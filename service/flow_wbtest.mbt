///|
/// A project for the sample app in `root`, its flow `connect` holding
/// `flow`, and an open run on the devices of `mac` in the store.
async fn a_project(
  root : String,
  mac : Bench,
  flow : String,
  far? : String,
) -> String {
  let dir = "\{root}/project"
  @fs.mkdir("\{dir}/\{flows_path}", recursive=true)
  @fs.write_text("\{dir}/\{@project.path}", app_text)
  @fs.write_text("\{dir}/\{flows_path}/connect.flow", flow)
  mac.world.store.write(dry_run=false, tx => {
    for entry in [("spare", @device.Tier::Free), ("other", Connect)] {
      let (name, tier) = entry
      guard @device.Device::new(
          name~,
          platform=Mac,
          tier~,
          reach=Local,
          address=None,
          password_command=None,
        )
        is Ok(device) else {
        fail("not a device")
      }
      add_device(tx, device)
    }
  })
  |> ignore
  mac.world.store.write(dry_run=false, tx => {
    add_run(tx, kind=Quick, version="1.0", device="spare", far~, project=dir)
  })
  |> ignore
  dir
}

///|
/// The answer of `answer`, a refusal's own when it raises one.
async fn answered(answer : async () -> @core.Answer) -> Json {
  let answer = answer() catch {
    Refuse(answer) => answer
    error => raise error
  }
  ToJson::to_json(answer)
}

///|
async test "a flow with an act and no expected result is refused before it is played, every fault at once" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store)
    let dir = a_project(root, mac, "press connect\npush x\nthen see y\n")
    let refused : Json = {
      "error": "connect:1: `press connect` names nothing that must then be true: add a line `then …`; connect:2: `push` is no act: press, press-first, pick, set, type, type-secret, key, menu, status-item or wait-until",
    }
    for verb in [@core.FlowVerb::Play, Check] {
      guard answered(() => {
          answer_flow(mac.world, verb, name=Some("connect"), project=Some(dir))
        })
        is Object({ "error": error, "faults": Array(faults), .. }) else {
        fail("not refused")
      }
      assert_eq(Json({ "error": error }), refused)
      assert_eq(faults.length(), 2)
      assert_true(faults[0].stringify().contains("\"bad_flow\""))
    }
    assert_eq(mac.calls().length(), 0)
  })
}

///|
async test "pictures stay in the tool's data directory, and the project gets none" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store)
    let dir = a_project(
      root, mac, "press connect\n  then see Up within 100ms\n",
    )
    guard answered(() => {
        answer_flow(mac.world, Play, name=Some("connect"), project=Some(dir))
      })
      is Object(
        {
          "outcome": outcome,
          "steps": Array([Object(step), ..]),
          "evidence": Array([Object({ "pictures": Array(pictures), .. })]),
          ..
        },
      ) else {
      fail("not played")
    }
    assert_eq(outcome, "failed")
    assert_eq(step.get("failure"), Some("not_so"))
    assert_eq(step.get("likelier"), Some("script"))
    assert_eq(pictures.length(), 5)
    let data = @fs.realpath(root)
    for picture in pictures {
      guard picture is String(path) else { fail("no path") }
      assert_true(@fs.realpath(path).has_prefix("\{data}/evidence/"), msg=path)
    }
    assert_eq(@fs.readdir("\{dir}/roadtest").length(), 2)
    // It is recorded with its run, and the session is ended.
    let rows = store.read(evidence_rows)
    assert_eq(rows.length(), 1)
    assert_eq((rows[0].device, rows[0].run), ("spare", Some(1)))
    assert_eq(mac.count("end_session"), 1)
  })
}

