///|
/// The stand-in for `cua-driver`, built once for all tests of a process.
let standin : @async.Lazy[String] = @async.Lazy(() => {
  let built = @process.run(
    "moon",
    ["build", "--target", "native", "tests/standins/cua-driver"],
    stdout=Collect,
    stderr=Collect,
  )
  for line in built.stdout_text().split("\n") {
    if line.trim().has_suffix("cua-driver.exe") &&
      line.trim().split(" ").to_array().last() is Some(path) {
      return @fs.realpath(path)
    }
  }
  fail("`moon build` named no cua-driver.exe: \{built.stdout_text()}")
})

///|
/// A Mac with the sample app on it: its driver, its status and its idle time
/// are stand-ins, answered from files in `dir`.
priv struct Bench {
  dir : String
  world : World
}

///|
fn control(
  index : Int32,
  role : String,
  id : String,
  value? : Json,
  subrole~ : String = "",
  enabled~ : Bool = true,
) -> Json {
  {
    "element_index": Json(index),
    "role": Json(role),
    "subrole": Json(subrole),
    "automation_id": Json(id),
    "label": Json(id),
    "parent_index": if index == 0 {
      null
    } else {
      0
    },
    "enabled": Json(enabled),
    "actions": ["AXPress"],
    "value": value.unwrap_or(null),
  }
}

///|
/// The sample app's window, with `more` beside its two controls.
fn sample(more~ : Array[Json] = [], id~ : Int32 = 7) -> Json {
  {
    "window_id": Json(id),
    "window_title": "Sample",
    "elements": Json(
      [
        control(0, "AXWindow", ""),
        control(1, "AXButton", "connect"),
        control(2, "AXPopUpButton", "quality", value="Low"),
        ..more,
      ],
    ),
    "observations": [],
  }
}

///|
let app_text : String =
  #|{"kind": "roadtest.app", "version": 1, "name": "Sample",
  #| "platform": "mac", "bundle_id": "com.example.sample",
  #| "installed": "/Applications/Sample.app", "data": [], "defaults": [],
  #| "status": ["/bin/sh", "-c", "cat \"$CUA_STANDIN/status.json\""],
  #| "far_side": true, "users_have": [], "cases": [], "floors": []}

///|
fn sample_app() -> @project.App raise {
  match @project.App::read(app_text) {
    Ok(app) => app
    Err(faults) => fail(faults.join("; "))
  }
}

///|
/// A new Mac in `root`, its app showing `windows` and following `rules`.
async fn a_mac(
  root : String,
  name : String,
  store : @db.Store,
  windows~ : Array[Json] = [sample()],
  rules~ : Array[Json] = [],
  running~ : Bool = true,
) -> Bench {
  let dir = "\{root}/\{name}"
  @fs.mkdir("\{dir}/bin", recursive=true)
  @fs.symlink(target=standin.wait(), "\{dir}/bin/cua-driver")
  @fs.write_text(
    "\{dir}/bin/ioreg",
    "#!/bin/sh\necho \"      \\\"HIDIdleTime\\\" = $(cat \"$CUA_STANDIN/idle\")\"\n",
    permission=0o755,
  )
  @fs.write_text("\{dir}/idle", "99000000000")
  @fs.write_text("\{dir}/status.json", "{\"link\": {\"state\": \"down\"}}")
  let state : Json = {
    "serial": 41,
    "apps": [
      {
        "bundle_id": "com.example.sample",
        "pid": 501,
        "running": Json(running),
      },
    ],
    "windows": Json(windows),
    "rules": Json(rules),
  }
  @fs.write_text("\{dir}/state.json", state.stringify())
  let env = {
    "PATH": "\{dir}/bin:/usr/bin:/bin:/usr/sbin",
    "HOME": dir,
    "CUA_STANDIN": dir,
  }
  { dir, world: { store, env, }, }
}

///|
/// This Mac as a side of a flow, registered with `tier`.
fn Bench::side(
  self : Bench,
  tier~ : @device.Tier = Free,
  password? : String,
  patience~ : Int32 = 300,
) -> Side raise {
  let device = match
    @device.Device::new(
      name="spare",
      platform=Mac,
      tier~,
      reach=Local,
      address=None,
      password_command=password,
    ) {
    Ok(device) => device
    Err(_) => fail("not a device")
  }
  {
    device,
    cua: self.world.cua(device),
    app: sample_app(),
    quiet: 10000,
    patience,
  }
}

