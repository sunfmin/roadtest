///|
/// A world whose `ssh` is the stand-in's, a device `far` behind it, its
/// login shell `shell`, and the directory of the stand-in's state, `ssh`.
async fn over_ssh(
  body : async (World, @device.Device, String) -> Unit,
  shell~ : String = "/bin/zsh",
  down~ : Bool = false,
) -> Unit {
  @scratch.with_dir("ssh", async fn(dir) {
    @fs.mkdir("\{dir}/home")
    let state : Json = {
      "home": Json::string("\{dir}/home"),
      "shell": Json::string(shell),
      "down": Json::boolean(down),
      "log": [],
    }
    @fs.write_text("\{dir}/ssh", state.stringify(), create_mode=CreateNew)
    let store = @db.open("\{dir}/store.db", migrations=@core.migrations)
    defer store.close()
    let env = @env.get_env_vars()
    env["ROADTEST_SSH"] = "\{dir}/ssh"
    env["PATH"] = "\{@fs.realpath("tests/standins")}:/usr/bin:/bin"
    let made = @device.Device::new(
      name="far",
      platform=Mac,
      tier=Free,
      reach=Ssh,
      address=Some("tester@far.invalid"),
      password_command=Some("cat '\{dir}/secret'"),
    )
    guard made is Ok(far) else { fail("no such device") }
    @fs.write_text("\{dir}/secret", "pa ss'w\"rd\n", create_mode=CreateNew)
    store.write(dry_run=false, tx => add_device(tx, far)) |> ignore
    body({ store, env, }, far, dir)
  })
}

///|
/// This Mac, as a device.
fn here() -> @device.Device raise {
  let made = @device.Device::new(
    name="here",
    platform=Mac,
    tier=Free,
    reach=Local,
    address=None,
    password_command=None,
  )
  guard made is Ok(device) else { fail("no such device") }
  device
}

///|
/// Arguments a shell would change, were they not quoted.
let awkward : Array[String] = [
  "a b", "", "it's", "$HOME", "`id`", "$(id)", "\\", "\\'", "\"", "*", "~", "#",
  "a\nb", ";exit 3", "!!", "-n", "é中", "a=b", "=ls",
]

///|
async test "arguments reach a program over SSH as they are, whatever the login shell" {
  for shell in ["/bin/sh", "/bin/zsh", "/bin/bash"] {
    over_ssh(shell~, async fn(world, far, _dir) {
      let ran = world.run(
        far,
        ["/usr/bin/perl", "-e", "print join(\"\\0\", @ARGV)", "--", ..awkward],
        limit=10,
      )
      assert_eq((ran.code, ran.out), (0, awkward.join("\u{0}")))
    })
  }
}

///|
async test "a program's exit code, stdout, stderr and stdin are its own, here and over SSH" {
  over_ssh((world, far, _dir) => {
    for device in [here(), far] {
      let ran = world.run(
        device,
        ["/bin/sh", "-c", "cat; echo err >&2; exit 7"],
        input="in",
        limit=10,
      )
      assert_eq((ran.code, ran.out, ran.err), (7, "in", "err\n"))
      // 255 is `ssh`'s own: a program's never reads as a device away.
      assert_eq(
        world.run(device, ["/bin/sh", "-c", "exit 255"], limit=10).code,
        254,
      )
      assert_eq(world.run(device, ["/no/such"], limit=10).code, 127)
    }
  })
}

///|
async test "a program whose time is up is ended with all it started, here and over SSH" {
  over_ssh((world, far, dir) => {
    for device in [here(), far] {
      let mark = "\{dir}/mark-\{device.name}"
      let ran = world.run(
        device,
        ["/bin/sh", "-c", "(sleep 2; touch \"$0\") & sleep 30", mark],
        limit=1,
      )
      assert_eq(ran.code, 124)
      @async.sleep(1500)
      assert_false(@fs.exists(mark))
    }
  })
}

///|
async test "a device that cannot be reached is refused unreachable, with ssh's reason" {
  over_ssh(down=true, async fn(world, far, _dir) {
    let (code, _) = refused_for(async fn() {
      world.run(far, ["/usr/bin/true"], limit=5) |> ignore
    })
    assert_eq(code, Unreachable)
    guard answer_device(world, Check(name="far"))
      is DeviceChecked(answers=false, why=Some(why), ..) else {
      fail("it answers")
    }
    assert_true(why.contains("Operation timed out"), msg=why)
  })
}

///|
async test "a password is never an argument, a stored value, a log line or in an answer" {
  over_ssh((world, far, dir) => {
    let secret = world.password(far)
    // It is given on stdin, and what the program says of it is masked.
    let ran = world.run(
      far,
      [
        "/bin/sh",
        "-c",
        "ps -wwo args= -p $$,$PPID; read -r p; echo \"$p\"; echo \"$p\" >&2; printf %s \"$p\" > \"$0\"",
        "\{dir}/got",
      ],
      secret~,
      limit=10,
    )
    assert_eq(@fs.read_text("\{dir}/got"), "pa ss'w\"rd")
    assert_true(ran.out.has_suffix("***\n"), msg=ran.out)
    assert_eq(ran.err, "***\n")
    for
      text in [
        ran.out,
        @fs.read_text("\{dir}/ssh"),
        world.store.dump().stringify(),
      ] {
      assert_false(text.contains("pa ss"), msg=text)
    }
  })
}

