///|
async fn busy_device(world : World, dir : String) -> Unit {
  let me = world.me()
  world.store.write(dry_run=false, tx => {
    add_undo(tx, "spare", thing(dir, true), "changed", me)
  })
  |> ignore
}

///|
async test "undo leaves the whole busy device alone but puts the others back" {
  on_a_device(async fn(world, spare, dir) {
    world.change(spare, Install, thing(dir, true), () => write_over(dir))
    busy_device(world, dir)
    left_halfway(world, "mine", "independent", ["/usr/bin/true"], "", [])
    for dry_run in [true, false] {
      guard answer_undo(world, All(dry_run~), device=None)
        is Undone(done~, left~) else {
        fail("no undo")
      }
      assert_eq(done.map(item => item.device), ["mine"])
      assert_eq(left.length(), 2)
      assert_eq(@fs.read_text("\{dir}/thing"), "changed")
    }
  })
}

///|
async test "state restore cannot run under a newer change still at work" {
  on_a_device(async fn(world, spare, dir) {
    world.env["HOME"] = dir
    @fs.mkdir("\{dir}/roadtest")
    @fs.write_text("\{dir}/roadtest/app.json", app_text)
    let data = { ..thing(dir, true), what: data_aside(sample_app()), }
    world.change(spare, MoveData, data, () => write_over(dir))
    busy_device(world, dir)
    let (code, _) = refused_for(async fn() {
      answer_state(
        world,
        Restore(dry_run=false),
        device=spare.name,
        project=Some(dir),
      )
      |> ignore
    })
    assert_eq(code, UndoOpen)
    assert_eq(@fs.read_text("\{dir}/thing"), "changed")
  })
}

///|
async test "a different registration cannot authorize a call on the original own Mac" {
  on_a_device(async fn(world, _spare, dir) {
    let device = world.registered("mine")
    world.store.write(dry_run=false, tx => {
      tx.execute("UPDATE devices SET tier = 'free' WHERE name = 'mine'", [])
    })
    |> ignore
    refused_for(async fn() {
      world.change(device, MoveData, thing(dir, true), () => write_over(dir))
    })
    |> ignore
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_eq(open(world).length(), 0)
  })
}

///|
fn paused_read(dir : String) -> Array[String] {
  let script =
    #|cat "$0/thing"
    #|touch "$0/reading"
    #|for i in $(seq 100); do test -e "$0/done" && break; sleep .02; done
  ["/bin/sh", "-c", script, dir]
}

///|
async fn wait_for_read(dir : String) -> Unit {
  for _ in 0..<300 {
    if @fs.exists("\{dir}/reading") {
      return
    }
    @async.sleep(5)
  }
  fail("the read did not start")
}

///|
async test "a tier changed during the read stops the command before it acts" {
  on_a_device(async fn(world, spare, dir) {
    let change = { ..thing(dir, true), read: paused_read(dir), }
    @async.with_task_group(group => {
      group.spawn_bg(async fn() {
        wait_for_read(dir)
        world.store.write(dry_run=false, tx => {
          tx.execute("UPDATE devices SET tier = 'own' WHERE name = 'spare'", [])
        })
        |> ignore
        @fs.write_text("\{dir}/done", "")
      })
      refused_for(async fn() {
        world.change(spare, MoveData, change, () => write_over(dir))
      })
      |> ignore
    })
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_eq(open(world).length(), 0)
  })
}

///|
async test "a change cannot act on a stale reading after another command finished" {
  on_a_device(async fn(world, spare, dir) {
    let change = { ..thing(dir, true), read: paused_read(dir), }
    @async.with_task_group(group => {
      group.spawn_bg(async fn() {
        wait_for_read(dir)
        world.change(spare, MoveData, thing(dir, true), () => write_over(dir))
        @fs.write_text("\{dir}/done", "")
      })
      refused_for(async fn() {
        world.change(spare, MoveData, change, () => write_over(dir))
      })
      |> ignore
    })
    assert_eq(@fs.read_text("\{dir}/copy"), "as it was")
    assert_eq(open(world).length(), 1)
  })
}

///|
async test "a busy undo skipped at the start still protects the one beneath it when it finishes" {
  on_a_device(async fn(world, spare, dir) {
    world.change(spare, Install, thing(dir, true), () => write_over(dir))
    left_halfway(world, "mine", "independent", paused_read(dir), "changed", [])
    busy_device(world, dir)
    let latest = @journal.order(open(world))[0].id
    @async.with_task_group(group => {
      group.spawn_bg(async fn() {
        wait_for_read(dir)
        world.store.write(dry_run=false, tx => {
          set_undo(tx, latest, Kept, owner="", problem="")
        })
        |> ignore
        @fs.write_text("\{dir}/done", "")
      })
      answer_undo(world, All(dry_run=false), device=None) |> ignore
    })
    assert_eq(@fs.read_text("\{dir}/thing"), "changed")
    assert_eq(open(world).length(), 2)
  })
}

///|
async test "two changes begun in the same instant never share a copy directory" {
  on_a_device(async fn(world, _spare, _dir) {
    let seen : Array[String] = []
    for _ in 0..<64 {
      let id = world.new_id()
      assert_false(seen.contains(id))
      seen.push(id)
    }
  })
}
