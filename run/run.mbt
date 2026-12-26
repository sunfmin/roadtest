///|
/// What a run is for.
#derive(Eq, Debug)
pub(all) enum Kind {
  Quick
  Full
}

///|
/// Every kind, in the order the manual lists them.
pub fn Kind::all() -> Array[Kind] {
  [Quick, Full]
}

///|
pub impl @help.Table for Kind with fn code(self) {
  match self {
    Quick => "quick"
    Full => "full"
  }
}

///|
pub impl @help.Table for Kind with fn help(self) {
  match self {
    Quick =>
      "After a test build: what changed, the findings waiting for a retest, and one main flow. It never answers `ready`."
    Full => "Before a release: every area."
  }
}

///|
pub impl ToJson for Kind with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Kind with fn from_json(json, path) {
  @codes.read(Kind::all(), json, path, "kind of run")
}

///|
/// What became of a case.
#derive(Eq, Debug)
pub(all) enum Outcome {
  Passed
  Failed
  Untested
}

///|
/// Every outcome, in the order the manual lists them.
pub fn Outcome::all() -> Array[Outcome] {
  [Passed, Failed, Untested]
}

///|
pub impl @help.Table for Outcome with fn code(self) {
  match self {
    Passed => "passed"
    Failed => "failed"
    Untested => "untested"
  }
}

///|
pub impl @help.Table for Outcome with fn help(self) {
  match self {
    Passed =>
      "What should be seen was read, on the far side where there is one."
    Failed => "It was not."
    Untested => "It was not tried, or not to its end: `--why` says why."
  }
}

///|
pub impl ToJson for Outcome with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Outcome with fn from_json(json, path) {
  @codes.read(Outcome::all(), json, path, "outcome")
}
