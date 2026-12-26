///|
/// One ping time in milliseconds, read as integer microseconds.
fn microseconds(text : StringView) -> Int32? {
  let (whole, fraction) = match text.split_once(".") {
    None => (text, "0"[:])
    Some(parts) => parts
  }
  guard natural(whole) is Some(ms) &&
    ms <= 2147483 &&
    natural(fraction) is Some(n) else {
    return None
  }
  let us = match fraction.length() {
    1 => n * 100
    2 => n * 10
    3 => n
    _ => return None
  }
  add(ms * 1000, us)
}

///|
/// Twenty distinct replies give one observation per five percent.
/// Retain neither addresses nor the text of the probe. A lost reply
/// or an unmeasured time makes the bare line incomplete.
pub fn round_trips(text : String) -> (Int32, Int32)? {
  let samples : Map[Int32, Int32] = Map([])
  for line in text.split("\n") {
    guard line.split_once("icmp_seq=") is Some((_, rest)) &&
      rest.split_once(" ") is Some((seq, rest)) &&
      natural(seq) is Some(seq) &&
      !samples.contains(seq) &&
      rest.split_once("time=") is Some((_, time)) &&
      time.split_once(" ms") is Some((time, _)) &&
      microseconds(time) is Some(us) else {
      continue
    }
    samples[seq] = us
  }
  guard samples.length() == 20 else { return None }
  let sorted = samples.values().collect()
  sorted.sort()
  // Nearest rank for p95 is the nineteenth reply of twenty.
  Some((midpoint(sorted[9], sorted[10]), sorted[18]))
}

///|
/// Only the kind of the interface that routes to the far side. Never
/// use a device name, a network name, or an address as a line kind.
pub fn line_kind(route : String, ports : String) -> String? {
  let mut interface = ""
  for line in route.split("\n") {
    if line.trim().strip_prefix("interface:") is Some(name) {
      interface = name.trim().to_owned()
    }
  }
  guard interface != "" else { return None }
  if interface.has_prefix("utun") {
    return Some("tunnel")
  }
  let mut kind = None
  for line in ports.split("\n") {
    if line.trim().strip_prefix("Hardware Port:") is Some(port) {
      let port = port.trim().to_owned()
      kind = if port is ("Wi-Fi" | "AirPort") {
        Some("wi-fi")
      } else if port.contains("Ethernet") || port.contains("LAN") {
        Some("ethernet")
      } else if port.contains("Thunderbolt") {
        Some("thunderbolt")
      } else if port.contains("Bluetooth") {
        Some("bluetooth")
      } else if port.contains("USB") {
        Some("usb")
      } else {
        None
      }
    } else if line.trim().strip_prefix("Device:") is Some(name) &&
      name.trim() == interface {
      return kind
    }
  }
  None
}
