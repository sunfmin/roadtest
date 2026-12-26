///|
/// Convert only short, forward intervals. A clock adjustment never
/// turns into a fast launch or a high transfer rate.
fn since_ms(start : Int64) -> Int32 {
  let end = @async.now()
  if start < 0L || end < start || end - start > 2147483647L {
    -1
  } else {
    (end - start).to_int()
  }
}

///|
/// Recheck the minute after measuring the app. A slow run can leave a
/// valid probe outside its minute.
priv struct Probe {
  kind : String
  p50_us : Int32
  p95_us : Int32
  kib_s : Int32
}

///|
/// Read the address the far end of this very SSH reach accepted. The
/// name in the registration may be a login or a local SSH alias.
async fn World::probe(
  self : World,
  near : @device.Device,
  remote : @device.Device,
) -> Result[Probe, String] {
  let connection = self.run(remote, ["printenv", "SSH_CONNECTION"], limit=2)
  guard connection.code == 0 &&
    connection.out.trim().split(" ").collect() is [_, _, ip, _] &&
    ip != "" &&
    ip.iter().all(c => c is ('0'..<='9' | 'a'..<='f' | 'A'..<='F' | '.' | ':')) else {
    return Err("the SSH reach did not name the far end of its line")
  }
  let ip = ip.to_owned()
  let ipv6 = ip.contains(":")
  let route = self.run(
    near,
    ["route", "-n", "get", if ipv6 { "-inet6" } else { "-inet" }, ip],
    limit=2,
  )
  let ports = self.run(near, ["networksetup", "-listallhardwareports"], limit=2)
  guard route.code == 0 &&
    ports.code == 0 &&
    @measure.line_kind(route.out, ports.out) is Some(kind) else {
    return Err("the kind of line to the far side is unknown")
  }
  // Finish the ping before loading the line with the transfer.
  let ping = self.run(
    near,
    [if ipv6 { "ping6" } else { "ping" }, "-n", "-c", "20", "-i", "0.2", ip],
    limit=7,
  )
  guard ping.code == 0 &&
    @measure.round_trips(ping.out) is Some((p50_us, p95_us)) else {
    return Err("too few replies for the bare line's round trip p50 and p95")
  }
  // Count every byte at the receiver. This is end-to-end speed over
  // the same reach, including SSH startup. Neither end writes a file.
  let payload = String::make(8388608, 'x')
  let start = @async.now()
  let transfer = self.run(
    remote,
    ["wc", "-c"],
    input=payload,
    limit=5,
    uncompressed=true,
  )
  guard transfer.code == 0 &&
    transfer.out.trim() == "8388608" &&
    @measure.per_second(8192, since_ms(start)) is Some(kib_s) &&
    kib_s > 0 else {
    return Err("the bounded transfer over SSH did not finish in time")
  }
  Ok({ kind, p50_us, p95_us, kib_s, })
}

///|
async fn World::probe_line(
  self : World,
  device : @device.Device,
  far : @device.Device,
) -> Result[Probe, String] {
  let (near, remote) = match (device.reach, far.reach) {
    (Local, Ssh) => (device, far)
    (Ssh, Local) => (far, device)
    _ => return Err("the bare line needs this Mac and a Mac reached over SSH")
  }
  @async.with_timeout_opt(12000, () => self.probe(near, remote)).unwrap_or(
    Err("the bare line did not answer in twelve seconds"),
  )
}
