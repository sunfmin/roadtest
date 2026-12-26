///|
/// A run with all its verdict rests on, read anew each time.
priv struct Standing {
  run : RunRow
  app : @project.App
  needs : Array[@plan.Need]
  results : Array[ResultRow]
  /// Every finding of the project seen up to this run.
  findings : Array[FindingRow]
  retests : Array[FindingRow]
  compared : Compared
  verdict : @run.Verdict
  reasons : Array[@run.Reason]
}

///|
/// Whether `run` can test `finding` again: said to be fixed in its version
/// or an earlier one, that version newer than the one it was seen in, and
/// the finding's own device among the run's.
fn can_retest(run : RunRow, finding : FindingRow) -> Bool {
  finding.state is Waiting &&
  has_fix(run, finding) &&
  on_its_device(run, finding)
}

///|
/// Whether the version of `run` is one that is said to fix `finding`.
fn has_fix(run : RunRow, finding : FindingRow) -> Bool {
  @finding.newer(run.version, than=finding.record.version) &&
  !(finding.fixed_in is Some(fix) && @finding.newer(fix, than=run.version))
}

///|
fn on_its_device(run : RunRow, finding : FindingRow) -> Bool {
  run.device == finding.record.device || run.far == Some(finding.record.device)
}

///|
/// What the run's device held as it ended; one that ended without being read
/// is `Unknown`.
fn RunRow::at_end(self : RunRow) -> @run.AtEnd {
  match (self.end_build, self.ended_at) {
    (Some(seen), _) => seen.at_end(version=self.version, build=self.build)
    (None, Some(_)) => Unknown
    (None, None) => StillOpen
  }
}

///|
/// How `run` stands now.
async fn World::standing(self : World, run : RunRow) -> Standing {
  let (_, app) = self.project(Some(run.project))
  let (results, findings) = self.store.read(tx => {
    (result_rows(tx, run.id), finding_rows(tx, through=run))
  })
  let retests = findings.filter(it => can_retest(run, it))
  let needs = @plan.plan(
    run.kind,
    app,
    results.map(it => {
      case_id: it.case_id,
      outcome: it.outcome,
      why: it.why,
      finding: it.finding,
    }),
    waiting=retests.map(it => it.record.case_id),
  ).map(need => {
    // Tried on another build it is untested, as if not recorded. One
    // recorded `untested` keeps its own reason.
    if need.outcome is Untested {
      return need
    }
    match results.iter().find_first(it => need.case_id == Some(it.case_id)) {
      Some(row) if run.uncounted(row.build) is Some(why) =>
        { ..need, outcome: Untested, why: Some(why), recorded: false, }
      _ => need
    }
  })
  let compared = self.compared(run, app)
  let cases = FixedArray::from_array(needs.map(it => it.outcome))
  let problems = FixedArray::from_array(
    findings.map(it => @run.Problem::{
      grave: it.record.grave,
      unsolved: it.state.unsolved(),
    }),
  )
  let figures = FixedArray::from_array(compared.figures.map(it => it.judged))
  let at_end = run.at_end()
  {
    run,
    app,
    needs,
    results,
    findings,
    retests,
    compared,
    verdict: @run.judge(run.kind, cases~, problems~, figures~, at_end~),
    reasons: @run.reasons(run.kind, cases~, problems~, figures~, at_end~),
  }
}

///|
/// The run as `show` and `end` answer it.
impl ToJson for Standing with fn to_json(self) {
  guard ToJson::to_json(self.run) is Object(run) else { Json::null() }
  run["verdict"] = ToJson::to_json(self.verdict)
  run["reasons"] = ToJson::to_json(self.reasons)
  run["cases"] = ToJson::to_json(self.needs)
  Json::object(run)
}

///|
/// The open run, or the refusal `no_run`.
fn World::open(self : World) -> RunRow raise {
  match self.store.read(open_run) {
    Some(run) => run
    None =>
      refuse(
        NoRun,
        "no run is open",
        "a run is started by a person's word: `\{@core.binary} run start --help`",
      )
  }
}

///|
/// The run a command that names none is about: the open one, else the last;
/// of the project at `project` when one is given.
async fn World::current(self : World, project : String?) -> RunRow? {
  let dir = match project {
    Some(_) => Some(self.project(project).0)
    None => None
  }
  self.store.read(tx => {
    if dir is None && open_run(tx) is Some(run) {
      return Some(run)
    }
    last_run(tx, project?=dir)
  })
}

