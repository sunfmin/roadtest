///|
/// Where a finding stands.
#derive(Eq, Debug)
pub(all) enum State {
  /// Seen, and not said to be fixed.
  Open
  /// Said to be fixed: it waits for its retest.
  Waiting
  /// Its retest passed.
  Closed
  /// Taken back, with a reason: it was no problem of the app.
  Withdrawn
}

///|
/// Every state, in the order the manual lists them.
pub fn State::all() -> Array[State] {
  [Open, Waiting, Closed, Withdrawn]
}

///|
pub impl @help.Table for State with fn code(self) {
  match self {
    Open => "open"
    Waiting => "waiting"
    Closed => "closed"
    Withdrawn => "withdrawn"
  }
}

///|
pub impl @help.Table for State with fn help(self) {
  match self {
    Open => "Seen, and nobody has said that it is fixed."
    Waiting => "A version is said to fix it: it waits for its retest."
    Closed => "Its own case passed again on its own device, in a newer version."
    Withdrawn => "Taken back, with the reason: it was no problem of the app."
  }
}

///|
pub impl ToJson for State with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for State with fn from_json(json, path) {
  @codes.read(State::all(), json, path, "state of a finding")
}

///|
/// Whether the problem is still there as far as anyone has shown: a fix
/// nobody has retested changes nothing.
pub fn State::unsolved(
  self : State,
) -> Bool where {
  proof_ensure: result => result == !over(self),
} {
  match self {
    Open | Waiting => true
    Closed | Withdrawn => false
  }
}

///|
/// Why a finding does not move.
#derive(Eq, Debug)
pub(all) enum Why {
  /// It is closed or withdrawn: what is seen now is a finding of its own.
  Over
  /// It is said to be fixed already.
  AlreadyWaiting
  /// Nobody has said it is fixed, so a retest shows nothing.
  NotWaiting
  /// The case played is not the finding's.
  OtherCase
  /// The device is not the finding's.
  OtherDevice
  /// The version is not newer than the one the problem was seen in.
  NotNewer
  /// It is withdrawn without a reason.
  NoReason
}

///|
/// Why, in words, and what to do about it.
pub fn Why::words(self : Why) -> (String, String) {
  match self {
    Over =>
      (
        "it is closed or withdrawn already", "record what is seen now as a finding of its own",
      )
    AlreadyWaiting =>
      (
        "it waits for its retest already", "install the version with the fix, then play its case again",
      )
    NotWaiting =>
      (
        "nobody has said that it is fixed", "say in which version it is fixed, then play its case again",
      )
    OtherCase =>
      (
        "a retest plays the finding's own case", "play the case the finding names",
      )
    OtherDevice =>
      (
        "a retest is on the finding's own device", "play the case on the device the finding names",
      )
    NotNewer =>
      (
        "the version is not newer than the one the problem was seen in", "install a newer version, then play its case again",
      )
    NoReason => ("it has no reason", "say why it is no problem of the app")
  }
}

///|
/// What a move comes to: the new state, or why there is none.
#derive(Eq, Debug)
pub(all) enum Step {
  To(State)
  No(Why)
}

///|
/// Somebody says it is fixed, in a version `newer` than the one it was seen
/// in. It never closes by that.
pub fn State::fixed(
  self : State,
  newer~ : Bool,
) -> Step where {
  proof_ensure: result => !closes(result),
  proof_ensure: result => moves(result) → is_open(self) && newer,
} {
  match self {
    Open => if newer { To(Waiting) } else { No(NotNewer) }
    Waiting => No(AlreadyWaiting)
    Closed | Withdrawn => No(Over)
  }
}

///|
/// Its case was played again. The one way to `closed`: a finding that
/// waits, its own case on its own device, a newer version, and a pass. The
/// same with a failure opens it again.
pub fn State::retested(
  self : State,
  same_case~ : Bool,
  same_device~ : Bool,
  newer~ : Bool,
  passed~ : Bool,
) -> Step where {
  proof_ensure: result => closes(result) → passed,
  proof_ensure: result => {
    moves(result) → waiting(self) && same_case && same_device && newer
  },
  proof_ensure: result => moves(result) → closes(result) == passed,
  proof_ensure: result => !waits(result),
} {
  match self {
    Open => No(NotWaiting)
    Closed | Withdrawn => No(Over)
    Waiting =>
      if !same_case {
        No(OtherCase)
      } else if !same_device {
        No(OtherDevice)
      } else if !newer {
        No(NotNewer)
      } else if passed {
        To(Closed)
      } else {
        To(Open)
      }
  }
}

///|
/// It was no problem of the app, for a reason that is kept.
pub fn State::withdrawn(
  self : State,
  reason~ : Bool,
) -> Step where {
  proof_ensure: result => !closes(result) && !waits(result),
  proof_ensure: result => moves(result) → reason && !over(self),
} {
  match self {
    Open | Waiting => if reason { To(Withdrawn) } else { No(NoReason) }
    Closed | Withdrawn => No(Over)
  }
}
