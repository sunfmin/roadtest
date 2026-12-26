///|
/// `app`: installs, removes or reads the app on a device.
async fn answer_app(
  world : World,
  verb : @core.AppVerb,
  device~ : String,
  project~ : String?,
) -> @core.Answer {
  match verb {
    Version => {
      let device = world.device(device, Read)
      let (_, app) = world.project(project)
      let now = world.look(device, target(app))
      AppShown(app=now.shown(device).stringify())
    }
    Install(path~, dry_run~) => {
      let device = world.device(device, Install)
      let (dir, app) = world.project(project)
      world.install(device, dir, app, path, dry_run~)
    }
    Remove(agreed~, dry_run~) => {
      let device = world.device(device, RemoveApp, agreed~)
      let (_, app) = world.project(project)
      let at = replaced_at(app)
      world.unblocked(device.name)
      let now = world.look(device, target(app))
      let written = Json::object({
        "app": { ..now, installed: false, }.shown(device),
        "before": @help.nullable(now.version),
      }).stringify()
      if !now.installed || dry_run {
        return Written(
          written~,
          changed=now.installed,
          undo=if now.installed { world.put_back_by(device, "") } else { [] },
          irreversible=None,
        )
      }
      let id = world.change_id(device)
      world.close_app(device, RemoveApp, app, id, agreed~)
      errdefer @async.protect_from_cancel(() => world.reopen(device, id))
      let plan = to_move(device, app, paths=[at])
      let change = move_change(
        id,
        plan,
        what="`\{app.bundle_id}` \{now.version.unwrap_or("")} is removed",
      )
      world.change_from(device, RemoveApp, change, agreed~, before => {
        world.move_aside(device, id, plan, before)
      })
      Written(
        written~,
        changed=true,
        undo=world.put_back_by(device, id),
        irreversible=None,
      )
    }
  }
}

///|
/// An app as the device it is on, or its package, shows it.
priv struct Look {
  installed : Bool
  version : String?
  build : String?
  bundle_id : String?
  /// Its signing team, `None` for none.
  team : String?
  /// Why its signature is not whole; `None` when it is.
  unsigned : String?
  open : Bool
  /// The checksum of all of it; empty where there is none.
  sum : String
  /// What identifies its code, as [@run.Build] has it.
  signature : String
  at : String
}

///|
/// The app `json`, what [hand] answered of it, tells of.
fn Look::read(json : Json) -> Look {
  let text = key => {
    if json is Object(o) && o.get(key) is Some(String(text)) {
      Some(text)
    } else {
      None
    }
  }
  let holds = key => json is Object(o) && o.get(key) is Some(True)
  let installed = holds("installed")
  {
    installed,
    version: text("version"),
    build: text("build"),
    bundle_id: text("bundle_id"),
    team: text("team"),
    unsigned: if holds("signed") || !installed {
      None
    } else {
      Some(text("why").unwrap_or("it is not signed"))
    },
    open: holds("open"),
    sum: text("sum").unwrap_or(""),
    signature: text("code").unwrap_or(""),
    at: text("at").unwrap_or(""),
  }
}

///|
/// The app as an answer shows it.
fn Look::shown(self : Look, device : @device.Device) -> Json {
  if !self.installed {
    return { "device": Json(device.name), "installed": false }
  }
  {
    "device": Json(device.name),
    "installed": true,
    "version": @help.nullable(self.version),
    "build": @help.nullable(self.build),
    "team": @help.nullable(self.team),
    "signature": match self.unsigned {
      None => "whole"
      Some(why) => Json("broken: \{why}")
    },
    "open": Json(self.open),
  }
}

///|
/// The project's app on `device`, as it is now.
async fn World::look(
  self : World,
  device : @device.Device,
  which : Array[String],
) -> Look {
  Look::read(
    self.asked(device, "look", which, what="reading the app", limit=undo_limit),
  )
}

///|
/// What a move covers, including where to keep a walk's data or the
/// checksum of the one replacement an install may take away again.
fn to_move(
  device : @device.Device,
  app : @project.App,
  paths~ : Array[String],
  domains~ : Array[String] = [],
  away~ : String = "",
  replacement~ : String = "",
) -> String raise {
  let want : Json = {
    "app": ToJson::to_json(target(app)),
    "manual": Json(device.tier is Own),
    "away": Json(away),
    "replacement": Json(replacement),
    "paths": Json(paths.map(path => Json(path))),
    "domains": Json(domains.map(domain => Json(domain))),
  }
  want.stringify()
}

///|
fn move_change(id : String, plan : String, what~ : String) -> Change {
  let change = by_hand_change(
    id,
    what~,
    read=("placed", [plan]),
    back=("back", [plan]),
    left=true,
  )
  { ..change, clean: by_hand("clean", [id, plan]), }
}