///|
/// `run`: starts, shows or ends a run.
async fn answer_run(world : World, verb : @core.RunVerb) -> @core.Answer {
  match verb {
    Start(kind~, version~, device~, far~, project~, dry_run~) =>
      world.start_run(kind~, version~, device~, far~, project~, dry_run~)
    Show(id~) => {
      let run = match id {
        Some(id) => world.store.read(tx => run_row(tx, id))
        None => world.current(None)
      }
      guard run is Some(run) else {
        refuse(
          NotThere,
          match id {
            Some(id) => "there is no run \{id}"
            None => "there is no run yet"
          },
          "`\{@core.binary} run show` without a number answers the last one; a run is started by a person's word",
        )
      }
      RunShown(run=ToJson::to_json(world.standing(run)).stringify())
    }
    End(dry_run~) => world.finish_run(dry_run~)
  }
}

///|
async fn World::start_run(
  self : World,
  kind~ : @run.Kind,
  version~ : String,
  device~ : String,
  far~ : String?,
  project~ : String?,
  dry_run~ : Bool,
) -> @core.Answer {
  let usage = message => {
    raise Refuse(@core.Answer::usage(message, command="run"))
  }
  let version = version.trim().to_owned()
  if @run.file_name(version) is None {
    usage(
      "`\{version}` is no version: it is of letters, digits, spaces and `.-_+()`, a letter or digit first",
    )
  }
  let still_none = (open : RunRow?) => {
    if open is Some(run) {
      refuse(
        RunOpen,
        "run \{run.id}, of \{run.version}, is open",
        "go on with it, `\{@core.binary} next`, or end it, `\{@core.binary} run end`; a new test build of \{run.version} needs a new run too, since what was passed was passed by other code",
      )
    }
  }
  still_none(self.store.read(open_run))
  let (dir, app) = self.project(project)
  let side = self.registered(device)
  if far is Some(far) {
    if !app.far_side {
      usage("the project says the app has no far side, so `--far` is left out")
    }
    if far == device {
      usage("`--far` is another device than `--device`")
    }
    self.registered(far) |> ignore
  } else if app.far_side {
    usage(
      "the app works between two devices: `--far` names the one a result is read on",
    )
  }
  // An iPhone's app cannot be read: its run starts, and is never `ready`.
  let (now, far_build) = self.both_seen(
    device,
    far,
    app,
    needed=!(side.platform is IPhone),
  )
  let build = match now {
    There(there) if there.version != version =>
      refuse(
        OtherBuild,
        "`\{device}` has \{app.name} \{named_build(there)}, not \{version}",
        "install the package of \{version}, `\{@core.binary} app install <PATH> --device \{device}`, or start the run of the version that is there, `--version \{@device.quoted(there.version)}`",
      )
    There(there) => Some(there)
    _ => None
  }
  let systems : Map[String, Json] = { "device": self.system(device) }
  if far is Some(far) {
    systems["far"] = self.system(far)
  }
  let (run, changed) = self.settle(dry_run~, tx => {
    still_none(open_run(tx))
    add_run(
      tx,
      kind~,
      version~,
      device~,
      far~,
      project=dir,
      build?,
      far_build?,
      systems=Json(systems),
    )
  })
  let run : Json = { "run": ToJson::to_json(run) }
  Written(
    written=run.stringify(),
    changed~,
    undo=[],
    irreversible=Some("a run is ended, never taken back"),
  )
}

///|
/// Ends the open run. The project's file is written first: a run cut off
/// here is still open, and ending it again writes the same.
async fn World::finish_run(self : World, dry_run~ : Bool) -> @core.Answer {
  let run = self.open()
  let (_, app) = self.project(Some(run.project))
  let seen = self.seen_if_read(run.device, app)
  // Judged as it will stand once it has ended.
  let standing = self.standing({
    ..run,
    build: seen.settles(version=run.version, build=run.build),
    end_build: Some(seen),
  })
  let release = match (run.kind, @run.file_name(run.version)) {
    (Full, Some(name)) => Some(self.write_release(standing, name, dry_run~))
    _ => None
  }
  let (run, changed) = self.settle(dry_run~, tx => {
    match open_run(tx) {
      Some(now) if now.id == run.id => end_run(tx, now, seen)
      _ =>
        refuse(
          NoRun,
          "run \{run.id} was ended by another command",
          "run `\{@core.binary} run show \{run.id}`",
        )
    }
  })
  if !dry_run {
    // A page written before the end is not the run's last word.
    @fs.remove(self.report_path(run), allow_missing=true)
  }
  let removed = self.prune(dry_run~)
  let written : Json = {
    "run": Json({ ..standing, run, }),
    "release": @help.nullable(release),
    "evidence_removed": ToJson::to_json(removed),
  }
  Written(
    written=written.stringify(),
    changed~,
    undo=[],
    irreversible=Some(
      "an ended run is not opened again; the file it wrote is the repository's to take back",
    ),
  )
}

