///|
async test "SSH failure during undo cannot put the password in its problem or the store" {
  over_ssh(async fn(world, far, dir) {
    @fs.mkdir("\{dir}/bin")
    @fs.write_text(
      "\{dir}/bin/ssh",
      (
        #|#!/bin/sh
        #|if read -r p; then echo "$p" >&2; exit 255; fi
        #|printf changed
      ),
      permission=0o755,
    )
    world.env["PATH"] = "\{dir}/bin:/usr/bin:/bin"
    let change = { ..thing(dir, true), password: true, }
    let undo = world.store.write(dry_run=false, tx => {
        add_undo(tx, far.name, change, "before", "")
      }).0
    guard world.put_back(undo) is Some(problem) else { fail("closed") }
    assert_true(problem.contains("cannot be reached"))
    assert_false(world.store.dump().stringify().contains("pa ss"))
    assert_false(problem.contains("pa ss"))
  })
}

///|
async test "a password command must print one password on one line" {
  over_ssh(async fn(world, far, dir) {
    @fs.write_text(
      "\{dir}/secret",
      "first\nsecond\n",
      create_mode=TruncateExisting,
    )
    let (code, _) = refused_for(() => world.password(far) |> ignore)
    assert_eq(code, NoPassword)
  })
}

///|
async test "a program's failed secret input cannot appear in diagnostic text" {
  over_ssh(async fn(world, far, _dir) {
    let ran = world.run(
      far,
      ["/bin/sh", "-c", "read -r p; echo \"${p%% *}\" >&2; exit 1"],
      secret=world.password(far),
      limit=5,
    )
    assert_eq(ran.code, 1)
    assert_false(ran.err.contains("pa"))
  })
}

///|
async test "a refused secret keystroke does not repeat the driver's code or message" {
  on_a_device(async fn(world, spare, dir) {
    @fs.write_text(
      "\{dir}/cua-driver",
      (
        #|#!/usr/bin/perl
        #|use JSON::PP;
        #|local $/; my $value = decode_json(<STDIN>)->{text};
        #|print encode_json({status=>'refused', code=>$value, message=>$value});
      ),
      permission=0o755,
    )
    world.env["PATH"] = "\{dir}:/usr/bin:/bin"
    let why = try {
      world.cua(spare).call("type_text", {}, secret=Secret(b"example secret\n"))
      |> ignore
      fail("accepted")
    } catch {
      NotSent(code~, why~, said~, ..) => code + why + said
      error => raise error
    }
    assert_false(why.contains("example secret"))
  })
}

///|
async test "an old literal password command is withheld without blocking recovery" {
  on_a_device(async fn(world, spare, dir) {
    world.change(spare, Install, thing(dir, true), () => write_over(dir))
    world.store.write(dry_run=false, tx => {
      tx.execute("UPDATE devices SET password_command = ? WHERE name = ?", [
        Text("echo\tprivate"),
        Text(spare.name),
      ])
    })
    |> ignore
    assert_true(world.registered(spare.name).password_command is None)
    guard answer_undo(world, All(dry_run=false), device=Some(spare.name))
      is Undone(left~, ..) else {
      fail("no undo")
    }
    assert_eq(left.length(), 0)
    assert_eq(@fs.read_text("\{dir}/thing"), "as it was")
  })
}