///|
async fn World::move_aside(
  self : World,
  device : @device.Device,
  id : String,
  plan : String,
  before : String,
) -> Unit {
  self.by_hand(
    device,
    "aside",
    [id, plan, before],
    what="copying and moving away what is there",
    limit=undo_limit,
  )
  |> ignore
}

///|
/// Why the app of a package is not the one the project describes: `None`
/// when it is.
fn not_the_projects(app : @project.App, found : Look) -> String? {
  if found.bundle_id != Some(app.bundle_id) {
    return Some(
      "it is `\{found.bundle_id.unwrap_or("")}`, and the project's is `\{app.bundle_id}`",
    )
  }
  if found.unsigned is Some(why) {
    return Some("its signature is not whole: \{why}")
  }
  if app.team is Some(team) && found.team != Some(team) {
    let by = match found.team {
      Some(team) => "by the team `\{team}`"
      None => "by no team"
    }
    return Some("it is signed \{by}, and the project's by `\{team}`")
  }
  None
}

///|
/// Installs the app of the package `path`, a file of this host. It is read
/// and judged here, before the device is touched; the one installed is
/// copied, the copy verified, and moved away; then the new one is put in its
/// place and read again there.
async fn World::install(
  self : World,
  device : @device.Device,
  project : String,
  app : @project.App,
  path : String,
  dry_run~ : Bool,
) -> @core.Answer {
  let at = replaced_at(app)
  self.unblocked(device.name)
  @scratch.with_dir("package", async fn(dir) {
    let here = this_mac()
    let refused = "give the package that will be released, a `.app`, `.zip` or `.dmg` of the project's app; `\{@core.binary} project check` shows what the project says of it"
    let found = Look::read(
      @json.parse(
        self.by_hand(
          here,
          "unpack",
          [@fs.realpath(path) catch { _ => path }, dir, app.bundle_id],
          what="reading the package `\{path}`",
          limit=undo_limit,
          code=BadPackage,
          fix=refused,
        ),
      ),
    )
    if not_the_projects(app, found) is Some(why) {
      refuse(BadPackage, "`\{path}` is not the project's app: \{why}", refused)
    }
    self.fits_the_run(device, project, found)
    let before = self.look(device, target(app))
    // The run is of the first build of its version that is installed.
    let settle = (now : Look) => {
      self.store.write(dry_run~, tx => {
        if open_run(tx) is Some(run) &&
          run.device == device.name &&
          run.project == project {
          settle_build(tx, run, now.seen()) |> ignore
        }
      })
      |> ignore
    }
    let written = (now : Look) => {
      Json::object({
        "app": now.shown(device),
        "before": @help.nullable(before.version),
      }).stringify()
    }
    if before.sum == found.sum {
      settle(before)
      return @core.Answer::Written(
        written=written(before),
        changed=false,
        undo=[],
        irreversible=None,
      )
    }
    if dry_run {
      return Written(
        written=written(found),
        changed=true,
        undo=self.put_back_by(device, ""),
        irreversible=None,
      )
    }
    let zip = "\{dir}/package.zip"
    self.by_hand(
      here,
      "pack",
      [found.at, zip],
      what="packing the app",
      limit=undo_limit,
    )
    |> ignore
    let id = self.change_id(device)
    self.close_app(device, Install, app, id, agreed=false)
    errdefer @async.protect_from_cancel(() => self.reopen(device, id))
    let plan = to_move(device, app, paths=[at], replacement=found.sum)
    let change = move_change(
      id,
      plan,
      what="`\{app.bundle_id}` \{found.version.unwrap_or("")} is installed, in place of \{before.version.unwrap_or("none")}",
    )
    let now = self.change_from(device, Install, change, async fn(was) {
      self.by_hand(
        device,
        "receive",
        [id],
        what="sending the app",
        limit=undo_limit,
        file=zip,
      )
      |> ignore
      self.move_aside(device, id, plan, was)
      self.by_hand(
        device,
        "place",
        [id, at, found.sum],
        what="installing the app",
        limit=undo_limit,
      )
      |> ignore
      let now = self.look(device, target(app))
      if not_the_projects(app, now) is Some(why) {
        refuse(
          Failed,
          "what is installed on `\{device.name}` is not right: \{why}",
          "see to it on the device, then the command again",
        )
      }
      now
    })
    settle(now)
    Written(
      written=written(now),
      changed=true,
      undo=self.put_back_by(device, id),
      irreversible=None,
    )
  })
}

///|
/// This Mac as [World::run] takes it, for work on a file of its own: no
/// registered device, so nothing of it is changed by it.
fn this_mac() -> @device.Device raise {
  let made = @device.Device::new(
    name="this-mac",
    platform=Mac,
    tier=Connect,
    reach=Local,
    address=None,
    password_command=None,
  )
  guard made is Ok(device) else { fail("this Mac is no device") }
  device
}
