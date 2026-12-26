///|
/// Where a project keeps its flows, under its repository.
let flows_path : String = "roadtest/flows"

///|
/// `flow`: checks, plays or records a flow.
async fn answer_flow(
  world : World,
  verb : @core.FlowVerb,
  name~ : String?,
  project~ : String?,
) -> @core.Answer {
  match (verb, name) {
    (Check, _) => world.check_flows(name, project)
    (_, None) =>
      raise Refuse(
        @core.Answer::usage(
          "`flow play` and `flow record` need the flow's name",
          command="flow",
        ),
      )
    (Play, Some(name)) => world.play_flow(name, project)
    (Record, Some(name)) =>
      world.record_flow(
        name,
        project,
        @utf8.decode_lossy(@stdio.stdin.read_all()),
      )
  }
}

///|
/// The file of the flow `name` in the project `dir`: a plain name, so that
/// it never leads out of the project.
fn flow_file(dir : String, name : String) -> String raise {
  let plain = name
    .iter()
    .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_'))
  guard plain && name != "" else {
    refuse(
      NoFlow,
      "`\{name}` is no name for a flow",
      "name it by letters, digits, `-` and `_`, without `.flow`",
    )
  }
  "\{dir}/\{flows_path}/\{name}.flow"
}

///|
/// The faults of the flow `name`, each with its line, as the refusal tells
/// them.
fn flow_faults(
  name : String,
  faults : FixedArray[@flow.Fault],
) -> Array[@core.Fault] {
  let out : Array[@core.Fault] = []
  for fault in faults {
    out.push({
      code: BadFlow,
      message: "\{name}:\{fault.line}: \{fault.message}",
      fix: "correct the line; `\{@core.binary} flow --help` says what a flow holds",
    })
  }
  out
}

///|
/// The steps `text` says, or a refusal naming every fault before anything is
/// played.
fn steps_in(name : String, text : String) -> FixedArray[@flow.Step] raise {
  match @flow.parse(text) {
    Steps(steps) => steps
    Faults(faults) =>
      raise Refuse(@core.Answer::refuse_all(flow_faults(name, faults)))
  }
}

///|
/// The text of the flow `name` of the project `dir`.
async fn flow_text(dir : String, name : String) -> String {
  let file = flow_file(dir, name)
  @fs.read_text(file) catch {
    error if @async.is_being_cancelled() => raise error
    _ =>
      refuse(
        NoFlow,
        "there is no flow `\{file}` that can be read",
        "run `\{@core.binary} flow check` for those there are",
      )
  }
}

///|
/// `flow check`: the flow `name`, or all of the project's, every fault of
/// every one named at once.
async fn World::check_flows(
  self : World,
  name : String?,
  project : String?,
) -> @core.Answer {
  let (dir, _) = self.project(project)
  let names = match name {
    Some(name) => [name]
    None => {
      let files = if @fs.exists("\{dir}/\{flows_path}") {
        @fs.readdir("\{dir}/\{flows_path}")
      } else {
        []
      }
      let names = files.filter_map(file => {
        file.strip_suffix(".flow").map(name => name.to_owned())
      })
      names.sort()
      names
    }
  }
  let faults : Array[@core.Fault] = []
  let flows : Array[Json] = []
  for name in names {
    match @flow.parse(flow_text(dir, name)) {
      Faults(found) => faults.append(flow_faults(name, found))
      Steps(steps) =>
        flows.push({
          "name": Json(name),
          "steps": Json(steps.length()),
          "far": Json(@flow.needs_far(steps)),
          "status": Json(@flow.needs_status(steps)),
        })
    }
  }
  if faults.length() > 0 {
    raise Refuse(@core.Answer::refuse_all(faults))
  }
  FlowsChecked(flows=Json(flows).stringify())
}

