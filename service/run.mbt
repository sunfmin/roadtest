///|
/// `run`: start, shows or ends a run.
fn answer_run(world : World, verb : @core.RunVerb) -> @core.Answer {
  ignore(world)
  ignore(verb)
  not_built("run")
}

///|
/// `next`: the one thing to do now.
fn answer_next(world : World, project~ : String?) -> @core.Answer {
  ignore(world)
  ignore(project)
  not_built("next")
}

///|
/// `result`: records what became of a case.
fn answer_result(
  world : World,
  case~ : String,
  outcome~ : @run.Outcome,
  why~ : String?,
  finding~ : Int32?,
) -> @core.Answer {
  ignore(world)
  ignore(case)
  ignore(outcome)
  ignore(why)
  ignore(finding)
  not_built("result")
}
