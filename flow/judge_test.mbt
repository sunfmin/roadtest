///|
/// An element as the driver writes one in `elements`.
fn element(
  index : Int32,
  role : String,
  label : String,
  parent? : Int32,
  id? : String,
  value? : Json,
  enabled~ : Bool = true,
  subrole? : String,
) -> Json {
  let out : Map[String, Json] = {
    "element_index": Json(index),
    "element_token": Json("s0000002a:\{index}"),
    "role": Json(role),
    "enabled": Json(enabled),
    "actions": if role
      is ("AXButton" | "AXCheckBox" | "AXPopUpButton" | "AXMenuBarItem") {
      ["AXShowMenu", "AXPress"]
    } else {
      ["AXShowMenu"]
    },
  }
  if label != "" {
    out["label"] = Json(label)
  }
  if parent is Some(parent) {
    out["parent_index"] = Json(parent)
  }
  if id is Some(id) {
    out["automation_id"] = Json(id)
  }
  if value is Some(value) {
    out["value"] = value
  }
  if subrole is Some(subrole) {
    out["subrole"] = Json(subrole)
  }
  Json(out)
}

///|
/// A text as the driver writes one in `observations`.
fn shown(text : String, id~ : String = "") -> Json {
  {
    "role": "AXStaticText",
    "label": Json(text),
    "value": Json(text),
    "parent_index": 0,
    "automation_id": Json(id),
  }
}

///|
fn window(
  elements : Array[Json],
  texts~ : Array[Json] = [],
  id~ : Int32 = 7,
  modal~ : Bool = false,
  truncated~ : Bool = false,
) -> @flow.Reading {
  {
    window: id,
    modal,
    json: (
      {
        "window_id": Json(id),
        "window_title": "Main",
        // The driver says this of every window, read whole or not.
        "elements_complete": false,
        "truncated": Json(truncated),
        "elements": Json([element(0, "AXWindow", "Main"), ..elements]),
        "observations": Json(texts),
      } : Json).stringify(),
  }
}

///|
/// What finding `name` answers: the token, or the failure's name.
fn find(screen : @flow.Screen, name : String, need : @flow.Need) -> String {
  match screen.find(name, need) {
    One(control) => control.token
    NotOne(failure, _) => failure.code()
  }
}

///|
fn so(
  screen : @flow.Screen,
  check : @flow.Check,
  status~ : @flow.Status = Unread("none"),
) -> Bool {
  check.judge(screen, status).so
}

///|
test "a control is found by its identifier first, then by its label" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXButton", "save", parent=0),
      element(2, "AXButton", "Other", parent=0, id="save"),
      element(3, "AXPopUpButton", "Quality, High", parent=0, value="High"),
    ]),
  ])
  assert_eq(find(screen, "save", ToPress), "s0000002a:2")
  assert_eq(find(screen, "Other", ToPress), "s0000002a:2")
  assert_eq(find(screen, "Quality", ToPick), "s0000002a:3")
}

///|
test "not found, found twice, disabled and covered each fail by their own name" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXButton", "Twin", parent=0, id="a"),
      element(2, "AXButton", "Twin", parent=0, id="b"),
      element(3, "AXButton", "Grey", parent=0, enabled=false),
    ]),
  ])
  assert_eq(find(screen, "Nowhere", ToPress), "not_found")
  assert_eq(find(screen, "Twin", ToPress), "found_twice")
  assert_eq(find(screen, "a", ToPress), "s0000002a:1")
  assert_eq(find(screen, "Grey", ToPress), "disabled")
  let sheet = @flow.Screen::read([
    window([
      element(1, "AXButton", "Go", parent=0),
      element(2, "AXSheet", "save", parent=0),
      element(3, "AXButton", "Cancel", parent=2),
    ]),
    // The same sheet, as the driver lists it again.
    {
      window: 8,
      modal: false,
      json: (
        {
          "truncated": false,
          "elements": [
            element(0, "AXSheet", "save"),
            element(1, "AXButton", "Cancel", parent=0),
          ],
        } : Json).stringify(),
    },
  ])
  assert_eq(find(sheet, "Go", ToPress), "covered")
  assert_eq(find(sheet, "Cancel", ToPress), "s0000002a:3")
  assert_eq(sheet.dialog, Some("save"))
}

