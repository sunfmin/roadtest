///|
/// One twentieth of the measured speed is a quarter of the variation
/// allowed between two bare lines. Catch a competing transfer before
/// it can account for all of that. With no speed there is no fraction
/// to take. Still name large transfers of at least 1 MiB/s.
pub fn observer_limit(
  kib_s : Int32?,
) -> Int32 where {
  proof_ensure: result => result > 0,
  proof_ensure: result => {
    match kib_s {
      Some(n) => n <= 0 || ((result - 1) * 20 < n && n <= result * 20)
      None => result == 1024
    }
  },
} {
  match kib_s {
    Some(n) => if n > 0 { (n - 1) / 20 + 1 } else { 1024 }
    None => 1024
  }
}

///|
/// Much CPU for a process that only watches, in percent of one core.
pub const OBSERVER_CPU : Int32 = 10

///|
/// Whether an observer can have changed how fast the app starts and what it
/// uses, and not its line alone: one that `records` the screen, moves at
/// least `limit`, or itself takes much CPU. A rate that could not be read is
/// not known to be small.
pub fn observes_all(
  records~ : Bool,
  kib_s~ : Int32?,
  limit~ : Int32,
  cpu_percent~ : Int32,
) -> Bool where {
  proof_ensure: result => {
    match kib_s {
      Some(n) => result == (records || n >= limit || cpu_percent >= 10)
      None => result
    }
  },
} {
  match kib_s {
    Some(n) => records || n >= limit || cpu_percent >= OBSERVER_CPU
    None => true
  }
}

///|
/// Counts are cumulative and can be far larger than a single reading.
/// Only their increases are summed, and checked before scaling.
fn traffic_rate(
  sent : Int64,
  received : Int64,
  ms : Int64,
) -> Int64? where {
  proof_ensure: result => {
    match result {
      Some(n) =>
        sent >= 0L &&
        received >= 0L &&
        ms > 0L &&
        n >= 0L &&
        n == (sent + received) * 1000L / ms
      None => true
    }
  },
} {
  if sent < 0L ||
    received < 0L ||
    ms <= 0L ||
    sent > 9223372036854775L ||
    received > 9223372036854775L - sent {
    None
  } else {
    Some((sent + received) * 1000L / ms)
  }
}

///|
/// External traffic of a process, both directions together.
#derive(Eq, Debug)
pub struct Traffic {
  pid : Int32
  process : String
  kib_s : Int32
  moved : Bool
}

///|
priv struct Counters {
  name : String
  received : Int64
  sent : Int64
  at : Int32?
}

///|
fn byte_count(value : StringView) -> Int64? {
  let value = value.trim()
  guard !value.is_empty() && value.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(@string.parse_int64(value, radix=10)) catch {
    _ => None
  }
}

///|
/// Milliseconds into the day from nettop's clock, which excludes
/// the time taken by SSH to return the readings.
fn traffic_time(time : StringView) -> Int32? {
  guard time.split(":").collect() is [h, m, tail] &&
    natural(h) is Some(h) &&
    h < 24 &&
    natural(m) is Some(m) &&
    m < 60 else {
    return None
  }
  let (seconds, digits) = tail.split_once(".").unwrap_or((tail, ""[:]))
  guard natural(seconds) is Some(s) &&
    s < 60 &&
    digits.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  let fraction = digits.to_owned() + "000"
  guard natural(fraction[:3]) is Some(ms) else { return None }
  Some(((h * 60 + m) * 60 + s) * 1000 + ms)
}

///|
/// Two CSV readings with only bytes_in and bytes_out, one row per
/// process. Names can contain dots. A missing or reset counter leaves
/// the rate unknown. The second answer says whether any were lost.
pub fn traffic(text : String, elapsed_ms~ : Int32) -> (Array[Traffic], Bool) {
  let first : Map[Int32, Counters] = Map([])
  let rates : Array[Traffic] = []
  let mut incomplete = false
  let mut header = false
  for row in text.split("\n") {
    let row = row.trim().trim_end(chars=",")
    if row.is_empty() {
      continue
    }
    if row.contains("bytes_in") && row.contains("bytes_out") {
      header = true
      continue
    }
    let cols = row.split(",").collect()
    let n = cols.length()
    guard n >= 3 else {
      incomplete = true
      continue
    }
    let who = cols[n - 3].trim(chars=" \"")
    guard who.rev_find(".") is Some(dot) &&
      dot > 0 &&
      natural(who[dot + 1:]) is Some(pid) &&
      pid > 0 &&
      byte_count(cols[n - 2]) is Some(received) &&
      byte_count(cols[n - 1]) is Some(sent) else {
      incomplete = true
      continue
    }
    let name = who[:dot].to_owned()
    let at = if n >= 4 { traffic_time(cols[0]) } else { None }
    guard first.get(pid) is Some(a) else {
      first[pid] = { name, received, sent, at, }
      continue
    }
    first.remove(pid)
    let ms = match (at, a.at) {
      (Some(b), Some(a)) => if b >= a { b - a } else { 86400000 - a + b }
      _ => elapsed_ms
    }
    guard name == a.name &&
      ms > 0 &&
      ms <= 10000 &&
      sent >= a.sent &&
      received >= a.received &&
      traffic_rate(sent - a.sent, received - a.received, ms.to_int64())
      is Some(rate) &&
      rate / 1024L <= 2147483647L else {
      incomplete = true
      continue
    }
    rates.push({
      pid,
      process: name,
      kib_s: (rate / 1024L).to_int(),
      moved: rate > 0L,
    })
  }
  (rates, !header || !first.is_empty() || incomplete)
}
