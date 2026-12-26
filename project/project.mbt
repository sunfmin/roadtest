///|
/// Where the project says what the app is, under its repository.
pub let path : String = "roadtest/app.json"

///|
/// The file's kind, in its `kind`.
pub let kind : String = "roadtest.app"

///|
/// The version of the file's shape this `roadtest` reads.
pub const VERSION : Int32 = 1

///|
/// One of the things a full run must cover.
#derive(Eq, Debug)
pub(all) enum Area {
  FirstUse
  Upgrade
  Main
  Trouble
  Figures
  MixedVersions
  FarWithoutApp
}

///|
/// Every area, in the order a run takes them.
pub fn Area::all() -> Array[Area] {
  [FirstUse, Upgrade, Main, Trouble, Figures, MixedVersions, FarWithoutApp]
}

///|
/// The areas a full run of an app must cover: the last two only for one
/// that needs a far side.
pub fn Area::required(far_side~ : Bool) -> Array[Area] {
  Area::all().filter(area => {
    far_side || !(area is (MixedVersions | FarWithoutApp))
  })
}

///|
pub impl @help.Table for Area with fn code(self) {
  match self {
    FirstUse => "first_use"
    Upgrade => "upgrade"
    Main => "main"
    Trouble => "trouble"
    Figures => "figures"
    MixedVersions => "mixed_versions"
    FarWithoutApp => "far_without_app"
  }
}

///|
pub impl @help.Table for Area with fn help(self) {
  match self {
    FirstUse => "A new user's first use."
    Upgrade => "An upgrade from each version users have."
    Main => "Each main function."
    Trouble =>
      "The network lost, the app killed, the device asleep, a permission missing."
    Figures => "The figures against the last release's."
    MixedVersions => "This version on one side, one users have on the other."
    FarWithoutApp => "A far side that does not have the app."
  }
}

///|
pub impl ToJson for Area with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Area with fn from_json(json, path) {
  @codes.read(Area::all(), json, path, "area")
}

///|
/// Where a case is played. The run says which devices these are.
#derive(Eq, Debug)
pub(all) enum Side {
  Device
  Far
  Both
}

///|
/// Every side, in the order the manual lists them.
pub fn Side::all() -> Array[Side] {
  [Device, Far, Both]
}

///|
pub impl @help.Table for Side with fn code(self) {
  match self {
    Device => "device"
    Far => "far"
    Both => "both"
  }
}

///|
pub impl @help.Table for Side with fn help(self) {
  match self {
    Device => "The run's device."
    Far => "The run's far side."
    Both => "Both: done on the one, read on the other."
  }
}

///|
pub impl ToJson for Side with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
/// One situation in an area, with what should be seen.
#derive(Eq, Debug)
pub struct Case {
  id : String
  /// What it tests, in a person's words, by language tag; empty when the
  /// project does not say.
  title : Map[String, String]
  area : Area
  on : Side
  situation : String
  expected : String
  /// Why it does not apply to this app; none when it does.
  does_not_apply : String?
}

///|
/// `text`, or none when it is empty.
fn said(text : String) -> String? {
  if text == "" {
    None
  } else {
    Some(text)
  }
}

///|
pub impl ToJson for Case with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "title": ToJson::to_json(self.title),
    "area": ToJson::to_json(self.area),
    "on": ToJson::to_json(self.on),
    // One that does not apply may say neither.
    "situation": @help.nullable(said(self.situation)),
    "expected": @help.nullable(said(self.expected)),
    "does_not_apply": @help.nullable(self.does_not_apply),
  }
}

///|
/// A limit on a figure, whatever the last release did.
#derive(Eq, Debug)
pub struct Floor {
  figure : String
  at_least : Int32?
  at_most : Int32?
}

///|
pub impl ToJson for Floor with fn to_json(self) {
  {
    "figure": ToJson::to_json(self.figure),
    "at_least": @help.nullable(self.at_least),
    "at_most": @help.nullable(self.at_most),
  }
}

///|
/// The app as its repository describes it. Only [App::read] makes one, so
/// its paths and domains are the app's own and safe to move and to give to
/// a program.
#derive(Eq, Debug)
pub struct App {
  name : String
  platform : @device.Platform
  bundle_id : String
  /// The team that signs it, which an installed one is checked against;
  /// none when the project does not say.
  team : String?
  /// Where it is installed on a Mac; none on an iPhone.
  installed : String?
  /// The directories its data is in, each under `~/`.
  data : Array[String]
  /// Its defaults domains.
  defaults : Array[String]
  /// The program that answers its status, and its arguments; empty when it
  /// has none and is judged by its windows alone.
  status : Array[String]
  /// The figures read from the status by their JSON paths.
  figures : Array[StatusFigure]
  far_side : Bool
  /// The versions users have, which it is upgraded from.
  users_have : Array[String]
  cases : Array[Case]
  floors : Array[Floor]
}

