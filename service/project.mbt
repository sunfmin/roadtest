///|
/// `project`: checks the project's files.
fn answer_project(
  world : World,
  verb : @core.ProjectVerb,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(project)
  not_built("project")
}
