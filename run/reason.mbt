///|
/// What a verdict rests on, each with how many.
#derive(Eq, Debug)
pub(all) enum Reason {
  /// Required cases that failed.
  CasesFailed(Int32)
  /// Grave findings not closed.
  GraveUnsolved(Int32)
  /// Figures worse beyond their margin.
  FiguresWorse(Int32)
  /// Figures outside the project's limit.
  FiguresUnderFloor(Int32)
  /// Required cases nobody tested.
  CasesUntested(Int32)
  /// Figures that could not be compared.
  FiguresNotComparable(Int32)
  /// The run has not ended, and the build it ends on is read then.
  StillOpen
  /// The device held another build than the run's as it ended, or none.
  AnotherBuild
  /// The device could not be read as the run ended.
  BuildUnread
  /// The run was quick, and covers only a part.
  OnlyQuick
}

///|
/// The reason as a code and its count.
pub fn Reason::code(self : Reason) -> (String, Int32) {
  match self {
    CasesFailed(n) => ("cases_failed", n)
    GraveUnsolved(n) => ("grave_unsolved", n)
    FiguresWorse(n) => ("figures_worse", n)
    FiguresUnderFloor(n) => ("figures_under_floor", n)
    CasesUntested(n) => ("cases_untested", n)
    FiguresNotComparable(n) => ("figures_not_comparable", n)
    StillOpen => ("still_open", 1)
    AnotherBuild => ("another_build", 1)
    BuildUnread => ("build_unread", 1)
    OnlyQuick => ("only_quick", 1)
  }
}

///|
/// A reason is `{"reason": "<its code>", "count": <n>}`.
pub impl ToJson for Reason with fn to_json(self) {
  let (code, count) = self.code()
  { "reason": ToJson::to_json(code), "count": ToJson::to_json(count) }
}

///|
/// Why [judge] answers what it answers for the same run, the gravest first:
/// every reason that keeps it from `ready`, none when it is `ready`.
pub fn reasons(
  kind : Kind,
  cases~ : FixedArray[Outcome],
  problems~ : FixedArray[Problem],
  figures~ : FixedArray[Judged],
  at_end~ : AtEnd,
) -> Array[Reason] {
  let outcome = wanted => cases.iter().filter(it => it == wanted).count()
  let figure = wanted => figures.iter().filter(it => it == wanted).count()
  let grave = problems.iter().filter(it => it.grave && it.unsolved).count()
  let counted : Array[(Int32, Reason)] = [
    (outcome(Failed), CasesFailed(outcome(Failed))),
    (grave, GraveUnsolved(grave)),
    (figure(Worse), FiguresWorse(figure(Worse))),
    (figure(UnderFloor), FiguresUnderFloor(figure(UnderFloor))),
    (outcome(Untested), CasesUntested(outcome(Untested))),
    (figure(NotComparable), FiguresNotComparable(figure(NotComparable))),
    (if at_end is StillOpen { 1 } else { 0 }, StillOpen),
    (if at_end is Another { 1 } else { 0 }, AnotherBuild),
    (if at_end is Unknown { 1 } else { 0 }, BuildUnread),
    (if kind is Quick { 1 } else { 0 }, OnlyQuick),
  ]
  counted.filter(it => it.0 > 0).map(it => it.1)
}