///|
/// Whether the figure `name`, as `measure` answers it, is of the app's line:
/// one of its status, unless the project says not, on either side.
pub fn App::of_line(self : App, name : String) -> Bool {
  let name = name.strip_prefix("far.").unwrap_or(name[:])
  self.figures.iter().any(it => it.name[:] == name && it.line)
}

///|
/// Whether the app is a part of macOS, which is never installed or removed.
pub fn App::of_the_system(self : App) -> Bool {
  self.installed is Some([.. "/System/", ..])
}

///|
/// The app in the shape its file has.
pub impl ToJson for App with fn to_json(self) {
  {
    "kind": ToJson::to_json(kind),
    "version": Json::number(VERSION.to_double()),
    "name": ToJson::to_json(self.name),
    "platform": ToJson::to_json(self.platform),
    "bundle_id": ToJson::to_json(self.bundle_id),
    "team": @help.nullable(self.team),
    "installed": @help.nullable(self.installed),
    "data": ToJson::to_json(self.data),
    "defaults": ToJson::to_json(self.defaults),
    "status": ToJson::to_json(self.status),
    "figures": ToJson::to_json(self.figures),
    "far_side": ToJson::to_json(self.far_side),
    "users_have": ToJson::to_json(self.users_have),
    "cases": ToJson::to_json(self.cases),
    "floors": ToJson::to_json(self.floors),
  }
}

///|
/// An object being read: every fault goes to one list, and a key nobody
/// asked for is one.
priv struct Reader {
  object : Map[String, Json]
  at : String
  asked : Array[String]
  faults : Array[String]
}

///|
/// The field `key`, or none when it is left out or `null`.
fn Reader::take(self : Reader, key : String) -> Json? {
  self.asked.push(key)
  match self.object.get(key) {
    None | Some(Null) => None
    found => found
  }
}

///|
fn Reader::fault(self : Reader, why : String) -> Unit {
  self.faults.push("\{self.at}: \{why}")
}

///|
/// The text at `key`, trimmed, or none when it is left out.
fn Reader::text(self : Reader, key : String) -> String? {
  match self.take(key) {
    None => None
    Some(String(text)) if text.trim() != "" => Some(text.trim().to_owned())
    Some(_) => {
      self.fault("`\{key}` is a text that is not empty")
      None
    }
  }
}

///|
/// The text at `key`, which must be there: a fault, and `""`, when it is
/// not.
fn Reader::need(self : Reader, key : String) -> String {
  if self.object.get(key) is (None | Some(Null)) {
    self.asked.push(key)
    self.fault("`\{key}` is missing")
    return ""
  }
  self.text(key).unwrap_or("")
}

///|
/// The one of `all` whose code `key` holds, `other` when it is left out.
fn[T : @help.Table] Reader::code(
  self : Reader,
  key : String,
  all : Array[T],
  other : T,
) -> T {
  guard self.text(key) is Some(code) else { return other }
  match @codes.find(all, code) {
    Some(value) => value
    None => {
      let codes = all.map(v => "`\{@help.Table::code(v)}`").join(", ")
      self.fault("`\{key}` is one of \{codes}, not `\{code}`")
      other
    }
  }
}

///|
/// The list at `key`; empty when it is left out.
fn Reader::list(self : Reader, key : String) -> Array[Json] {
  match self.take(key) {
    None => []
    Some(Array(items)) => items
    Some(_) => {
      self.fault("`\{key}` is a list")
      []
    }
  }
}

///|
/// The list of texts at `key`; empty when it is left out.
fn Reader::texts(self : Reader, key : String) -> Array[String] {
  let texts = []
  for item in self.list(key) {
    match item {
      String(text) if text != "" => texts.push(text)
      _ => self.fault("`\{key}` is a list of texts, none empty")
    }
  }
  texts
}

///|
/// The number at `key`, or none when it is left out.
fn Reader::number(self : Reader, key : String) -> Double? {
  match self.take(key) {
    None => None
    Some(Number(n, ..)) => Some(n)
    Some(_) => {
      self.fault("`\{key}` is a number")
      None
    }
  }
}

///|
/// A fault for each key nobody asked for.
fn Reader::end(self : Reader) -> Unit {
  for key, _ in self.object {
    if !self.asked.contains(key) {
      self.fault("there is no `\{key}`; its keys are \{self.asked.join(", ")}")
    }
  }
}