///|
/// The calls the driver got: each tool with its whole line.
async fn Bench::calls(self : Bench) -> Array[(String, String)] {
  let text = @fs.read_text("\{self.dir}/calls.jsonl") catch { _ => "" }
  let out = []
  for line in text.split("\n") {
    if line != "" && @json.parse(line) is Object({ "tool": String(tool), .. }) {
      out.push((tool, line.to_owned()))
    }
  }
  out
}

///|
/// How often the driver got `tool`.
async fn Bench::count(self : Bench, tool : String) -> Int32 {
  self.calls().filter(call => call.0 == tool).length()
}

///|
/// `body` on a store and a directory of its own.
async fn on_benches(body : async (String, @db.Store) -> Unit) -> Unit {
  @scratch.with_dir("play", async fn(root) {
    let store = @db.open("\{root}/roadtest.db", migrations=@core.migrations)
    defer store.close()
    body(root, store)
  })
}

///|
fn steps_of(text : String) -> FixedArray[@flow.Step] raise {
  guard @flow.parse(text) is Steps(steps) else { fail("the flow has faults") }
  steps
}

///|
/// What became of each step: its outcome's name, a failure's own.
fn came(played : Array[Played]) -> Array[String] {
  played.map(played => {
    match played.came {
      Passed => "passed"
      Failed(failure, _) => failure.code()
      Untested(_) => "untested"
      NotPlayed => "not_played"
    }
  })
}

///|
let nothing : async () -> Unit = () => ()

///|
async test "a step passes by its result, never by its press" {
  on_benches((root, store) => {
    // The driver says "confirmed" of a choice the app dropped.
    let bench = a_mac(root, "a", store)
    let played = play(
      steps_of(
        "pick quality High\n  then value quality High within 400ms\npress connect\n  then see x\n",
      ),
      bench.side(),
      None,
      nothing,
    )
    assert_eq(came(played), ["not_so", "not_played"])
    guard played[0].came is Failed(_, seen) else { fail("no failure") }
    assert_eq(seen, "\"quality\" is \"Low\"")
    assert_eq(played[0].line, 2)
    assert_eq(bench.count("set_value"), 1)
    // What comes after a failure is not tried.
    assert_eq(bench.count("click"), 0)
  })
}

///|
async test "a step is played until its result is read, or its time is up" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, rules=[
      {
        "tool": "click",
        "on": "connect",
        "reads": 3,
        "patch": [{ "show": "Up" }],
      },
    ])
    let played = play(
      steps_of(
        "press connect\n  then see Up\npress connect\n  then see Down within 300ms\n",
      ),
      bench.side(),
      None,
      nothing,
    )
    assert_eq(came(played), ["passed", "not_so"])
    assert_false(played[0].already)
    assert_true(played[1].ms >= 300)
  })
}

///|
async test "a result is read on the far side where there is one" {
  on_benches((root, store) => {
    let here = a_mac(root, "a", store)
    let far = a_mac(root, "b", store)
    @fs.write_text("\{far.dir}/status.json", "{\"link\": {\"state\": \"up\"}}")
    let flow = "press connect\n  then far status link.state up within 300ms\n  then status link.state up within 300ms\n"
    let played = play(
      steps_of(flow),
      here.side(),
      Some(far.side(tier=Connect)),
      nothing,
    )
    // Up over there, and still down where the button is.
    assert_eq(came(played), ["not_so"])
    assert_eq(played[0].line, 3)
    // Without a far side it is untested, never passed.
    assert_eq(came(play(steps_of(flow), here.side(), None, nothing)), [
      "untested",
    ])
  })
}

