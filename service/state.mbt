///|
/// `state`: moves the app's data aside and back.
async fn answer_state(
  world : World,
  verb : @core.StateVerb,
  device~ : String,
  project~ : String?,
  asks~ : Ref[String?] = { val: None, },
) -> @core.Answer {
  match verb {
    Status => {
      let device = world.device(device, Read)
      let (_, app) = world.project(project)
      StateShown(state=world.state_of(device, app, None).stringify())
    }
    Aside(agreed~, dry_run~) => {
      let device = world.device(device, MoveData, agreed~, dry=(dry_run, asks))
      let (_, app) = world.project(project)
      installed_at(app) |> ignore
      if app.data.is_empty() && app.defaults.is_empty() {
        refuse(
          BadProject,
          "the project does not say where `\{app.name}` keeps its data",
          "name its directories in `data` and its domains in `defaults` of `\{@project.path}`, then the command again",
        )
      }
      world.unblocked(device.name)
      let there = world.checked_aside(
        device,
        app,
        world.aside_undo(device, app),
      )
      if !there && !dry_run {
        let id = world.change_id(device)
        world.close_app(device, MoveData, app, id, agreed~)
        errdefer @async.protect_from_cancel(() => world.reopen(device, id))
        let plan = data_plan(device, app)
        let change = move_change(id, plan, what=data_aside(app))
        world.change(device, MoveData, change, agreed~, before => {
          world.move_aside(device, id, plan, before)
        })
      }
      world.state_written(device, app, aside=true, changed=!there)
    }
    Restore(dry_run~) => {
      // Whatever its tier says, what was moved is owed back.
      let device = world.registered(device)
      let (_, app) = world.project(project)
      guard world.aside_undo(device, app) is Some(undo) else {
        world.checked_aside(device, app, None) |> ignore
        return world.state_written(device, app, aside=false, changed=false)
      }
      if !world.claim(undo, world.me(), dry_run~) {
        refuse(
          UndoOpen,
          "another command is changing this device now",
          "wait until it ends, then the command again",
        )
      }
      if !dry_run {
        if world.put_back(undo) is Some(problem) {
          refuse(
            UndoOpen,
            "the data is not all back: \{problem}",
            "see to it on the device, then the command again; `\{@core.binary} undo list` keeps it until it is done",
          )
        }
        if undo.read is [.., "placed", id, _] {
          world.reopen(device, id)
        }
      }
      world.state_written(device, app, aside=false, changed=true)
    }
  }
}

///|
/// Where on a device what new users' walks made is kept, a directory for
/// each app.
let walks : String = "~/.local/share/roadtest/new-user"

///|
/// How the undo of the data of `app` moved aside says it: what finds it
/// again, too.
fn data_aside(app : @project.App) -> String {
  "the data of `\{app.bundle_id}` is aside"
}

///|
/// The open undo of the data of `app` moved aside on `device`.
fn World::aside_undo(
  self : World,
  device : @device.Device,
  app : @project.App,
) -> @journal.Undo? raise {
  self.store
  .read(tx => open_undos(tx, Some(device.name)))
  .iter()
  .find_first(undo => undo.what == data_aside(app))
}

///|
fn data_plan(device : @device.Device, app : @project.App) -> String raise {
  to_move(
    device,
    app,
    paths=app.data,
    domains=app.defaults,
    away="\{walks}/\{app.bundle_id}",
  )
}

///|
/// Only report a whole move of these paths with matching records here
/// and there. Restore still uses the original undo if a record was lost.
async fn World::checked_aside(
  self : World,
  device : @device.Device,
  app : @project.App,
  undo : @journal.Undo?,
) -> Bool {
  let fix = "check the project and use `\{@core.binary} undo all --device \{device.name}` with the store that moved the data"
  let args = match undo {
    None => ["state", app.bundle_id]
    Some(undo) => {
      guard undo.state is Kept &&
        undo.read is [.., "placed", id, plan] &&
        plan == data_plan(device, app) else {
        refuse(
          UndoOpen,
          "the open undo is not a whole move of these paths",
          fix,
        )
      }
      [id, app.bundle_id, undo.before]
    }
  }
  self.by_hand(
    device,
    "data-state",
    args,
    what="checking the data against its undo",
    code=UndoOpen,
    fix~,
  )
  |> ignore
  undo is Some(_)
}

///|
/// Where the data of `app` is on `device`: `aside` when a command has just
/// made it so, else as the device is read.
async fn World::state_of(
  self : World,
  device : @device.Device,
  app : @project.App,
  aside : Bool?,
) -> Json {
  let undo = self.aside_undo(device, app)
  let aside = match aside {
    Some(aside) => aside
    None => self.checked_aside(device, app, undo)
  }
  {
    "device": Json(device.name),
    "aside": Json(aside),
    "since": match undo {
      Some(undo) if aside => Json(undo.at)
      _ => Json::null()
    },
    "data": Json(app.data.map(at => Json(at))),
    "defaults": Json(app.defaults.map(at => Json(at))),
    "walks": self.asked(
      device,
      "walks",
      [app.bundle_id],
      what="reading what walks left",
    ),
  }
}

///|
/// The answer of `aside` and `restore`.
async fn World::state_written(
  self : World,
  device : @device.Device,
  app : @project.App,
  aside~ : Bool,
  changed~ : Bool,
) -> @core.Answer {
  Written(
    written=Json::object({ "state": self.state_of(device, app, Some(aside)) }).stringify(),
    changed~,
    undo=if changed && aside {
      ["\{@core.binary} state restore --device \{device.name}"]
    } else {
      []
    },
    irreversible=if changed && !aside {
      Some(
        "the app has its person's data again; what the walk made is kept in the last of `walks` and no command puts it in the app",
      )
    } else {
      None
    },
  )
}
