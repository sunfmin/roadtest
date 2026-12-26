///|
/// `undo`: lists or does the open undos.
async fn answer_undo(
  world : World,
  verb : @core.UndoVerb,
  device~ : String?,
) -> @core.Answer {
  if device is Some(name) {
    world.registered(name) |> ignore
  }
  match verb {
    List => {
      let (undos, cursor) = world.store.read(tx => {
        (@journal.order(open_undos(tx, device)), tx.cursor())
      })
      Undos(undos=FixedArray::from_array(undos), cursor~)
    }
    All(dry_run~) => {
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
    claim_undo(tx, undo, owner)
  }).0
}