///|
async test "not found, found twice, disabled and covered are failures, and nothing is sent" {
  on_benches((root, store) => {
    let twin = control(4, "AXButton", "")
    guard twin is Object(twin) else { fail("no object") }
    twin["label"] = "Twin"
    let other = twin.copy()
    other["element_index"] = 5
    let bench = a_mac(root, "a", store, windows=[
      sample(more=[
        control(3, "AXButton", "grey", enabled=false),
        Json(twin),
        Json(other),
      ]),
    ])
    let covered = a_mac(root, "b", store, windows=[
      sample(more=[control(3, "AXSheet", "Really?")]),
    ])
    let one : async (Bench, String) -> String = (bench, name) => {
      let text = "press \{name} within 200ms\n  then see x\n"
      came(play(steps_of(text), bench.side(), None, nothing))[0]
    }
    assert_eq(one(bench, "nowhere"), "not_found")
    assert_eq(one(bench, "Twin"), "found_twice")
    assert_eq(one(bench, "grey"), "disabled")
    assert_eq(one(covered, "connect"), "covered")
    assert_eq(bench.count("click"), 0)
    assert_eq(covered.count("click"), 0)
  })
}

///|
async test "a stale token is read again, and an act that may have been sent is never sent twice" {
  on_benches((root, store) => {
    let stale = a_mac(root, "a", store, rules=[
      {
        "tool": "click",
        "on": "connect",
        "times": 1,
        "exit": 1,
        "answer": {
          "refusal": { "code": "stale_element_token" },
          "status": "refused",
        },
      },
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let flow = steps_of("press connect\n  then see Up\n")
    assert_eq(came(play(flow, stale.side(), None, nothing)), ["passed"])
    assert_eq(stale.count("click"), 2)
    let broken = a_mac(root, "b", store, rules=[
      { "tool": "click", "on": "connect", "answer": "half an answer" },
    ])
    assert_eq(came(play(flow, broken.side(), None, nothing)), ["refused"])
    assert_eq(broken.count("click"), 1)
  })
}

///|
/// A press the driver will only send in front.
let needs_front : Array[Json] = [
  {
    "tool": "click",
    "on": "connect",
    "times": 1,
    "exit": 1,
    "answer": {
      "code": "background_unavailable",
      "effect": "refused",
      "escalation": { "recommended": "foreground" },
    },
  },
  { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
]

///|
async test "a step that needs the front of an own device waits for idle, and is untested when that takes too long" {
  on_benches((root, store) => {
    let flow = steps_of("press connect\n  then see Up\n")
    let busy = a_mac(root, "a", store, rules=needs_front)
    @fs.write_text("\{busy.dir}/idle", "1000000")
    assert_eq(came(play(flow, busy.side(tier=Own), None, nothing)), ["untested"])
    assert_eq(busy.count("click"), 1)
    let idle = a_mac(root, "b", store, rules=needs_front)
    assert_eq(came(play(flow, idle.side(tier=Own), None, nothing)), ["passed"])
    assert_eq(
      idle
      .calls()
      .filter(call => call.1.contains("\"delivery_mode\":\"foreground\""))
      .length(),
      1,
    )
  })
}

///|
async test "nothing is brought to the front that can be played behind" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, rules=[
      { "tool": "click", "on": "connect", "patch": [{ "show": "Up" }] },
    ])
    let flow = steps_of(
      "press connect\n  then see Up\nkey cmd+s\n  then see Up\n",
    )
    let played = play(flow, bench.side(), None, nothing)
    assert_eq(came(played), ["passed", "passed"])
    // The second proves little: it was so before.
    assert_true(played[1].already)
    assert_false(
      bench
      .calls()
      .iter()
      .any(call => call.0 == "bring_to_front" || call.1.contains("foreground")),
    )
  })
}

