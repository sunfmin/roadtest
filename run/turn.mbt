///|
/// What it is the turn of.
#derive(Eq, Debug)
pub(all) enum Turn {
  /// An undo an ended command left halfway.
  Restore
  /// A finding said to be fixed in the version under test.
  Retest
  /// A required case with nothing recorded that counts.
  Try
  /// A failed case without its finding.
  Record
  /// The run, with nothing left to do in it.
  End
  /// What was left aside on purpose for the cases.
  PutBack
  /// The page for the person.
  Report
  /// The case of a closed grave finding, to become a flow.
  MakeFlow
  /// Nothing.
  Rest
}

///|
/// Whose turn it is, of how many there are of each: open undos first, then
/// retests, then the required cases with nothing recorded, then the end, then the report. What
/// was left aside on purpose stays until the run is over: the app under test
/// may be part of it, and the end reads which build is there. `ended` says whether the run is over, `reported` whether its page
/// was written.
pub fn turn(
  halfway~ : Int32,
  retests~ : Int32,
  untried~ : Int32,
  unrecorded~ : Int32,
  aside~ : Int32,
  unflowed~ : Int32,
  ended~ : Bool,
  reported~ : Bool,
) -> Turn where {
  proof_require: halfway >= 0 && retests >= 0 && untried >= 0,
  proof_require: unrecorded >= 0 && aside >= 0 && unflowed >= 0,
  proof_ensure: result => is_restore(result) == (halfway > 0),
  proof_ensure: result => {
    is_retest(result) == (halfway == 0 && !ended && retests > 0)
  },
  proof_ensure: result => {
    is_try(result) == (halfway == 0 && !ended && retests == 0 && untried > 0)
  },
  proof_ensure: result => {
    is_end(result) →
    halfway == 0 && !ended && retests == 0 && untried == 0 && unrecorded == 0
  },
  proof_ensure: result => {
    is_report(result) → halfway == 0 && aside == 0 && ended && !reported
  },
  proof_ensure: result => {
    after_report(result) → halfway == 0 && aside == 0 && ended && reported
  },
} {
  if halfway > 0 {
    Restore
  } else if !ended && retests > 0 {
    Retest
  } else if !ended && untried > 0 {
    Try
  } else if !ended && unrecorded > 0 {
    Record
  } else if !ended {
    End
  } else if aside > 0 {
    PutBack
  } else if !reported {
    Report
  } else if unflowed > 0 {
    MakeFlow
  } else {
    Rest
  }
}
