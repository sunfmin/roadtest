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
  /// Whether it says something of the app's line, as it does unless the
  /// project says not: any session on the line can change it then.
  line : Bool
  /// What a person calls it, by language tag; empty when only `name` does.
  title : Map[String, String]
  /// `unit` in a person's words, by language tag.
  unit_words : Map[String, String]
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
    "line": Json(self.line),
    "title": ToJson::to_json(self.title),
    "unit_words": ToJson::to_json(self.unit_words),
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
/// The mark at `key`, `other` when it is left out.
fn Reader::flag(self : Reader, key : String, other : Bool) -> Bool {
  match self.take(key) {
    None => other
    Some(True) => true
    Some(False) => false
    Some(_) => {
      self.fault("`\{key}` is `true` or `false`")
      other
    }
  }
}

///|
/// The texts at `key` by language tag, such as `en` or `zh-Hans`, each on
/// one line of at most `most` characters; empty when it is left out.
fn Reader::by_language(
  self : Reader,
  key : String,
  most~ : Int32,
) -> Map[String, String] {
  let texts : Map[String, String] = Map([])
  match self.take(key) {
    None => ()
    Some(Object(given)) =>
      for tag, text in given {
        if !domain(tag) || tag.contains("_") || tag.contains(".") {
          self.fault("`\{key}`: `\{tag}` is no language tag, such as `en`")
        }
        match text {
          String(text) if text.trim() != "" &&
            text.length() <= most &&
            !text.iter().any(c => c < ' ') =>
            texts[tag] = text.trim().to_owned()
          _ =>
            self.fault(
              "`\{key}`: `\{tag}` is a text of at most \{most} characters on one line, not empty",
            )
        }
      }
    Some(_) =>
      self.fault("`\{key}` is an object with a text for each language tag")
  }
  texts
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
    let per_second = one.flag("per_second", false)
    let line = one.flag("line", true)
    let title = one.by_language("title", most=80)
    let unit_words = one.by_language("unit_words", most=32)
    one.end()
    figures.push({
      name,
      path,
      unit,
      better,
      on,
      per_second,
      line,
      title,
      unit_words,
    })
  }
  if !status && !figures.is_empty() {
    self.fault("`figures` needs a `status` command")
  }
  figures
}
