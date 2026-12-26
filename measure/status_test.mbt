///|
test "status numbers at dotted paths are whole, and a counter gives only this window's work" {
  let status : Json = {
    "links": [
      { "frames": 36, "time": 2.75, "age": -1 },
      { "frames": 2147483647, "time": "4", "age": 2147483648 },
    ],
  }
  assert_eq(@measure.status_number(status, "links.0.frames"), Some(36))
  let last = @measure.status_number(status, "links.1.frames")
  assert_eq(last, Some(2147483647))
  for
    path in [
      "links.1.time", "links.1.age", "links.0.time", "links.0.age", "links.-1", "links",
      "links..frames", "links.0.frames.0", "links.2.frames",
    ] {
    assert_eq(@measure.status_number(status, path), None)
  }
  assert_eq(@measure.counter_rate(Some(2147483522), last, 2500), Some(50))
  assert_eq(@measure.counter_rate(last, Some(1), 2500), None)
  assert_eq(@measure.counter_rate(None, last, 2500), None)
}

///|
test "take bounds both repeat count and time, before multiplying either" {
  assert_eq(@measure.window_ms(6, 5), Some(6000))
  assert_eq(@measure.window_ms(15, 3), Some(15000))
  assert_eq(@measure.window_ms(45, 1), Some(45000))
  assert_eq(@measure.window_ms(1, 20), Some(1000))
  for
    pair in [
      (1, 21),
      (0, 1),
      (1, 0),
      (46, 1),
      (16, 3),
      (2147483647, 2147483647),
    ] {
    assert_eq(@measure.window_ms(pair.0, pair.1), None)
  }
}
