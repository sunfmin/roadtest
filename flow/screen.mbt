///|
/// One thing of a window: a control that takes an act, or a text that is
/// only read (`token` is then empty).
#derive(Eq, Debug)
pub(all) struct Control {
  /// What the driver acts on it by, good for this one reading.
  token : String
  /// The window it is in.
  window : Int32
  role : String
  /// What it is, in the words a person has for it.
  kind : String
  /// Its identifier, empty when it has none.
  id : String
  /// Every name it goes by: its label, its title, its description.
  names : FixedArray[String]
  value : String?
  /// The value was read from its identifier: no window shows it as a text.
  held : Bool
  enabled : Bool
  /// It says it can be pressed.
  presses : Bool
  /// It hides what is typed into it.
  secure : Bool
  /// The name of the unanswered dialog that lies over it.
  under : String?
}

///|
/// The app's icon at the right of the menu bar, or an item of its open menu.
#derive(Eq, Debug)
pub(all) struct Entry {
  token : String
  window : Int32
  /// Its place in the reading, and that of the entry its menu hangs from.
  index : Int32
  under : Int32?
  names : FixedArray[String]
  enabled : Bool
}

///|
/// What the app shows: the controls and texts of all its windows, its menu
/// bar left out, since that names every menu whatever the windows show.
#derive(Eq, Debug)
pub(all) struct Screen {
  controls : FixedArray[Control]
  /// The windows it was read from.
  windows : FixedArray[Int32]
  /// The app's status items and what is open of their menus. They are no
  /// controls of a window: the driver sends to them another way.
  entries : FixedArray[Entry]
  /// The dialog that waits for an answer, when there is one.
  dialog : String?
  /// Every window was read to its end: only then is a thing not there gone.
  whole : Bool
}

///|
/// One window as the driver answered it: `modal` when it lies over all the
/// app's others until it is answered.
pub(all) struct Reading {
  window : Int32
  modal : Bool
  /// The answer, JSON as text: `moon prove` cannot read a `Json` in a field.
  json : String
}

///|
/// A field that is a string and not empty.
fn text(object : Map[String, Json], key : String) -> String? {
  match object.get(key) {
    Some(String(text)) if text != "" => Some(text)
    _ => None
  }
}

///|
/// A field that is a whole number.
fn whole(object : Map[String, Json], key : String) -> Int32? {
  match object.get(key) {
    Some(Number(number, ..)) => Some(number.to_int())
    _ => None
  }
}

///|
/// The objects of a list, what is no object left out.
fn objects(
  object : Map[String, Json],
  key : String,
) -> Array[Map[String, Json]] {
  match object.get(key) {
    Some(Array(all)) =>
      all.filter_map(json => {
        if json is Object(object) {
          Some(object)
        } else {
          None
        }
      })
    _ => []
  }
}

///|
/// The identifier and the value of a control whose app writes its value into
/// its identifier, as `Display;value:7+`. The value is all that follows, so
/// that none is taken for another.
fn in_identifier(raw : String) -> (String, String)? {
  guard raw.find(";value:") is Some(at) && at > 0 else { return None }
  let id = raw[:at].to_owned()
  guard !id.contains(";") else { return None }
  Some((id, raw[at + ";value:".length():].to_owned()))
}

///|
/// Every name an element goes by, each once.
fn names_of(element : Map[String, Json]) -> FixedArray[String] {
  let names : Array[String] = []
  for key in ["label", "title", "description"] {
    if text(element, key) is Some(name) && !names.contains(name) {
      names.push(name)
    }
  }
  FixedArray::from_array(names)
}

///|
/// What a control is, in words. A role without one is told as the system
/// writes it, `AX` left out.
fn kind_of(role : String, subrole : String, secure : Bool) -> String {
  if secure {
    return "password field"
  }
  match (role, subrole) {
    (_, "AXSearchField") => "search field"
    ("AXTextField", _) => "text field"
    ("AXTextArea", _) => "text area"
    ("AXComboBox", _) => "combo box"
    ("AXButton", _) => "button"
    ("AXPopUpButton", _) => "pop-up list"
    ("AXMenuButton", _) => "menu button"
    ("AXCheckBox", _) => "checkbox"
    ("AXSwitch", _) => "switch"
    ("AXRadioButton", _) => "radio button"
    ("AXRadioGroup", _) => "radio group"
    ("AXSlider", _) => "slider"
    ("AXLink", _) => "link"
    ("AXStaticText" | "AXHeading", _) => "text"
    ("AXImage", _) => "picture"
    _ => role.strip_prefix("AX").map(rest => rest.to_owned()).unwrap_or(role)
  }
}