///|
/// Writes the verdict and the figures of a full run into the project, and
/// answers the file's path. Nothing in it can name a device: the figures
/// hold a random key for each.
async fn World::write_release(
  self : World,
  standing : Standing,
  name : String,
  dry_run~ : Bool,
) -> String {
  let dir = "\{standing.run.project}/\{releases_path}"
  let path = "\{dir}/\{name}"
  let day = self.store.read(today)
  let text = @run.Release::{
    version: standing.run.version,
    day,
    verdict: standing.verdict,
    reasons: FixedArray::from_array(standing.reasons),
    figures: standing.compared.kept.stringify(),
  }.text()
  if !dry_run {
    @fs.mkdir(dir, recursive=true, allow_existing=true)
    let draft = "\{path}.new"
    @fs.write_text(draft, text, create_mode=CreateOrTruncate)
    @fs.rename(draft, path, replace=true)
  }
  path
}

///|
/// Removes the evidence of the oldest runs, as `run` decides, and answers
/// how many pieces. A piece whose file is already gone is forgotten too.
async fn World::prune(self : World, dry_run~ : Bool) -> Int32 {
  let dir = "\{self.data_dir()}/evidence/"
  let old = self.store.read(tx => {
    let unsolved = finding_rows(tx).filter(it => it.state.unsolved())
    let newest = last_run(tx).map_or(0, run => run.id)
    evidence_rows(tx).filter(row => {
      // Taken outside a run, it is as old as the last run begun before it.
      let run = match row.run {
        Some(run) => run
        None =>
          tx.query(
            "SELECT coalesce(max(id), 0) FROM runs WHERE started_at <= ?",
            [Text(row.at)],
          )[0].int(0)
      }
      @run.evidence_goes(
        newer=newest - run,
        unsolved=unsolved
          .iter()
          .any(it => row.finding == Some(it.id) || shows(row, it.record)),
      )
    })
  })
  if !dry_run {
    for row in old {
      for file in row.files {
        // Only what this tool put there is ever deleted.
        if file.has_prefix(dir) && !file.contains("/../") {
          @fs.remove(file, allow_missing=true)
        }
      }
      self.store.write(dry_run=false, tx => remove_evidence(tx, row)) |> ignore
    }
  }
  old.length()
}

///|
/// Whether `record` names this piece of evidence, by a file or by its id.
fn shows(row : EvidenceRow, record : @finding.Record) -> Bool {
  record.evidence
  .iter()
  .any(it => it == row.id.to_string() || row.files.contains(it))
}

///|
/// The flows of the project `dir`, by name.
async fn flow_names(dir : String) -> Array[String] {
  let at = "\{dir}/\{flows_path}"
  if !@fs.exists(at) {
    return []
  }
  @fs.readdir(at).filter_map(file => {
    file.strip_suffix(".flow").map(name => name.to_owned())
  })
}

///|
/// The tier of the device `name`; of one no longer registered, the one that
/// allows least.
fn World::tier_of(self : World, name : String) -> @device.Tier raise {
  self.store.read(tx => device_row(tx, name)).map_or(Connect, it => it.0.tier)
}

///|
/// `next`: the one thing to do now.
async fn answer_next(world : World, project~ : String?) -> @core.Answer {
  let ways = []
  for undo in @journal.order(world.store.read(tx => open_undos(tx, None))) {
    // One a command is at work on is that command's.
    if !world.at_work(undo.owner) {
      ways.push(@plan.Way::{
        id: undo.id,
        device: undo.device,
        what: undo.what,
        kept: undo.state is Kept,
      })
    }
  }
  let known = (it : FindingRow) => @plan.Known::{
    id: it.id,
    title: it.record.title,
    case_id: it.record.case_id,
    device: it.record.device,
  }
  let now = match world.current(project) {
    None =>
      @plan.Now::{
        kind: Full,
        needs: [],
        ways,
        retests: [],
        unflowed: [],
        flows: [],
        unsolved: 0,
        tier: Free,
        far_tier: None,
        begun: false,
        ended: true,
        reported: true,
      }
    Some(run) => {
      let standing = world.standing(run)
      let flows = flow_names(run.project)
      {
        kind: run.kind,
        needs: standing.needs,
        ways,
        retests: standing.retests.map(known),
        unflowed: standing.findings
        .filter(it => {
          it.record.grave &&
          it.state is Closed &&
          !flows.contains(@plan.flow_name(it.record.case_id))
        })
        .map(known),
        flows,
        unsolved: standing.findings.filter(it => it.state.unsolved()).length(),
        // One removed since is read as one nothing may be done to.
        tier: world.tier_of(run.device),
        far_tier: run.far.map(far => world.tier_of(far)),
        begun: true,
        ended: run.ended_at is Some(_),
        reported: @fs.exists(world.report_path(run)),
      }
    }
  }
  let next = now.next(@core.binary)
  Next(what=next.what, command=next.command, read=next.read)
}

