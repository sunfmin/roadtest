// The state is `$CUA_STANDIN/state.json`, and each call is a line of
// `$CUA_STANDIN/calls.jsonl`: its tool, its arguments from stdin, and its
// argument list, which must never hold what was typed.
//
// state.json:
//   apps      [{bundle_id, pid, running}]
//   windows   [{window_id, window_title, layer, is_on_screen, elements, observations}],
//             elements as the driver writes them, without their tokens.
//             One with `front_only` is enabled only while the app is in
//             front; one with `menu` has those items hanging from it, listed
//             only while it is open
//   menus     [{path, enabled, front_only}]: the items of the menu bar
//   front     whether the app is in front, as `bring_to_front` leaves it
//   rules     [{tool, on, times, answer, exit, reads, patch}]: what the call of
//             `tool` on the control `on` (its automation_id, "" for none)
//             does: its answer and exit code when not the usual ones, and
//             what changes, `reads` readings later
//   patch     [{id, field, value}] sets a control's field, [{show}] and
//             [{hide}] add and take a text
//
// Its awkward ways, each seen on the real one:
//   - a reading replaces the tokens of the one before, which are then stale
//   - a press, and a value set, answer that they were sent or "confirmed",
//     whether or not anything came of it
//   - `elements_complete` is false of a whole reading too
//   - it exits 0 for an unknown window's own refusal in some tools, 1 in
//     others: a refusal is read from the answer
//   - an ended session's name is refused from then on
//   - a disabled control is refused with "recommended": "foreground" while the
//     app is behind, whatever disabled it
//   - a menu path that is missing, there twice or disabled has one code for
//     all of it; only the message tells which
//   - a status item is refused from behind as "outside the target window"; in
//     front its menu opens, and the call fails all the same with a line that
//     is no JSON
//   - a choice in an open menu is "sent" whether or not the menu took it; a
//     rule with `stuck` leaves it open
//   - a value set on what takes none, as a button, fails with a plain line
//     and no JSON; a rule's `answer` that is a string is such a line
//   - a picture is under `screenshot_png_b64` whatever its format

///|
fn object(json : Json) -> Map[String, Json] {
  guard json is Object(fields) else { return Map([]) }
  fields
}

///|
fn list(json : Json?) -> Array[Json] {
  guard json is Some(Array(items)) else { return [] }
  items
}

///|
fn text(json : Json?) -> String {
  guard json is Some(String(value)) else { return "" }
  value
}

///|
fn number(json : Json?, fallback~ : Int32 = 0) -> Int32 {
  guard json is Some(Number(value, ..)) else { return fallback }
  value.to_int()
}

///|
/// Makes the changes of `patch` in the windows of `state`.
fn change(state : Map[String, Json], patch : Array[Json]) -> Unit {
  for one in patch {
    let one = object(one)
    for window in list(state.get("windows")) {
      let window = object(window)
      for element in list(window.get("elements")) {
        let element = object(element)
        if one.get("id") is Some(String(id)) &&
          text(element.get("automation_id")) == id {
          element[text(one.get("field"))] = one.get("value").unwrap_or(null)
        }
      }
      let texts = list(window.get("observations"))
      if one.get("show") is Some(String(shown)) {
        texts.push({
          "role": "AXStaticText",
          "label": Json(shown),
          "value": Json(shown),
          "parent_index": 0,
        })
        window["observations"] = Json(texts)
      }
      if one.get("hide") is Some(String(hidden)) {
        window["observations"] = Json(
          texts.filter(json => text(object(json).get("value")) != hidden),
        )
      }
    }
  }
}

///|
/// Whether an element can be used now.
fn enabled(state : Map[String, Json], element : Map[String, Json]) -> Bool {
  if element.get("front_only") is Some(True) {
    state.get("front") is Some(True)
  } else {
    !(element.get("enabled") is Some(False))
  }
}