///|
test "a modal window covers the app's others" {
  let screen = @flow.Screen::read([
    window([element(1, "AXButton", "Go", parent=0)]),
    window([element(1, "AXButton", "OK", parent=0)], id=9, modal=true),
  ])
  assert_eq(find(screen, "Go", ToPress), "covered")
  assert_eq(find(screen, "OK", ToPress), "s0000002a:1")
}

///|
test "a field and the button beside it of one name are told apart by the act" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXComboBox", "font size", parent=0, value="12"),
      element(2, "AXButton", "font size", parent=1),
    ]),
  ])
  assert_eq(find(screen, "font size", ToSet), "s0000002a:1")
  assert_eq(find(screen, "font size", ToPress), "s0000002a:2")
  assert_true(so(screen, Value("font size", "12")))
}

///|
test "the menu bar's names are no controls and no texts" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXMenuBar", ""),
      element(2, "AXMenuBarItem", "View", parent=1),
    ]),
  ])
  assert_eq(find(screen, "View", ToPress), "not_found")
  assert_true(so(screen, Gone("View")))
}

///|
test "each control is listed by the one name a flow calls it by" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXTextArea", "Body", id="body"),
      element(2, "AXButton", "Save"),
      element(3, "AXButton", "Save"),
      element(4, "AXButton", ""),
    ]),
  ])
  assert_eq(screen.usables().map(one => one.name), ["body", "Save"])
}

///|
test "see wants one whole text, and gone wants it in none" {
  let screen = @flow.Screen::read([
    window([], texts=[shown("Not connected"), shown("Sent to Studio", id="to")]),
  ])
  assert_false(so(screen, See("connected")))
  assert_true(so(screen, See("Not connected")))
  assert_true(so(screen, See("Sent to …")))
  assert_true(so(screen, See("…Studio")))
  assert_false(so(screen, See("…Sent")))
  assert_false(so(screen, Gone("connected")))
  assert_true(so(screen, Gone("Connected")))
  assert_true(so(screen, Value("to", "Sent to Studio")))
}

///|
test "nothing is gone from a window read only in part" {
  assert_false(
    so(@flow.Screen::read([window([], truncated=true)]), Gone("Connected")),
  )
  let refused : @flow.Reading = {
    window: 7,
    modal: false,
    json: "{\"code\": \"app_unresponsive\"}",
  }
  assert_false(so(@flow.Screen::read([refused]), Gone("Connected")))
}

///|
test "a switch is on or off, and usable is not the same as there" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXCheckBox", "Sound", parent=0, value="1"),
      element(2, "AXButton", "Grey", parent=0, enabled=false),
    ]),
  ])
  assert_true(so(screen, Value("Sound", "on")))
  assert_true(so(screen, Value("Sound", "1")))
  assert_false(so(screen, Value("Sound", "off")))
  assert_true(so(screen, Usable("Sound")))
  assert_false(so(screen, Usable("Grey")))
  assert_true(so(screen, Unusable("Grey")))
  assert_false(so(screen, Unusable("Nowhere")))
}

///|
test "a field of the status is read by its path, a list's by its index" {
  let screen = @flow.Screen::read([])
  let status : @flow.Status = Read(
    "{\"links\": [{\"state\": \"up\", \"fps\": 60, \"on\": true}]}",
  )
  assert_true(so(screen, Status("links.0.state", "up"), status~))
  assert_true(so(screen, Status("links.0.fps", "60"), status~))
  assert_true(so(screen, Status("links.0.on", "true"), status~))
  let missing = @flow.Check::Status("links.1.state", "up").judge(screen, status)
  assert_eq(missing, {
    so: false,
    seen: "the status has no `links.1.state`; nearest: \"links.0.state\", \"links.0.on\", \"links.0.fps\"",
    there: false,
    greyed: false,
    close: false,
  })
}

