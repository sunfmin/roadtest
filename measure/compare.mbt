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
pub fn Figure::under_floor(
  self : Figure,
  floor : Int32,
) -> Bool where {
  proof_ensure: result => {
    match self.better {
      Lower => result == (self.repeats.median > floor)
      Higher => result == (self.repeats.median < floor)
    }
  },
} {
  match self.better {
    Lower => self.repeats.median > floor
    Higher => self.repeats.median < floor
  }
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
  floor? : Int32,
) -> Comparison {
  let under_floor = floor is Some(floor) && current.under_floor(floor)
  fn cannot(reason : String) -> Comparison {
    { change: NotComparable, reason, margin: None, under_floor, }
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
