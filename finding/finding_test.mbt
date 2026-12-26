///|
test "a version is newer by its numbers, not by its letters" {
  for
    pair in [
      ("1.10", "1.9"),
      ("1.4", "1.4-beta.2"),
      ("1.4-beta.10", "1.4-beta.9"),
      ("1.4 (12)", "1.4 (9)"),
      ("1.4+12", "1.4 (9)"),
      ("2.0-beta.1", "1.9.9"),
      ("2.0-beta.1", "2.0-alpha.2"),
      ("2.0-rc.1", "2.0-beta.3"),
      ("v1.4.1", "1.4"),
    ] {
    let (later, earlier) = pair
    assert_true(@finding.newer(later, than=earlier), msg=later)
    assert_false(@finding.newer(earlier, than=later), msg=earlier)
  }
  assert_false(@finding.newer("1.4.0", than="1.4"))
  assert_false(@finding.newer("1.4", than="1.4.0"))
}

///|
let whole : Json = {
  "title": "The picture stays black",
  "grave": true,
  "case": "first-connect",
  "device": "spare",
  "version": "1.4",
  "situation": "a fresh install, both on one network",
  "steps": ["open the app", "choose the other Mac"],
  "seen": "a black window",
  "expected": "the other Mac's screen",
  "evidence": ["evidence/1/0.png"],
  "fixed_means": "the screen shows within 5 seconds",
}

///|
test "a finding is one record that reads back whole" {
  guard @finding.Record::read(whole) is Ok(record) else { fail("refused") }
  assert_eq(ToJson::to_json(record), whole)
}

///|
test "a finding is refused until it holds every part, all it lacks named at once" {
  guard @finding.Record::read({
      "title": "  ",
      "grave": "yes",
      "case": "first-connect",
      "steps": [],
      "evidence": ["evidence/1/0.png", ""],
      "severity": "high",
    })
    is Err(faults) else {
    fail("taken")
  }
  assert_eq(faults.map(fault => fault.split(":").to_array()[0].to_owned()), [
    "`title` is missing", "`grave` is missing", "`device` is missing", "`version` is missing",
    "`situation` is missing", "`steps` is missing", "`seen` is missing", "`expected` is missing",
    "`evidence` is missing", "`fixed_means` is missing", "a finding has no field `severity`",
  ])
}

///|
test "only a passed retest of the same case on the same device closes a finding" {
  let retest = (
    state : @finding.State,
    same_case : Bool,
    same_device : Bool,
    newer : Bool,
    passed : Bool,
  ) => state.retested(same_case~, same_device~, newer~, passed~)
  assert_eq(retest(Waiting, true, true, true, true), To(Closed))
  assert_eq(retest(Waiting, true, true, true, false), To(Open))
  assert_eq(retest(Waiting, false, true, true, true), No(OtherCase))
  assert_eq(retest(Waiting, true, false, true, true), No(OtherDevice))
  assert_eq(retest(Waiting, true, true, false, true), No(NotNewer))
  assert_eq(retest(Open, true, true, true, true), No(NotWaiting))
  assert_eq(retest(Closed, true, true, true, false), No(Over))
}

///|
test "a fix makes it wait, and a reason takes it back" {
  let open = @finding.State::Open
  let waiting = @finding.State::Waiting
  let withdrawn = @finding.State::Withdrawn
  assert_eq(open.fixed(newer=true), To(Waiting))
  assert_eq(open.fixed(newer=false), No(NotNewer))
  assert_eq(waiting.fixed(newer=true), No(AlreadyWaiting))
  assert_eq(waiting.withdrawn(reason=true), To(Withdrawn))
  assert_eq(open.withdrawn(reason=false), No(NoReason))
  assert_eq(withdrawn.withdrawn(reason=true), No(Over))
}
