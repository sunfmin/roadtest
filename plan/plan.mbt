///|
/// What was recorded of a case in a run, the last word on it.
#derive(Eq, Debug)
pub(all) struct Result {
  case_id : String
  outcome : @run.Outcome
  /// Why it is untested, or what was seen.
  why : String?
  /// The finding a failed case left.
  finding : Int32?
}

///|
/// One thing the verdict counts: a case, or a whole area nobody wrote a case
/// for.
#derive(Eq, Debug)
pub(all) struct Need {
  area : @project.Area
  /// `None` for an area without a case, which cannot have been tested.
  case_id : String?
  /// Where it is played.
  on : @project.Side
  /// What to do and to see, as the project says.
  situation : String
  expected : String
  /// What became of it; `untested` when nothing was recorded.
  outcome : @run.Outcome
  why : String?
  finding : Int32?
  /// Whether anything was recorded that counts for the run, `untested` with
  /// its reason too: it says nothing of whether the case was tried.
  recorded : Bool
}

///|
/// The need as an answer shows it.
pub impl ToJson for Need with fn to_json(self) {
  {
    "case": @help.nullable(self.case_id),
    "area": ToJson::to_json(self.area),
    "outcome": ToJson::to_json(self.outcome),
    "why": @help.nullable(self.why),
    "finding": @help.nullable(self.finding),
  }
}

///|
/// Everything the verdict of a run counts, in the order a run takes it. A
/// full run needs each case of each area the app has, and an area with no
/// case is a need nobody can have met. A quick one needs one main case, the
/// cases of the findings that wait for a retest, `waiting`, and whatever
/// else was recorded. A case that does not apply is no need, nor is an area
/// whose every case says so.
pub fn plan(
  kind : @run.Kind,
  app : @project.App,
  results : Array[Result],
  waiting~ : Array[String],
) -> Array[Need] {
  let result = id => results.iter().find_first(it => it.case_id == id)
  let applies = app.cases.filter(it => it.does_not_apply is None)
  let need = (case_ : @project.Case) => {
    let found = result(case_.id)
    {
      area: case_.area,
      case_id: Some(case_.id),
      on: case_.on,
      situation: case_.situation,
      expected: case_.expected,
      outcome: found.map_or(Untested, it => it.outcome),
      why: found.bind(it => it.why),
      finding: found.bind(it => it.finding),
      recorded: found is Some(_),
    }
  }
  let no_case = (area : @project.Area) => {
    area,
    case_id: None,
    on: Device,
    situation: @help.Table::help(area),
    expected: "",
    outcome: Untested,
    why: Some("The project has no case for it."),
    finding: None,
    recorded: false,
  }
  let needs = []
  match kind {
    Full =>
      for area in @project.Area::required(far_side=app.far_side) {
        let cases = applies.filter(it => it.area == area)
        if cases.is_empty() && !app.cases.iter().any(it => it.area == area) {
          needs.push(no_case(area))
        }
        for case_ in cases {
          needs.push(need(case_))
        }
      }
    Quick => {
      let main = applies.filter(it => it.area is Main)
      let main_done = main.iter().any(it => result(it.id) is Some(_))
      for case_ in applies {
        let first = !main_done && main.get(0).map(it => it.id) == Some(case_.id)
        if first || waiting.contains(case_.id) || result(case_.id) is Some(_) {
          needs.push(need(case_))
        }
      }
      if main.is_empty() && !app.cases.iter().any(it => it.area is Main) {
        needs.push(no_case(Main))
      }
    }
  }
  needs
}
