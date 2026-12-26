///|
/// Read only the requested number. Dots separate object keys or array
/// indexes from zero, as in a flow's status check.
pub fn status_number(status : Json, path : String) -> Int32? {
  let mut value = status
  for part in path.split(".") {
    if part.is_empty() {
      return None
    }
    let child = match value {
      Object(fields) => fields.get(part.to_owned())
      Array(items) => natural(part).bind(i => items.get(i))
      _ => None
    }
    guard child is Some(item) else { return None }
    value = item
  }
  let n : Int32 = @json.from_json(value) catch { _ => return None }
  if n < 0 {
    None
  } else {
    Some(n)
  }
}

///|
/// A counter which has started again, or either reading missing, gives
/// no rate. Never count the earlier work as part of this window.
pub fn counter_rate(
  first : Int32?,
  last : Int32?,
  elapsed_ms : Int32,
) -> Int32? where {
  proof_ensure: result => {
    match (first, last, result) {
      (Some(a), Some(b), Some(n)) =>
        a >= 0 &&
        b >= a &&
        elapsed_ms > 0 &&
        n >= 0 &&
        n == (b - a) * 1000 / elapsed_ms
      (_, _, None) => true
      _ => false
    }
  },
} {
  match (first, last) {
    (Some(a), Some(b)) =>
      if a >= 0 && b >= a {
        per_second(b - a, elapsed_ms)
      } else {
        None
      }
    _ => None
  }
}

///|
/// A take has to leave time in the same minute for starting the app,
/// reading the status, and measuring the bare line.
pub fn window_ms(
  seconds : Int32,
  repeat : Int32,
) -> Int32? where {
  proof_ensure: result => {
    match result {
      Some(ms) =>
        seconds >= 1 &&
        seconds <= 45 &&
        repeat >= 1 &&
        repeat <= 20 &&
        seconds * repeat <= 45 &&
        ms == seconds * 1000 &&
        ms >= 1000 &&
        ms <= 45000
      None =>
        seconds < 1 ||
        seconds > 45 ||
        repeat < 1 ||
        repeat > 20 ||
        seconds * repeat > 45
    }
  },
} {
  if seconds < 1 ||
    seconds > 45 ||
    repeat < 1 ||
    repeat > 20 ||
    seconds * repeat > 45 {
    None
  } else {
    Some(seconds * 1000)
  }
}
