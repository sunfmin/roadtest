///|
/// A problem as it was seen: all another agent needs to see it again, and to
/// know when it is fixed. Only [Record::read] makes one, so none lacks a
/// part.
#derive(Eq, Debug)
pub struct Record {
  /// What is wrong, in one line.
  title : String
  /// It stops a release.
  grave : Bool
  /// The case it was seen in.
  case_id : String
  /// The device it was seen on.
  device : String
  /// The version of the app it was seen in.
  version : String
  /// How things were before: the app, the device, the network.
  situation : String
  /// What to do to see it again, one step each.
  steps : FixedArray[String]
  /// What was seen.
  seen : String
  /// What should be seen.
  expected : String
  /// The pictures and the status taken as it was seen, by their paths.
  evidence : FixedArray[String]
  /// What must be true for it to be fixed.
  fixed_means : String
}

///|
/// The fields of a record, each with what to write in it, in the order they
/// are asked for and printed.
pub let fields : Array[(String, String)] = [
  ("title", "what is wrong, in one line"),
  ("grave", "`true` when it stops a release, else `false`"),
  ("case", "the case it was seen in, by its id"),
  ("device", "the device it was seen on"),
  ("version", "the version of the app it was seen in"),
  ("situation", "how the app, the device and the network were before"),
  ("steps", "a list: what to do to see it again, one step each"),
  ("seen", "what was seen"),
  ("expected", "what should be seen"),
  ("evidence", "a list: the paths `roadtest evidence take` answered"),
  ("fixed_means", "what must be true for it to be fixed"),
]

///|
/// The record `json` holds, or every fault in it at once: a field that is
/// not there, is blank or is of another kind, each with what to write, and
/// a field no record has.
pub fn Record::read(json : Json) -> Result[Record, Array[String]] {
  guard json is Object(object) else {
    return Err(["a finding is one JSON object"])
  }
  let faults = []
  let text = name => {
    match object.get(name) {
      Some(String(text)) if !blank(text) => return text.trim().to_owned()
      _ => faults.push(wanted(name))
    }
    ""
  }
  let texts = name => {
    let read = []
    if object.get(name) is Some(Array(items)) {
      for item in items {
        if item is String(text) && !blank(text) {
          read.push(text.trim().to_owned())
        } else {
          read.clear()
          break
        }
      }
    }
    if read.is_empty() {
      faults.push(wanted(name))
    }
    FixedArray::from_array(read)
  }
  let title = text("title")
  let grave = match object.get("grave") {
    Some(True) => true
    Some(False) => false
    _ => {
      faults.push(wanted("grave"))
      false
    }
  }
  let record = {
    title,
    grave,
    case_id: text("case"),
    device: text("device"),
    version: text("version"),
    situation: text("situation"),
    steps: texts("steps"),
    seen: text("seen"),
    expected: text("expected"),
    evidence: texts("evidence"),
    fixed_means: text("fixed_means"),
  }
  for name, _ in object {
    if !fields.iter().any(field => field.0 == name) {
      faults.push("a finding has no field `\{name}`")
    }
  }
  if faults.is_empty() {
    Ok(record)
  } else {
    Err(faults)
  }
}

///|
/// What the field `name` wants.
fn wanted(name : String) -> String {
  let what = fields
    .iter()
    .find_first(field => field.0 == name)
    .map_or("", field => field.1)
  "`\{name}` is missing: \{what}"
}

///|
/// The object [Record::read] reads.
pub impl ToJson for Record with fn to_json(self) {
  {
    "title": ToJson::to_json(self.title),
    "grave": ToJson::to_json(self.grave),
    "case": ToJson::to_json(self.case_id),
    "device": ToJson::to_json(self.device),
    "version": ToJson::to_json(self.version),
    "situation": ToJson::to_json(self.situation),
    "steps": ToJson::to_json(self.steps),
    "seen": ToJson::to_json(self.seen),
    "expected": ToJson::to_json(self.expected),
    "evidence": ToJson::to_json(self.evidence),
    "fixed_means": ToJson::to_json(self.fixed_means),
  }
}

///|
fn blank(text : String) -> Bool {
  text.trim().is_empty()
}
