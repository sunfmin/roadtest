///|
test "the bare line's round trip p50 and p95 come from measured replies in any order" {
  let rows = []
  for i in 1..<21 {
    rows.push("64 bytes: icmp_seq=\{i} ttl=42 time=\{21 - i}.051 ms")
  }
  rows.push("64 bytes: icmp_seq=2 ttl=42 time=1000.000 ms (DUP!)")
  rows.push("round-trip min/avg/max/stddev = 1.0/2.0/3.0/4.0 ms")
  assert_eq(@measure.round_trips(rows.join("\n")), Some((10551, 19051)))
  for bad in ["0.0001", "-1", "2147483.648", "4,001"] {
    rows[0] = "64 bytes: icmp_seq=1 ttl=42 time=\{bad} ms"
    assert_eq(@measure.round_trips(rows.join("\n")), None)
  }
}

///|
test "the kind of line follows the route to the far side" {
  let ports =
    #|Hardware Port: Wi-Fi
    #|Device: if1
    #|Hardware Port: USB Ethernet
    #|Device: if0
    #|Hardware Port: Unknown
    #|Device: if2
  assert_eq(@measure.line_kind(" interface: if1\n", ports), Some("wi-fi"))
  assert_eq(@measure.line_kind("interface: if0", ports), Some("ethernet"))
  assert_eq(@measure.line_kind("interface: if2", ports), None)
  assert_eq(@measure.line_kind("interface: if3", ports), None)
  assert_eq(@measure.line_kind("interface: utun0", ""), Some("tunnel"))
  assert_eq(@measure.line_kind("", ports), None)
}
