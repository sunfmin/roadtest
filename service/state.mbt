///|
/// `state`: moves the app's data aside and back.
fn answer_state(
  world : World,
  verb : @core.StateVerb,
  device~ : String,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(device)
  ignore(project)
  not_built("state")
}
