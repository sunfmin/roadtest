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
  assert_eq(screen.control_names(), ["body", "Save"])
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
    seen: "the status has no `links.1.state`",
    there: false,
    greyed: false,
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
    moved: true,
    late: false,
  }
  assert_eq(known.cause().0, App)
  assert_eq({ ..known, moved: false, }.cause().0, Script)
  assert_eq({ ..known, there: false, }.cause().0, Script)
  assert_eq({ ..known, there: false, late: true, }.cause().0, App)
  assert_eq({ ..known, failure: Disabled, }.cause().0, App)
  assert_eq({ ..known, failure: Disabled, first: true, }.cause().0, Script)
  assert_eq({ ..known, failure: NotFound, }.cause().0, Script)
  assert_eq({ ..known, failure: NotRunning, }.cause().0, App)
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
    seen: "no text is \"Up\"",
    there: true,
    greyed: false,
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
