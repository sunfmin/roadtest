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
    "actions": if role == "AXTextField" {
      ["AXConfirm"]
    } else {
      ["AXPress"]
    },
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
///
/// What changes in it changes by the number of readings, never by the clock:
/// how fast the machine is then decides nothing. `idle` is how long ago it was
/// used, in nanoseconds, and `idle.first` the same for the first reading alone.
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
    (
      #|#!/bin/sh
      #|cd "$CUA_STANDIN" || exit 1
      #|idle=$(cat idle)
      #|if test -e idle.first; then idle=$(cat idle.first); rm idle.first; fi
      #|echo "      \"HIDIdleTime\" = $idle"
      #|
    ),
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
    waited: 0,
    fronted: false,
    acted: 0,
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
        "press connect\n  then see Up within 1m\npress connect\n  then see Down within 300ms\n",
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
    let flow = steps_of("press connect within 1m\n  then see Up\n")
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
    guard played[0].cause is Some((Unknown, _)) else { fail("not unknown") }
    let deaf = a_mac(root, "b", store)
    let played = play(flow, deaf.side(), None, nothing)
    guard played[0].cause is Some((Script, _)) else { fail("not the script") }
    let gone = a_mac(root, "c", store, running=false)
    let played = play(flow, gone.side(), None, nothing)
    assert_eq(came(played), ["not_running"])
    guard played[0].cause is Some((Script, _)) else { fail("not the script") }
    // The status says it, and the window does not: that speaks for the app.
    let split = a_mac(root, "d", store)
    @fs.write_text(
      "\{split.dir}/status.json",
      "{\"link\": {\"state\": \"up\"}}",
    )
    let one : async (String) -> @flow.Cause = check => {
      let text = "press connect\n  then status link.state up\n  then see \{check} within 1ms\n"
      let played = play(steps_of(text), split.side(), None, nothing)
      guard played[0].cause is Some((cause, _)) else { fail("no failure") }
      cause
    }
    assert_eq(one("Up"), App)
    assert_eq(one("Elsewhere"), Script)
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

///|
/// The sample app's menu bar, as `menus` of the stand-in's state.
let menus : Json = [
  { "path": ["Tools", "Mark"] },
  { "path": ["Tools", "More", "Deep…"] },
  { "path": ["Tools", "Greyed"], "enabled": false },
  { "path": ["Tools", "In front"], "front_only": true },
  { "path": ["Tools", "Twin"] },
  { "path": ["Tools", "Twin"] },
]

///|
/// Adds `fields` to what the stand-in knows.
async fn Bench::knows(self : Bench, fields : Map[String, Json]) -> Unit {
  let path = "\{self.dir}/state.json"
  guard @json.parse(@fs.read_text(path)) is Object(state) else {
    fail("no state")
  }
  for key, value in fields {
    state[key] = value
  }
  @fs.write_text(path, Json(state).stringify(), create_mode=CreateOrTruncate)
}

///|
/// A control the app has enabled only while it is in front.
fn front_only(index : Int32, id : String) -> Json {
  guard control(index, "AXButton", id) is Object(button) else {
    abort("no object")
  }
  button["front_only"] = true
  Json(button)
}

///|
/// The app's status item, its menu closed.
let status_item : Json = {
  "element_index": 9,
  "role": "AXMenuBarItem",
  "subrole": "AXMenuExtra",
  "label": "Sm",
  "description": "Sample status",
  "enabled": true,
  "actions": ["AXPress"],
  "menu": [
    { "label": "Pause", "automation_id": "pause", "enabled": true },
    { "label": "Later", "enabled": false },
    {
      "label": "More",
      "enabled": true,
      "menu": [{ "label": "Inner", "automation_id": "inner", "enabled": true }],
    },
  ],
}

///|
async test "an item of the app's menus is chosen by its path, the app staying behind" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, rules=[
      { "tool": "invoke_menu", "on": "Mark", "patch": [{ "show": "Marked" }] },
      { "tool": "invoke_menu", "on": "Deep...", "patch": [{ "show": "Deep" }] },
    ])
    bench.knows({ "menus": menus })
    let flow = steps_of(
      "menu Tools Mark\n  then see Marked\nmenu Tools More Deep...\n  then see Deep\n",
    )
    assert_eq(came(play(flow, bench.side(tier=Own), None, nothing)), [
      "passed", "passed",
    ])
    assert_eq(bench.count("invoke_menu"), 2)
    assert_eq(bench.count("bring_to_front"), 0)
  })
}

///|
async test "a menu item not found, found twice and disabled are told apart, though the driver has one code" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store)
    bench.knows({ "menus": menus })
    let one : async (String) -> String = name => {
      let text = "menu Tools \{name} within 200ms\n  then see x\n"
      came(play(steps_of(text), bench.side(), None, nothing))[0]
    }
    assert_eq(one("Nope"), "not_found")
    assert_eq(one("Twin"), "found_twice")
    assert_eq(one("Greyed"), "disabled")
  })
}