///|
async test "on a failure the evidence is taken at once, a series and not one picture" {
  on_benches((root, store) => {
    let here = a_mac(root, "a", store)
    let far = a_mac(root, "b", store, running=false)
    let sides = [here.side(), far.side()]
    let taken : Ref[Array[Taken]] = Ref([])
    let trouble : async () -> Unit = () => {
      taken.val = take(
        [(sides[0].device, sides[0].cua), (sides[1].device, sides[1].cua)],
        sample_app(),
        3,
        "\{root}/evidence/1",
      )
    }
    let played = play(
      steps_of(
        "press connect\n  then see Up within 200ms\npress connect\n  then see Up\n",
      ),
      sides[0],
      Some(sides[1]),
      trouble,
    )
    assert_eq(came(played), ["not_so", "not_played"])
    assert_eq(here.count("click"), 1)
    let one = taken.val[0]
    assert_eq(one.pictures.length(), 3)
    for path in one.pictures {
      assert_true(@fs.exists(path))
    }
    assert_eq(one.status, Ok("{\"link\": {\"state\": \"down\"}}"))
    // Each device of the case, also one whose app is gone.
    assert_eq(taken.val[1].pictures.length(), 0)
    assert_eq(
      taken.val[1].without,
      Some("the app is not running on this device"),
    )
  })
}

///|
async test "a failure says whether the script or the app is the likelier cause" {
  on_benches((root, store) => {
    let slow = a_mac(root, "a", store, rules=[
      {
        "tool": "click",
        "on": "connect",
        "reads": 4,
        "patch": [{ "show": "Up" }],
      },
    ])
    let flow = steps_of("press connect\n  then see Up within 1ms\n")
    // The evidence takes readings, and the result comes meanwhile.
    let trouble : async () -> Unit = () => {
      let side = slow.side()
      for _ in 0..<4 {
        side.cua.screen(501) |> ignore
      }
    }
    let played = play(flow, slow.side(), None, trouble)
    guard played[0].cause is Some((App, _)) else { fail("not the app") }
    let deaf = a_mac(root, "b", store)
    let played = play(flow, deaf.side(), None, nothing)
    guard played[0].cause is Some((Script, _)) else { fail("not the script") }
    let gone = a_mac(root, "c", store, running=false)
    let played = play(flow, gone.side(), None, nothing)
    assert_eq(came(played), ["not_running"])
    guard played[0].cause is Some((App, _)) else { fail("not the app") }
  })
}

///|
async test "a password is never an argument, a stored value, a log line or in a picture" {
  on_benches((root, store) => {
    let field = control(
      3,
      "AXTextField",
      "password",
      subrole="AXSecureTextField",
    )
    let bench = a_mac(root, "a", store, windows=[sample(more=[field])], rules=[
      {
        "tool": "type_text",
        "on": "password",
        "patch": [{ "id": "password", "field": "value", "value": "hunter2" }],
      },
    ])
    @fs.write_text("\{bench.dir}/secret", "hunter2\n")
    let side = bench.side(password="cat \"$CUA_STANDIN/secret\"")
    let taken : Ref[Array[Taken]] = Ref([])
    let trouble : async () -> Unit = () => {
      taken.val = take(
        [(side.device, side.cua)],
        side.app,
        3,
        "\{root}/evidence",
      )
    }
    let played = play(
      steps_of("type-secret password\n  then see Welcome within 200ms\n"),
      side,
      None,
      trouble,
    )
    assert_eq(came(played), ["not_so"])
    let typed = bench.calls().filter(call => call.0 == "type_text")
    assert_eq(typed.length(), 1)
    // It got there by stdin, and is in no argument.
    guard @json.parse(typed[0].1)
      is Object(
        { "args": Object({ "text": String(text), .. }), "argv": argv, .. },
      ) else {
      fail("no call")
    }
    assert_eq(text, "hunter2")
    assert_false(argv.stringify().contains("hunter2"))
    // No picture while the field is there, and its text is told nowhere.
    assert_eq(taken.val[0].pictures.length(), 0)
    assert_true(taken.val[0].without is Some(_))
    assert_false(taken.val[0].json().stringify().contains("hunter2"))
    guard played[0].came is Failed(_, seen) else { fail("no failure") }
    assert_false(seen.contains("hunter2"))
    assert_false(store.dump().stringify().contains("hunter2"))
  })
}

///|
async test "a password is typed only into a field that hides it" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[
      sample(more=[control(3, "AXTextField", "name")]),
    ])
    let side = bench.side(password="cat /dev/null")
    let played = play(
      steps_of("type-secret name\n  then see x\n"),
      side,
      None,
      nothing,
    )
    assert_eq(came(played), ["not_secure"])
    assert_eq(bench.count("type_text"), 0)
  })
}
