///|
/// Cua Driver on one device: the only place that builds its command line.
/// Every call's arguments go through its stdin, so that what is typed, a
/// secret among it, is never an argument another process can read.
priv struct Cua {
  world : World
  device : @device.Device
  /// The driver retires a session's name when it ends: each has its own.
  session : String
}

///|
/// How long one call may take, in seconds.
let cua_limit : Int32 = 40

///|
/// Finds the driver where a login shell would: over SSH the `PATH` is the
/// system's alone.
let cua_script : String =
  #|PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/homebrew/bin:$HOME/.local/bin" exec cua-driver "$@"

///|
/// The driver on `device`, under a session name nobody had before.
fn World::cua(self : World, device : @device.Device) -> Cua {
  { world: self, device, session: "roadtest-\{@async.now()}-\{device.name}", }
}

///|
/// A call the driver did not carry out: its own code, what it said, and
/// whether it says the app must be in front for it. `said` is its message.
priv suberror NotSent {
  NotSent(code~ : String, why~ : String, front~ : Bool, said~ : String)
}

///|
/// How an act is delivered: `Behind`, the app staying where it is, or
/// `Front`, which takes the screen from whoever is using it.
priv enum Delivery {
  Behind
  Front
}

///|
/// What the driver said of a call it did not carry out, on one line: the
/// fields of its answer that say it or, where it has none, all it printed.
fn driver_words(answer : Json, ran : Ran) -> String {
  let said : Array[String] = []
  if answer is Object(answer) {
    let inner = match answer.get("refusal") {
      Some(Object(refusal)) => refusal
      _ => Map([])
    }
    for key in ["code", "error", "message", "reason", "hint"] {
      for from in [inner, answer] {
        if from.get(key) is Some(String(text)) &&
          text != "" &&
          !said.contains(text) {
          said.push(text)
        }
      }
    }
  }
  let all = if said.length() > 0 {
    said.join("; ")
  } else {
    [ran.out, ran.err].filter(text => text.trim() != "").join("; ")
  }
  let line = all
    .split("\n")
    .map(part => part.trim().to_owned())
    .filter(part => part != "")
    .join(" ")
  let chars = line.to_array()
  if chars.length() == 0 {
    "it said nothing"
  } else if chars.length() > 600 {
    String::from_array(chars[:600]) + "…"
  } else {
    line
  }
}

///|
/// Calls the driver's `tool`. Its exit code is not enough: a refusal is also
/// told by `status` or `effect` in what it answers.
async fn Cua::call(
  self : Cua,
  tool : String,
  args : Map[String, Json],
  secret? : Secret,
) -> Map[String, Json] {
  // `list_apps` refuses a field it does not know, a session among them.
  if tool != "list_apps" {
    args["session"] = Json(self.session)
  }
  let argv = ["/bin/sh", "-c", cua_script, "sh", "call", tool]
  let ran = match secret {
    None =>
      self.world.run(
        self.device,
        argv,
        limit=cua_limit,
        input=Json(args).stringify(),
        evidence=args.contains("screenshot_format"),
      )
    Some(Secret(bytes)) => {
      args["text"] = Json(@utf8.decode_lossy(bytes).trim_end(chars="\r\n"))
      let input = @utf8.encode(Json(args).stringify())
      self.world.run(self.device, argv, limit=cua_limit, secret=Secret(input))
    }
  }
  let answer = @json.parse(ran.out) catch { _ => Json::null() }
  // Its own words are always told, but for a secret's: they may repeat it.
  let words = if secret is None {
    driver_words(answer, ran)
  } else {
    "what it said is not told, since it may repeat the password"
  }
  guard answer is Object(answer) else {
    raise NotSent(
      code="driver_failed",
      why=if ran.code == 124 {
        "the driver did not answer `\{tool}` in \{cua_limit} s: \{words}"
      } else {
        "the driver's `\{tool}` failed, exit \{ran.code}: \{words}"
      },
      front=false,
      said="",
    )
  }
  let refused = answer.get("status") is Some(String("refused")) ||
    answer.get("effect") is Some(String("refused"))
  if ran.code == 0 && !refused {
    return answer
  }
  let inner = match answer.get("refusal") {
    Some(Object(refusal)) => refusal
    _ => answer
  }
  // A driver can repeat the text in any of these fields, even its code.
  let code = match (secret, inner.get("code"), answer.get("error")) {
    (None, Some(String(code)), _) | (None, _, Some(String(code))) => code
    _ => "driver_failed"
  }
  raise NotSent(
    code~,
    why=if code == "target_focus_unconfirmed" {
      "the control did not take the keyboard, so nothing was typed; the driver refused `\{tool}`: \{words}"
    } else {
      "the driver refused `\{tool}`: \{words}"
    },
    front=answer.get("escalation") is Some(Object(escalation)) &&
      escalation.get("recommended") is Some(String("foreground")),
    said=if secret is None && inner.get("message") is Some(String(message)) {
      message
    } else {
      ""
    },
  )
}