///|
/// Opens the menu of `parent` in every window that lists it: the menu, and
/// its items under that.
fn open_menu(state : Map[String, Json], parent : Map[String, Json]) -> Unit {
  let from = number(parent.get("element_index"))
  for window in list(state.get("windows")) {
    let window = object(window)
    let elements = list(window.get("elements"))
    let menu = from * 10
    elements.push({
      "element_index": Json(menu),
      "parent_index": Json(from),
      "role": "AXMenu",
      "enabled": true,
      "opened": true,
    })
    for i, item in list(parent.get("menu")) {
      let item = object(item).copy()
      item["element_index"] = Json(menu + i + 1)
      item["parent_index"] = Json(menu)
      item["role"] = "AXMenuItem"
      item["opened"] = true
      elements.push(Json(item))
    }
    window["elements"] = Json(elements)
  }
}

///|
/// Closes every open menu.
fn close_menus(state : Map[String, Json]) -> Unit {
  for window in list(state.get("windows")) {
    let window = object(window)
    window["elements"] = Json(
      list(window.get("elements")).filter(json => {
        !(json is { "opened": True, .. })
      }),
    )
  }
}

///|
/// The refusal of a menu path, in the driver's words.
fn no_path(code : String, message : String) -> (Json, Int32) {
  (
    {
      "refusal": {
        "code": Json(code),
        "message": Json("invoke_menu: \{message}"),
      },
      "status": "refused",
    },
    1,
  )
}

///|
/// Why the item at `path` of the menu bar cannot be chosen, `None` when it
/// can.
fn menu_refusal(
  state : Map[String, Json],
  path : Array[Json],
) -> (Json, Int32)? {
  let same = (json : Json) => {
    Json(text(Some(json)).replace_all(old="...", new="…"))
  }
  let items = list(state.get("menus")).map(object)
  let wanted = path.map(same)
  for depth in 0..<path.length() {
    let above = wanted[:depth].to_owned()
    let here = items.filter(item => {
      let own = list(item.get("path"))
      own.length() > depth && own[:depth].to_owned() == above
    })
    let found = here.filter(item => {
      list(item.get("path"))[depth] == wanted[depth]
    })
    if found.length() == 0 {
      let place = if depth == 0 {
        "in the menu bar"
      } else {
        "under \"\{text(Some(path[depth - 1]))}\""
      }
      let there : Array[String] = []
      for item in here {
        let name = "\"\{text(Some(list(item.get("path"))[depth]))}\""
        if !there.contains(name) {
          there.push(name)
        }
      }
      return Some(
        no_path(
          "menu_path_unavailable",
          "path segment \{depth} \"\{text(Some(path[depth]))}\" was not found \{place}. Items there: \{there.join(", ")}",
        ),
      )
    }
    if depth + 1 == path.length() {
      if found.length() > 1 {
        return Some(
          no_path("menu_path_unavailable", "path segment \{depth} is ambiguous"),
        )
      }
      if !enabled(state, found[0]) {
        return Some(
          if state.get("front") is Some(True) {
            no_path(
              "menu_path_unavailable",
              "path segment \{depth} is disabled. No menu window this call opened is still on screen.",
            )
          } else {
            no_path(
              "background_unavailable",
              "path segment \{depth} is disabled while the app is in the background. invoke_menu does not activate a background app.",
            )
          },
        )
      }
    }
  }
  None
}

///|
/// The control a token names, `None` for one of an older reading.
fn addressed(state : Map[String, Json], token : String) -> Map[String, Json]? {
  guard token.split_once(":") is Some((snapshot, position)) else { return None }
  let taken = snapshot.to_owned()
  let index = position.to_owned()
  for window in list(state.get("windows")) {
    let window = object(window)
    if text(window.get("snapshot")) == taken {
      for element in list(window.get("elements")) {
        let element = object(element)
        if number(element.get("element_index")).to_string() == index {
          return Some(element)
        }
      }
    }
  }
  None
}

///|
let stale : Json = {
  "hint": "That element_token comes from an older read. Read the window again for fresh tokens, then act with the new one.",
  "refusal": {
    "code": "stale_element_token",
    "message": "element_token is stale or unknown; call get_window_state again to refresh.",
  },
  "status": "refused",
}

