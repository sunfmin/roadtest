///|
fn figure(
  readings : FixedArray[Int32],
  better~ : @measure.Direction = Lower,
) -> @measure.Figure raise {
  guard @measure.repeats(readings) is Some(repeats) else {
    fail("invalid readings")
  }
  { name: "latency", unit: "ms", better, repeats, }
}

///|
let here : @measure.Conditions = {
  devices: "one",
  line: Local,
  observed: false,
}

///|
test "a project's floor holds whatever the margin" {
  let now = figure([8, 12, 19])
  let same = @measure.compare(
    now,
    Some(figure([10, 10, 10])),
    now=here,
    before=here,
    floor={ at_least: None, at_most: Some(11), },
  )
  assert_eq(same.change, Same)
  assert_true(same.under_floor)
  assert_false(now.under_floor({ at_least: Some(12), at_most: Some(12), }))
  let short = figure([9], better=Higher)
  let missing = @measure.compare(short, None, now=here, before=here, floor={
    at_least: Some(10),
    at_most: None,
  })
  assert_eq(missing.change, NotComparable)
  assert_true(missing.under_floor)
  assert_false(short.under_floor({ at_least: Some(9), at_most: None, }))
  assert_true(short.under_floor({ at_least: Some(1), at_most: Some(8), }))
  assert_true(short.under_floor({ at_least: Some(10), at_most: Some(11), }))
}

///|
test "with too few repeats there is no margin, and the comparison says so" {
  let few = figure([9, 100])
  let many = figure([3, 5, 7])
  for pair in [(few, many), (many, few)] {
    let c = @measure.compare(pair.0, Some(pair.1), now=here, before=here)
    assert_eq(c.change, NotComparable)
    assert_eq(c.margin, None)
    assert_true(c.reason.contains("too few repeats for a margin (2 of 3)"))
  }
}

///|
fn conditions(
  devices : String,
  kind : String,
  speed : Int32,
) -> @measure.Conditions {
  {
    devices,
    observed: false,
    line: @measure.bare_line(
      kind~,
      p50_us=50,
      p95_us=80,
      kib_s=speed,
      elapsed_ms=500,
    ),
  }
}

///|
test "a figure is compared only with one of the same devices, the same kind of line and a like bare line" {
  let a = figure([100, 99, 101])
  let b = figure([9, 10, 11])
  let now = conditions("pair", "wireless", 100)
  let alike = conditions("pair", "wireless", 120)
  assert_eq(@measure.compare(a, Some(b), now~, before=alike).change, Worse)
  for
    before in [
      conditions("other", "wireless", 100),
      conditions("pair", "wired", 100),
      conditions("pair", "wireless", 121),
      conditions("pair", "wireless", 0),
      here,
    ] {
    let c = @measure.compare(a, Some(b), now~, before~)
    assert_eq(c.change, NotComparable)
    assert_false(c.reason.is_empty())
  }
}

///|
test "otherwise the comparison answers not_comparable, which is neither better nor worse" {
  let a = figure([0, 0, 0])
  let b = figure([2147483647, 2147483647, 2147483647])
  let unknown : @measure.Conditions = {
    devices: "",
    line: Missing,
    observed: false,
  }
  for pair in [(a, b), (b, a)] {
    let c = @measure.compare(pair.0, Some(pair.1), now=unknown, before=unknown)
    assert_eq(c.change.code(), "not_comparable")
    assert_false(c.under_floor)
  }
  for
    old in [
      None,
      Some({ ..b, unit: "us", }),
      Some({ ..b, better: Higher, }),
      Some({ ..b, name: "speed", }),
    ] {
    let c = @measure.compare(a, old, now=here, before=here)
    assert_eq(c.change, NotComparable)
    assert_false(c.reason.is_empty())
  }
}

///|
test "figures taken beside an observer in either version are never better, same or worse" {
  let seen = { ..here, observed: true, }
  for pair in [(here, seen), (seen, here), (seen, seen)] {
    for previous in [1, 10, 100] {
      let c = @measure.compare(
        figure([10, 10, 10]),
        Some(figure([previous, previous, previous])),
        now=pair.0,
        before=pair.1,
        floor={ at_most: Some(9), at_least: None, },
      )
      assert_eq(c.change, NotComparable)
      assert_true(c.reason.contains("observer"))
      assert_true(c.under_floor)
    }
  }
  let short = @measure.compare(figure([2]), None, now=seen, before=seen)
  assert_true(
    short.reason.contains("observer") && short.reason.contains("too few"),
  )
}

///|
test "only a change beyond both spreads is better or worse, in the figure's better direction" {
  for direction in [@measure.Lower, Higher] {
    let a = figure([10, 11, 12], better=direction)
    for median in [9, 11, 13] {
      let b = figure([median, median, median], better=direction)
      for pair in [(a, b), (b, a)] {
        let c = @measure.compare(pair.0, Some(pair.1), now=here, before=here)
        assert_eq(c.margin, Some(2))
        assert_eq(c.change.code(), "same")
        assert_true(c.reason.contains("within"))
      }
    }
    let b = figure([8, 8, 8], better=direction)
    let up = @measure.compare(a, Some(b), now=here, before=here)
    let down = @measure.compare(b, Some(a), now=here, before=here)
    let (good, bad) = if direction == Higher { (up, down) } else { (down, up) }
    assert_eq(good.change.code(), "better")
    assert_true(good.reason.contains("improved"))
    assert_eq(bad.change.code(), "worse")
    assert_true(bad.reason.contains("worsened"))
  }
}