///|
test "what a password field holds is neither read nor pictured" {
  let screen = @flow.Screen::read([
    window([
      element(
        1,
        "AXTextField",
        "Password",
        parent=0,
        value="hunter2",
        subrole="AXSecureTextField",
      ),
    ]),
  ])
  assert_false(screen.may_be_pictured())
  assert_false(screen.texts().contains("hunter2"))
  assert_false(so(screen, Value("Password", "hunter2")))
  assert_true(@flow.Screen::read([window([])]).may_be_pictured())
}

///|
test "a failure says whether the script or the app is the likelier cause" {
  let known : @flow.Known = {
    failure: NotSo,
    first: false,
    there: true,
    close: false,
    moved: true,
    late: false,
    passed: None,
    contradicts: false,
  }
  assert_eq(known.cause().0, Script)
  assert_eq({ ..known, passed: Some("on 1.2"), }.cause().0, App)
  assert_eq({ ..known, contradicts: true, }.cause().0, App)
}

///|
test "the app is never named as the likelier cause until something speaks for it" {
  let all : Array[@flow.Failure] = [
    NotFound,
    FoundTwice,
    Disabled,
    Covered,
    NotSecure,
    Refused,
    NotSo,
    NotRunning,
    NoStatus,
    OutOfReach,
  ]
  for failure in all {
    for bits in 0..<32 {
      let on = bit => bits / bit % 2 == 1
      let known : @flow.Known = {
        failure,
        first: on(1),
        there: on(2),
        close: on(4),
        moved: on(8),
        late: on(16),
        passed: None,
        contradicts: false,
      }
      assert_true(known.cause().0 != App, msg=failure.code())
      // What only the driver, the status command or the first step tells is
      // not the app's fault for having passed before.
      let passed = { ..known, passed: Some("on 1.2"), }.cause().0
      let spoken = !known.first &&
        !(failure is (NoStatus | NotSecure | OutOfReach | Refused))
      assert_eq(passed == App, spoken, msg=failure.code())
    }
  }
}

///|
test "nothing speaks for either where the driver failed, the app ended or the result came late" {
  let known : @flow.Known = {
    failure: NotSo,
    first: false,
    there: true,
    close: false,
    moved: true,
    late: true,
    passed: None,
    contradicts: false,
  }
  assert_eq(known.cause().0, Unknown)
  for failure in [@flow.Failure::Refused, OutOfReach, NotRunning] {
    assert_eq({ ..known, failure, }.cause().0, Unknown, msg=failure.code())
  }
}

///|
test "the status and the window contradict each other only on one and the same thing" {
  let status = @flow.Check::Status("link.state", "connected")
  assert_true(status.same_of_other(See("Connected")))
  assert_true(@flow.Check::Value("state", "Connected").same_of_other(status))
  assert_false(status.same_of_other(See("Not connected")))
  assert_false(status.same_of_other(Status("link.other", "connected")))
  assert_false(@flow.Check::See("Up").same_of_other(Value("state", "Up")))
  assert_false(status.same_of_other(Gone("connected")))
}

///|
/// A calculator that writes its value into an identifier, and the same with
/// spaces as the text its window shows.
fn calculator() -> @flow.Screen {
  let raw = "Display;value:7+"
  @flow.Screen::read([
    window(
      [
        element(1, "AXScrollArea", raw, parent=0, id=raw),
        element(2, "AXButton", "All Clear", parent=0, id="AllClear"),
        element(3, "AXButton", "Seven", parent=0, id="Seven"),
        element(4, "AXButton", "Mode", parent=0, id="Mode: basic; units: false"),
      ],
      texts=[
        {
          "role": "AXStaticText",
          "label": "Edit field",
          "value": "7 +",
          "parent_index": 0,
        },
      ],
    ),
  ])
}