///|
/// `flow play`: the project's flow on the open run's devices.
async fn World::play_flow(
  self : World,
  name : String,
  project : String?,
) -> @core.Answer {
  let (dir, app) = self.project(project)
  let steps = steps_in(name, flow_text(dir, name))
  let essence = @flow.essence(steps)
  let passed = self.store
    .read(tx => flow_passed(tx, app=app.bundle_id, flow=name, steps=essence))
    .map(on_build)
  let (played, json, build) = self.play_on_run(name, steps, app, passed?)
  let fault = short_of_passing(name, played)
  if fault is None {
    self.store.write(dry_run=false, tx => {
      add_flow_passed(tx, app=app.bundle_id, flow=name, steps=essence, build~)
    })
    |> ignore
  }
  FlowPlayed(played=Json(json).stringify(), fault~)
}

///|
/// A side of a flow on `device`.
fn World::side(
  self : World,
  device : @device.Device,
  app : @project.App,
) -> Side {
  {
    device,
    cua: self.cua(device),
    app,
    quiet,
    patience,
    waited: 0,
    fronted: false,
    acted: 0,
  }
}

///|
/// The build a flow passed on, in words.
fn on_build(seen : @run.Seen) -> String {
  match seen {
    There({ version, number: Some(number), .. }) => "on \{version} (\{number})"
    There({ version, .. }) => "on \{version}"
    Absent | Unread(_) => "on a build that could not be read"
  }
}

///|
/// Why a played flow is not passed, `None` when it is: its answer keeps the
/// steps, and its exit code is this fault's.
fn short_of_passing(name : String, played : Array[Played]) -> @core.Fault? {
  for one in played {
    match one.came {
      Failed(failure, seen) =>
        return Some({
          code: FlowFailed,
          message: "the flow `\{name}` failed at line \{one.line}, \{failure.code()}: \{seen}",
          fix: match one.cause {
            Some((App, why)) =>
              "likelier the app: \{why}. See it once more by hand, then `\{@core.binary} finding --help`"
            _ if failure is Refused => next_try(one.step.act)
            Some((Script, why)) =>
              "likelier the script: \{why}. `\{@core.binary} help doubt` has the usual mistakes"
            _ =>
              "nothing speaks yet for the script or for the app: look at the pictures of `evidence`, then `\{@core.binary} help doubt`"
          },
        })
      Untested(why) =>
        return Some({
          code: FlowUntested,
          message: "the flow `\{name}` is untested from line \{one.line}: \{why}",
          fix: "take away what is in the way, then play it again: an untested step has not passed",
        })
      Passed | NotPlayed => ()
    }
  }
  let acts = played.filter(one => !(one.step.act is Wait)).length()
  if acts > 0 && !played.iter().any(one => one.proves) {
    return Some({
      code: FlowUntested,
      message: "the flow `\{name}` is untested: all it checks was so before its acts, so they may have done nothing",
      fix: "give a step a check that is not so before its act and is so after it, such as a text only the result shows; or an act that is missing, such as `key return` after a text",
    })
  }
  None
}

///|
/// What to try when the driver did not carry `act` out: another way to the
/// same thing, since the same one again fails the same.
fn next_try(act : @flow.Act) -> String {
  let other = match act {
    Set(_, _) =>
      "try `type`, which sends keys instead, or the app's own shortcut for the field by `key`, then one `key` for each letter"
    Type(_, _) | TypeSecret(_) =>
      "try `set`, which writes into the field without the keyboard, or `press` the field first"
    Press(_) | PressFirst(_) | Pick(_, _) =>
      "try the same by the app's menus with `menu`, or by its shortcut with `key`"
    Key(_, _, _) => "try the same by the app's menus with `menu`"
    Menu(_) | StatusItem(_) | Wait =>
      "try the control of the window that does the same"
  }
  "the driver did not carry the act out, which says nothing of the app: \{other}. `controls` of `\{@core.binary} evidence take` has what each control takes"
}

