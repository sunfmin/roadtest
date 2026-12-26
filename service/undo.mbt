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
      for undo in @journal.order(world.store.read(tx => open_undos(tx, device))) {
        // One a command is at work on is that command's to put back.
        if world.at_work(undo.owner) {
          continue
        }
        if dry_run {
          done.push(undo)
          continue
        }
        let claimed = world.store.write(dry_run=false, tx => {
            claim_undo(tx, undo, me)
          }).0
        if claimed && world.put_back(undo) is None {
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