///|
test "a value in a control's identifier is read as that control's value, and as no text of the window" {
  let screen = calculator()
  assert_true(so(screen, Value("Display", "7+")))
  assert_false(so(screen, Value("Display", "7")))
  assert_false(so(screen, Value("Display", "7 +")))
  // The window shows it with spaces: `see` is of what is shown.
  assert_false(so(screen, See("7+")))
  assert_true(so(screen, See("7 +")))
  // `gone` is never so of a value that is still held.
  assert_false(so(screen, Gone("7+")))
  assert_true(screen.usables().iter().any(one => one.name == "Display"))
  // An identifier of other fields is one name, whole.
  assert_true(so(screen, Usable("Mode: basic; units: false")))
}

///|
test "a failed check always says what is nearest to what it wanted" {
  let screen = calculator()
  let seen = (check : @flow.Check) => {
    check.judge(screen, Read("{\"link\": {\"state\": \"up\"}}")).seen
  }
  assert_eq(
    seen(See("7+")),
    "no text is \"7+\"; nearest: \"7 +\", \"Display;value:7+\", \"Main\"; no text shows it, but the control \"Display\" holds it: `value \"Display\" \"7+\"`",
  )
  for
    check in [
      @flow.Check::See("Quite another"),
      Value("Clear", "x"),
      Usable("Clear"),
      Unusable("Clear"),
      Status("link.stat", "up"),
    ] {
    assert_true(seen(check).contains("nearest: \""), msg=seen(check))
  }
  assert_true(seen(Usable("Clear")).contains("nearest: \"AllClear\""))
  assert_eq(
    @flow.Check::See("x").judge(@flow.Screen::read([]), Unread("")).seen,
    "no text is \"x\"; the windows show no text",
  )
}

///|
test "a control with no value to read is never an empty one" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXButton", "Go", parent=0),
      element(2, "AXTextField", "Name", parent=0),
    ]),
  ])
  assert_false(so(screen, Value("Go", "")))
  assert_true(so(screen, Value("Name", "")))
}

///|
test "press-first takes the first name that is there, and never passes over one it cannot use" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXButton", "Clear", parent=0, enabled=false),
      element(2, "AXButton", "All Clear", parent=0, id="AllClear"),
      element(3, "AXButton", "Twin", parent=0),
      element(4, "AXButton", "Twin", parent=0),
    ]),
  ])
  let first = (names : FixedArray[String]) => {
    match screen.first(names, ToPress) {
      One(control) => control.token
      NotOne(failure, _) => failure.code()
    }
  }
  assert_eq(first(["Nowhere", "AllClear", "Twin"]), "s0000002a:2")
  assert_eq(first(["Clear", "AllClear"]), "disabled")
  assert_eq(first(["Twin", "AllClear"]), "found_twice")
  assert_eq(first(["Nowhere", "Neither"]), "not_found")
}

///|
test "two readings of the same windows do not differ, whatever their tokens" {
  let one = window([element(1, "AXButton", "Go", parent=0)])
  let again = {
    ..one,
    json: one.json.replace_all(old="s0000002a", new="s0000002b"),
  }
  let other = window([element(1, "AXButton", "Go", parent=0, enabled=false)])
  let read = one => @flow.Screen::read([one])
  assert_false(read(one).differs(read(again)))
  assert_true(read(one).differs(read(other)))
}

///|
test "a text that never comes is not blamed on the flow alone" {
  let seen = @flow.Check::See("Up").judge(
    @flow.Screen::read([window([])]),
    Unread("none"),
  )
  assert_eq(seen, {
    so: false,
    seen: "no text is \"Up\"; nearest: \"Main\"",
    there: true,
    greyed: false,
    close: false,
  })
}

///|
/// A status item with its menu open, as the driver writes it beside a window:
/// the icon hangs from nothing, and the menu lies between it and its items.
fn with_status_item(id : Int32) -> @flow.Reading {
  guard element(10, "AXMenuBarItem", "Sm", subrole="AXMenuExtra")
    is Object(icon) else {
    abort("no object")
  }
  icon["description"] = "Sample status"
  window(
    [
      element(1, "AXButton", "Pause", parent=0),
      Json(icon),
      element(11, "AXMenu", "", parent=10),
      element(12, "AXMenuItem", "Pause", parent=11),
      element(13, "AXMenuItem", "Later", parent=11, enabled=false),
      element(14, "AXMenuItem", "Twin", parent=11),
      element(15, "AXMenuItem", "Twin", parent=11),
      element(16, "AXMenuItem", "More", parent=11),
      element(17, "AXMenu", "", parent=16),
      element(18, "AXMenuItem", "Deep…", parent=17),
    ],
    id~,
  )
}

