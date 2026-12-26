///|
/// A world of its own: a store, and two devices, `spare` (`free`, this Mac)
/// and `theirs` (`connect`), with a directory to change.
async fn on_a_device(
  body : async (World, @device.Device, String) -> Unit,
) -> Unit {
  @scratch.with_dir("change", async fn(dir) {
    let store = @db.open("\{dir}/store.db", migrations=@core.migrations)
    defer store.close()
    let world = { store, env: @env.get_env_vars(), }
    let spare = registered(world, "spare", Free)
    registered(world, "theirs", Connect) |> ignore
    registered(world, "mine", Own) |> ignore
    @fs.write_text("\{dir}/thing", "as it was", create_mode=CreateNew)
    body(world, spare, dir)
  })
}

///|
/// `name` registered in the store, this Mac, of `tier`.
fn registered(
  world : World,
  name : String,
  tier : @device.Tier,
  password_command? : String,
) -> @device.Device raise {
  let made = @device.Device::new(
    name~,
    platform=Mac,
    tier~,
    reach=Local,
    address=None,
    password_command~,
  )
  guard made is Ok(device) else { fail("no such device") }
  world.store.write(dry_run=false, tx => add_device(tx, device)) |> ignore
  device
}

///|
/// The change of `dir`'s thing: its way back is a copy `body` makes first.
fn thing(dir : String, left : Bool) -> Change {
  {
    what: "the thing is changed",
    read: ["/bin/cat", "\{dir}/thing"],
    back: ["/bin/cp", "\{dir}/copy", "\{dir}/thing"],
    clean: ["/bin/rm", "-f", "\{dir}/copy"],
    password: false,
    left,
  }
}

///|
/// Copies the thing, then writes over it.
async fn write_over(dir : String) -> Unit {
  @fs.write_text(
    "\{dir}/copy",
    @fs.read_text("\{dir}/thing"),
    create_mode=CreateOrTruncate,
  )
  @fs.write_text("\{dir}/thing", "changed", create_mode=TruncateExisting)
}

///|
/// Why `body` was refused: its code and fix.
async fn refused_for(body : async () -> Unit) -> (@core.Refusal, String) {
  body() catch {
    Refuse(Refused(faults~, ..)) => return (faults[0].code, faults[0].fix)
    error => raise error
  }
  fail("it was not refused")
}

///|
/// An undo of `device` left by a command that has ended, put back by `back`.
fn left_halfway(
  world : World,
  device : String,
  what : String,
  read : Array[String],
  before : String,
  back : Array[String],
) -> Unit raise {
  let change = { what, read, back, clean: [], password: false, left: true, }
  world.store.write(
    dry_run=false,
    // No process has this number and this start.
    tx => add_undo(tx, device, change, before, "1 Thu Jan  1 00:00:00 1970"),
  )
  |> ignore
}

///|
fn open(world : World) -> Array[@journal.Undo] raise {
  world.store.read(tx => open_undos(tx, None))
}

///|
async test "each change writes its undo to the store and commits it before it acts" {
  on_a_device((world, spare, dir) => {
    world.change(spare, Install, thing(dir, false), async fn() {
      // Another process opens the store: what is not committed is not there.
      let other = @db.open("\{dir}/store.db", migrations=@core.migrations)
      defer other.close()
      let undos = other.read(tx => open_undos(tx, Some("spare")))
      assert_eq(undos.length(), 1)
      assert_eq(undos[0].before, "as it was")
      assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
      write_over(dir)
    })
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_eq(open(world).length(), 0)
  })
}

///|
async test "an undo closes only when the device was read again and matches" {
  on_a_device((world, spare, dir) => {
    // Its way back does nothing, and says that it went well.
    let change = { ..thing(dir, true), back: ["/usr/bin/true"], }
    world.change(spare, Install, change, () => write_over(dir))
    let answer = answer_undo(world, All(device=None, dry_run=false))
    guard answer is Undone(done~, left~) else { fail("no answer") }
    assert_eq((done.length(), left.length()), (0, 1))
    assert_eq(left[0].problem, "it was put back, and is not as it was")
    // Put right by hand, it is read again, and closes.
    @fs.write_text("\{dir}/thing", "as it was", create_mode=TruncateExisting)
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(done~, left~) else {
      fail("no answer")
    }
    assert_eq((done.length(), left.length()), (1, 0))
  })
}

///|
async test "commands that change a device with an undo an ended command left halfway are refused, the fix naming what puts it back" {
  on_a_device((world, spare, dir) => {
    left_halfway(
      world,
      "spare",
      "cut off",
      ["/bin/cat", "\{dir}/thing"],
      "as it was",
      ["/usr/bin/true"],
    )
    let acted = Ref(false)
    let (code, fix) = refused_for(async fn() {
      world.change(spare, Install, thing(dir, false), () => acted.val = true)
    })
    assert_eq(code, UndoOpen)
    assert_true(fix.contains("roadtest undo one "), msg=fix)
    assert_false(acted.val)
    answer_undo(world, All(device=Some("spare"), dry_run=false)) |> ignore
    world.change(spare, Install, thing(dir, false), () => acted.val = true)
    assert_true(acted.val)
  })
}

