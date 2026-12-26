///|
/// Why a step failed, each by its own name: never one word for all.
#derive(Eq, Debug)
pub(all) enum Failure {
  /// No control has that identifier or label.
  NotFound
  /// More than one has it, and the act fits more than one of them.
  FoundTwice
  /// It is there and the app has it disabled.
  Disabled
  /// A dialog nobody answered lies over it.
  Covered
  /// A secret was to be typed into a field that shows it.
  NotSecure
  /// It is there, and is no control the act can be for: text for a button.
  WrongKind
  /// The driver would not send the act.
  Refused
  /// The act was sent, and what must then be true was not in its time.
  NotSo
  /// The app was not running.
  NotRunning
  /// The app's status could not be read.
  NoStatus
  /// The driver has no way to it as the app is now. That says nothing of the
  /// app, and is never a pass.
  OutOfReach
}

///|
/// The name of a failure, as answers write it.
pub fn Failure::code(self : Failure) -> String {
  match self {
    NotFound => "not_found"
    FoundTwice => "found_twice"
    Disabled => "disabled"
    Covered => "covered"
    NotSecure => "not_secure"
    WrongKind => "wrong_kind"
    Refused => "refused"
    NotSo => "not_so"
    NotRunning => "not_running"
    NoStatus => "no_status"
    OutOfReach => "out_of_reach"
  }
}

///|
/// The one control a name is, or why it is none, in words.
#derive(Eq, Debug)
pub(all) enum Found {
  One(Control)
  NotOne(Failure, String)
}

///|
/// What a control is looked for: it tells apart two of one name, such as a
/// field and the button beside it.
#derive(Eq, Debug)
pub(all) enum Need {
  ToPress
  ToPick
  ToSet
  ToType
  /// A key alone, which a button takes too.
  ToKey
  /// To read its value.
  ToRead
  /// To see whether it can be used.
  ToUse
}

///|
fn Need::fits(self : Need, control : Control) -> Bool {
  let role = control.role
  match self {
    ToPress => control.presses
    ToPick =>
      role is ("AXPopUpButton" | "AXComboBox" | "AXMenuButton" | "AXRadioGroup")
    ToSet =>
      role
      is ("AXTextField"
      | "AXTextArea"
      | "AXComboBox"
      | "AXSlider"
      | "AXIncrementor"
      | "AXStepper"
      | "AXDateTimeArea")
    ToType | ToKey =>
      control.secure ||
      role is ("AXTextField" | "AXTextArea" | "AXComboBox" | "AXWebArea")
    ToRead => control.value is Some(_)
    ToUse => control.presses || control.value is Some(_)
  }
}

///|
/// Whether a control can never take the act: the driver would send text to a
/// button all the same, and fail in words that do not say so.
fn Need::never(self : Need, control : Control) -> Bool {
  let shown = control.role
    is ("AXButton" | "AXStaticText" | "AXHeading" | "AXImage" | "AXLink")
  match self {
    ToPick => shown || control.role is ("AXCheckBox" | "AXTextField")
    ToSet => shown || control.role is "AXMenuButton"
    ToType =>
      shown ||
      control.role
      is ("AXMenuButton"
      | "AXPopUpButton"
      | "AXCheckBox"
      | "AXRadioButton"
      | "AXSlider")
    ToPress | ToKey | ToRead | ToUse => false
  }
}

///|
/// The acts a control takes, as a flow writes them.
fn acts_of(control : Control) -> FixedArray[String] {
  let acts : Array[String] = []
  if control.token != "" {
    let hides = control.secure
    for
      act in [
        ("press", Need::ToPress.fits(control)),
        ("pick", Need::ToPick.fits(control)),
        ("set", Need::ToSet.fits(control) && !hides),
        ("type", Need::ToType.fits(control) && !hides),
        ("type-secret", hides),
        ("key", Need::ToKey.fits(control)),
      ] {
      if act.1 {
        acts.push(act.0)
      }
    }
  }
  FixedArray::from_array(acts)
}

