///|
/// `undo`: lists or does the open undos.
fn answer_undo(
  world : World,
  verb : @core.UndoVerb,
  device~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(device)
  not_built("undo")
}