///|
/// The rule for this call, spent once more, when there is one.
fn rule(
  state : Map[String, Json],
  tool : String,
  on : String,
) -> Map[String, Json] {
  for json in list(state.get("rules")) {
    let rule = object(json)
    let times = number(rule.get("times"), fallback=1000)
    if text(rule.get("tool")) == tool && text(rule.get("on")) == on && times > 0 {
      rule["times"] = Json(times - 1)
      return rule
    }
  }
  Map([])
}

///|
/// What the call answers, and its exit code.
fn answer(
  state : Map[String, Json],
  tool : String,
  args : Map[String, Json],
) -> (Json, Int32) {
  let session = text(args.get("session"))
  if tool == "list_apps" {
    if args.length() > 0 {
      return ({ "code": "invalid_arguments" }, 1)
    }
    return ({ "apps": Json(list(state.get("apps"))) }, 0)
  }
  let ended = list(state.get("ended"))
  if ended.contains(Json(session)) {
    return (
      {
        "refusal": {
          "code": "session_ended",
          "message": Json("session '\{session}' has ended"),
        },
        "status": "refused",
      },
      1,
    )
  }
  if tool == "end_session" {
    ended.push(Json(session))
    state["ended"] = Json(ended)
    return ({ "active": false, "session": Json(session) }, 0)
  }
  let pid = number(args.get("pid"))
  let alive = list(state.get("apps"))
    .iter()
    .any(app => {
      let app = object(app)
      number(app.get("pid")) == pid && app.get("running") is Some(True)
    })
  if tool == "list_windows" {
    let windows = if alive { list(state.get("windows")) } else { [] }
    return (
      {
        "current_space_id": 1,
        "windows": Json(
          windows.map(window => {
            let window = object(window)
            Json({
              "window_id": window.get("window_id").unwrap_or(0),
              "title": window.get("window_title").unwrap_or(""),
              "layer": window.get("layer").unwrap_or(0),
              "is_on_screen": window.get("is_on_screen").unwrap_or(true),
              "pid": Json(pid),
              "z_index": null,
            })
          }),
        ),
      },
      0,
    )
  }
  if tool == "get_window_state" {
    let id = number(args.get("window_id"))
    let found = list(state.get("windows"))
      .iter()
      .map(object)
      .find_first(window => number(window.get("window_id")) == id)
    guard alive && found is Some(window) else {
      return (
        {
          "code": "window_id_not_found",
          "pid": Json(pid),
          "stale_pid_alive": Json(alive),
          "window_id": Json(id),
        },
        1,
      )
    }
    if args.get("include_accessibility_tree") is Some(False) {
      return (
        {
          "window_id": Json(id),
          "element_count": 0,
          "screenshot_mime_type": "image/jpeg",
          "screenshot_png_b64": "/9j/4AAQ",
        },
        0,
      )
    }
    let serial = number(state.get("serial")) + 1
    state["serial"] = Json(serial)
    let taken = "s" + serial.to_string(radix=16).pad_start(8, '0')
    window["snapshot"] = Json(taken)
    let elements = list(window.get("elements")).map(element => {
      let element = object(element).copy()
      element["element_token"] = Json(
        "\{taken}:\{number(element.get("element_index"))}",
      )
      element["enabled"] = Json(enabled(state, element))
      for own in ["front_only", "menu", "opened"] {
        element.remove(own)
      }
      Json(element)
    })
    let read : Json = {
      "app_name": "Sample",
      "snapshot_id": Json(taken),
      "window_id": Json(id),
      "window_title": window.get("window_title").unwrap_or(""),
      "elements": Json(elements),
      "observations": Json(list(window.get("observations"))),
      "elements_complete": false,
      "truncated": window.get("truncated").unwrap_or(false),
    }
    // What an earlier act started comes due by the number of readings.
    let waiting : Array[Json] = []
    for json in list(state.get("pending")) {
      let pending = object(json)
      let left = number(pending.get("reads")) - 1
      if left <= 0 {
        change(state, list(pending.get("patch")))
      } else {
        pending["reads"] = Json(left)
        waiting.push(json)
      }
    }
    state["pending"] = Json(waiting)
    return (read, 0)
  }
  let token = text(args.get("element_token"))
  let control = addressed(state, token)
  if token != "" && control is None {
    return (stale, 1)
  }
  let front = args.get("delivery_mode") is Some(String("foreground"))
  let path = list(args.get("path"))
  let on = match control {
    Some(control) => text(control.get("automation_id"))
    None => text(path.last())
  }
  if tool == "invoke_menu" && menu_refusal(state, path) is Some(refusal) {
    return refusal
  }
  if tool == "bring_to_front" {
    state["front"] = true
  }
  if tool == "press_key" && text(args.get("key")) == "escape" {
    close_menus(state)
  }
  if tool == "click" && control is Some(control) {
    let role = text(control.get("role"))
    let icon = text(control.get("subrole")) == "AXMenuExtra"
    if (icon || role == "AXMenuItem") && !front {
      let reason = "the addressed element could not be proven to belong to window 7"
      return (
        {
          "code": "element_outside_target_window",
          "effect": "refused",
          "escalation": {
            "reason": Json(reason),
            "recommended": "get_window_state",
          },
          "reason": Json(reason),
        },
        1,
      )
    }
    if !enabled(state, control) {
      let refusal : Map[String, Json] = {
        "action": "press",
        "code": "element_disabled",
        "effect": "refused",
      }
      if !front && !(state.get("front") is Some(True)) {
        refusal["escalation"] = {
          "reason": "the app is in the background, which disables some controls",
          "recommended": "foreground",
        }
      }
      return (Json(refusal), 1)
    }
    if control.get("menu") is Some(_) {
      open_menu(state, control)
      if icon {
        return (
          "AX action failed: AXUIElementPerformAction(AXPress) returned -25204",
          1,
        )
      }
    }
  }
  let rule = rule(state, tool, on)
  if rule.get("answer") is Some(answer) {
    return (answer, number(rule.get("exit")))
  }
  if tool == "click" &&
    args.get("action") is Some(String("pick")) &&
    !(rule.get("stuck") is Some(True)) {
    close_menus(state)
  }
  let patch = list(rule.get("patch"))
  let reads = number(rule.get("reads"))
  if reads == 0 {
    change(state, patch)
  } else {
    let pending = list(state.get("pending"))
    pending.push({ "reads": Json(reads), "patch": Json(patch) })
    state["pending"] = Json(pending)
  }
  (
    {
      "delivery": {
        "mode": Json(if front { "foreground" } else { "background" }),
      },
      "effect": Json(
        if tool == "set_value" {
          "confirmed"
        } else {
          "unverifiable"
        },
      ),
      "summary": Json("Sent, effect not verified: \{tool}"),
    },
    0,
  )
}

