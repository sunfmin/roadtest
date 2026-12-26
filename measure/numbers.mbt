///|
/// Decimal digits only. Signs, prefixes, underscores and overflow are
/// all errors in a reading.
fn natural(text : StringView) -> Int32? {
  if text.is_empty() || text.length() > 10 {
    return None
  }
  for c in text {
    guard c is ('0'..<='9') else { return None }
  }
  Some(@string.parse_int(text, radix=10)) catch {
    _ => None
  }
}

///|
/// No partial sum is ever allowed to wrap.
fn add(
  a : Int32,
  b : Int32,
) -> Int32? where {
  proof_ensure: result => {
    match result {
      None => a < 0 || b < 0 || a > 2147483647 - b
      Some(n) => n >= a && n >= b && n == a + b
    }
  },
} {
  if a < 0 || b < 0 || a > 2147483647 - b {
    None
  } else {
    Some(a + b)
  }
}

///|
/// Counts per second, including centiseconds of CPU per second (percent).
/// The difference, not the accumulated counter, must fit when scaled.
pub fn per_second(
  count : Int32,
  elapsed_ms : Int32,
) -> Int32? where {
  proof_ensure: result => {
    match result {
      None => count < 0 || count > 2147483 || elapsed_ms <= 0
      Some(n) => 0 <= n && elapsed_ms > 0 && n == count * 1000 / elapsed_ms
    }
  },
} {
  if count < 0 || count > 2147483 || elapsed_ms <= 0 {
    None
  } else {
    Some(count * 1000 / elapsed_ms)
  }
}