///|
async test "a control or menu item disabled only because the app is behind is used in front, and only a truly disabled one fails" {
  on_benches((root, store) => {
    let bench = a_mac(
      root,
      "a",
      store,
      windows=[
        sample(more=[
          front_only(3, "shy"),
          control(4, "AXButton", "dead", enabled=false),
        ]),
      ],
      rules=[
        { "tool": "click", "on": "shy", "patch": [{ "show": "Up" }] },
        { "tool": "invoke_menu", "on": "In front", "patch": [{ "show": "Up" }] },
      ],
    )
    bench.knows({ "menus": menus })
    let one : async (String) -> String = act => {
      bench.knows({ "front": false })
      let text = "\{act} within 200ms\n  then see Up\n"
      came(play(steps_of(text), bench.side(), None, nothing))[0]
    }
    assert_eq(one("press shy"), "passed")
    assert_eq(bench.count("bring_to_front"), 1)
    assert_eq(one("menu Tools \"In front\""), "passed")
    assert_eq(bench.count("bring_to_front"), 2)
    assert_eq(one("press dead"), "disabled")
    assert_eq(bench.count("bring_to_front"), 3)
  })
}

///|
async test "a check that rests on a disabled control is read in front before it is believed" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[
      sample(more=[
        front_only(3, "shy"),
        control(4, "AXButton", "dead", enabled=false),
      ]),
    ])
    let one : async (String) -> String = check => {
      bench.knows({ "front": false })
      let text = "wait-until \{check} within 200ms\n"
      came(play(steps_of(text), bench.side(), None, nothing))[0]
    }
    assert_eq(one("usable shy"), "passed")
    assert_eq(one("unusable shy"), "not_so")
    assert_eq(one("unusable dead"), "passed")
    assert_eq(one("usable dead"), "not_so")
    // What the app shows as enabled needs no front.
    let fronts = bench.count("bring_to_front")
    assert_eq(one("usable connect"), "passed")
    assert_eq(bench.count("bring_to_front"), fronts)
  })
}

///|
async test "an own device in use is not fronted for a disabled control nor for a status item: the step is untested" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[
      sample(more=[front_only(3, "shy"), status_item]),
    ])
    @fs.write_text("\{bench.dir}/idle", "1000000")
    for act in ["press shy", "status-item Pause"] {
      let text = "\{act} within 200ms\n  then see x\n"
      assert_eq(
        came(play(steps_of(text), bench.side(tier=Own), None, nothing)),
        ["untested"],
      )
    }
    assert_eq(bench.count("bring_to_front"), 0)
    assert_eq(bench.count("click"), 0)
  })
}

///|
async test "an item of the status item's menu is chosen though the driver calls the opening a failure" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[sample(more=[status_item])], rules=[
      { "tool": "click", "on": "pause", "patch": [{ "show": "Paused" }] },
      { "tool": "click", "on": "inner", "patch": [{ "show": "Inside" }] },
    ])
    let flow = steps_of(
      "status-item Pause\n  then see Paused\nstatus-item More Inner\n  then see Inside\n",
    )
    assert_eq(came(play(flow, bench.side(), None, nothing)), [
      "passed", "passed",
    ])
    // The icon twice, Pause, More and Inner: nothing is pressed again.
    assert_eq(bench.count("click"), 5)
    assert_eq(bench.count("press_key"), 0)
  })
}

///|
async test "a status item's menu is never left open, and a choice it did not take never passes" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, windows=[sample(more=[status_item])], rules=[
      { "tool": "click", "on": "pause", "stuck": true },
    ])
    let open : async () -> Bool = () => {
      let screen = bench.side().cua.screen(501)
      guard screen.status_item() is Entry(icon) else { fail("no icon") }
      screen.is_open(icon)
    }
    let one : async (String) -> String = titles => {
      let text = "status-item \{titles} within 200ms\n  then see Paused within 200ms\n"
      came(play(steps_of(text), bench.side(), None, nothing))[0]
    }
    assert_eq(one("Pause"), "not_so")
    assert_false(open())
    assert_eq(one("Later"), "disabled")
    assert_false(open())
    assert_eq(one("Nope"), "not_found")
    assert_false(open())
    assert_eq(one("More Nope"), "not_found")
    assert_false(open())
    assert_eq(bench.count("press_key"), 4)
  })
}

///|
async test "what the driver cannot reach fails by a name of its own, never as a pass" {
  on_benches((root, store) => {
    // The commonest menu bar app: an icon, and no window.
    let bench = a_mac(root, "a", store, windows=[])
    bench.knows({ "menus": menus })
    let one : async (String) -> Played = act => {
      let text = "\{act} within 200ms\n  then gone x\n"
      play(steps_of(text), bench.side(), None, nothing)[0]
    }
    for act in ["status-item Pause", "status-item", "menu Tools Mark"] {
      let played = one(act)
      assert_eq(came([played]), ["out_of_reach"])
      guard played.cause is Some((Unknown, _)) else { fail("one is blamed") }
    }
    assert_eq(bench.count("click"), 0)
    assert_eq(bench.count("invoke_menu"), 0)
  })
}

