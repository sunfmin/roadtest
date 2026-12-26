///|
/// One version on one set of devices and one bare line. Spread is the
/// distance from least to greatest, in the figure's own unit.
#derive(Eq, Debug)
pub struct Repeats {
  count : Int32
  median : Int32
  spread : Int32
}

///|
/// Allow as much movement as was seen between any two repeats. With
/// fewer than three there is no middle reading distinct from the ends.
pub fn Repeats::margin(
  self : Repeats,
) -> Int32? where {
  proof_ensure: result => {
    match result {
      None => self.count < 3
      Some(m) => self.count >= 3 && m == self.spread
    }
  },
} {
  if self.count >= 3 {
    Some(self.spread)
  } else {
    None
  }
}

///|
pub fn Repeats::margin_reason(self : Repeats) -> String {
  match self.margin() {
    None => "too few repeats for a margin (\{self.count} of 3)"
    Some(_) => "the spread of \{self.count} repeats"
  }
}

///|
/// A midpoint rounds down, including at the upper bound of a reading.
fn midpoint(
  a : Int32,
  b : Int32,
) -> Int32 where {
  proof_require: 0 <= a && a <= b,
  proof_ensure: result => a <= result && result <= b,
  proof_ensure: result => result - a == (b - a) / 2,
} {
  a + (b - a) / 2
}

///|
/// Repeats must be non-negative. Keep the caller's order intact.
pub fn repeats(values : FixedArray[Int32]) -> Repeats? {
  let ordered = values.copy()
  ordered.sort()
  sorted_repeats(ordered)
}

///|
fn sorted_repeats(
  ordered : FixedArray[Int32],
) -> Repeats? where {
  proof_ensure: result => {
    match result {
      Some(r) =>
        r.count > 0 &&
        r.count == ordered.length() &&
        0 <= r.median &&
        0 <= r.spread &&
        r.spread == ordered[r.count - 1] - ordered[0]
      None => true
    }
  },
} {
  let n = ordered.length()
  if n <= 0 {
    None
  } else {
    let lo = ordered[0]
    let hi = ordered[n - 1]
    let a = ordered[(n - 1) / 2]
    let b = ordered[n / 2]
    if lo >= 0 && lo <= a && a <= b && b <= hi {
      Some({ count: n, median: midpoint(a, b), spread: hi - lo, })
    } else {
      None
    }
  }
}
