///|
/// `evidence`: takes pictures and the status.
fn answer_evidence(
  world : World,
  verb : @core.EvidenceVerb,
  device~ : String,
  far~ : String?,
  count~ : Int32,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(device)
  ignore(far)
  ignore(count)
  ignore(project)
  not_built("evidence")
}