///|
/// The name of its kind, for a control that has none of its own: no
/// identifier, and no label but the value it holds, which changes. Only what
/// a person puts a value into is called so.
fn Control::by_kind(self : Control) -> String? {
  let own = self.id != "" ||
    self.names.iter().any(name => self.value != Some(name))
  let holds = self.secure ||
    self.role
    is ("AXTextField"
    | "AXTextArea"
    | "AXComboBox"
    | "AXPopUpButton"
    | "AXSlider")
  if !own && holds {
    Some(self.kind)
  } else {
    None
  }
}

///|
/// What the app shows, from the driver's reading of each of its windows.
///
/// The driver lists a sheet twice, inside its window and as a window of its
/// own: the second is left out, or each of its controls would be found twice.
///
/// An answer that is no JSON counts as a window that could not be read.
pub fn Screen::read(readings : Array[Reading]) -> Screen {
  let controls : Array[Control] = []
  let windows : Array[Int32] = []
  let entries : Array[Entry] = []
  let mut dialog : String? = None
  let mut complete = true
  let modal = readings.search_by(reading => reading.modal)
  let modal_name = match modal {
    Some(i) =>
      match parsed(readings[i].json) {
        Object(object) =>
          Some(text(object, "window_title").unwrap_or("a dialog"))
        _ => Some("a dialog")
      }
    None => None
  }
  for i, reading in readings {
    guard parsed(reading.json) is Object(object) &&
      object.get("elements") is Some(_) else {
      complete = false
      continue
    }
    let elements = objects(object, "elements")
    if elements.get(0) is Some(root) && text(root, "role") is Some("AXSheet") {
      continue
    }
    windows.push(reading.window)
    if !(object.get("truncated") is Some(False)) {
      complete = false
    }
    let by_index : Map[Int32, Map[String, Json]] = Map([])
    for element in elements {
      if whole(element, "element_index") is Some(index) {
        by_index[index] = element
      }
    }
    // The element's own index, then each one's above it, to the window.
    let above = (element : Map[String, Json]) => {
      let path : Array[Int32] = []
      let mut at = match whole(element, "element_index") {
        Some(index) => Some(index)
        None => whole(element, "parent_index")
      }
      while at is Some(index) && !path.contains(index) {
        path.push(index)
        at = match by_index.get(index) {
          Some(parent) => whole(parent, "parent_index")
          None => None
        }
      }
      path
    }
    let sheets : Array[(Int32, Int32?, String)] = []
    for element in elements {
      if text(element, "role") is Some("AXSheet") &&
        whole(element, "element_index") is Some(index) {
        sheets.push(
          (
            index,
            whole(element, "parent_index"),
            text(element, "label").unwrap_or("a sheet"),
          ),
        )
      }
    }
    if sheets.last() is Some((_, _, name)) {
      dialog = Some(name)
    }
    // Every window's reading has them again: one is enough.
    let first = entries.length() == 0
    let mine = modal is Some(m) && m == i
    let add = (element : Map[String, Json], acts : Bool) => {
      let role = text(element, "role").unwrap_or("")
      let path = above(element)
      if path
        .iter()
        .any(index => {
          by_index.get(index) is Some(parent) &&
          text(parent, "role") is Some("AXMenuBar")
        }) {
        return
      }
      let extra = path
        .iter()
        .any(index => {
          by_index.get(index) is Some(parent) &&
          text(parent, "subrole") is Some("AXMenuExtra")
        })
      if extra {
        if first &&
          role is ("AXMenuBarItem" | "AXMenuItem") &&
          whole(element, "element_index") is Some(index) {
          entries.push({
            token: text(element, "element_token").unwrap_or(""),
            window: reading.window,
            index,
            // Past the menu between them.
            under: path
            .iter()
            .find_first(above => {
              above != index &&
              by_index.get(above) is Some(parent) &&
              text(parent, "role") is Some("AXMenuBarItem" | "AXMenuItem")
            }),
            names: names_of(element),
            enabled: !(element.get("enabled") is Some(False)),
          })
        }
        return
      }
      let mut under = if mine { None } else { modal_name }
      for sheet in sheets {
        let (index, host, name) = sheet
        let over = match host {
          Some(host) => path.contains(host)
          None => true
        }
        if over && !path.contains(index) {
          under = Some(name)
        }
      }
      let secure = role == "AXSecureTextField" ||
        text(element, "subrole") is Some("AXSecureTextField")
      let raw = text(element, "automation_id").unwrap_or("")
      let value : String? = if secure {
        None
      } else {
        match element.get("value") {
          Some(String(value)) => Some(value)
          Some(Number(_) as number) => Some(number.stringify())
          Some(True) => Some("1")
          Some(False) => Some("0")
          _ => None
        }
      }
      let (id, value, held) = match in_identifier(raw) {
        Some((id, inner)) if value is None && !secure => (id, Some(inner), true)
        _ => (raw, value, false)
      }
      controls.push({
        token: if acts {
          text(element, "element_token").unwrap_or("")
        } else {
          ""
        },
        window: reading.window,
        role,
        kind: kind_of(role, text(element, "subrole").unwrap_or(""), secure),
        id,
        names: names_of(element),
        value,
        held,
        enabled: !(element.get("enabled") is Some(False)),
        presses: match element.get("actions") {
          Some(Array(actions)) =>
            actions.any(action => {
              action is String("AXPress" | "AXPick" | "AXOpen")
            })
          _ => false
        },
        secure,
        under,
      })
    }
    for element in elements {
      add(element, true)
    }
    for element in objects(object, "observations") {
      add(element, false)
    }
  }
  if modal_name is Some(name) {
    dialog = Some(name)
  }
  {
    controls: FixedArray::from_array(controls),
    windows: FixedArray::from_array(windows),
    entries: FixedArray::from_array(entries),
    dialog,
    whole: complete,
  }
}

