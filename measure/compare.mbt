///|
#derive(Eq, Debug)
pub(all) enum Direction {
  Lower
  Higher
}

///|
#derive(Eq, Debug)
pub(all) struct Figure {
  name : String
  unit : String
  better : Direction
  repeats : Repeats
  /// Taken beside an observer that can have changed this very figure.
  observed : Bool
}

///|
/// An opaque key for the devices in their roles. No names or addresses
/// belong in the figures of a release.
#derive(Eq, Debug)
pub(all) struct Conditions {
  devices : String
  line : BareLine
}

///|
#derive(Eq, Debug)
pub(all) enum Change {
  Better
  Same
  Worse
  NotComparable
}

///|
pub fn Change::code(self : Change) -> String {
  match self {
    Better => "better"
    Same => "same"
    Worse => "worse"
    NotComparable => "not_comparable"
  }
}

///|
/// A floor is independent of the comparison, including when there is
/// no margin or no last release at all.
#derive(Eq, Debug)
pub struct Comparison {
  change : Change
  reason : String
  margin : Int32?
  under_floor : Bool
}

///|
/// The project may require both a minimum and a maximum.
#derive(Eq, Debug)
pub(all) struct Floor {
  at_least : Int32?
  at_most : Int32?
}

///|
pub fn Figure::under_floor(
  self : Figure,
  floor : Floor,
) -> Bool where {
  proof_ensure: result => {
    match (floor.at_least, floor.at_most) {
      (Some(lo), Some(hi)) =>
        result == (self.repeats.median < lo || self.repeats.median > hi)
      (Some(lo), None) => result == (self.repeats.median < lo)
      (None, Some(hi)) => result == (self.repeats.median > hi)
      (None, None) => !result
    }
  },
} {
  let value = self.repeats.median
  let low = match floor.at_least {
    Some(lo) => value < lo
    None => false
  }
  let high = match floor.at_most {
    Some(hi) => value > hi
    None => false
  }
  low || high
}

///|
/// Compare the medians with the larger of the two observed spreads.
/// Difference is bounded even when a reading is the largest integer.
fn judge(
  current : Int32,
  last : Int32,
  margin : Int32,
  better : Direction,
) -> Change where {
  proof_require: current >= 0 && last >= 0 && margin >= 0,
  proof_ensure: result => {
    match result {
      Same => current - last <= margin && last - current <= margin
      Better =>
        match better {
          Higher => current - last > margin
          Lower => last - current > margin
        }
      Worse =>
        match better {
          Higher => last - current > margin
          Lower => current - last > margin
        }
      NotComparable => false
    }
  },
} {
  if current - last > margin {
    match better {
      Higher => Better
      Lower => Worse
    }
  } else if last - current > margin {
    match better {
      Higher => Worse
      Lower => Better
    }
  } else {
    Same
  }
}

///|
pub fn compare(
  current : Figure,
  last : Figure?,
  now~ : Conditions,
  before~ : Conditions,
  floor? : Floor,
) -> Comparison {
  let under_floor = floor is Some(floor) && current.under_floor(floor)
  fn cannot(reason : String) -> Comparison {
    { change: NotComparable, reason, margin: None, under_floor, }
  }
  let observed_before = last is Some(old) && old.observed
  if current.observed || observed_before {
    let when = if current.observed && observed_before {
      "in both runs"
    } else if current.observed {
      "in this run"
    } else {
      "in the last release"
    }
    let few = if current.repeats.margin() is None {
      ". There were " + current.repeats.margin_reason() + " in this run"
    } else if last is Some(old) && old.repeats.margin() is None {
      ". There were " + old.repeats.margin_reason() + " in the last release"
    } else {
      ""
    }
    return cannot("the figure was taken beside an observer " + when + few)
  }
  guard current.repeats.margin() is Some(m) else {
    return cannot(current.repeats.margin_reason() + " in this run")
  }
  guard last is Some(last) else {
    return cannot("no such figure in the last release")
  }
  if current.name != last.name ||
    current.unit != last.unit ||
    current.better != last.better {
    return cannot("different figure, unit or better direction")
  }
  guard last.repeats.margin() is Some(n) else {
    return cannot(last.repeats.margin_reason() + " in the last release")
  }
  if now.devices == "" || now.devices != before.devices {
    return cannot("the devices differ or are unknown")
  }
  if now.line.difference(before.line) is Some(reason) {
    return cannot(reason)
  }
  let margin = if m >= n { m } else { n }
  let change = judge(
    current.repeats.median,
    last.repeats.median,
    margin,
    current.better,
  )
  let reason = match change {
    Better => "the median improved by more than the margin"
    Worse => "the median worsened by more than the margin"
    Same => "the medians are within the margin"
    NotComparable => "the medians could not be compared"
  }
  { change, reason, margin: Some(margin), under_floor, }
}