///|
async fn main {
  let args = @env.args()[1:].to_owned()
  let dir = @env.get_env_var("CUA_STANDIN").unwrap_or(".")
  let log = async fn(call : Json) {
    @fs.write_text(
      "\{dir}/calls.jsonl",
      call.stringify() + "\n",
      append=true,
      create_mode=OpenOrCreate,
    )
  }
  let (json, code) : (Json, Int32) = match args {
    ["permissions", "status", "--json"] => {
      log({ "tool": "permissions status" })
      let ready : Json = {
        "accessibility": true,
        "daemon_running": true,
        "screen_recording": true,
      }
      (ready, 0)
    }
    ["call", tool] => {
      let given = @json.parse(@utf8.decode(@stdio.stdin.read_all()))
      let fields = object(given)
      let state = object(@json.parse(@fs.read_text("\{dir}/state.json")))
      let reply = answer(state, tool, fields)
      log({ "tool": Json(tool), "args": given, "argv": Json(args) })
      // Two devices may share it. Neither may read it half written.
      if tool != "list_apps" {
        let session = text(fields.get("session"))
        let next = "\{dir}/state-\{session}.json"
        @fs.write_text(
          next,
          Json(state).stringify(),
          create_mode=CreateOrTruncate,
        )
        @fs.rename(next, "\{dir}/state.json", replace=true)
      }
      reply
    }
    _ => {
      @stdio.stderr.write(b"Unknown subcommand\n")
      @env.exit(64)
    }
  }
  let out = if json is String(line) { line } else { json.stringify(indent=2) }
  @stdio.stdout.write(@utf8.encode(out + "\n"))
  if code != 0 {
    @env.exit(code)
  }
}