///|
async test "a password command that fails is told without what it printed" {
  on_a_device((world, _spare, dir) => {
    @fs.write_text(
      "\{dir}/fetch",
      "#!/bin/sh\necho hunter2; echo hunter2 >&2; exit 1\n",
      permission=0o755,
    )
    let device = registered(
      world,
      "locked",
      Free,
      password_command="'\{dir}/fetch'",
    )
    let told = try {
      world.password(device) |> ignore
      ""
    } catch {
      Refuse(answer) => ToJson::to_json(answer).stringify()
      error => raise error
    }
    assert_true(told.contains("no_password"), msg=told)
    assert_false(told.contains("hunter2"), msg=told)
    assert_false(world.store.dump().stringify().contains("hunter2"))
  })
}

///|
async test "doctor names what is missing, which tests that leaves out, and the fix" {
  over_ssh(down=true, async fn(world, _far, dir) {
    // No Cua Driver and no macpermit on this PATH, and the device is away.
    @fs.mkdir("\{dir}/bin")
    @fs.symlink(target=@fs.realpath("tests/standins/ssh"), "\{dir}/bin/ssh")
    world.env["PATH"] = "\{dir}/bin:/usr/bin:/bin"
    guard answer_doctor(world, project=None) is Doctor(findings~) else {
      fail("no answer")
    }
    let found = findings.map(lack => lack.finding).join("\n")
    for what in ["`cua-driver`", "`macpermit`", "`far` cannot be reached"] {
      assert_true(found.contains(what), msg=found)
    }
    for lack in findings {
      assert_true(lack.leaves_out != "" && lack.fix != "")
    }
  })
}

///|
async test "the tool asks for no permission itself: doctor only reads what Cua Driver has, and the fix asks for all at once" {
  over_ssh((world, _far, dir) => {
    @fs.mkdir("\{dir}/bin")
    @fs.symlink(target=@fs.realpath("tests/standins/ssh"), "\{dir}/bin/ssh")
    // As Cua Driver answers with neither permission; it writes its calls.
    @fs.write_text(
      "\{dir}/bin/cua-driver",
      "#!/bin/sh\necho \"$*\" >> \"\{dir}/cua\"\necho '{\"daemon_running\":true,\"accessibility\":false,\"screen_recording\":false}'\n",
      create_mode=CreateNew,
      permission=0o755,
    )
    world.env["PATH"] = "\{dir}/bin:/usr/bin:/bin"
    guard answer_doctor(world, project=None) is Doctor(findings~) else {
      fail("no answer")
    }
    guard findings.iter().find_first(lack => lack.finding.contains("lacks"))
      is Some(lack) else {
      fail("it says nothing of the permissions")
    }
    assert_eq(
      lack.finding,
      "Cua Driver lacks Accessibility and Screen Recording",
    )
    assert_true(lack.fix.contains("Accessibility presses"), msg=lack.fix)
    assert_eq(@fs.read_text("\{dir}/cua"), "permissions status --json\n")
  })
}

///|
async test "one place builds an ssh command line" {
  let builds = []
  for name in @fs.readdir("service") {
    if name.has_suffix(".mbt") &&
      !name.has_suffix("_wbtest.mbt") &&
      @fs.read_text("service/\{name}").contains("\"ssh\"") {
      builds.push(name)
    }
  }
  assert_eq(builds, ["host.mbt"])
}

///|
async test "ssh is told never to prompt" {
  over_ssh((world, far, dir) => {
    world.run(far, ["/usr/bin/true"], limit=5) |> ignore
    let calls = @fs.read_text("\{dir}/ssh")
    assert_true(calls.contains("BatchMode=yes"), msg=calls)
  })
}

///|
async test "only Cua Driver is needed to begin: with it and a device doctor names nothing that keeps a flow from being played" {
  on_a_device((world, _spare, dir) => {
    @fs.mkdir("\{dir}/bin")
    @fs.write_text(
      "\{dir}/bin/cua-driver",
      "#!/bin/sh\necho '{\"daemon_running\":true,\"accessibility\":true,\"screen_recording\":true}'\n",
      permission=0o755,
    )
    world.env["PATH"] = "\{dir}/bin:/usr/bin:/bin"
    guard answer_doctor(world, project=None) is Doctor(findings~) else {
      fail("no answer")
    }
    // The rest is asked for by the disturbances that use it.
    for lack in findings {
      assert_true(lack.leaves_out.contains("`disturb "), msg=lack.leaves_out)
    }
  })
}