///|
/// Whether a picture of the app may be taken: never while a window has a
/// field that hides what is typed into it.
pub fn Screen::may_be_pictured(self : Screen) -> Bool {
  !self.controls.iter().any(control => control.secure)
}

///|
/// Every text the windows show, each once, in their order.
pub fn Screen::texts(self : Screen) -> Array[String] {
  let out : Array[String] = []
  for control in self.controls {
    for name in control.names {
      if !out.contains(name) {
        out.push(name)
      }
    }
    if control.value is Some(value) &&
      value != "" &&
      !control.held &&
      !out.contains(value) {
      out.push(value)
    }
  }
  out
}

///|
/// A control as a flow can use it.
#derive(Eq, Debug)
pub(all) struct Usable {
  /// Its identifier or, when it has none, its label; its kind when it has
  /// neither.
  name : String
  kind : String
  /// The acts it takes, as a flow writes them; none for what is only read.
  acts : FixedArray[String]
}

///|
/// What a flow calls each control, what it is and what it takes, each once,
/// in their order.
pub fn Screen::usables(self : Screen) -> Array[Usable] {
  let out : Array[Usable] = []
  for control in self.controls {
    if control.token == "" || control.role is ("AXWindow" | "AXSheet") {
      continue
    }
    let name = if control.id != "" {
      control.id
    } else {
      control.by_kind().unwrap_or(control.names.get(0).unwrap_or(""))
    }
    let one = { name, kind: control.kind, acts: acts_of(control), }
    if name != "" && !out.contains(one) {
      out.push(one)
    }
  }
  out
}

///|
/// A JSON text as JSON, `null` when it is none.
fn parsed(text : String) -> Json {
  @json.parse(text) catch {
    _ => Json::null()
  }
}

///|
/// Whether two readings show something else: the driver's tokens, new at
/// each reading, are no difference.
pub fn Screen::differs(self : Screen, other : Screen) -> Bool {
  if self.controls.length() != other.controls.length() ||
    self.windows != other.windows ||
    self.dialog != other.dialog {
    return true
  }
  for i in 0..<self.controls.length() {
    if { ..self.controls[i], token: "", } != { ..other.controls[i], token: "", } {
      return true
    }
  }
  false
}