///|
/// `flow record`: plays the steps on stdin and adds those that passed to the
/// project's flow, so that a file is made of nothing that was not seen to
/// work. One that does not pass ends it, and those after it are not played.
async fn World::record_flow(
  self : World,
  name : String,
  project : String?,
  text : String,
) -> @core.Answer {
  let (dir, app) = self.project(project)
  let file = flow_file(dir, name)
  let steps = steps_in("stdin", text)
  let (played, json, _) = self.play_on_run(name, steps, app)
  let passed = played.map(played => played.came is Passed)
  let kept = @flow.kept(steps, FixedArray::from_array(passed))
  if kept != "" {
    @fs.mkdir("\{dir}/\{flows_path}", recursive=true, allow_existing=true)
    // The last line of a file written by hand may have no end.
    let kept = if @fs.exists(file) &&
      @fs.read_text(file) is there &&
      there != "" &&
      !there.has_suffix("\n") {
      "\n" + kept
    } else {
      kept
    }
    @fs.write_text(file, kept, append=true, create_mode=OpenOrCreate)
  }
  json["file"] = Json(file)
  json["kept"] = Json(passed.filter(passed => passed).length())
  FlowPlayed(
    played=Json(json).stringify(),
    fault=short_of_passing(name, played),
  )
}

///|
/// Plays `steps` on the devices of the open run. The first failure's
/// evidence is taken and recorded before the answer.
async fn World::play_on_run(
  self : World,
  name : String,
  steps : FixedArray[@flow.Step],
  app : @project.App,
  passed? : String,
) -> (Array[Played], Map[String, Json], @run.Seen) {
  guard self.store.read(open_run) is Some(run) else {
    refuse(
      NoRun,
      "a flow is played on the open run's devices, and no run is open",
      "run `\{@core.binary} run --help`, then start one",
    )
  }
  let device = self.device(run.device, Play)
  self.unblocked(device.name)
  let here = self.side(device, app)
  let far = match run.far {
    None => None
    Some(name) => {
      let device = self.device(name, Read)
      Some(self.side(device, app))
    }
  }
  let sides = match far {
    Some(far) => [(here.device, here.cua), (far.device, far.cua)]
    None => [(here.device, here.cua)]
  }
  defer @async.protect_from_cancel(() => {
    for side in sides {
      side.1.end() catch {
        _ => ()
      }
    }
  })
  let evidence : Ref[Array[Json]] = Ref([])
  let played = play(steps, here, far, passed?, () => {
    evidence.val = self.evidence(sides, app, 5, Some(run.id))
  })
  let (build, far_build) = self.both_seen(
    run.device,
    run.far,
    app,
    needed=false,
  )
  let run = self.store.write(dry_run=false, tx => {
      settle_build(tx, run_row(tx, run.id).unwrap_or(run), build)
    }).0
  let outcome = match short_of_passing(name, played) {
    Some({ code: FlowFailed, .. }) => @run.Outcome::Failed
    Some(_) => Untested
    None => Passed
  }
  (
    played,
    {
      "flow": Json(name),
      "run": Json(run.id),
      "outcome": ToJson::to_json(outcome),
      "proves_little": Json(played.filter(one => one.already).length()),
      "steps": Json(played.map(Played::json)),
      "evidence": Json(evidence.val),
      "build": Json(build),
      "far_build": @help.nullable(far_build),
      "uncounted": @help.nullable(run.uncounted(build)),
    },
    build,
  )
}

///|
/// A step as its answer shows it: a failure by its name, what was read, and
/// the likelier cause first.
fn Played::json(self : Played) -> Json {
  let out : Map[String, Json] = {
    "line": Json(self.step.line),
    "step": Json(self.step.text),
    "ms": Json(self.ms),
  }
  match self.came {
    Passed => {
      out["outcome"] = "passed"
      if self.already {
        out["note"] = "what it wants was so before the act: this proves little"
      }
    }
    Failed(failure, seen) => {
      out["outcome"] = "failed"
      if self.cause is Some((cause, why)) {
        out["likelier"] = Json(cause.code())
        out["because"] = Json(why)
      }
      out["failure"] = Json(failure.code())
      out["seen"] = Json(seen)
      out["at_line"] = Json(self.line)
    }
    Untested(why) => {
      out["outcome"] = "untested"
      out["why"] = Json(why)
    }
    NotPlayed => out["outcome"] = "not_played"
  }
  if !(self.came is NotPlayed) {
    out["looking_ms"] = Json(self.ms - self.acted - self.waited - self.resulted)
    out["act_ms"] = Json(self.acted)
    out["waited_for_idle_ms"] = Json(self.waited)
    out["result_ms"] = Json(self.resulted)
  }
  if self.fronted {
    out["took_front"] = Json(true)
  }
  Json(out)
}