///|
/// The app `text`, the file's, describes, or every fault in it.
pub fn App::read(text : String) -> Result[App, Array[String]] {
  let json = @json.parse(text) catch {
    error => return Err(["`\{path}` is not JSON: \{error}"])
  }
  guard json is Object(object) else {
    return Err(["`\{path}` is not one JSON object"])
  }
  let faults = []
  let file = { object, at: path, asked: [], faults, }
  if file.need("kind") is found && found != "" && found != kind {
    file.fault("`kind` is `\{kind}`, not `\{found}`")
  }
  match file.number("version") {
    None => file.fault("`version` is missing: this one is \{VERSION}")
    Some(n) if n != VERSION.to_double() =>
      // What another version holds cannot be judged by this one's rules.
      return Err([
        "`\{path}` is of version \{n}, and this `roadtest` reads \{VERSION}",
      ])
    Some(_) => ()
  }
  let name = file.need("name")
  if file.object.get("platform") is None {
    file.fault("`platform` is missing")
  }
  let platform = file.code("platform", @device.Platform::all(), Mac)
  let bundle_id = file.need("bundle_id")
  let valid_bundle = domain(bundle_id) &&
    bundle_id.contains(".") &&
    !bundle_id.has_suffix(".") &&
    !bundle_id.contains("..")
  if bundle_id != "" && !valid_bundle {
    file.fault("`\{bundle_id}` is no bundle identifier")
  }
  let team = file.text("team")
  if team is Some(team) && (!domain(team) || team.length() != 10) {
    file.fault("`team` is the ten letters and digits of the signing team")
  }
  let installed = file.text("installed")
  match (platform, installed) {
    (Mac, None) =>
      if file.object.get("installed") is (None | Some(Null)) {
        file.fault("`installed` is missing: where the app is on a Mac")
      }
    (Mac, Some(at)) if !app_path(at) ||
      file.object.get("installed") != Some(Json(at)) =>
      file.fault(
        "`installed` is `/Applications/<name>.app`, or under `~/Applications/` or `/System/Applications/`, not `\{at}`",
      )
    (IPhone, Some(_)) =>
      file.fault("`installed` is a Mac app's: leave it out for an iPhone")
    _ => ()
  }
  let data = file.texts("data")
  let seen = []
  for at in data {
    let tree = at.to_lower() + "/"
    if !own_directory(at, name, bundle_id) {
      file.fault(
        "`data` holds `\{at}`, which is not a directory of the app's own under `~/`: a test moves it away whole",
      )
    } else if seen
      .iter()
      .any(other => tree.has_prefix(other) || other.has_prefix(tree)) {
      file.fault("`data` holds `\{at}` and another path to the same data")
    }
    seen.push(tree)
  }
  let defaults = file.texts("defaults")
  for i, at in defaults {
    if at.to_lower().has_prefix("com.apple.") {
      file.fault(
        "`defaults` holds `\{at}`, the settings of an app of Apple's or of macOS, which a test never moves: leave `defaults` empty, and where a case needs them gone, say in its `does_not_apply` that they stay",
      )
    } else if !domain(at) ||
      !at.contains(".") ||
      (valid_bundle && at != bundle_id) ||
      defaults[:i].contains(at) {
      file.fault(
        "`defaults` holds `\{at}`, which is no domain of the app's own",
      )
    }
  }
  let status = file.texts("status")
  let far_side = file.flag("far_side", false)
  let users_have = file.texts("users_have")
  let cases = file.read_cases(far_side)
  let figures = file.read_figures(far_side, !status.is_empty())
  let floors = file.read_floors()
  file.end()
  if faults.is_empty() {
    Ok({
      name,
      platform,
      bundle_id,
      team,
      installed,
      data,
      defaults,
      status,
      figures,
      far_side,
      users_have,
      cases,
      floors,
    })
  } else {
    Err(faults)
  }
}

///|
/// The objects of the list at `key`, each a reader named by its place.
fn Reader::objects(self : Reader, key : String) -> Array[Reader] {
  let readers = []
  for i, item in self.list(key) {
    let at = "\{self.at}: `\{key}` \{i + 1}"
    match item {
      Object(object) =>
        readers.push({ object, at, asked: [], faults: self.faults, })
      _ => self.faults.push("\{at}: is an object")
    }
  }
  readers
}

