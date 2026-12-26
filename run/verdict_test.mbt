///|
fn judge(
  kind~ : @run.Kind = Full,
  cases~ : FixedArray[@run.Outcome] = [Passed],
  problems~ : FixedArray[@run.Problem] = [],
  figures~ : FixedArray[@run.Judged] = [],
  at_end~ : @run.AtEnd = Tested,
) -> (@run.Verdict, Array[(String, Int32)]) {
  (
    @run.judge(kind, cases~, problems~, figures~, at_end~),
    @run.reasons(kind, cases~, problems~, figures~, at_end~).map(it => it.code()),
  )
}

///|
test "ready is only answered by a full run with nothing untested, failed, grave, worse or not comparable" {
  let solved : @run.Problem = { grave: true, unsolved: false, }
  let small : @run.Problem = { grave: false, unsolved: true, }
  assert_eq(judge(problems=[solved, small], figures=[Held]), (Ready, []))
  assert_eq(
    judge(cases=[Passed, Untested]),
    (CannotSay, [("cases_untested", 1)]),
  )
  assert_eq(
    judge(figures=[NotComparable, Held]),
    (CannotSay, [("figures_not_comparable", 1)]),
  )
}

///|
test "not_ready says every reason, and is never softened by what is untested" {
  let grave : @run.Problem = { grave: true, unsolved: true, }
  assert_eq(
    judge(cases=[Failed, Untested, Failed], problems=[grave], figures=[
      Worse,
      UnderFloor,
      NotComparable,
    ]),
    (
      NotReady,
      [
        ("cases_failed", 2),
        ("grave_unsolved", 1),
        ("figures_worse", 1),
        ("figures_under_floor", 1),
        ("cases_untested", 1),
        ("figures_not_comparable", 1),
      ],
    ),
  )
  // What is wrong counts the same after something untested, in a quick run too.
  for kind in [@run.Kind::Full, Quick] {
    assert_eq(
      judge(kind~, cases=[Untested, Failed], problems=[], figures=[]).0,
      NotReady,
    )
    assert_eq(
      judge(kind~, cases=[Untested], problems=[grave], figures=[]).0,
      NotReady,
    )
    assert_eq(
      judge(kind~, cases=[Untested], problems=[], figures=[NotComparable, Worse]).0,
      NotReady,
    )
  }
}

///|
test "a quick run never answers ready" {
  assert_eq(judge(kind=Quick), (CannotSay, [("only_quick", 1)]))
  assert_eq(judge(kind=Quick, cases=[Failed]).0, NotReady)
}
