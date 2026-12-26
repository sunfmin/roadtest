///|
/// A number in the app's status. A counter is read at both ends of
/// the same window as CPU, and its increase is given per second.
#derive(Eq, Debug)
pub struct StatusFigure {
  name : String
  path : String
  unit : String
  better : String
  on : Side
  per_second : Bool
}

///|
pub impl ToJson for StatusFigure with fn to_json(self) {
  {
    "name": Json(self.name),
    "path": Json(self.path),
    "unit": Json(self.unit),
    "better": Json(self.better),
    "on": Json(self.on),
    "per_second": Json(self.per_second),
  }
}

///|
fn Reader::limit(self : Reader, key : String) -> Int32? {
  guard self.take(key) is Some(value) else { return None }
  let limit : Int32 = @json.from_json(value) catch { _ => -1 }
  if limit < 0 {
    self.fault("`\{key}` is a whole number from 0 through 2147483647")
    None
  } else {
    Some(limit)
  }
}

///|
fn Reader::read_figures(
  self : Reader,
  far_side : Bool,
  status : Bool,
) -> Array[StatusFigure] {
  let figures : Array[StatusFigure] = []
  for one in self.objects("figures") {
    let name = one.need("name")
    if !domain(name) ||
      name.length() > 80 ||
      name.has_prefix("far.") ||
      name is ("launch" | "cpu" | "memory") {
      one.fault(
        "`name` must be a short, distinct figure name, outside `launch`, `cpu`, `memory` and `far.*`",
      )
    }
    if figures.iter().any(f => f.name == name) {
      one.fault("a second figure `\{name}`")
    }
    let path = one.need("path")
    if path.split(".").any(part => part.is_empty()) {
      one.fault("`path` is a JSON path of names or indexes joined by dots")
    }
    let unit = one.need("unit")
    if unit.length() > 32 || unit.iter().any(c => c < ' ') {
      one.fault("`unit` is at most 32 characters on one line")
    }
    let better = one.need("better")
    if !(better is ("lower" | "higher")) {
      one.fault("`better` is `lower` or `higher`")
    }
    let on = one.code("on", Side::all(), Device)
    if !far_side && on != Device {
      one.fault("it needs a far side, and `far_side` is not `true`")
    }
    let per_second = match one.take("per_second") {
      None | Some(False) => false
      Some(True) => true
      _ => {
        one.fault("`per_second` is `true` or `false`")
        false
      }
    }
    one.end()
    figures.push({ name, path, unit, better, on, per_second, })
  }
  if !status && !figures.is_empty() {
    self.fault("`figures` needs a `status` command")
  }
  figures
}
