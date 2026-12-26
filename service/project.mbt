///|
/// `project`: checks the project's files.
async fn answer_project(
  world : World,
  verb : @core.ProjectVerb,
  project~ : String?,
) -> @core.Answer {
  match verb {
    Check => {
      let (dir, app) = world.project(project)
      Project(dir~, app=ToJson::to_json(app).stringify())
    }
  }
}

///|
/// The project a command works on, and the app it describes: `given`, else
/// the open run's, else the current directory's. Refuses `no_project` where
/// there is no `roadtest/app.json`, `bad_project` naming every fault in it.
async fn World::project(
  self : World,
  given : String?,
) -> (String, @project.App) {
  let dir = match given {
    Some(dir) => dir
    None =>
      match self.store.read(open_run) {
        Some(run) => run.project
        None => "."
      }
  }
  let file = "\{dir}/\{@project.path}"
  let text = @fs.read_text(file) catch {
    error if @async.is_being_cancelled() => raise error
    _ =>
      refuse(
        NoProject,
        "there is no `\{file}` that can be read",
        "give `--project` the app's repository; `\{@core.binary} project --help` says what the file holds",
      )
  }
  match @project.App::read(text) {
    Ok(app) => (@fs.realpath(dir), app)
    Err(faults) =>
      raise Refuse(
        @core.Answer::refuse_all(
          faults.map(message => {
            code: @core.Refusal::BadProject,
            message,
            fix: "correct `\{file}`, then run `\{@core.binary} project check`",
          }),
        ),
      )
  }
}