///|
/// The controls `name` is, by the first way that finds any: the identifier,
/// a whole name, a name up to its first comma, as an app that joins a label
/// and its value writes it, then its kind, for a field that has no name.
fn named(screen : Screen, name : String, texts : Bool) -> Array[Control] {
  let all = screen.controls
    .iter()
    .filter(control => {
      control.role != "AXWindow" &&
      control.role != "AXSheet" &&
      (control.token != "" || (texts && control.id == name))
    })
    .collect()
  let by_id = all.filter(control => control.id == name)
  if by_id.length() > 0 {
    return by_id
  }
  let whole = all.filter(control => control.names.contains(name))
  if whole.length() > 0 {
    return whole
  }
  let joined = all.filter(control => {
    control.names
    .iter()
    .any(full => {
      match full.find(",") {
        Some(comma) => full[:comma].trim() == name
        None => false
      }
    })
  })
  if joined.length() > 0 {
    return joined
  }
  all.filter(control => control.by_kind() == Some(name))
}

///|
/// A text as it is compared for likeness: no spaces, and no capitals.
fn compact(text : String) -> String {
  let out = StringBuilder()
  for c in text.to_lower() {
    if !(c is (' ' | '\u{a0}' | '\u{202f}' | '\t' | '\n')) {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// Whether two texts are one but for how it is written. One in the other is
/// not: "Not connected" says the opposite of "connected".
fn alike(a : String, b : String) -> Bool {
  let a = compact(a)
  a != "" && a == compact(b)
}

///|
/// How like two texts are: 1000 for one but for how it is written, above 500
/// where one is in the other, else by the pairs of letters they share.
fn likeness(a : String, b : String) -> Int32 {
  let a = compact(a)
  let b = compact(b)
  let (short, long) = if a.length() < b.length() { (a, b) } else { (b, a) }
  if a == b {
    1000
  } else if short == "" {
    0
  } else if long.contains(short) {
    500 + 100 * short.length() / long.length()
  } else {
    let pairs = (text : String) => {
      let chars = text.to_array()
      let out : Array[(Char, Char)] = []
      for i in 1..<chars.length() {
        if i > 200 {
          break
        }
        out.push((chars[i - 1], chars[i]))
      }
      out
    }
    let (a, b) = (pairs(a), pairs(b))
    let shared = a.filter(pair => b.contains(pair)).length()
    if a.length() + b.length() == 0 {
      0
    } else {
      200 * shared / (a.length() + b.length())
    }
  }
}

///|
/// The three of `all` most like `wanted`, the likest first, in words; `none`
/// where there is not one. They are named however unlike they are: that
/// nothing is like it says that another view is shown.
fn nearest(all : Array[String], wanted : String, none : String) -> String {
  let scored : Array[(Int32, Int32, String)] = []
  for i, text in all {
    if text.trim() != "" {
      scored.push((-likeness(text, wanted), i, text))
    }
  }
  scored.sort_by((a, b) => {
    if a.0 == b.0 {
      a.1.compare(b.1)
    } else {
      a.0.compare(b.0)
    }
  })
  if scored.length() == 0 {
    return none
  }
  let named : Array[String] = []
  for one in scored {
    if named.length() == 3 {
      break
    }
    let chars = one.2.to_array()
    let text = if chars.length() > 80 {
      String::from_array(chars[:80]) + "…"
    } else {
      one.2
    }
    named.push("\"\{text}\"")
  }
  "nearest: \{named.join(", ")}"
}

///|
/// Every name a flow can call a control by, each once.
fn callable(screen : Screen) -> Array[String] {
  let out : Array[String] = []
  for control in screen.controls {
    if control.token != "" && !(control.role is ("AXWindow" | "AXSheet")) {
      for name in [control.id, ..control.names, control.by_kind().unwrap_or("")] {
        if name != "" && !out.contains(name) {
          out.push(name)
        }
      }
    }
  }
  out
}

///|
/// Finds the control `name` is, whether or not it can be used.
fn Screen::locate(self : Screen, name : String, need : Need) -> Found {
  let mut all = named(self, name, need is ToRead)
  if all.length() == 0 {
    let like = nearest(callable(self), name, "the windows show no control")
    let dialog = match self.dialog {
      Some(dialog) => "; the dialog \"\{dialog}\" is open"
      None => ""
    }
    return NotOne(NotFound, "no control \"\{name}\"; \{like}\{dialog}")
  }
  let fit = all.filter(control => need.fits(control))
  if fit.length() > 0 {
    all = fit
  }
  // One in the open dialog is meant before one it lies over.
  let open = all.filter(control => control.under is None)
  if open.length() > 0 {
    all = open
  }
  if all.length() > 1 {
    let ids = all
      .filter(control => control.id != "" && control.id != name)
      .map(control => "\"\{control.id}\"")
    let ids = if ids.length() == 0 {
      ""
    } else {
      "; by identifier: \{ids.join(", ")}"
    }
    return NotOne(FoundTwice, "\{all.length()} controls are \"\{name}\"\{ids}")
  }
  One(all[0])
}

///|
/// Finds the one control `name` is and an act can be sent to: by identifier
/// first, then by label. A disabled one, or one under an unanswered dialog,
/// is not found for an act.
pub fn Screen::find(self : Screen, name : String, need : Need) -> Found {
  match self.locate(name, need) {
    One(control) =>
      if control.under is Some(dialog) {
        NotOne(
          Covered,
          "the dialog \"\{dialog}\" lies over \"\{name}\" and waits for an answer",
        )
      } else if need.never(control) {
        let takes : Array[String] = []
        for other in self.usables() {
          let act = match need {
            ToPick => "pick"
            ToSet => "set"
            _ => "type"
          }
          let named = "\"\{other.name}\""
          if other.acts.contains(act) && !takes.contains(named) {
            takes.push(named)
          }
        }
        let takes = if takes.length() == 0 {
          "no control of the windows does"
        } else {
          "what does: \{takes.join(", ")}"
        }
        let given = if need is ToPick { "choice" } else { "text" }
        NotOne(
          WrongKind,
          "\"\{name}\" is a \{control.kind} and takes no \{given}; \{takes}",
        )
      } else if !control.enabled {
        NotOne(Disabled, "\"\{name}\" is disabled")
      } else {
        One(control)
      }
    none => none
  }
}

///|
/// Finds the first of `names` that is there, by [Screen::find]: one that is
/// there and cannot be used is the one meant, and the next is not tried.
pub fn Screen::first(
  self : Screen,
  names : FixedArray[String],
  need : Need,
) -> Found {
  for name in names {
    if !(self.locate(name, need) is NotOne(NotFound, _)) {
      return self.find(name, need)
    }
  }
  let all = names.iter().map(name => "\"\{name}\"").collect()
  let like = if names.length() > 0 {
    nearest(callable(self), names[0], "the windows show no control")
  } else {
    ""
  }
  NotOne(NotFound, "no control \{all.join(" or ")}; \{like}")
}

///|
/// One entry of the menu bar's right side, or why it is none, in words.
#derive(Eq, Debug)
pub(all) enum FoundEntry {
  Entry(Entry)
  NoEntry(Failure, String)
}

///|
/// The app's status item. One that is not among what the driver reads is out
/// of its reach: an app that shows no window cannot be read at all.
pub fn Screen::status_item(self : Screen) -> FoundEntry {
  let icons = self.entries.iter().filter(entry => entry.under is None).collect()
  match icons {
    [icon] => Entry(icon)
    [] =>
      if self.windows.length() == 0 {
        NoEntry(
          OutOfReach,
          "the app shows no window, and the driver reads a status item only beside one",
        )
      } else {
        NoEntry(NotFound, "the app has no status item")
      }
    _ => NoEntry(FoundTwice, "the app has \{icons.length()} status items")
  }
}

///|
/// Whether the menu of `parent` is open.
pub fn Screen::is_open(self : Screen, parent : Entry) -> Bool {
  self.entries.iter().any(entry => entry.under == Some(parent.index))
}

///|
/// A title as it is compared: three dots are the one sign menus use.
fn title(text : String) -> String {
  text.trim().to_owned().replace_all(old="...", new="…")
}

///|
/// The item `name` of the open menu of `parent`.
pub fn Screen::item(self : Screen, parent : Entry, name : String) -> FoundEntry {
  let items = self.entries
    .iter()
    .filter(entry => entry.under == Some(parent.index))
    .collect()
  let found = items.filter(entry => {
    entry.names.iter().any(other => title(other) == title(name))
  })
  match found {
    [item] =>
      if item.enabled {
        Entry(item)
      } else {
        NoEntry(Disabled, "the menu item \"\{name}\" is disabled")
      }
    [] => {
      let there = items
        .filter_map(item => item.names.get(0))
        .map(name => "\"\{name}\"")
        .join(", ")
      NoEntry(NotFound, "no menu item \"\{name}\"; there are \{there}")
    }
    _ => NoEntry(FoundTwice, "\{found.length()} menu items are \"\{name}\"")
  }
}

///|
/// What was read of one check: whether it is so, what was there instead, and
/// whether the thing it asks about was there at all.
#derive(Eq, Debug)
pub(all) struct Seen {
  so : Bool
  seen : String
  there : Bool
  /// It rests on a control being disabled, which it may be only because the
  /// app is behind another.
  greyed : Bool
  /// It is not so, and what is wanted is there written otherwise: with other
  /// spaces or capitals, or where no text shows it.
  close : Bool
}

///|
fn Seen::new(
  so : Bool,
  seen : String,
  there~ : Bool = true,
  greyed~ : Bool = false,
  close~ : Bool = false,
) -> Seen {
  { so, seen, there, greyed, close, }
}

///|
/// The app's status as it was read: `Unread` with the reason when the
/// project's command failed or answered no JSON.
pub(all) enum Status {
  /// JSON, as text.
  Read(String)
  Unread(String)
}

///|
/// A value as a flow writes it: a switch's `1` and `0` are also `on` and
/// `off`.
fn same(control : Control, value : String, wanted : String) -> Bool {
  value == wanted ||
  (
    control.role
    is ("AXCheckBox" | "AXSwitch" | "AXRadioButton" | "AXDisclosureTriangle") &&
    ((value == "1" && wanted == "on") || (value == "0" && wanted == "off"))
  )
}

///|
/// Whether one whole text is `wanted`, or fits it where it starts or ends
/// with `…`.
fn fits(text : String, wanted : String) -> Bool {
  let open = wanted.has_prefix("…")
  let close = wanted.has_suffix("…")
  let core = wanted.trim(chars="…")
  // A text of the app that itself ends in `…`, as `Save As…` does.
  text == wanted ||
  (open && close && text.contains(core)) ||
  (open && !close && text.has_suffix(core)) ||
  (close && !open && text.has_prefix(core))
}

///|
/// The field of a status at a dotted path: a list's items by their index
/// from 0.
fn at(status : Json, path : String) -> Json? {
  let mut json = status
  for part in path.split(".") {
    json = match json {
      Object(object) =>
        match object.get(part.to_owned()) {
          Some(json) => json
          None => return None
        }
      Array(items) => {
        let mut index : Int32 = 0
        guard part.length() > 0 && part.length() <= 6 else { return None }
        for c in part {
          guard c is ('0'..<='9') else { return None }
          index = index * 10 + (c.to_int() - '0'.to_int())
        }
        match items.get(index) {
          Some(json) => json
          None => return None
        }
      }
      _ => return None
    }
  }
  Some(json)
}

///|
/// Whether `check` is so of what the app shows and says. `status` is asked
/// for a `status` check alone.
///
/// `see` wants one whole text, since "Not connected" holds "connected";
/// `gone` wants it in no text at all, and is never so of windows read only
/// in part.
pub fn Check::judge(self : Check, screen : Screen, status : Status) -> Seen {
  match self {
    Value(name, wanted) =>
      match screen.locate(name, ToRead) {
        NotOne(_, why) => Seen::new(false, why, there=false)
        One({ secure: true, .. }) =>
          Seen::new(false, "\"\{name}\" hides its value, which is not read")
        One(control) => {
          // An empty field may say nothing of its value; what is no field
          // and says nothing has none, which is not an empty one.
          let value = match control.value {
            Some(value) => value
            None if Need::ToSet.fits(control) || Need::ToType.fits(control) =>
              ""
            None =>
              return Seen::new(
                false,
                "\"\{name}\" has no value to read",
                there=false,
              )
          }
          let so = same(control, value, wanted)
          Seen::new(
            so,
            "\"\{name}\" is \"\{value}\"",
            close=!so && alike(value, wanted),
          )
        }
      }
    See(wanted) => {
      // Whether it is there is the question itself, so it is never lacking.
      let texts = screen.texts()
      if texts.search_by(text => fits(text, wanted)) is Some(i) {
        return Seen::new(true, "\"\{texts[i]}\" is shown")
      }
      let core = wanted.trim(chars="…").to_owned()
      let like = nearest(texts, core, "the windows show no text")
      let holder = screen.controls
        .iter()
        .find_first(control => {
          control.held && control.value is Some(value) && alike(value, core)
        })
      let holder = match holder {
        Some({ id, value: Some(value), .. }) =>
          "; no text shows it, but the control \"\{id}\" holds it: `value \"\{id}\" \"\{value}\"`"
        _ => ""
      }
      Seen::new(
        false,
        "no text is \"\{wanted}\"; \{like}\{holder}",
        close=holder != "" || texts.any(text => alike(text, core)),
      )
    }
    Gone(text) => {
      // A value no window shows is still there: more is asked of `gone`.
      let texts = screen.texts()
      for control in screen.controls {
        if control.held && control.value is Some(value) {
          texts.push(value)
        }
      }
      match texts.search_by(shown => shown.contains(text)) {
        Some(i) => Seen::new(false, "\"\{texts[i]}\" is still shown")
        None if screen.whole => Seen::new(true, "\"\{text}\" is not shown")
        None =>
          Seen::new(
            false,
            "the windows were read only in part, so nothing is known to be gone",
            there=false,
          )
      }
    }
    Usable(name) =>
      match screen.find(name, ToUse) {
        One(_) => Seen::new(true, "\"\{name}\" can be used")
        NotOne(why, seen) =>
          Seen::new(
            false,
            seen,
            there=why is (Disabled | Covered),
            greyed=why is Disabled,
          )
      }
    Unusable(name) =>
      match screen.locate(name, ToUse) {
        One(control) =>
          if control.enabled {
            Seen::new(false, "\"\{name}\" is not disabled")
          } else {
            Seen::new(true, "\"\{name}\" is disabled", greyed=true)
          }
        NotOne(_, seen) => Seen::new(false, seen, there=false)
      }
    Status(path, wanted) =>
      match status {
        Unread(why) => Seen::new(false, why, there=false)
        Read(json) => {
          let status = parsed(json)
          match at(status, path) {
            None => {
              let like = nearest(fields(status), path, "it has no field")
              Seen::new(
                false,
                "the status has no `\{path}`; \{like}",
                there=false,
              )
            }
            Some(value) => {
              let value = match value {
                String(text) => text
                other => other.stringify()
              }
              let so = value == wanted
              Seen::new(
                so,
                "`\{path}` is `\{value}`",
                close=!so && alike(value, wanted),
              )
            }
          }
        }
      }
  }
}

///|
/// The paths of a status's fields, as a flow writes them.
fn fields(status : Json) -> Array[String] {
  let out : Array[String] = []
  fn walk(json : Json, above : String) -> Unit {
    let go = (name : String, json : Json) => {
      if out.length() < 500 {
        let path = if above == "" { name } else { "\{above}.\{name}" }
        if json is (Object(_) | Array(_)) {
          walk(json, path)
        } else {
          out.push(path)
        }
      }
    }
    match json {
      Object(object) =>
        for name, json in object {
          go(name, json)
        }
      Array(items) =>
        for i, json in items {
          go(i.to_string(), json)
        }
      _ => ()
    }
  }

  walk(status, "")
  out
}

///|
/// Whether two checks want one and the same thing of the app's two accounts
/// of itself, its status and its window: when one is so and the other is not,
/// the app contradicts itself.
pub fn Check::same_of_other(self : Check, other : Check) -> Bool {
  let claim = (check : Check) => {
    match check {
      Value(_, wanted) | See(wanted) | Status(_, wanted) =>
        compact(wanted.trim(chars="…").to_owned())
      Gone(_) | Usable(_) | Unusable(_) => ""
    }
  }
  (self is Status(_, _)) != (other is Status(_, _)) &&
  claim(self) != "" &&
  claim(self) == claim(other)
}

///|
/// Who is likelier at fault for a failure: `Unknown` where nothing speaks
/// for either.
#derive(Eq, Debug)
pub(all) enum Cause {
  Script
  App
  Unknown
}

///|
/// The name of a cause, as answers write it.
pub fn Cause::code(self : Cause) -> String {
  match self {
    Script => "script"
    App => "app"
    Unknown => "unknown"
  }
}

///|
/// What is known of a failure when its cause is judged.
#derive(Eq, Debug)
pub(all) struct Known {
  failure : Failure
  /// It is the first step: nothing says yet where the app was.
  first : Bool
  /// The thing a failed check asks about was there.
  there : Bool
  /// What was wanted is there, written otherwise.
  close : Bool
  /// The app showed something else after the act than before it.
  moved : Bool
  /// What must be true was so when it was read again after the evidence.
  late : Bool
  /// The very same flow passed before, and on which build, in words.
  passed : String?
  /// The app's status and its window say different things of what was
  /// wanted.
  contradicts : Bool
}

///|
/// The likelier cause, and why. It is the script until something speaks for
/// the app: most first failures are the script's, and a wrong word sends
/// people to mend the wrong thing.
pub fn Known::cause(self : Known) -> (Cause, String) {
  match self.failure {
    NoStatus =>
      return (
        Script,
        "the project's status command failed: try it by hand before the app is blamed",
      )
    NotSecure => return (Script, "the name is not a password field's")
    OutOfReach =>
      return (
        Unknown,
        "the driver has no way to it as the app is now, which says nothing of the app",
      )
    Refused =>
      return (
        Unknown,
        "the driver did not carry the act out, which says nothing of the app",
      )
    NotRunning if self.first =>
      return (
        Script,
        "the app was not running when the flow began: open it first",
      )
    _ => ()
  }
  if self.contradicts && !self.close {
    return (
      App,
      "the app contradicts itself: of its status and its window, one says it and the other does not",
    )
  }
  if self.passed is Some(build) {
    return if self.first {
      (
        Unknown,
        "this very flow passed before, \{build}, but it is the first step: the app was perhaps not where the flow begins",
      )
    } else {
      (App, "this very flow passed before, \{build}")
    }
  }
  match self.failure {
    NotRunning =>
      (
        Unknown,
        "the app ended while the flow was played: it crashed, or a step of the flow ended it",
      )
    NotFound =>
      (
        Script,
        "a control of that name is not in the app's windows: it has another name, or another view is shown",
      )
    WrongKind =>
      (
        Script,
        "the name is that of another kind of control than the act is for",
      )
    FoundTwice => (Script, "the name is not one control's: use its identifier")
    Covered => (Script, "the flow answers no dialog here")
    Disabled =>
      (
        Script,
        "it is there and disabled, also with the app in front: the app may want something else first",
      )
    _ =>
      if self.late {
        (
          Unknown,
          "it became so after its time was up: the app is slow, or the limit too short",
        )
      } else if self.close {
        (
          Script,
          "it is there, written otherwise: `seen` has it as the app writes it",
        )
      } else if !self.there {
        (Script, "what the check names is not there to be read")
      } else if !self.moved {
        (
          Script,
          "nothing the app shows changed after the act: it may never have arrived",
        )
      } else {
        (
          Script,
          "this flow never passed here before, so nothing shows yet that what it wants is right",
        )
      }
  }
}