///|
async test "a flow is played on the open run's devices, and with none it is refused" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store)
    let dir = a_project(
      root,
      mac,
      "press connect\n  then see Up\n",
      far="other",
    )
    store.write(dry_run=false, tx => {
      guard open_run(tx) is Some(run) else { fail("no run") }
      end_run(tx, run, unseen())
    })
    |> ignore
    let refused = answered(() => {
      answer_flow(mac.world, Play, name=Some("connect"), project=Some(dir))
    })
    assert_true(refused.stringify().contains("\"no_run\""))
    for name in ["../connect", "missing", ""] {
      let refused = answered(() => {
        answer_flow(mac.world, Play, name=Some(name), project=Some(dir))
      })
      assert_true(refused.stringify().contains("\"no_flow\""), msg=name)
    }
  })
}

///|
async test "record keeps only the steps that passed, after those the flow has" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store, rules=[
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let first = "press connect\n  then see Up\n"
    let dir = a_project(root, mac, first)
    let answer = answered(() => {
      mac.world.record_flow(
        "connect",
        Some(dir),
        "# again\npress connect\n  then see Up\npress nowhere within 100ms\n  then see Up\n",
      )
    })
    guard answer is Object({ "kept": kept, .. }) else { fail("not played") }
    assert_eq(kept, 1)
    assert_eq(
      @fs.read_text("\{dir}/\{flows_path}/connect.flow"),
      first + "# again\npress connect\n  then see Up\n",
    )
  })
}

///|
async test "evidence is taken by hand of the devices named, and of no other" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store)
    let dir = a_project(root, mac, "")
    let take = (device, far) => {
      answered(() => {
        answer_evidence(
          mac.world,
          Take,
          device~,
          far~,
          count=2,
          project=Some(dir),
        )
      })
    }
    guard take("spare", Some("other"))
      is Object({ "evidence": Array([_, _] as taken), .. }) else {
      fail("not of both")
    }
    // A `connect` device is read, never pressed.
    for one in taken {
      guard one is Object({ "pictures": Array(pictures), .. }) else {
        fail("no pictures")
      }
      assert_eq(pictures.length(), 2)
    }
    assert_eq(mac.count("click"), 0)
    assert_true(
      take("stranger", None).stringify().contains("\"unknown_device\""),
    )
  })
}

///|
/// The answer of playing the flow `connect` of the project `dir`.
async fn Bench::plays(self : Bench, dir : String) -> @core.Answer {
  answer_flow(self.world, Play, name=Some("connect"), project=Some(dir))
}

///|
async test "a flow that failed and one that is untested each exit with a code of their own, the steps in the answer" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store, rules=[
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let dir = a_project(root, mac, "press connect\n  then see Up\n")
    let code : async (String) -> (Int32, String?, Int32) = text => {
      @fs.write_text(
        "\{dir}/\{flows_path}/connect.flow",
        text,
        create_mode=CreateOrTruncate,
      )
      let answer = mac.plays(dir)
      guard ToJson::to_json(answer)
        is Object({ "steps": Array(steps), "faults"? : faults, .. }) else {
        fail("no steps")
      }
      let fault = match faults {
        Some(Array([Object({ "code": String(code), .. })])) => Some(code)
        _ => None
      }
      (answer.exit_code().get(), fault, steps.length())
    }
    assert_eq(code("press connect\n  then see Up\n"), (0, None, 1))
    assert_eq(
      code("press connect\n  then see Down within 1ms\nkey a\n  then see x\n"),
      (26, Some("flow_failed"), 2),
    )
    assert_eq(
      code("press connect\n  then far see Up\n"),
      (27, Some("flow_untested"), 1),
    )
    // `record` too, though it kept what passed.
    let recorded = mac.world.record_flow(
      "new",
      Some(dir),
      "press connect\n  then see Up\npress connect\n  then see Down within 1ms\n",
    )
    assert_eq(recorded.exit_code().get(), 26)
    guard ToJson::to_json(recorded) is Object({ "kept": kept, .. }) else {
      fail("nothing kept")
    }
    assert_eq(kept, 1)
  })
}

