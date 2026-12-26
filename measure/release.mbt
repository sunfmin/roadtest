///|
/// The small part of the host's record that belongs in a release.
/// No process, path, status text, run or device name goes with it.
#derive(Eq, Debug)
pub(all) struct Figures {
  conditions : Conditions
  values : FixedArray[Figure]
}

///|
pub impl ToJson for Direction with fn to_json(self) {
  match self {
    Lower => "lower"
    Higher => "higher"
  }
}

///|
pub impl ToJson for BareLine with fn to_json(self) {
  match self {
    Local => { "kind": "local" }
    Missing => Json::null()
    Measured(line) =>
      {
        "kind": Json(line.kind),
        "p50_us": Json(line.p50_us),
        "p95_us": Json(line.p95_us),
        "kib_s": Json(line.kib_s),
        "elapsed_ms": Json(line.elapsed_ms),
      }
  }
}

///|
/// One random key per registration, in the order of the two roles.
fn keys(devices : String) -> Bool {
  (devices.length() == 32 || devices.length() == 64) &&
  devices.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
}

///|
/// Whether an observer can have changed any of them.
pub fn Figures::observed(self : Figures) -> Bool {
  self.values.iter().any(f => f.observed)
}

///|
/// The margin is not stored. Both releases use the same rule at
/// comparison time, derived only from the count and spread.
pub fn Figures::release(self : Figures) -> Json {
  guard keys(self.conditions.devices) else { return Json::null() }
  let values : Map[String, Json] = Map([])
  for f in self.values {
    values[f.name] = {
      "unit": Json(f.unit),
      "better": Json(f.better),
      "count": Json(f.repeats.count),
      "median": Json(f.repeats.median),
      "spread": Json(f.repeats.spread),
      "observed": Json(f.observed),
    }
  }
  {
    "devices": Json(self.conditions.devices),
    "line": Json(self.conditions.line),
    "observed": Json(self.observed()),
    "values": Json(values),
  }
}

///|
fn unsigned(fields : Map[String, Json], key : String) -> Int32? {
  guard fields.get(key) is Some(value) else { return None }
  let n : Int32 = @json.from_json(value) catch { _ => return None }
  if n >= 0 {
    Some(n)
  } else {
    None
  }
}

///|
/// The mark at `key`, `other` when it is left out, none when it is no mark.
fn flag(fields : Map[String, Json], key : String, other : Bool) -> Bool? {
  match fields.get(key) {
    None => Some(other)
    Some(True) => Some(true)
    Some(False) => Some(false)
    Some(_) => None
  }
}

///|
fn line_read(json : Json) -> BareLine {
  guard json is Object(line) && line.get("kind") is Some(String(kind)) else {
    return Missing
  }
  if kind == "local" {
    return Local
  }
  guard unsigned(line, "p50_us") is Some(p50_us) &&
    unsigned(line, "p95_us") is Some(p95_us) &&
    unsigned(line, "kib_s") is Some(kib_s) &&
    unsigned(line, "elapsed_ms") is Some(elapsed_ms) else {
    return Missing
  }
  bare_line(kind~, p50_us~, p95_us~, kib_s~, elapsed_ms~)
}

///|
/// Read back a release's figures. Invalid readings cannot become a
/// comparable value, and only the original counts can give a margin.
pub fn Figures::read(json : Json) -> Figures? {
  guard json is Object(record) &&
    record.get("devices") is Some(String(devices)) &&
    keys(devices) &&
    record.get("line") is Some(line) &&
    record.get("values") is Some(Object(fields)) else {
    return None
  }
  // A release that does not say it of each figure says it of all of them.
  guard flag(record, "observed", false) is Some(all) else { return None }
  let values : Array[Figure] = []
  for name, value in fields {
    guard value is Object(f) &&
      name != "" &&
      f.get("unit") is Some(String(unit)) &&
      unit != "" &&
      f.get("better") is Some(String(direction)) &&
      unsigned(f, "count") is Some(count) &&
      count >= 1 &&
      count <= 20 &&
      unsigned(f, "median") is Some(median) &&
      unsigned(f, "spread") is Some(spread) &&
      (count > 1 || spread == 0) &&
      flag(f, "observed", all) is Some(observed) else {
      return None
    }
    let better = match direction {
      "lower" => Lower
      "higher" => Higher
      _ => return None
    }
    values.push({
      name,
      unit,
      better,
      repeats: { count, median, spread, },
      observed,
    })
  }
  let line = line_read(line)
  if line is Local && devices.length() != 32 {
    return None
  }
  Some({
    conditions: { devices, line, },
    values: FixedArray::from_array(values),
  })
}