///|
async test "a step says how long it waited for the device to be idle, and whether it took the front" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, rules=needs_front)
    // In use when it is first asked, and left alone when it is asked again.
    @fs.write_text("\{bench.dir}/idle.first", "1000000")
    let flow = steps_of("press connect\n  then see Up\nwait-until see Up\n")
    let played = play(flow, bench.side(tier=Own, patience=60000), None, nothing)
    assert_eq(came(played), ["passed", "passed"])
    let first = played[0]
    assert_true(first.waited >= 900 && first.waited <= first.ms)
    assert_true(first.fronted)
    // What one step cost is not told of the next.
    assert_eq(played[1].waited, 0)
    assert_false(played[1].fronted)
    let shown = first.json()
    guard shown is Object({ "waited_for_idle_ms": _, "took_front": True, .. }) else {
      fail(shown.stringify())
    }
  })
}

///|
async test "a flow begins from a known place whatever the app was left in: press-first presses the name there is, once" {
  on_benches((root, store) => {
    let flow = steps_of("press-first all-clear clear\n  then see 0\n")
    for name in ["clear", "all-clear"] {
      let bench = a_mac(
        root,
        name,
        store,
        windows=[sample(more=[control(3, "AXButton", name)])],
        rules=[
          { "tool": "click", "on": Json(name), "patch": [{ "show": "0" }] },
        ],
      )
      assert_eq(came(play(flow, bench.side(), None, nothing)), ["passed"])
      assert_eq(bench.count("click"), 1)
    }
  })
}

///|
async test "the driver's own words are in the refusal, whatever form they come in, and never those that may repeat a password" {
  on_benches((root, store) => {
    let bench = a_mac(
      root,
      "a",
      store,
      windows=[
        sample(more=[
          control(3, "AXTextField", "words"),
          control(4, "AXTextField", "password", subrole="AXSecureTextField"),
        ]),
      ],
      rules=[
        {
          "tool": "set_value",
          "on": "words",
          "exit": 1,
          "answer": "set_value failed: AXUIElementSetAttributeValue(AXValue) failed with error -25205",
        },
        {
          "tool": "type_text",
          "on": "words",
          "exit": 1,
          "answer": {
            "code": "target_focus_unconfirmed",
            "effect": "refused",
            "hint": "The window did not confirm keyboard focus.",
            "message": "the addressed element did not acquire keyboard focus",
          },
        },
        {
          "tool": "type_text",
          "on": "password",
          "exit": 1,
          "answer": "type_text failed: hunter2",
        },
      ],
    )
    @fs.write_text("\{bench.dir}/secret", "hunter2\n")
    let one : async (String) -> (String, String) = act => {
      let played = play(
        steps_of("\{act} within 200ms\n  then see x\n"),
        bench.side(password="cat \"$CUA_STANDIN/secret\""),
        None,
        nothing,
      )
      guard short_of_passing("words", played) is Some(fault) else {
        fail("it passed")
      }
      (fault.message, fault.fix)
    }
    let (message, fix) = one("set words apple")
    assert_true(message.contains("failed with error -25205"), msg=message)
    assert_true(fix.contains("`type`"), msg=fix)
    let (message, fix) = one("type words apple")
    assert_true(message.contains("did not acquire keyboard focus"), msg=message)
    assert_true(message.contains("nothing was typed"), msg=message)
    assert_true(fix.contains("`set`"), msg=fix)
    let (message, fix) = one("type-secret password")
    assert_false((message + fix).contains("hunter2"))
    assert_true(message.contains("may repeat the password"), msg=message)
  })
}

///|
async test "a step's time is told apart: looking, the driver's act, the wait for idle and the wait for the result" {
  on_benches((root, store) => {
    let bench = a_mac(root, "a", store, rules=needs_front)
    @fs.write_text("\{bench.dir}/idle.first", "1000000")
    let played = play(
      steps_of("press connect\n  then see Up\nkey a\n  then see Up\n"),
      bench.side(tier=Own, patience=60000),
      None,
      nothing,
    )
    let act_and_idle : (Played) -> (Double, Double) raise = played => {
      guard played.json()
        is Object(
          {
            "ms": Number(ms, ..),
            "looking_ms": Number(looking, ..),
            "act_ms": Number(act, ..),
            "waited_for_idle_ms": Number(idle, ..),
            "result_ms": Number(result, ..),
            ..
          },
        ) else {
        fail(played.json().stringify())
      }
      assert_eq(looking + act + idle + result, ms)
      assert_true(looking > 0 && act > 0 && result > 0)
      (act, idle)
    }
    assert_true(act_and_idle(played[0]).1 >= 900)
    assert_eq(act_and_idle(played[1]).1, 0)
  })
}
