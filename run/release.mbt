///|
/// How many runs keep their evidence, the newest ones.
pub const KEPT_RUNS : Int32 = 5

///|
/// Whether a piece of evidence is removed: only once `newer` runs came after
/// its own, as many as are kept, and never while a finding that it shows,
/// `unsolved`, is not closed or withdrawn.
pub fn evidence_goes(
  newer~ : Int32,
  unsolved~ : Bool,
) -> Bool where {
  proof_ensure: result => result → !unsolved,
  proof_ensure: result => result → newer >= 5,
  proof_ensure: result => newer >= 5 && !unsolved → result,
} {
  newer >= 5 && !unsolved
}

///|
/// The version as the name of its file, or none when it cannot be one: it is
/// of letters, digits, spaces and `.-_+()`, a letter or digit first.
pub fn file_name(version : String) -> String? {
  for i, c in version {
    let letter = c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9')
    if !letter && (i == 0 || !(c is (' ' | '.' | '-' | '_' | '+' | '(' | ')'))) {
      return None
    }
  }
  if version == "" || version.has_suffix(" ") {
    None
  } else {
    Some("\{version}.json")
  }
}

///|
/// What the project keeps of a full run: the verdict, what it rests on and
/// the figures, so that the next release has something to be compared with.
/// It has no field for a device, a path, or a text somebody wrote.
pub(all) struct Release {
  version : String
  /// The day the run ended.
  day : String
  verdict : Verdict
  reasons : FixedArray[Reason]
  /// The figures of the run and the line they were measured on, as
  /// `measure` writes them for a repository; one JSON
  /// value as text; `null` when none were taken.
  figures : String
}

///|
/// The file's text.
pub fn Release::text(self : Release) -> String raise {
  let json : Json = {
    "kind": "roadtest.release",
    "version": 1,
    "app_version": self.version,
    "day": self.day,
    "verdict": ToJson::to_json(self.verdict),
    "reasons": ToJson::to_json(self.reasons),
    "figures": @json.parse(self.figures),
  }
  json.stringify(indent=2) + "\n"
}
