///|
/// One device needs no bare line. On two devices a missing bare line
/// can never count as a match, even against another missing one.
#derive(Eq, Debug)
pub(all) enum BareLine {
  Local
  Missing
  Measured(Line)
}

///|
#derive(Eq, Debug)
pub struct Line {
  kind : String
  p50_us : Int32
  p95_us : Int32
  kib_s : Int32
  elapsed_ms : Int32
}

///|
/// The whole interval, from the earliest reading (app or line) to the
/// last, has to fit in a minute.
fn in_time(
  elapsed_ms : Int32,
) -> Bool where {
  proof_ensure: result => result == (0 <= elapsed_ms && elapsed_ms <= 60000),
} {
  elapsed_ms >= 0 && elapsed_ms <= 60000
}

///|
pub fn bare_line(
  kind~ : String,
  p50_us~ : Int32,
  p95_us~ : Int32,
  kib_s~ : Int32,
  elapsed_ms~ : Int32,
) -> BareLine {
  if kind.trim().is_empty() ||
    kind == "unknown" ||
    p50_us < 0 ||
    p95_us < p50_us ||
    kib_s <= 0 ||
    !in_time(elapsed_ms) {
    Missing
  } else {
    Measured({ kind, p50_us, p95_us, kib_s, elapsed_ms, })
  }
}

///|
/// Neither reading may exceed the smaller by more than one fifth.
/// This is symmetric even at zero and avoids multiplying a reading.
fn like(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: 0 <= a && 0 <= b,
  proof_ensure: result => result == (a - b <= b / 5 && b - a <= a / 5),
} {
  if a >= b {
    a - b <= b / 5
  } else {
    b - a <= a / 5
  }
}

///|
/// Why the two bare lines cannot be compared. All three readings
/// must be alike. A faster line could hide a worse version too.
pub fn BareLine::difference(self : BareLine, other : BareLine) -> String? {
  match (self, other) {
    (Local, Local) => None
    (Missing, _) | (_, Missing) => Some("the bare line was not measured")
    (Local, _) | (_, Local) => Some("only one run had a far side")
    (Measured(a), Measured(b)) =>
      if a.kind != b.kind {
        Some("different kinds of line")
      } else if !like(a.p50_us, b.p50_us) {
        Some("the bare line's round trip p50 differs by more than a fifth")
      } else if !like(a.p95_us, b.p95_us) {
        Some("the bare line's round trip p95 differs by more than a fifth")
      } else if !like(a.kib_s, b.kib_s) {
        Some("the bare line's speed differs by more than a fifth")
      } else {
        None
      }
  }
}