///|
/// The process of the app `bundle`, `None` when it is not running.
async fn Cua::pid(self : Cua, bundle : String) -> Int32? {
  guard self.call("list_apps", Map([])).get("apps") is Some(Array(apps)) else {
    return None
  }
  for app in apps {
    if app is Object(app) &&
      app.get("bundle_id") is Some(String(id)) &&
      id == bundle &&
      app.get("running") is Some(True) &&
      app.get("pid") is Some(Number(pid, ..)) &&
      pid > 0 {
      return Some(pid.to_int())
    }
  }
  None
}

///|
/// The windows of `pid` on the screen, and whether each is a modal panel
/// over the app's others. The driver also lists windows never shown.
async fn Cua::windows(self : Cua, pid : Int32) -> Array[(Int32, Bool)] {
  let answer = self.call("list_windows", { "pid": Json(pid) })
  guard answer.get("windows") is Some(Array(windows)) else { return [] }
  let out = []
  for window in windows {
    if window is Object(window) &&
      window.get("is_on_screen") is Some(True) &&
      window.get("window_id") is Some(Number(id, ..)) &&
      window.get("layer") is Some(Number(layer, ..)) &&
      // An ordinary window, or a modal panel; not a menu or a tooltip.
      (layer == 0 || layer == 8) &&
      !(window.get("kind")
      is Some(String("window_sharing_indicator" | "passive_popup"))) {
      out.push((id.to_int(), layer == 8))
    }
  }
  out
}

///|
/// What the app shows now, in all its windows.
///
/// It reads the driver's `elements`, not its text tree: the tree leaves out
/// a switch's value, and a value of two lines breaks its lines.
async fn Cua::screen(self : Cua, pid : Int32) -> @flow.Screen {
  let readings : Array[@flow.Reading] = []
  for entry in self.windows(pid) {
    let (window, modal) = entry
    let json = self.call("get_window_state", {
      "pid": Json(pid),
      "window_id": Json(window),
      "include_screenshot": false,
      "full_output": true,
      "timeout_ms": 3000,
    }) catch {
      // A window closed since it was listed is simply not there.
      NotSent(code="window_id_not_found", ..) => continue
      NotSent(code~, ..) => Map([("code", Json(code))])
      error => raise error
    }
    readings.push({ window, modal, json: Json(json).stringify(), })
  }
  @flow.Screen::read(readings)
}

///|
/// The field that asks for the front, for a tool that has one.
fn delivered(
  args : Map[String, Json],
  delivery : Delivery,
  pid : Int32,
  window : Int32,
) -> Map[String, Json] {
  if delivery is Front {
    args["delivery_mode"] = "foreground"
    args["pid"] = Json(pid)
    args["window_id"] = Json(window)
  }
  args
}

///|
/// Brings a window of the app to the front, where it stays.
async fn Cua::to_front(self : Cua, pid : Int32, window : Int32) -> Unit {
  self.call("bring_to_front", { "pid": Json(pid), "window_id": Json(window) })
  |> ignore
}

///|
/// Chooses an item of the app's menus in the menu bar, by the titles down to
/// it, the app staying behind. Answers why it did not, when it did not: the
/// driver has one code for all of it, and tells them apart in words only.
async fn Cua::menu(
  self : Cua,
  pid : Int32,
  window : Int32,
  path : FixedArray[String],
) -> (@flow.Failure, String)? {
  let args = {
    "pid": Json(pid),
    "window_id": Json(window),
    "path": Json(path.iter().map(title => Json(title)).collect()),
  }
  (self.call("invoke_menu", args) |> ignore) catch {
    NotSent(
      code="menu_path_unavailable"
      | "background_unavailable",
      said~,
      why~,
      ..
    ) => {
      let failure : @flow.Failure = if said.contains(" is disabled") {
        Disabled
      } else if said.contains(" is ambiguous") {
        FoundTwice
      } else if said.contains(" was not found ") {
        NotFound
      } else {
        Refused
      }
      return Some((failure, if said == "" { why } else { said }))
    }
    error => raise error
  }
  None
}

