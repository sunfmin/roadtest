///|
test "only the very build of the run counts: another version, other code, none and one not read say why" {
  let tested = @run.Build::{
    version: "2.4",
    number: Some("7"),
    signature: "arm64:a",
  }
  let why = (seen : @run.Seen) => {
    seen.uncounted(version="2.4", build=Some(tested)).unwrap_or("")
  }
  let other = @run.Seen::There({ ..tested, signature: "arm64:b", })
  let older = @run.Seen::There({ ..tested, version: "2.3", })
  assert_eq(why(There(tested)), "")
  assert_true(why(other).contains("start a new one for that build"))
  assert_true(why(older).contains("tried on 2.3, and the run is of 2.4"))
  assert_true(why(Absent).contains("not installed"))
  assert_true(why(Unread("asleep")).contains("could not be read"))
  // Each reads back as itself.
  for seen in [@run.Seen::There(tested), other, older, Absent, Unread("asleep")] {
    assert_eq(@run.Seen::read(ToJson::to_json(seen)), seen)
  }
  // The first build of the version is the run's, and stays it.
  assert_eq(older.settles(version="2.4", build=None), None)
  assert_eq(other.settles(version="2.4", build=Some(tested)), Some(tested))
  assert_eq(
    @run.Seen::There(tested).settles(version="2.4", build=None),
    Some(tested),
  )
}

///|
test "a run that ended on another build, or on a device not read, is never ready, and says which" {
  let judged = (at_end : @run.AtEnd) => {
    let cases : FixedArray[@run.Outcome] = [Passed]
    (
      @run.judge(Full, cases~, problems=[], figures=[], at_end~),
      @run.reasons(Full, cases~, problems=[], figures=[], at_end~).map(it => {
        it.code().0
      }),
    )
  }
  assert_eq(judged(Tested), (Ready, []))
  assert_eq(judged(Another), (CannotSay, ["another_build"]))
  assert_eq(judged(Unknown), (CannotSay, ["build_unread"]))
}