///|
async test "a change left on purpose does not refuse the next one" {
  on_a_device((world, spare, dir) => {
    world.change(spare, MoveData, thing(dir, true), () => write_over(dir))
    assert_eq(open(world).map(undo => undo.state), [Kept])
    let next = {
      ..thing(dir, true),
      back: ["/bin/sh", "-c", "printf changed > \"$0\"", "\{dir}/thing"],
      clean: [],
    }
    world.change(spare, Install, next, async fn() {
      @fs.write_text("\{dir}/thing", "twice", create_mode=TruncateExisting)
    })
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(done~, left~) else {
      fail("no answer")
    }
    assert_eq((done.length(), left.length()), (2, 0))
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
  })
}

///|
async test "undos are done last first; one that cannot be done stays open and is told, the others go on" {
  on_a_device((world, _spare, dir) => {
    let log = "\{dir}/log"
    @fs.write_text(log, "", create_mode=CreateNew)
    let add = (name : String, ends : String) => {
      left_halfway(
        world,
        "spare",
        name,
        ["/bin/sh", "-c", "grep -c \{name} \"$0\" || true", log],
        "0\n",
        ["/bin/sh", "-c", "echo \{name}-tried >> \"$0\"; \{ends}", log],
      )
    }
    // Each reads as not as it was from the start.
    @fs.write_text(log, "one\ntwo\nthree\n", create_mode=TruncateExisting)
    let gone = (name : String) => {
      "sed -i '' '/^\{name}/d' \"$0\"; echo \{name.rev()} >> \"$0.done\""
    }
    add("one", gone("one"))
    add("two", "echo no way >&2; exit 9")
    add("three", gone("three"))
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(done~, left~) else {
      fail("no answer")
    }
    assert_eq(done.map(undo => undo.what), ["three", "one"])
    assert_eq(left.map(undo => undo.what), ["two"])
    assert_eq(left[0].problem, "putting it back exited 9: no way")
    assert_eq(@fs.read_text("\{log}.done"), "eerht\neno\n")
  })
}

///|
async test "a copy is deleted only after the original is back and verified" {
  on_a_device((world, spare, dir) => {
    let change = { ..thing(dir, true), back: ["/usr/bin/true"], }
    world.change(spare, Install, change, () => write_over(dir))
    answer_undo(world, All(device=None, dry_run=false)) |> ignore
    assert_eq(@fs.read_text("\{dir}/copy"), "as it was")
    @fs.write_text("\{dir}/thing", "as it was", create_mode=TruncateExisting)
    answer_undo(world, All(device=None, dry_run=false)) |> ignore
    assert_false(@fs.exists("\{dir}/copy"))
  })
}

///|
async test "a change that fails is put back at once, and says why it failed" {
  on_a_device((world, spare, dir) => {
    let (code, _) = refused_for(async fn() {
      world.change(spare, Install, thing(dir, true), async fn() {
        write_over(dir)
        refuse(Unreachable, "gone", "wait")
      })
    })
    assert_eq(code, Unreachable)
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_eq(open(world).length(), 0)
  })
}

///|
async test "an undo whose command is still at work is left to it" {
  on_a_device((world, _spare, dir) => {
    let change = thing(dir, true)
    let me = world.me()
    assert_true(world.at_work(me))
    world.store.write(dry_run=false, tx => {
      add_undo(tx, "spare", change, "other", me)
    })
    |> ignore
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(done~, left~) else {
      fail("no answer")
    }
    assert_eq((done.length(), left.length()), (0, 1))
    assert_eq(left[0].problem, "")
  })
}

///|
async test "every command that acts asks the tier first: nothing is run, read or recorded where it forbids" {
  on_a_device((world, _spare, dir) => {
    for name in ["theirs", "mine"] {
      let device = world.registered(name)
      let change = {
        ..thing(dir, true),
        read: ["/usr/bin/touch", "\{dir}/read"],
      }
      let (code, _) = refused_for(async fn() {
        world.change(device, Disturb(Lock), change, () => write_over(dir))
      })
      assert_eq(code, TierForbids)
    }
    assert_false(@fs.exists("\{dir}/read"))
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_eq(open(world).length(), 0)
  })
}

///|
async test "a device that is not registered is refused and never touched" {
  on_a_device((world, spare, dir) => {
    world.store.write(dry_run=false, tx => remove_device(tx, spare)) |> ignore
    let (code, _) = refused_for(async fn() {
      world.change(spare, Install, thing(dir, true), () => write_over(dir))
    })
    assert_eq(code, UnknownDevice)
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
  })
}

