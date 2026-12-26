///|
test "measure takes five six-second windows by default and compares with the last release" {
  let help = manual()
  let args : Array[(Array[String], @core.MeasureVerb)] = [
    (["take"], Take(seconds=6, repeat=5)),
    (["take", "--repeat", "2", "--seconds", "9"], Take(seconds=9, repeat=2)),
    (["compare"], Compare(against="last")),
    (["compare", "--against", "1.2"], Compare(against="1.2")),
  ]
  for pair in args {
    guard help.parse(["measure", ..pair.0]) is Run(Measure, matches) else {
      fail("measure \{pair.0.join(" ")}")
    }
    assert_eq(
      request(help, Measure, matches),
      Some(@core.Request::Measure(pair.1, project=None)),
    )
  }
}
