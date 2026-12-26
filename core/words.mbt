///|
/// The answer in words: what a command prints without `--json`, made to be
/// read as it is. A kind with no arm of its own prints its fields, as
/// `@help.words` writes any JSON; give it one where a sentence reads better,
/// such as for an empty list.
pub fn Answer::words(self : Answer) -> String {
  match self {
    Doctor(findings~) if findings.length() == 0 => "nothing to fix"
    Devices(devices~, ..) if devices.length() == 0 => "no device is registered"
    Undos(undos~, ..) if undos.length() == 0 => "no undo is open"
    Undone(done~, left~) if done.length() == 0 && left.length() == 0 =>
      "nothing to put back"
    Unsolved(unsolved="[]", ..) => "no finding is unsolved"
    DryRun(would~, needs_yes~) => {
      let would : Json = { "would": parsed(would) }
      let first = match needs_yes {
        Some(ask) => "Before it is done in earnest: \{ask}.\n"
        None => ""
      }
      "Nothing was written or changed: a dry run. \{first}Without `--dry-run` it would answer this:\n\{@help.words(would)}"
    }
    FlowPlayed(played~, fault=Some(fault)) =>
      "error: \{fault.message}\nfix: \{fault.fix}\n" +
      @help.words(parsed(played))
    _ => @help.words(ToJson::to_json(self))
  }
}
