///|
test "median and spread are in the original unit even near the largest reading" {
  let values : FixedArray[Int32] = [2147483647, 2147483630, 2147483639, 3]
  guard @measure.repeats(values) is Some(figures) else { fail("four repeats") }
  assert_eq(figures.count, 4)
  assert_eq(figures.median, 2147483634)
  assert_eq(figures.spread, 2147483644)
  assert_eq(values[0], 2147483647)
}

///|
test "no margin until three repeats, then the measured spread even when zero" {
  assert_eq(@measure.repeats([]), None)
  assert_eq(@measure.repeats([1, -1, 2]), None)
  guard @measure.repeats([0]) is Some(one) &&
    @measure.repeats([5, 9]) is Some(two) &&
    @measure.repeats([5, 9, 6]) is Some(three) &&
    @measure.repeats([0, 0, 0]) is Some(still) else {
    fail("non-negative repeats")
  }
  assert_eq(one.margin(), None)
  assert_eq(two.margin(), None)
  assert_eq(two.margin_reason(), "too few repeats for a margin (2 of 3)")
  assert_eq(three.median, 6)
  assert_eq(three.margin(), Some(4))
  assert_eq(three.margin_reason(), "the spread of 3 repeats")
  assert_eq(still.margin(), Some(0))
}

///|
test "at most half the repeats lie strictly on either side of the median" {
  @quickcheck.check(fn(values : Array[UInt32]) {
    let samples = [
      0,
      2147483647,
      ..values.map(x => (x >> 1).reinterpret_as_int()),
    ]
    guard @measure.repeats(FixedArray::from_array(samples)) is Some(r) else {
      return false
    }
    let half = samples.length() / 2
    samples.filter(x => x < r.median).length() <= half &&
    samples.filter(x => x > r.median).length() <= half &&
    r.spread == 2147483647
  })
}
