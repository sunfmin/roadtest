///|
test "the figures of a release are kept in the project, small and without device names" {
  let devices = "00000000000000000000000000000001"
  let f = figure([1, 5, 4])
  let known : @measure.Figures = {
    conditions: { devices, line: Local, observed: false, },
    values: [f],
  }
  let json = known.release()
  assert_eq(json, {
    "devices": Json(devices),
    "line": { "kind": "local" },
    "observed": false,
    "values": {
      "latency": {
        "unit": "ms",
        "better": "lower",
        "count": 3,
        "median": 4,
        "spread": 4,
      },
    },
  })
  assert_eq(@measure.Figures::read(json), Some(known))
  let named = {
    ..known,
    conditions: { devices: "private-name", line: Local, observed: false, },
  }
  assert_false(named.release().stringify().contains("private-name"))
  assert_eq(@measure.Figures::read(named.release()), None)
}

///|
test "a release retains the same minute, direction and measured spread, never a supplied margin" {
  let devices = "0000000000000000000000000000000100000000000000000000000000000002"
  let previous : @measure.Figures = {
    conditions: conditions(devices, "wi-fi", 100),
    values: [figure([11, 13, 9], better=Higher)],
  }
  let json = previous.release()
  assert_eq(@measure.Figures::read(json), Some(previous))
  guard json is Object(record) &&
    record.get("values") is Some(Object(values)) &&
    values.get("latency") is Some(Object(f)) &&
    record.get("line") is Some(Object(line)) else {
    fail("bad release")
  }
  f["margin"] = 0
  guard @measure.Figures::read(json) is Some(read) else {
    fail("valid reading")
  }
  assert_eq(read.values[0].repeats.margin(), Some(4))
  line["elapsed_ms"] = 60001
  guard @measure.Figures::read(json) is Some(late) else { fail("no figure") }
  assert_eq(late.conditions.line, Missing)
  f["count"] = -1
  assert_eq(@measure.Figures::read(json), None)
  f["count"] = 1
  assert_eq(@measure.Figures::read(json), None)
  f["count"] = 3
  f["median"] = 2147483648
  assert_eq(@measure.Figures::read(json), None)
}