///|
fn Reader::read_cases(self : Reader, far_side : Bool) -> Array[Case] {
  let cases : Array[Case] = []
  for one in self.objects("cases") {
    let id = one.need("id")
    if id != "" && !domain(id) {
      one.fault("`id` is of letters, digits, `-`, `_` and `.`, not `\{id}`")
    }
    // Its place in the list names a case only until its id is known.
    let one = if domain(id) {
      { ..one, at: "\{self.at}: case `\{id}`", }
    } else {
      one
    }
    if cases.iter().any(other => other.id == id && id != "") {
      one.fault("a second case `\{id}`")
    }
    let title = one.by_language("title", most=80)
    if !one.object.contains("area") {
      one.fault("`area` is missing")
    }
    let area = one.code("area", Area::all(), Main)
    let on = one.code("on", Side::all(), Device)
    let does_not_apply = one.text("does_not_apply")
    if !far_side &&
      does_not_apply is None &&
      (on is (Far | Both) || area is (MixedVersions | FarWithoutApp)) {
      one.fault(
        "it needs a far side, and `far_side` is not `true`: leave the case out, or say in `does_not_apply` why the app needs none",
      )
    }
    // One that does not apply need not say what would be seen.
    let read = key => {
      if does_not_apply is Some(_) {
        one.text(key).unwrap_or("")
      } else {
        one.need(key)
      }
    }
    let situation = read("situation")
    let expected = read("expected")
    one.end()
    cases.push({ id, title, area, on, situation, expected, does_not_apply, })
  }
  cases
}

///|
fn Reader::read_floors(self : Reader) -> Array[Floor] {
  self
  .objects("floors")
  .map(one => {
    let figure = one.need("figure")
    let at_least = one.limit("at_least")
    let at_most = one.limit("at_most")
    if at_least is Some(lo) && at_most is Some(hi) && lo > hi {
      one.fault("`at_least` exceeds `at_most`")
    }
    if at_least is None && at_most is None {
      one.fault("it holds `at_least` or `at_most`")
    }
    one.end()
    { figure, at_least, at_most, }
  })
}

///|
/// Whether `text` is of letters, digits, `-`, `_` and `.`, a letter or
/// digit first: a bundle identifier's or a domain's characters.
fn domain(text : String) -> Bool {
  for i, c in text {
    let letter = c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9')
    if !letter && (i == 0 || !(c is ('-' | '_' | '.'))) {
      return false
    }
  }
  text != ""
}

///|
/// The names on the way to `path`; none when one of them is empty, `.` or
/// `..`, or holds a control character.
fn steps(path : StringView) -> Array[String]? {
  let steps = path.split("/").map(step => step.to_owned()).collect()
  for step in steps {
    if step is ("" | "." | "..") || step.iter().any(c => c < ' ') {
      return None
    }
  }
  Some(steps)
}

///|
/// Whether `path` is where a Mac app is installed.
fn app_path(path : String) -> Bool {
  let inside = match path {
    [.. "/Applications/", .. rest]
    | [.. "~/Applications/", .. rest]
    | [.. "/System/Applications/", .. rest] => rest
    _ => return false
  }
  guard steps(inside) is Some(parts) && parts.last() is Some(app) else {
    return false
  }
  app.has_suffix(".app") &&
  app != ".app" &&
  !parts[:parts.length() - 1].iter().any(p => p.to_lower().has_suffix(".app"))
}

///|
/// The directories of a home that hold more than one app's things.
let shared : Array[String] = [
  "Applications", "Desktop", "Documents", "Downloads", "Library", "Movies", "Music",
  "Pictures", "Public", ".config", ".local", ".local/share", ".local/state", ".cache",
  ".ssh", ".Trash",
]

///|
/// Whether `path` is a directory of one app alone, under the home: a test
/// moves it away whole, so none that others share.
fn own_directory(path : String, name : String, bundle : String) -> Bool {
  guard path is [.. "~/", .. rest] && steps(rest) is Some(steps) else {
    return false
  }
  // The first private directory must name this app. Matching just a
  // descendant would let a path reach into another app's directory.
  let own = (dir : String) => {
    dir.to_lower() == name.to_lower() || dir.to_lower() == bundle.to_lower()
  }
  match steps {
    [
      "Library",
      "Application Support"
      | "Caches"
      | "Logs"
      | "WebKit"
      | "HTTPStorages",
      dir,
      ..,
    ] => own(dir)
    ["Library", "Containers", id, ..] => id == bundle
    ["Library", "Saved Application State", state, ..] =>
      state == "\{bundle}.savedState"
    [".config" | ".cache", dir, ..] => own(dir)
    [".local", "share" | "state", dir, ..] =>
      dir.to_lower() != "roadtest" && own(dir)
    [dir, ..] =>
      !shared.iter().any(other => other.to_lower() == dir.to_lower()) &&
      (own(dir) || (dir is [.. ".", .. rest] && own(rest.to_owned())))
    _ => false
  }
}