///|
async test "a flow that passed before speaks for the app when it fails, and a changed one does not" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store, rules=[
      // It answers the first two plays, and then no more.
      {
        "tool": "click",
        "on": "connect",
        "times": 2,
        "patch": [{ "show": "Up" }],
      },
      { "tool": "click", "on": "quality", "patch": [{ "hide": "Up" }] },
    ])
    let flow = "press quality\n  then gone Up\npress connect\n  then see Up within 200ms\n"
    let dir = a_project(root, mac, flow)
    let likelier : async () -> Json? = () => {
      guard ToJson::to_json(mac.plays(dir))
        is Object({ "steps": Array([_, Object(step)]), .. }) else {
        fail("no steps")
      }
      step.get("likelier")
    }
    assert_eq(likelier(), None)
    assert_eq(likelier(), None)
    // Once for one build, however often it passes.
    let rows = store.read(tx => tx.query("SELECT flow FROM flows_passed", []))
    assert_eq(rows.length(), 1)
    assert_eq(likelier(), Some("app"))
    @fs.write_text(
      "\{dir}/\{flows_path}/connect.flow",
      flow.replace(old="see Up", new="see Down"),
      create_mode=CreateOrTruncate,
    )
    assert_eq(likelier(), Some("script"))
  })
}

///|
async test "record adds to a flow that is there and changes nothing of it, also where its last line has no end" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store, rules=[
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let first = "press connect\n  then see Up"
    let dir = a_project(root, mac, first)
    mac.world.record_flow("connect", Some(dir), "wait-until see connect\n")
    |> ignore
    assert_eq(
      @fs.read_text("\{dir}/\{flows_path}/connect.flow"),
      first + "\nwait-until see connect\n",
    )
    // The steps that are there were not played again.
    assert_eq(mac.count("click"), 0)
  })
}

///|
async test "a flow in which no check proves anything is untested, never passed" {
  on_benches((root, store) => {
    let mac = a_mac(root, "a", store, rules=[
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let dir = a_project(root, mac, "")
    let one : async (String) -> (Int32, Json, Json) = text => {
      @fs.write_text(
        "\{dir}/\{flows_path}/connect.flow",
        text,
        create_mode=CreateOrTruncate,
      )
      let answer = mac.plays(dir)
      guard ToJson::to_json(answer)
        is Object({ "outcome": outcome, "proves_little"? : little, .. }) else {
        fail("not played")
      }
      (answer.exit_code().get(), outcome, little.unwrap_or(null))
    }
    // What was so before each act: the act may have done nothing.
    let idle = "press quality\n  then see connect\nkey a\n  then see connect\n"
    assert_eq(one(idle), (27, "untested", 2))
    let rows = store.read(tx => tx.query("SELECT flow FROM flows_passed", []))
    assert_eq(rows.length(), 0)
    // A look that finds it so at once adds nothing to it.
    assert_eq(one(idle + "wait-until see connect\n"), (27, "untested", 2))
    // One check that turned true is enough, and the others are counted.
    assert_eq(one(idle + "press connect\n  then see Up\n"), (0, "passed", 2))
    // A flow that only looks has no act that could have done nothing.
    assert_eq(one("wait-until see connect\n"), (0, "passed", 0))
  })
}

///|
async test "each control is listed with what it is and the acts it takes" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[
      sample(more=[
        control(3, "AXTextField", "", subrole="AXSearchField"),
        control(4, "AXTextField", "password", subrole="AXSecureTextField"),
      ]),
    ])
    let side = bench.side()
    let taken = take([(side.device, side.cua)], side.app, 1, "\{root}/taken")
    guard taken[0].json() is Object({ "controls": controls, .. }) else {
      fail("no controls")
    }
    let expected : Json = [
      { "name": "connect", "kind": "button", "acts": ["press"] },
      { "name": "quality", "kind": "pop-up list", "acts": ["press", "pick"] },
      {
        "name": "search field",
        "kind": "search field",
        "acts": ["set", "type", "key"],
      },
      {
        "name": "password",
        "kind": "password field",
        "acts": ["type-secret", "key"],
      },
    ]
    assert_eq(controls, expected)
  })
}
