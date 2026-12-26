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
    ToType =>
      control.secure ||
      role is ("AXTextField" | "AXTextArea" | "AXComboBox" | "AXWebArea")
    ToRead => control.value is Some(_)
    ToUse => control.presses || control.value is Some(_)
  }
}

///|
/// The controls `name` is, by the first way that finds any: the identifier,
/// a whole name, then a name up to its first comma, as an app that joins a
/// label and its value writes it.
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
  all.filter(control => {
    control.names
    .iter()
    .any(full => {
      match full.find(",") {
        Some(comma) => full[:comma].trim() == name
        None => false
      }
    })
  })
}

///|
/// Names like `name`, to help whoever wrote it.
fn near(screen : Screen, name : String) -> Array[String] {
  let low = name.to_lower()
  let out : Array[String] = []
  for control in screen.controls {
    if control.token != "" {
      for full in [control.id, ..control.names] {
        let other = full.to_lower()
        if full != "" &&
          out.length() < 3 &&
          !out.contains(full) &&
          (other.contains(low) || low.contains(other)) {
          out.push(full)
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
    let like = near(self, name)
    let like = if like.length() == 0 {
      ""
    } else {
      "; near it: \{like.map(name => "\"\{name}\"").join(", ")}"
    }
    let dialog = match self.dialog {
      Some(dialog) => "; the dialog \"\{dialog}\" is open"
      None => ""
    }
    return NotOne(NotFound, "no control \"\{name}\"\{like}\{dialog}")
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
      } else if !control.enabled {
        NotOne(Disabled, "\"\{name}\" is disabled")
      } else {
        One(control)
      }
    none => none
  }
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
        One(control) =>
          if control.secure {
            {
              so: false,
              seen: "\"\{name}\" hides its value, which is not read",
              there: true,
              greyed: false,
            }
          } else {
            let value = control.value.unwrap_or("")
            {
              so: same(control, value, wanted),
              seen: "\"\{name}\" is \"\{value}\"",
              there: true,
              greyed: false,
            }
          }
        NotOne(_, why) => { so: false, seen: why, there: false, greyed: false, }
      }
    See(wanted) => {
      // Whether it is there is the question itself, so it is never lacking.
      let texts = screen.texts()
      match texts.search_by(text => fits(text, wanted)) {
        Some(i) =>
          {
            so: true,
            seen: "\"\{texts[i]}\" is shown",
            there: true,
            greyed: false,
          }
        None => {
          let core = wanted.trim(chars="…").to_lower()
          let like = texts.filter(text => text.to_lower().contains(core))
          if like.length() > 0 {
            {
              so: false,
              seen: "no text is \"\{wanted}\"; there is \"\{like[0]}\"",
              there: true,
              greyed: false,
            }
          } else {
            {
              so: false,
              seen: "no text is \"\{wanted}\"",
              there: true,
              greyed: false,
            }
          }
        }
      }
    }
    Gone(text) => {
      let texts = screen.texts()
      match texts.search_by(shown => shown.contains(text)) {
        Some(i) =>
          {
            so: false,
            seen: "\"\{texts[i]}\" is still shown",
            there: true,
            greyed: false,
          }
        None =>
          if screen.whole {
            {
              so: true,
              seen: "\"\{text}\" is not shown",
              there: true,
              greyed: false,
            }
          } else {
            {
              so: false,
              seen: "the windows were read only in part, so nothing is known to be gone",
              there: false,
              greyed: false,
            }
          }
      }
    }
    Usable(name) =>
      match screen.find(name, ToUse) {
        One(_) =>
          {
            so: true,
            seen: "\"\{name}\" can be used",
            there: true,
            greyed: false,
          }
        NotOne(why, seen) =>
          {
            so: false,
            seen,
            there: why is (Disabled | Covered),
            greyed: why is Disabled,
          }
      }
    Unusable(name) =>
      match screen.locate(name, ToUse) {
        One(control) =>
          if control.enabled {
            {
              so: false,
              seen: "\"\{name}\" is not disabled",
              there: true,
              greyed: false,
            }
          } else {
            {
              so: true,
              seen: "\"\{name}\" is disabled",
              there: true,
              greyed: true,
            }
          }
        NotOne(_, seen) => { so: false, seen, there: false, greyed: false, }
      }
    Status(path, wanted) =>
      match status {
        Unread(why) => { so: false, seen: why, there: false, greyed: false, }
        Read(json) =>
          match at(parsed(json), path) {
            None =>
              {
                so: false,
                seen: "the status has no `\{path}`",
                there: false,
                greyed: false,
              }
            Some(value) => {
              let value = match value {
                String(text) => text
                other => other.stringify()
              }
              {
                so: value == wanted,
                seen: "`\{path}` is `\{value}`",
                there: true,
                greyed: false,
              }
            }
          }
      }
  }
}

///|
/// Who is likelier at fault for a failure.
#derive(Eq, Debug)
pub(all) enum Cause {
  Script
  App
}

///|
/// The name of a cause, as answers write it.
pub fn Cause::code(self : Cause) -> String {
  match self {
    Script => "script"
    App => "app"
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
  /// The app showed something else after the act than before it.
  moved : Bool
  /// What must be true was so when it was read again after the evidence.
  late : Bool
}

///|
/// The likelier cause, and why. The script is doubted first: the app is
/// named only where what was read points at it.
pub fn Known::cause(self : Known) -> (Cause, String) {
  match self.failure {
    NotRunning =>
      (App, "the app was not running: it ended, or was never opened")
    NoStatus =>
      (
        Script,
        "the project's status command failed: try it by hand before the app is blamed",
      )
    NotFound =>
      (
        Script,
        "a control of that name is not in the app's windows: it was renamed, or another view is shown",
      )
    FoundTwice => (Script, "the name is not one control's: use its identifier")
    Covered =>
      (
        Script,
        "the flow answers no dialog here: if none should have come, the app is at fault",
      )
    OutOfReach =>
      (
        Script,
        "the driver has no way to it as the app is now, which says nothing of the app",
      )
    NotSecure => (Script, "the name is not a password field's")
    Refused => (Script, "the driver sent nothing to the app")
    Disabled =>
      if self.first {
        (
          Script,
          "it is the first step: the app was perhaps not where the flow begins",
        )
      } else {
        (
          App,
          "every step before it passed by its result, and it is still disabled with the app in front",
        )
      }
    NotSo =>
      if self.late {
        (
          App,
          "it became so after its time was up: the app is slow, or the limit too short",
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
          App,
          "the act arrived, and what the app then shows is not what must be true",
        )
      }
  }
}