///|
async test "every table reads back what was written" {
  on_a_device((world, _spare, _dir) => {
    world.store.write(dry_run=false, tx => {
      let run = add_run(
        tx,
        kind=Full,
        version="1.2",
        device="spare",
        far=None,
        project="/p",
      )
      assert_eq(Json(open_run(tx)), Json(Some(run)))
      let (before, first) = set_result(
        tx,
        run=run.id,
        case_id="a",
        outcome=Failed,
        why=Some("w"),
        finding=Some(1),
      )
      assert_true(before is None)
      assert_eq(Json(result_rows(tx, run.id)), Json([first]))
      let (prior, again) = set_result(
        tx,
        run=run.id,
        case_id="a",
        outcome=Passed,
        why=None,
        finding=None,
      )
      assert_eq(Json(prior), Json(Some(first)))
      assert_eq(Json(result_rows(tx, run.id)), Json([again]))
      let figures = add_figures(
        tx,
        run=run.id,
        figures={ "launch_ms": 5 },
        line=None,
      )
      assert_eq(Json(figures_rows(tx, run.id)), Json([figures]))
      let evidence = add_evidence(
        tx,
        run=Some(run.id),
        finding=None,
        device="spare",
        files=["/a.jpg"],
        status=None,
      )
      assert_eq(Json(evidence_rows(tx)), Json([evidence]))
      remove_evidence(tx, evidence)
      assert_eq(evidence_rows(tx).length(), 0)
      let record = @finding.Record::read({
        "title": "t",
        "grave": true,
        "case": "a",
        "device": "spare",
        "version": "1.2",
        "situation": "s",
        "steps": ["one"],
        "seen": "x",
        "expected": "y",
        "evidence": ["/a.jpg"],
        "fixed_means": "z",
      })
      guard record is Ok(record) else { fail("no record") }
      let finding = add_finding(tx, record, run=Some(run.id))
      let waiting = {
        ..finding,
        state: @finding.State::Waiting,
        fixed_in: Some("1.3"),
      }
      set_finding(tx, finding, waiting)
      assert_eq(Json(finding_rows(tx)), Json([waiting]))
      let ended = end_run(tx, run, unseen())
      assert_true(open_run(tx) is None)
      assert_eq(Json(last_run(tx)), Json(Some(ended)))
    })
    |> ignore
  })
}

///|
async test "what a cut-off command still does on the device after it was read is put back too" {
  on_a_device((world, _spare, dir) => {
    @fs.write_text("\{dir}/copy", "as it was", create_mode=CreateNew)
    // The first clean-up comes just after the change of a program left at
    // work, and refuses, as `clean` of the data does while it is aside.
    let late =
      $|cd '\{dir}'; if [ -e late ]; then rm copy; else touch late; printf changed > thing; echo 'it is still aside' >&2; exit 1; fi
    let change = { ..thing(dir, true), clean: ["/bin/sh", "-c", late], }
    world.store.write(dry_run=false, tx => {
      add_undo(tx, "spare", change, "as it was", "1 Thu Jan  1 00:00:00 1970")
    })
    |> ignore
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(left~, ..) else {
      fail("not an answer")
    }
    assert_eq(left.length(), 0)
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
    assert_false(@fs.exists("\{dir}/copy"))
    assert_eq(open(world).length(), 0)
  })
}

///|
async test "a late change is put back even when clean succeeds" {
  on_a_device((world, spare, dir) => {
    @fs.write_text("\{dir}/copy", "as it was", create_mode=CreateNew)
    // A lock, input change or permission can land after the first read
    // without leaving a file that would make clean refuse.
    let late =
      #|cd "$1" && if [ ! -e late ]; then touch late && printf changed > thing; fi
    let change = {
      ..thing(dir, true),
      clean: ["/bin/sh", "-c", late, "sh", dir],
    }
    world.change(spare, Disturb(InputMethod), change, () => ())
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(left~, ..) else {
      fail("no answer")
    }
    assert_eq(left.length(), 0)
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
  })
}

///|
async test "a second change after clean leaves the undo halfway" {
  on_a_device((world, spare, dir) => {
    @fs.write_text("\{dir}/copy", "as it was", create_mode=CreateNew)
    let change = {
      ..thing(dir, true),
      clean: ["/bin/sh", "-c", "printf changed > \"$1\"", "sh", "\{dir}/thing"],
    }
    world.change(spare, Disturb(Lock), change, () => ())
    guard answer_undo(world, All(device=None, dry_run=false))
      is Undone(done~, left~) else {
      fail("no answer")
    }
    assert_eq((done.length(), left.length()), (0, 1))
    assert_true(left[0].state is Halfway && left[0].problem != "")
  })
}

///|
async test "a failed reading leaves an undo open without acting on the device" {
  on_a_device((world, _spare, dir) => {
    left_halfway(world, "spare", "cannot read", ["/usr/bin/false"], "open", [
      "/usr/bin/touch",
      "\{dir}/acted",
    ])
    answer_undo(world, All(device=None, dry_run=false)) |> ignore
    assert_false(@fs.exists("\{dir}/acted"))
    assert_eq(open(world).length(), 1)
  })
}