///|
test "a status item's menu is no part of a window, and each of its items is found by its title" {
  // Two windows: the driver lists the icon with each.
  let screen = @flow.Screen::read([with_status_item(7), with_status_item(8)])
  assert_false(so(screen, See("Later")))
  guard screen.status_item() is Entry(icon) else { fail("no icon") }
  assert_eq((icon.index, icon.window), (10, 7))
  let item = (parent, name) => {
    match screen.item(parent, name) {
      Entry(entry) => entry.token
      NoEntry(failure, _) => failure.code()
    }
  }
  assert_eq(item(icon, "Pause"), "s0000002a:12")
  assert_eq(item(icon, "Later"), "disabled")
  assert_eq(item(icon, "Twin"), "found_twice")
  assert_eq(item(icon, "Deep…"), "not_found")
  guard screen.item(icon, "More") is Entry(more) else { fail("no More") }
  assert_true(screen.is_open(more))
  assert_eq(item(more, "Deep..."), "s0000002a:18")
}

///|
test "a status item the driver cannot read is out of its reach, and not missing" {
  guard @flow.Screen::read([]).status_item() is NoEntry(OutOfReach, _) else {
    fail("not out of reach")
  }
  guard @flow.Screen::read([window([])]).status_item() is NoEntry(NotFound, _) else {
    fail("not missing")
  }
}

///|
test "what rests on a disabled control says so, since the app may only be behind" {
  let screen = @flow.Screen::read([
    window([
      element(1, "AXButton", "Grey", parent=0, enabled=false),
      element(2, "AXButton", "Go", parent=0),
    ]),
  ])
  let greyed = (check : @flow.Check) => {
    check.judge(screen, Unread("none")).greyed
  }
  assert_true(greyed(Unusable("Grey")))
  assert_true(greyed(Usable("Grey")))
  assert_false(greyed(Unusable("Go")))
  assert_false(greyed(Usable("Go")))
  assert_false(greyed(Usable("Nowhere")))
}

///|
/// A search field as a toolbar has one: no identifier, its value for its
/// label, none when it is empty, and a button inside it.
fn searching(value : String) -> @flow.Screen {
  let field = if value == "" {
    element(3, "AXTextField", "", parent=0, subrole="AXSearchField")
  } else {
    element(
      3,
      "AXTextField",
      value,
      parent=0,
      subrole="AXSearchField",
      value=Json(value),
    )
  }
  @flow.Screen::read([
    window([field, element(4, "AXButton", "Search", parent=3)]),
  ])
}

///|
test "a field with no name of its own goes by its kind, whatever it holds" {
  for value in ["", "pear"] {
    let screen = searching(value)
    guard screen.find("search field", ToSet) is One(control) else {
      fail("not found with \"\{value}\"")
    }
    assert_eq(control.role, "AXTextField")
    assert_true(
      @flow.Check::Value("search field", value).judge(screen, Unread("")).so,
    )
  }
  // One that has a name is not called by its kind.
  let named = @flow.Screen::read([
    window([element(3, "AXTextField", "Address", parent=0)]),
  ])
  assert_true(named.find("text field", ToSet) is NotOne(NotFound, _))
}

///|
test "text is never sent to a control that takes none, and the failure names the one that does" {
  let screen = searching("")
  for need in [@flow.Need::ToSet, ToType] {
    guard screen.find("Search", need) is NotOne(failure, why) else {
      fail("text for a button")
    }
    assert_eq(failure.code(), "wrong_kind")
    assert_true(why.contains("is a button"), msg=why)
    assert_true(why.contains("\"search field\""), msg=why)
  }
  // Pressed, it is the button.
  assert_true(screen.find("Search", ToPress) is One(_))
}