///|
/// Presses the app's status item, or an item of its open menu that has a menu
/// of its own. The driver sends to neither from behind.
///
/// Opening a menu blocks the app, so the driver's press runs out of time and
/// it answers a failure though the menu is open: read what is open instead.
/// Answers whether the driver says it was sent.
async fn Cua::open(self : Cua, pid : Int32, entry : @flow.Entry) -> Bool {
  let args = { "element_token": Json(entry.token) }
  (self.call("click", delivered(args, Front, pid, entry.window)) |> ignore) catch {
    NotSent(code="driver_failed", ..) => return false
    error => raise error
  }
  true
}

///|
/// Chooses an item of an open menu.
async fn Cua::choose(self : Cua, pid : Int32, entry : @flow.Entry) -> Unit {
  let args = { "element_token": Json(entry.token), "action": "pick" }
  self.call("click", delivered(args, Front, pid, entry.window)) |> ignore
}

///|
/// Closes whatever menu the app has open.
async fn Cua::close_menu(self : Cua, pid : Int32, window : Int32) -> Unit {
  self.key(pid, window, None, [], "escape", Behind)
}

///|
/// Presses a control. In front, the driver gives the screen back after.
async fn Cua::press(
  self : Cua,
  pid : Int32,
  control : @flow.Control,
  delivery : Delivery,
) -> Unit {
  let args = { "element_token": Json(control.token) }
  self.call("click", delivered(args, delivery, pid, control.window)) |> ignore
}

///|
/// Gives a control a value: a field's text, or a list's choice by its title.
/// The driver has no front for it alone, so the app stays in front after.
async fn Cua::set(
  self : Cua,
  pid : Int32,
  control : @flow.Control,
  value : String,
  delivery : Delivery,
) -> Unit {
  if delivery is Front {
    self.to_front(pid, control.window)
  }
  self.call("set_value", {
    "element_token": Json(control.token),
    "value": Json(value),
  })
  |> ignore
}

///|
/// Types into a control, `text` exactly as it is.
async fn Cua::type_(
  self : Cua,
  pid : Int32,
  control : @flow.Control,
  text : String,
  delivery : Delivery,
) -> Unit {
  let args = {
    "element_token": Json(control.token),
    "text": Json(text),
    "literal": true,
  }
  self.call("type_text", delivered(args, delivery, pid, control.window))
  |> ignore
}

///|
/// Types the device's password into a control that hides it.
async fn Cua::type_secret(
  self : Cua,
  pid : Int32,
  control : @flow.Control,
  secret : Secret,
  delivery : Delivery,
) -> Unit {
  let args = { "element_token": Json(control.token), "literal": true }
  self.call(
    "type_text",
    delivered(args, delivery, pid, control.window),
    secret~,
  )
  |> ignore
}

///|
/// Presses a key, `held` its modifiers, for one control or for a window.
async fn Cua::key(
  self : Cua,
  pid : Int32,
  window : Int32,
  control : @flow.Control?,
  held : Array[String],
  key : String,
  delivery : Delivery,
) -> Unit {
  let args = {
    "pid": Json(pid),
    "window_id": Json(window),
    "key": Json(key),
    "modifiers": Json(held.map(held => Json(held))),
  }
  if control is Some(control) {
    args["element_token"] = Json(control.token)
  }
  self.call("press_key", delivered(args, delivery, pid, window)) |> ignore
}

///|
/// A picture of one window, a JPEG. It comes in the answer and not as a file,
/// which a device reached over SSH would keep.
async fn Cua::picture(self : Cua, pid : Int32, window : Int32) -> Bytes {
  let answer = self.call("get_window_state", {
    "pid": Json(pid),
    "window_id": Json(window),
    "include_accessibility_tree": false,
    "screenshot_format": "jpeg",
    "screenshot_quality": 70,
  })
  // The field keeps that name for a JPEG too.
  guard answer.get("screenshot_png_b64") is Some(String(text)) else {
    raise NotSent(
      code="no_picture",
      why="the driver answered no picture of the window",
      front=false,
      said="",
    )
  }
  @base64.decode(text)
}

///|
/// Ends the session, whatever came of it.
async fn Cua::end(self : Cua) -> Unit {
  (self.call("end_session", Map([])) |> ignore) catch {
    NotSent(..) => ()
    error => raise error
  }
}
