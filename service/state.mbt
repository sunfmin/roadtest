///|
/// `state`: moves the app's data aside and back.
async fn answer_state(
  world : World,
  verb : @core.StateVerb,
  device~ : String,
  project~ : String?,
) -> @core.Answer {
  match verb {
    Status => {
      let device = world.device(device, Read)
      let (_, app) = world.project(project)
      StateShown(state=world.state_of(device, app, None).stringify())
    }
    Aside(agreed~, dry_run~) => {
      let device = world.device(device, MoveData, agreed~)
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
      let there = world.aside_undo(device, app) is Some(_)
      if !there && !dry_run {
        world.close_app(device, MoveData, app, agreed~)
        let id = new_id()
        let change = by_hand_change(
          id,
          what=data_aside(app),
          read=("placed", []),
          back=("back", []),
          left=true,
        )
        world.change(device, MoveData, change, agreed~, () => {
          world.move_aside(
            device,
            id,
            app,
            paths=app.data,
            domains=app.defaults,
            away="\{walks}/\{app.bundle_id}",
          )
        })
      }
      world.state_written(device, app, aside=true, changed=!there)
    }
    Restore(dry_run~) => {
      // Whatever its tier says, what was moved is owed back.
      let device = world.registered(device)
      let (_, app) = world.project(project)
      guard world.aside_undo(device, app) is Some(undo) else {
        return world.state_written(device, app, aside=false, changed=false)
      }
      let taken = "another command is putting the data back now"
      if world.at_work(undo.owner) {
        refuse(UndoOpen, taken, "wait until it ends, then the command again")
      }
      if !dry_run {
        let me = world.me()
        if !world.store.write(dry_run=false, tx => claim_undo(tx, undo, me)).0 {
          refuse(UndoOpen, taken, "wait until it ends, then the command again")
        }
        if world.put_back(undo) is Some(problem) {
          refuse(
            UndoOpen,
            "the data is not all back: \{problem}",
            "see to it on the device, then the command again; `\{@core.binary} undo list` keeps it until it is done",
          )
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
/// Where the data of `app` is on `device`: `aside` when a command has just
/// made it so, else as the device is read.
async fn World::state_of(
  self : World,
  device : @device.Device,
  app : @project.App,
  aside : Bool?,
) -> Json {
  let undo = self.aside_undo(device, app)
  let aside = match (aside, undo) {
    (Some(aside), _) => aside
    (None, None) => false
    (None, Some(undo)) =>
      self
      .must(
        device,
        [..undo.read],
        what="reading whether the data is aside",
        limit=undo_limit,
      )
      .trim() ==
      "aside"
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
