///|
/// `undo`: lists the open undos, or does one or all of them.
async fn answer_undo(world : World, verb : @core.UndoVerb) -> @core.Answer {
  if verb is (List(device=Some(name)) | All(device=Some(name), ..)) {
    world.registered(name) |> ignore
  }
  match verb {
    List(device~) => {
      let (undos, cursor) = world.store.read(tx => {
        (@journal.order(open_undos(tx, device)), tx.cursor())
      })
      Undos(undos=FixedArray::from_array(undos), cursor~)
    }
    One(id~, dry_run~) => world.undo_one(id.to_int64(), dry_run~)
    All(device~, dry_run~) => {
      let done : Array[@journal.Undo] = []
      let me = world.me()
      let pending = @journal.order(
        world.store.read(tx => open_undos(tx, device)),
      )
      let busy : Array[String] = []
      for undo in pending {
        if busy.contains(undo.device) {
          continue
        }
        if !world.claim(undo, me, dry_run~, latest=pending[0].id) {
          busy.push(undo.device)
          continue
        }
        if dry_run {
          done.push(undo)
        } else if world.put_back(undo) is None {
          done.push({ ..undo, state: Closed, problem: "", })
        }
      }
      let left = @journal.order(world.store.read(tx => open_undos(tx, device))).filter(undo => {
          !(dry_run && done.iter().any(it => it.id == undo.id))
        },
      )
      Undone(
        done=FixedArray::from_array(done),
        left=FixedArray::from_array(left),
      )
    }
  }
}

///|
/// Leave a busy device to the command using it. Check for a new owner
/// or a later change again in the transaction that takes this undo.
async fn World::claim(
  self : World,
  undo : @journal.Undo,
  owner : String,
  dry_run~ : Bool,
  latest? : Int64,
) -> Bool {
  let prior = self.store.read(tx => open_undos(tx, Some(undo.device)))
  if !prior.contains(undo) {
    return false
  }
  for item in prior {
    if (latest is Some(id) && item.id > id) || self.at_work(item.owner) {
      return false
    }
  }
  if dry_run {
    return true
  }
  self.store.write(dry_run=false, tx => {
    if open_undos(tx, Some(undo.device)) != prior {
      return false
    }
    // The whole open list still matches, including this undo's owner.
    // Mark it halfway before any part of its way back can be interrupted.
    set_undo(tx, undo.id, Halfway, owner~, problem=undo.problem)
    true
  }).0
}

///|
/// The name of the change on the device, and what its read is of: the verb
/// of [hand] and its arguments. `None` for a program that is not [hand]'s.
fn hand_words(undo : @journal.Undo) -> (String, String, Array[String])? {
  match undo.read {
    [_, _, _, "--", verb, id, .. rest] => Some((verb, id, rest.to_owned()))
    _ => None
  }
}

///|
/// What the change of `undo` touches on its device.
fn touches(undo : @journal.Undo) -> Array[@journal.Touch] {
  match hand_words(undo) {
    Some(("placed", _, [plan])) => {
      let plan = @json.parse(plan) catch { _ => Json::null() }
      guard plan
        is {
          "app": [String(app), ..],
          "paths": Array(paths),
          "domains": Array(domains),
          ..
        } else {
        return [Anything]
      }
      let touches : Array[@journal.Touch] = [
        if paths.contains(Json(app)) {
          Installed(app)
        } else {
          Closes(app)
        },
      ]
      for path in paths {
        touches.push(if path is String(path) { Place(path) } else { Anything })
      }
      for domain in domains {
        touches.push(
          if domain is String(domain) {
            Place("defaults:\{domain}")
          } else {
            Anything
          },
        )
      }
      touches
    }
    Some(("running", _, [app, ..])) => [Running(app)]
    Some(("permits", _, [app, _, _, .. names])) =>
      names.to_owned().map(name => @journal.Touch::Permission(app, name))
    Some(("net", _, things)) =>
      things.map(thing => @journal.Touch::Network(thing))
    Some(("screen" | "awake", _, _)) => [Screen]
    Some(("input", _, _)) => [Input]
    _ => [Anything]
  }
}

