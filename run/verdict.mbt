///|
/// What a run says of a release. It is advice: the person decides.
#derive(Eq, Debug)
pub(all) enum Verdict {
  /// Everything a full run must cover was tested and passed.
  Ready
  /// Something is wrong that a release should not have.
  NotReady
  /// Nothing is known to be wrong, and not everything is known.
  CannotSay
}

///|
/// Every verdict, in the order the manual lists them.
pub fn Verdict::all() -> Array[Verdict] {
  [Ready, NotReady, CannotSay]
}

///|
pub impl @help.Table for Verdict with fn code(self) {
  match self {
    Ready => "ready"
    NotReady => "not_ready"
    CannotSay => "cannot_say"
  }
}

///|
pub impl @help.Table for Verdict with fn help(self) {
  match self {
    Ready =>
      "Every required case passed, no grave finding is unsolved, and no figure is worse, and the run ended on the very build it tested. Only a full run answers it."
    NotReady =>
      "A case failed, a grave finding is not closed, or a figure is worse beyond its margin or under its floor."
    CannotSay =>
      "Nothing of that, but a required case is untested, a figure could not be compared, the run has not ended, or the device held another build at the end or could not be read; a quick run says no more than this."
  }
}

///|
pub impl ToJson for Verdict with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Verdict with fn from_json(json, path) {
  @codes.read(Verdict::all(), json, path, "verdict")
}

///|
/// What a figure's comparison means for a release.
#derive(Eq, Debug)
pub(all) enum Judged {
  /// Not worse, or the first of its kind, with nothing to compare it with.
  Held
  /// Worse than the last release's, beyond the margin.
  Worse
  /// Outside the limit the project sets.
  UnderFloor
  /// The devices or the line were not the same, or there is no margin.
  NotComparable
}

///|
/// A finding as the verdict weighs it. One said to be fixed and not
/// retested is unsolved.
#derive(Eq, Debug)
pub(all) struct Problem {
  grave : Bool
  unsolved : Bool
}

///|
/// The verdict of a run: `cases` the outcome of each required case, one
/// with nothing recorded being `untested`; `problems` every finding of the project;
/// `figures` each figure judged; `at_end` what the device held at the end. `ready` needs all of it to be good, in a
/// full run.
pub fn judge(
  kind : Kind,
  cases~ : FixedArray[Outcome],
  problems~ : FixedArray[Problem],
  figures~ : FixedArray[Judged],
  at_end~ : AtEnd,
) -> Verdict where {
  proof_ensure: result => ready(result) → full(kind),
  proof_ensure: result => ready(result) → tested(at_end),
  proof_ensure: result => {
    ready(result) →
    (∀ i : Int32, 0 <= i && i < cases.length() → passed(cases[i]))
  },
  proof_ensure: result => {
    ready(result) →
    (∀ i : Int32, 0 <= i && i < problems.length() → !stops(problems[i]))
  },
  proof_ensure: result => {
    ready(result) →
    (∀ i : Int32, 0 <= i && i < figures.length() → held(figures[i]))
  },
  proof_ensure: result => {
    (∃ i : Int32, 0 <= i && i < cases.length() && failed(cases[i])) →
    not_ready(result)
  },
  proof_ensure: result => {
    (∃ i : Int32, 0 <= i && i < problems.length() && stops(problems[i])) →
    not_ready(result)
  },
  proof_ensure: result => {
    (∃ i : Int32, 0 <= i && i < figures.length() && fell(figures[i])) →
    not_ready(result)
  },
} {
  let whole = match kind {
    Full => Verdict::Ready
    Quick => CannotSay
  }
  worst(
    worst(worst(whole, of_end(at_end)), of_cases(cases)),
    worst(of_problems(problems), of_figures(figures)),
  )
}

///|
/// The graver of two: `not_ready`, then `cannot_say`, then `ready`.
fn worst(
  a : Verdict,
  b : Verdict,
) -> Verdict where {
  proof_ensure: result => ready(result) == (ready(a) && ready(b)),
  proof_ensure: result => not_ready(result) == (not_ready(a) || not_ready(b)),
} {
  match a {
    NotReady => NotReady
    Ready => b
    CannotSay =>
      match b {
        NotReady => NotReady
        _ => CannotSay
      }
  }
}

///|
fn of_end(
  at_end : AtEnd,
) -> Verdict where {
  proof_ensure: result => ready(result) == tested(at_end),
  proof_ensure: result => !not_ready(result),
} {
  match at_end {
    Tested => Ready
    StillOpen => CannotSay
    Another => CannotSay
    Unknown => CannotSay
  }
}

///|
fn of_cases(
  cases : FixedArray[Outcome],
) -> Verdict where {
  proof_ensure: result => {
    ready(result) →
    (∀ i : Int32, 0 <= i && i < cases.length() → passed(cases[i]))
  },
  proof_ensure: result => {
    !not_ready(result) →
    (∀ i : Int32, 0 <= i && i < cases.length() → !failed(cases[i]))
  },
} {
  for i = 0, verdict = Verdict::Ready; i < cases.length(); {
    let one = match cases[i] {
      Passed => Verdict::Ready
      Failed => NotReady
      Untested => CannotSay
    }
    continue i + 1, worst(verdict, one)
  } nobreak {
    verdict
  } where {
    proof_invariant: 0 <= i && i <= cases.length(),
    proof_invariant: ready(verdict) →
    (∀ j : Int32, 0 <= j && j < i → passed(cases[j])),
    proof_invariant: !not_ready(verdict) →
    (∀ j : Int32, 0 <= j && j < i → !failed(cases[j])),
  }
}

///|
fn of_problems(
  problems : FixedArray[Problem],
) -> Verdict where {
  proof_ensure: result => {
    !not_ready(result) →
    (∀ i : Int32, 0 <= i && i < problems.length() → !stops(problems[i]))
  },
} {
  for i = 0, verdict = Verdict::Ready; i < problems.length(); {
    let one = if problems[i].grave && problems[i].unsolved {
      Verdict::NotReady
    } else {
      Ready
    }
    continue i + 1, worst(verdict, one)
  } nobreak {
    verdict
  } where {
    proof_invariant: 0 <= i && i <= problems.length(),
    proof_invariant: !not_ready(verdict) →
    (∀ j : Int32, 0 <= j && j < i → !stops(problems[j])),
  }
}

///|
fn of_figures(
  figures : FixedArray[Judged],
) -> Verdict where {
  proof_ensure: result => {
    ready(result) →
    (∀ i : Int32, 0 <= i && i < figures.length() → held(figures[i]))
  },
  proof_ensure: result => {
    !not_ready(result) →
    (∀ i : Int32, 0 <= i && i < figures.length() → !fell(figures[i]))
  },
} {
  for i = 0, verdict = Verdict::Ready; i < figures.length(); {
    let one = match figures[i] {
      Held => Verdict::Ready
      Worse | UnderFloor => NotReady
      NotComparable => CannotSay
    }
    continue i + 1, worst(verdict, one)
  } nobreak {
    verdict
  } where {
    proof_invariant: 0 <= i && i <= figures.length(),
    proof_invariant: ready(verdict) →
    (∀ j : Int32, 0 <= j && j < i → held(figures[j])),
    proof_invariant: !not_ready(verdict) →
    (∀ j : Int32, 0 <= j && j < i → !fell(figures[j])),
  }
}
