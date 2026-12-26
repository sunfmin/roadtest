///|
test "much traffic starts at one twentieth of the measured speed, rounded up" {
  assert_eq(@measure.observer_limit(Some(2000)), 100)
  assert_eq(@measure.observer_limit(Some(2001)), 101)
  assert_eq(@measure.observer_limit(Some(1)), 1)
  assert_eq(@measure.observer_limit(Some(2147483647)), 107374183)
  assert_eq(@measure.observer_limit(None), 1024)
}

///|
test "traffic sums both directions of a process from byte differences over the sample alone" {
  let csv =
    #|time,,bytes_in,bytes_out,
    #|23:59:59.900000,Transfer.Task.19,4000000000,20,
    #|23:59:59.900000,Peer.7,7,1234,
    #|00:00:00.900000,Peer.7,7,1234,
    #|00:00:00.900000,Transfer.Task.19,4001048576,524308,
  let (rates, lost) = @measure.traffic(csv, elapsed_ms=3000)
  assert_false(lost)
  assert_eq(rates.length(), 2)
  assert_eq(rates[0].kib_s, 0)
  assert_false(rates[0].moved)
  assert_eq(rates[1].pid, 19)
  assert_eq(rates[1].process, "Transfer.Task")
  assert_eq(rates[1].kib_s, 1536)
}

///|
test "an absent, reset, reused or unbounded byte counter is unknown" {
  let start = ",bytes_in,bytes_out,\nWorker.4,1000,20,\n"
  for
    last in [
      "", "Worker.4,0,25,", "Other.4,1002,26,", "Worker.4,9223372036854775807,20,",
      "Worker.4,not-a-count,20,",
    ] {
    let (rates, lost) = @measure.traffic(start + last, elapsed_ms=1000)
    assert_true(lost)
    assert_true(rates.is_empty())
  }
  let (rates, lost) = @measure.traffic(
    start + "Worker.4,5096,20,",
    elapsed_ms=2000,
  )
  assert_false(lost)
  assert_eq(rates[0].kib_s, 2)
}
