///|
/// `disturb`: puts a condition on a device.
fn answer_disturb(
  world : World,
  condition~ : @device.Condition,
  device~ : String,
  seconds~ : Int32?,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(condition)
  ignore(device)
  ignore(seconds)
  ignore(project)
  not_built("disturb")
}