///|
/// Those of `open`, the undos open on its device, that go before `undo`.
fn before_it(
  undo : @journal.Undo,
  open : Array[@journal.Undo],
) -> Array[@journal.Undo] {
  let later = @journal.order(open).filter(it => it.id > undo.id)
  later.rev_in_place()
  @journal.goes_first(touches(undo), later.map(it => (it, touches(it))))
}

///|
/// Puts back the one change `id` and closes its undo, whatever else is open.
/// Refused where a later one rests on it. The app that was closed for this
/// change alone is opened again: that was a part of it. Done already, it
/// changes nothing, so a command cut off is simply given again.
async fn World::undo_one(
  self : World,
  id : Int64,
  dry_run~ : Bool,
) -> @core.Answer {
  guard self.store.read(tx => undo_row(tx, id)) is Some(undo) else {
    refuse(
      NotThere,
      "there is no undo \{id}",
      "run `\{@core.binary} undo list` for those that are open",
    )
  }
  let done : Array[@journal.Undo] = []
  if !(undo.state is Closed) {
    let open = self.store.read(tx => open_undos(tx, Some(undo.device)))
    let first = before_it(undo, open)
    if first.length() > 0 {
      let named = first.map(it => "\{it.id}, \{it.what}").join("; ")
      let commands = first
        .map(it => "`\{@core.binary} undo one \{it.id}`")
        .join(", then ")
      refuse(
        UndoOpen,
        "undo \{id}, \{undo.what}, cannot be done alone: later changes rest on it: \{named}",
        "run \{commands}, then the command again",
      )
    }
    self.do_one(undo, open, dry_run~)
    done.push({ ..undo, state: Closed, problem: "", })
  }
  let open = self.store
    .read(tx => open_undos(tx, Some(undo.device)))
    .filter(it => !dry_run || it.id != undo.id)
  if hand_words(undo) is Some((_, name, _)) &&
    open.iter().find_first(it => closed_for(it) == Some(name)) is Some(closed) &&
    before_it(closed, open).is_empty() {
    self.do_one(closed, open, dry_run~)
    done.push({ ..closed, state: Closed, problem: "", })
  }
  let left = @journal.order(open).filter(it => {
    !done.iter().any(done => done.id == it.id)
  })
  Undone(done=FixedArray::from_array(done), left=FixedArray::from_array(left))
}

///|
/// Does `undo` alone, or refuses with why it could not be done. `open` are
/// the undos its device had when this was decided: any later one, or a
/// command at work there, comes first.
async fn World::do_one(
  self : World,
  undo : @journal.Undo,
  open : Array[@journal.Undo],
  dry_run~ : Bool,
) -> Unit {
  let latest = open.fold(init=undo.id, (id, it) => {
    if it.id > id {
      it.id
    } else {
      id
    }
  })
  if !self.claim(undo, self.me(), dry_run~, latest~) {
    refuse(
      UndoOpen,
      "another command is changing `\{undo.device}` now",
      "wait until it ends, then the command again",
    )
  }
  if !dry_run && self.put_back(undo) is Some(problem) {
    refuse(
      UndoOpen,
      "undo \{undo.id}, \{undo.what}, could not be done: \{problem}",
      "see to it on the device, then `\{@core.binary} undo one \{undo.id}`; it stays open until then",
    )
  }
}

///|
/// The command that puts back the change `name` of `device`, just made and
/// left; with `--dry-run` its number is not known yet.
fn World::put_back_by(
  self : World,
  device : @device.Device,
  name : String,
) -> FixedArray[String] raise {
  let open = self.store.read(tx => open_undos(tx, Some(device.name)))
  let id = match
    open
    .iter()
    .find_first(it => hand_words(it) is Some((_, id, _)) && id == name) {
    Some(undo) => undo.id.to_string()
    None => "<ID>"
  }
  ["\{@core.binary} undo one \{id}"]
}
