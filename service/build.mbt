///|
/// The project's app on the registered device `name`: its version, build
/// number and code signature, without the checksum of the whole app that
/// [World::look] takes. Refuses where the device cannot be read.
async fn World::seen(
  self : World,
  name : String,
  app : @project.App,
) -> @run.Seen {
  let device = self.device(name, Read)
  @run.Seen::read(
    self.asked(
      device,
      "build",
      target(app),
      what="reading which build of the app is there",
      limit=undo_limit,
    ),
  )
}

///|
/// As [World::seen], but a device that cannot be read is told as that.
async fn World::seen_if_read(
  self : World,
  name : String,
  app : @project.App,
) -> @run.Seen {
  self.seen(name, app) catch {
    error if @async.is_being_cancelled() => raise error
    Refuse(Refused(error~, ..)) => Unread(error)
    error => raise error
  }
}

///|
/// The app on the run's device and on the far side, read beside each other.
/// `needed` refuses where the run's device cannot be read. The far side may
/// be off the network, or without the app, as a case.
async fn World::both_seen(
  self : World,
  device : String,
  far : String?,
  app : @project.App,
  needed~ : Bool,
) -> (@run.Seen, @run.Seen?) {
  let reads : Array[async () -> @run.Seen] = [
    () => {
      if needed {
        self.seen(device, app)
      } else {
        self.seen_if_read(device, app)
      }
    },
  ]
  if far is Some(far) {
    reads.push(() => self.seen_if_read(far, app))
  }
  let seen = @async.all(reads, max_concurrency=2)
  (seen[0], seen.get(1))
}

///|
/// The kind of a Mac as its maker calls it, such as `MacBook Air (13-inch,
/// M4, 2025)`, and its version of macOS, a line each: never its own name.
/// One too old to say it in full is asked for its short name.
let system_script : String =
  #|kind=$(/usr/sbin/ioreg -rd1 -k product-name | sed -n 's/.*"product-name" = <"\([^"]*\)">.*/\1/p' | head -n 1)
  #|test -n "$kind" || kind=$(/usr/sbin/system_profiler -detailLevel mini SPHardwareDataType | sed -n 's/^ *Model Name: //p')
  #|echo "$kind"; /usr/bin/sw_vers -productVersion

///|
/// What kind of device `name` is, `{"kind", "macos"}`; null for one that
/// does not say.
async fn World::system(self : World, name : String) -> Json {
  let device = self.device(name, Read)
  guard device.platform is Mac else { return Json::null() }
  let said = self.must(
    device,
    ["/bin/sh", "-c", system_script],
    what="reading what kind of Mac it is",
    limit=20,
  ) catch {
    error if @async.is_being_cancelled() => raise error
    _ => return Json::null()
  }
  match said.trim().split("\n").to_array() {
    [kind, macos] if kind != "" =>
      { "kind": Json(kind.to_owned()), "macos": Json(macos.to_owned()) }
    _ => Json::null()
  }
}

///|
/// The build a package or a device holds, as [World::look] read it.
fn Look::seen(self : Look) -> @run.Seen {
  if !self.installed {
    return Absent
  }
  There({
    version: self.version.unwrap_or(self.build.unwrap_or("")),
    number: self.build,
    signature: self.signature,
  })
}

///|
/// A build in a message.
fn named_build(build : @run.Build) -> String {
  match build.number {
    Some(number) => "\{build.version} (\{number})"
    None => build.version
  }
}

///|
/// Refuses a package that the open run on `device` cannot take: the first
/// installed in it is of its version, and one of its version is its build.
/// Any other version may come, as for an upgrade.
fn World::fits_the_run(
  self : World,
  device : @device.Device,
  dir : String,
  found : Look,
) -> Unit raise {
  guard self.store.read(open_run) is Some(run) &&
    run.device == device.name &&
    run.project == dir &&
    found.seen() is There(one) else {
    return
  }
  match run.build {
    None if one.version != run.version =>
      refuse(
        OtherBuild,
        "run \{run.id} is of \{run.version}, and the package holds \{named_build(one)}: the first app installed in a run is the one it tests",
        "install the package of \{run.version} first; or, to test \{one.version}, `\{@core.binary} run end` and start a run of it",
      )
    Some(tested) if one.version == run.version && one != tested =>
      refuse(
        OtherBuild,
        "the package is another build of \{run.version}, \{named_build(one)}, than the one run \{run.id} tests, \{named_build(tested)}",
        "`\{@core.binary} run end`, install it, and start a new run: what was passed was passed by other code",
      )
    _ => ()
  }
}
