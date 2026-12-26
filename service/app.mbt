///|
/// `app`: installs, removes or reads the app on a device.
fn answer_app(
  world : World,
  verb : @core.AppVerb,
  device~ : String,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(device)
  ignore(project)
  not_built("app")
}
