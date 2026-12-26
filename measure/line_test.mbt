///|
test "the bare line is measured in the same minute as the app" {
  let line = elapsed => {
    @measure.bare_line(
      kind="wired",
      p50_us=20,
      p95_us=90,
      kib_s=100,
      elapsed_ms=elapsed,
    )
  }
  assert_true(line(60000) is Measured(_))
  assert_eq(line(60001), Missing)
  assert_eq(line(-1), Missing)
}

///|
test "both directions of a like bare line include the boundary and require all three readings" {
  let line = (a, b, speed) => {
    @measure.bare_line(
      kind="wireless",
      p50_us=a,
      p95_us=b,
      kib_s=speed,
      elapsed_ms=20,
    )
  }
  let x = line(100, 200, 1000)
  let y = line(120, 240, 1200)
  assert_eq(x.difference(y), None)
  assert_eq(y.difference(x), None)
  for z in [line(121, 200, 1000), line(100, 241, 1000), line(100, 200, 1201)] {
    assert_true(x.difference(z) is Some(_))
    assert_eq(z.difference(x), x.difference(z))
  }
  for z in [line(-1, 2, 1), line(2, 1, 1), line(1, 1, 0)] {
    assert_eq(z, Missing)
    assert_true(z.difference(z) is Some(_))
  }
  assert_true(line(0, 0, 2147483647).difference(line(1, 1, 1)) is Some(_))
}