///|
/// The case `id` of `app`, which applies to it, or the refusal.
fn case_of(app : @project.App, id : String) -> @project.Case raise {
  match app.cases.iter().find_first(it => it.id == id) {
    Some({ does_not_apply: Some(why), .. }) =>
      refuse(
        NotThere,
        "the project says the case `\{id}` does not apply: \{why}",
        "take its `does_not_apply` out of `\{@project.path}` when it does",
      )
    Some(case_) => case_
    None => {
      let ids = app.cases
        .filter(it => it.does_not_apply is None)
        .map(it => "`\{it.id}`")
        .join(", ")
      refuse(
        NotThere,
        "the project has no case `\{id}`",
        "its cases are \{ids}; a new one is written into `\{@project.path}`",
      )
    }
  }
}

///|
/// `result`: records what became of a case.
async fn answer_result(
  world : World,
  case~ : String,
  outcome~ : @run.Outcome,
  why~ : String?,
  finding~ : Int32?,
  evidence~ : Int32?,
  dry_run~ : Bool,
) -> @core.Answer {
  let usage = message => {
    raise Refuse(@core.Answer::usage(message, command="result"))
  }
  let why = why.bind(it => {
    if it.trim().is_empty() {
      None
    } else {
      Some(it.trim().to_owned())
    }
  })
  if outcome is Untested && why is None {
    usage("a case is `untested` for a reason: give it in `--why`")
  }
  if finding is Some(_) && !(outcome is Failed) {
    usage("`--finding` is for a case that failed")
  }
  let run = world.open()
  let (_, app) = world.project(Some(run.project))
  case_of(app, case) |> ignore
  if finding is Some(id) {
    let row = world.finding(id)
    if row.record.case_id != case {
      refuse(
        NotThere,
        "finding \{id} is of the case `\{row.record.case_id}`, not of `\{case}`",
        "name a finding of this case, or record one with `\{@core.binary} finding add`",
      )
    }
  }
  if evidence is Some(id) &&
    !world.store
    .read(tx => evidence_rows(tx))
    .iter()
    .any(it => it.id == id && it.run == Some(run.id)) {
    refuse(
      NotThere,
      "no evidence \{id} was taken in this run",
      "give the `id` that `\{@core.binary} evidence take` answered in this run",
    )
  }
  // What was not tested can be said of a device that cannot be read.
  let (build, far_build) = world.both_seen(
    run.device,
    run.far,
    app,
    needed=!(outcome is Untested),
  )
  let ((before, row, run), changed) = world.store.write(dry_run~, tx => {
    let run = settle_build(tx, run_row(tx, run.id).unwrap_or(run), build)
    let (before, row) = set_result(
      tx,
      run=run.id,
      case_id=case,
      outcome~,
      why~,
      finding~,
      evidence?,
      build~,
      far_build?,
    )
    (before, row, run)
  })
  let next = if outcome is Failed && finding is None {
    Some(
      "A failed case leaves a finding. When it is the app and not the script (`\{@guide.Guide::Doubt.command(@core.binary)}`), record it with `\{@core.binary} finding add`, then name it on the case: `\{@core.binary} result \{case} --outcome failed --finding <ID>`.",
    )
  } else {
    None
  }
  let written : Json = {
    "result": ToJson::to_json(row),
    "uncounted": @help.nullable(run.uncounted(build)),
    "next": @help.nullable(next),
  }
  Written(
    written=written.stringify(),
    changed~,
    undo=match before {
      Some(before) => [before.command()]
      None => []
    },
    irreversible=if changed && before is None {
      Some("a case once recorded is recorded again, never taken back")
    } else {
      None
    },
  )
}

///|
/// The command that records this result.
fn ResultRow::command(self : ResultRow) -> String {
  let words = [
    @core.binary,
    "result",
    self.case_id,
    "--outcome",
    @help.Table::code(self.outcome),
  ]
  if self.why is Some(why) {
    words.push("--why")
    words.push(@device.quoted(why))
  }
  if self.finding is Some(id) {
    words.push("--finding")
    words.push(id.to_string())
  }
  if self.evidence is Some(id) {
    words.push("--evidence")
    words.push(id.to_string())
  }
  words.join(" ")
}
