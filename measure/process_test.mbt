///|
test "CPU is the difference in CPU time for every process of the installed app, including helpers" {
  let first =
    #| 14 1:59.90  1024 /A B.app/Contents/MacOS/Main
    #| 18 0:03.55  100 /A B.app/Contents/Helpers/Worker One
    #| 55 0:03.00  100 /A B.app.old/Contents/MacOS/Main
  let last =
    #| 18 0:04.05  512 /A B.app/Contents/Helpers/Worker One
    #| 14 2:02.90 2048 /A B.app/Contents/MacOS/Main
    #| 55 0:04.00  100 /A B.app.old/Contents/MacOS/Main
  guard @measure.window("/A B.app", first, last, elapsed_ms=2000) is Some(w) else {
    fail("valid snapshots")
  }
  assert_eq(w.processes.length(), 2)
  assert_eq(w.processes[0].executable, "Helpers/Worker One")
  assert_eq(w.processes[0].cpu_percent, Some(25))
  assert_eq(w.processes[1].cpu_percent, Some(150))
  assert_eq(w.cpu_percent, Some(175))
  assert_eq(w.memory_kib, Some(2560))
}

///|
test "ask for the first window of the app itself, never of a helper or a different app" {
  let helpers =
    #| 5 0:00 8 /A.app/Contents/Helpers/B.app/Contents/MacOS/B
    #| 3 0:00 9 /AA.app/Contents/MacOS/AA
  assert_eq(@measure.app_pid("/A.app", helpers), None)
  let both = helpers + "\n7 0:00 9 /A.app/Contents/MacOS/A"
  assert_eq(@measure.app_pid("/A.app", both), Some(7))
}

///|
test "CPU time crosses a day, and is added up before rounding to percent" {
  let a = "1 23:59:59.99 1 /A.app/Contents/a\n2 0:00.0 1 /A.app/Contents/b"
  let b = "1 1-00:00:00 1 /A.app/Contents/a\n2 0:00.01 1 /A.app/Contents/b"
  guard @measure.window("/A.app", a, b, elapsed_ms=2000) is Some(w) else {
    fail("valid snapshots")
  }
  assert_eq(w.cpu_percent, Some(1))
  assert_eq(w.processes[0].cpu_percent, Some(0))
}

///|
test "a new or missing process or a counter going backwards leaves CPU unknown" {
  let a = "7 0:08 1 /A.app/Contents/a"
  let b = "8 0:10 32 /A.app/Contents/b"
  let c = "7 0:07 2 /A.app/Contents/a"
  let d = "7 0:12 1 /A.app/Contents/b"
  for end in [b, c, d, ""] {
    guard @measure.window("/A.app", a, end, elapsed_ms=2000) is Some(w) else {
      fail("a process at the start")
    }
    assert_eq(w.cpu_percent, None)
    assert_eq(w.processes[0].cpu_percent, None)
    if end == b {
      assert_eq(w.memory_kib, Some(32))
      assert_eq(w.processes.length(), 2)
      assert_eq(w.processes[1].memory_kib, None)
    }
  }
}

///|
test "too large or malformed readings never become a smaller figure" {
  assert_eq(@measure.per_second(2147483, 1), Some(2147483000))
  assert_eq(@measure.per_second(2147484, 1), None)
  assert_eq(@measure.per_second(-1, 1), None)
  assert_eq(@measure.per_second(1, 0), None)
  let a = "7 0:08 2147483647 /A.app/Contents/a"
  let b = a + "\n8 0:10 1 /A.app/Contents/b"
  guard @measure.window("/A.app", b, b, elapsed_ms=1000) is Some(w) else {
    fail("two valid readings")
  }
  assert_eq(w.memory_kib, None)
  for
    bad in [
      "0:60", "1:1.234", "-1:00", "357913:56.48", "249-00:00:00", "4294967296:00",
    ] {
    let end = "7 \{bad} 2 /A.app/Contents/a"
    assert_eq(@measure.window("/A.app", a, end, elapsed_ms=1), None)
  }
  for bad in ["-1", "1_000", "2147483648", "4294967296"] {
    let end = "7 0:11 \{bad} /A.app/Contents/a"
    assert_eq(@measure.window("/A.app", a, end, elapsed_ms=1), None)
  }
  assert_eq(@measure.window("/A.app", a, a, elapsed_ms=0), None)
  assert_eq(@measure.window("/A.app", "", "", elapsed_ms=1), None)
}
