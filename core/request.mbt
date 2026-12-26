// Generated from the manual by `ROADTEST_REQUEST=write moon test --target native -p roadtest/cmd/main`: never edit it by hand.

///|
/// A command, as data: what the binary parsed, one variant per command of
/// the manual, each field declared by an argument of the command.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `doctor`, as `--help` says.
  Doctor(project~ : String?)
  /// `device`, as `--help` says.
  Device(DeviceVerb)
  /// `project`, as `--help` says.
  Project(ProjectVerb, project~ : String?)
  /// `run`, as `--help` says.
  Run(RunVerb)
  /// `next`, as `--help` says.
  Next(project~ : String?)
  /// `result`, as `--help` says.
  Result(case~ : String, outcome~ : @run.Outcome, why~ : String?, finding~ : Int32?, evidence~ : Int32?, dry_run~ : Bool)
  /// `app`, as `--help` says.
  App(AppVerb, device~ : String, project~ : String?)
  /// `state`, as `--help` says.
  State(StateVerb, device~ : String, project~ : String?)
  /// `undo`, as `--help` says.
  Undo(UndoVerb)
  /// `disturb`, as `--help` says.
  Disturb(condition~ : @device.Condition, device~ : String, seconds~ : Int32?, permission~ : @device.Permission?, project~ : String?, agreed~ : Bool, dry_run~ : Bool)
  /// `flow`, as `--help` says.
  Flow(FlowVerb, name~ : String?, project~ : String?)
  /// `evidence`, as `--help` says.
  Evidence(EvidenceVerb, device~ : String, far~ : String?, count~ : Int32, project~ : String?)
  /// `measure`, as `--help` says.
  Measure(MeasureVerb, project~ : String?)
  /// `finding`, as `--help` says.
  Finding(FindingVerb)
  /// `report`, as `--help` says.
  Report(language~ : String?, project~ : String?, dry_run~ : Bool)
  /// `changes`, as `--help` says.
  Changes(since~ : String?)
  /// `db`, as `--help` says.
  Db(DbVerb)
}

///|
/// The verbs of `device`.
#derive(Eq, Debug)
pub(all) enum DeviceVerb {
  /// `device add`: Registers a device.
  Add(name~ : String, platform~ : @device.Platform, tier~ : @device.Tier, reach~ : @device.Reach, address~ : String?, password_command~ : String?, dry_run~ : Bool)
  /// `device list`: Lists the registered devices.
  List
  /// `device remove`: Forgets a device; the device itself is not touched.
  Remove(name~ : String, dry_run~ : Bool)
  /// `device check`: Reads whether a device answers, and changes nothing on it.
  Check(name~ : String)
}

///|
/// The verbs of `project`.
#derive(Eq, Debug)
pub(all) enum ProjectVerb {
  /// `project check`: Reads and checks the project's files, changing nothing.
  Check
}

///|
/// The verbs of `run`.
#derive(Eq, Debug)
pub(all) enum RunVerb {
  /// `run start`: Starts a run of one version.
  Start(kind~ : @run.Kind, version~ : String, device~ : String, far~ : String?, project~ : String?, dry_run~ : Bool)
  /// `run show`: Shows a run: its cases, outcomes and verdict.
  Show(id~ : Int32?)
  /// `run end`: Ends the open run.
  End(dry_run~ : Bool)
}

///|
/// The verbs of `app`.
#derive(Eq, Debug)
pub(all) enum AppVerb {
  /// `app install`: Installs the app from its package, as a user would.
  Install(path~ : String, dry_run~ : Bool)
  /// `app remove`: Removes the app, once a verified copy is kept.
  Remove(agreed~ : Bool, dry_run~ : Bool)
  /// `app version`: Reads the version installed.
  Version
}

///|
/// The verbs of `state`.
#derive(Eq, Debug)
pub(all) enum StateVerb {
  /// `state aside`: Moves the data to a verified copy.
  Aside(agreed~ : Bool, dry_run~ : Bool)
  /// `state restore`: Puts the data back and verifies it.
  Restore(dry_run~ : Bool)
  /// `state status`: Says what is aside, changing nothing.
  Status
}

///|
/// The verbs of `undo`.
#derive(Eq, Debug)
pub(all) enum UndoVerb {
  /// `undo list`: Lists the open undos, the next to be done first.
  List(device~ : String?)
  /// `undo one`: Does one undo alone, whatever else is open.
  One(id~ : Int32, dry_run~ : Bool)
  /// `undo all`: Does each open undo, last first.
  All(device~ : String?, dry_run~ : Bool)
}

///|
/// The verbs of `flow`.
#derive(Eq, Debug)
pub(all) enum FlowVerb {
  /// `flow check`: Reads the project's flows and names every fault, playing
  /// nothing.
  Check
  /// `flow play`: Plays a flow on the open run's devices.
  Play
  /// `flow record`: Writes a flow from what is done in the app.
  Record
}

///|
/// The verbs of `evidence`.
#derive(Eq, Debug)
pub(all) enum EvidenceVerb {
  /// `evidence take`: Takes the pictures and the status now.
  Take
}

///|
/// The verbs of `measure`.
#derive(Eq, Debug)
pub(all) enum MeasureVerb {
  /// `measure take`: Measures the app on the open run's devices.
  Take(seconds~ : Int32, repeat~ : Int32)
  /// `measure compare`: Compares the open run's figures with a version's.
  Compare(against~ : String)
}

///|
/// The verbs of `finding`.
#derive(Eq, Debug)
pub(all) enum FindingVerb {
  /// `finding add`: Records a finding, read as one JSON object.
  Add(from~ : String, dry_run~ : Bool)
  /// `finding list`: Lists the findings not closed.
  List
  /// `finding show`: Shows one finding whole.
  Show(id~ : Int32)
  /// `finding waiting`: Says a version fixes it: it waits for its retest.
  Waiting(id~ : Int32, version~ : String, dry_run~ : Bool)
  /// `finding retest`: Records its own case played again on its own device.
  Retest(id~ : Int32, outcome~ : @run.Outcome, dry_run~ : Bool)
  /// `finding withdraw`: Takes back a finding that was none.
  Withdraw(id~ : Int32, why~ : String, dry_run~ : Bool)
}

///|
/// The verbs of `db`.
#derive(Eq, Debug)
pub(all) enum DbVerb {
  /// `db export`: The whole store as JSON.
  Export
}

///|
/// The request as JSON: its command under `command`, its verb under `verb`,
/// its fields beside them, an optional field `null` when `None`.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor(project~) =>
      @help.tagged("doctor", [("project", @help.nullable(project))])
    Device(Add(name~, platform~, tier~, reach~, address~, password_command~, dry_run~)) =>
      @help.tagged("device", [("name", ToJson::to_json(name)), ("platform", ToJson::to_json(platform)), ("tier", ToJson::to_json(tier)), ("reach", ToJson::to_json(reach)), ("address", @help.nullable(address)), ("password_command", @help.nullable(password_command)), ("dry_run", ToJson::to_json(dry_run))], verb="add")
    Device(List) => @help.tagged("device", [], verb="list")
    Device(Remove(name~, dry_run~)) =>
      @help.tagged("device", [("name", ToJson::to_json(name)), ("dry_run", ToJson::to_json(dry_run))], verb="remove")
    Device(Check(name~)) =>
      @help.tagged("device", [("name", ToJson::to_json(name))], verb="check")
    Project(Check, project~) =>
      @help.tagged("project", [("project", @help.nullable(project))], verb="check")
    Run(Start(kind~, version~, device~, far~, project~, dry_run~)) =>
      @help.tagged("run", [("kind", ToJson::to_json(kind)), ("version", ToJson::to_json(version)), ("device", ToJson::to_json(device)), ("far", @help.nullable(far)), ("project", @help.nullable(project)), ("dry_run", ToJson::to_json(dry_run))], verb="start")
    Run(Show(id~)) =>
      @help.tagged("run", [("id", @help.nullable(id))], verb="show")
    Run(End(dry_run~)) =>
      @help.tagged("run", [("dry_run", ToJson::to_json(dry_run))], verb="end")
    Next(project~) =>
      @help.tagged("next", [("project", @help.nullable(project))])
    Result(case~, outcome~, why~, finding~, evidence~, dry_run~) =>
      @help.tagged("result", [("case", ToJson::to_json(case)), ("outcome", ToJson::to_json(outcome)), ("why", @help.nullable(why)), ("finding", @help.nullable(finding)), ("evidence", @help.nullable(evidence)), ("dry_run", ToJson::to_json(dry_run))])
    App(Install(path~, dry_run~), device~, project~) =>
      @help.tagged("app", [("path", ToJson::to_json(path)), ("device", ToJson::to_json(device)), ("project", @help.nullable(project)), ("dry_run", ToJson::to_json(dry_run))], verb="install")
    App(Remove(agreed~, dry_run~), device~, project~) =>
      @help.tagged("app", [("device", ToJson::to_json(device)), ("project", @help.nullable(project)), ("agreed", ToJson::to_json(agreed)), ("dry_run", ToJson::to_json(dry_run))], verb="remove")
    App(Version, device~, project~) =>
      @help.tagged("app", [("device", ToJson::to_json(device)), ("project", @help.nullable(project))], verb="version")
    State(Aside(agreed~, dry_run~), device~, project~) =>
      @help.tagged("state", [("device", ToJson::to_json(device)), ("project", @help.nullable(project)), ("agreed", ToJson::to_json(agreed)), ("dry_run", ToJson::to_json(dry_run))], verb="aside")
    State(Restore(dry_run~), device~, project~) =>
      @help.tagged("state", [("device", ToJson::to_json(device)), ("project", @help.nullable(project)), ("dry_run", ToJson::to_json(dry_run))], verb="restore")
    State(Status, device~, project~) =>
      @help.tagged("state", [("device", ToJson::to_json(device)), ("project", @help.nullable(project))], verb="status")
    Undo(List(device~)) =>
      @help.tagged("undo", [("device", @help.nullable(device))], verb="list")
    Undo(One(id~, dry_run~)) =>
      @help.tagged("undo", [("id", ToJson::to_json(id)), ("dry_run", ToJson::to_json(dry_run))], verb="one")
    Undo(All(device~, dry_run~)) =>
      @help.tagged("undo", [("device", @help.nullable(device)), ("dry_run", ToJson::to_json(dry_run))], verb="all")
    Disturb(condition~, device~, seconds~, permission~, project~, agreed~, dry_run~) =>
      @help.tagged("disturb", [("condition", ToJson::to_json(condition)), ("device", ToJson::to_json(device)), ("seconds", @help.nullable(seconds)), ("permission", @help.nullable(permission)), ("project", @help.nullable(project)), ("agreed", ToJson::to_json(agreed)), ("dry_run", ToJson::to_json(dry_run))])
    Flow(Check, name~, project~) =>
      @help.tagged("flow", [("name", @help.nullable(name)), ("project", @help.nullable(project))], verb="check")
    Flow(Play, name~, project~) =>
      @help.tagged("flow", [("name", @help.nullable(name)), ("project", @help.nullable(project))], verb="play")
    Flow(Record, name~, project~) =>
      @help.tagged("flow", [("name", @help.nullable(name)), ("project", @help.nullable(project))], verb="record")
    Evidence(Take, device~, far~, count~, project~) =>
      @help.tagged("evidence", [("device", ToJson::to_json(device)), ("far", @help.nullable(far)), ("count", ToJson::to_json(count)), ("project", @help.nullable(project))], verb="take")
    Measure(Take(seconds~, repeat~), project~) =>
      @help.tagged("measure", [("seconds", ToJson::to_json(seconds)), ("repeat", ToJson::to_json(repeat)), ("project", @help.nullable(project))], verb="take")
    Measure(Compare(against~), project~) =>
      @help.tagged("measure", [("against", ToJson::to_json(against)), ("project", @help.nullable(project))], verb="compare")
    Finding(Add(from~, dry_run~)) =>
      @help.tagged("finding", [("from", ToJson::to_json(from)), ("dry_run", ToJson::to_json(dry_run))], verb="add")
    Finding(List) => @help.tagged("finding", [], verb="list")
    Finding(Show(id~)) =>
      @help.tagged("finding", [("id", ToJson::to_json(id))], verb="show")
    Finding(Waiting(id~, version~, dry_run~)) =>
      @help.tagged("finding", [("id", ToJson::to_json(id)), ("version", ToJson::to_json(version)), ("dry_run", ToJson::to_json(dry_run))], verb="waiting")
    Finding(Retest(id~, outcome~, dry_run~)) =>
      @help.tagged("finding", [("id", ToJson::to_json(id)), ("outcome", ToJson::to_json(outcome)), ("dry_run", ToJson::to_json(dry_run))], verb="retest")
    Finding(Withdraw(id~, why~, dry_run~)) =>
      @help.tagged("finding", [("id", ToJson::to_json(id)), ("why", ToJson::to_json(why)), ("dry_run", ToJson::to_json(dry_run))], verb="withdraw")
    Report(language~, project~, dry_run~) =>
      @help.tagged("report", [("language", @help.nullable(language)), ("project", @help.nullable(project)), ("dry_run", ToJson::to_json(dry_run))])
    Changes(since~) =>
      @help.tagged("changes", [("since", @help.nullable(since))])
    Db(Export) => @help.tagged("db", [], verb="export")
  }
}

///|
/// The request `json` holds, every key known: what [ToJson] writes, an
/// optional field or a flag also left out.
pub impl @json.FromJson for Request with fn from_json(json, path) {
  let fields = @help.Fields::new(json, path)
  let request : Request = match (fields.command(), fields.verb()) {
    ("doctor", None) => Doctor(project=fields.optional("project"))
    ("device", Some("add")) =>
      Device(Add(name=fields.need("name"), platform=fields.need("platform"), tier=fields.need("tier"), reach=fields.need("reach"), address=fields.optional("address"), password_command=fields.optional("password_command"), dry_run=fields.or("dry_run", false)))
    ("device", Some("list")) => Device(List)
    ("device", Some("remove")) =>
      Device(Remove(name=fields.need("name"), dry_run=fields.or("dry_run", false)))
    ("device", Some("check")) => Device(Check(name=fields.need("name")))
    ("project", Some("check")) =>
      Project(Check, project=fields.optional("project"))
    ("run", Some("start")) =>
      Run(Start(kind=fields.need("kind"), version=fields.need("version"), device=fields.need("device"), far=fields.optional("far"), project=fields.optional("project"), dry_run=fields.or("dry_run", false)))
    ("run", Some("show")) => Run(Show(id=fields.optional("id")))
    ("run", Some("end")) => Run(End(dry_run=fields.or("dry_run", false)))
    ("next", None) => Next(project=fields.optional("project"))
    ("result", None) =>
      Result(case=fields.need("case"), outcome=fields.need("outcome"), why=fields.optional("why"), finding=fields.optional("finding"), evidence=fields.optional("evidence"), dry_run=fields.or("dry_run", false))
    ("app", Some("install")) =>
      App(Install(path=fields.need("path"), dry_run=fields.or("dry_run", false)), device=fields.need("device"), project=fields.optional("project"))
    ("app", Some("remove")) =>
      App(Remove(agreed=fields.or("agreed", false), dry_run=fields.or("dry_run", false)), device=fields.need("device"), project=fields.optional("project"))
    ("app", Some("version")) =>
      App(Version, device=fields.need("device"), project=fields.optional("project"))
    ("state", Some("aside")) =>
      State(Aside(agreed=fields.or("agreed", false), dry_run=fields.or("dry_run", false)), device=fields.need("device"), project=fields.optional("project"))
    ("state", Some("restore")) =>
      State(Restore(dry_run=fields.or("dry_run", false)), device=fields.need("device"), project=fields.optional("project"))
    ("state", Some("status")) =>
      State(Status, device=fields.need("device"), project=fields.optional("project"))
    ("undo", Some("list")) => Undo(List(device=fields.optional("device")))
    ("undo", Some("one")) =>
      Undo(One(id=fields.need("id"), dry_run=fields.or("dry_run", false)))
    ("undo", Some("all")) =>
      Undo(All(device=fields.optional("device"), dry_run=fields.or("dry_run", false)))
    ("disturb", None) =>
      Disturb(condition=fields.need("condition"), device=fields.need("device"), seconds=fields.optional("seconds"), permission=fields.optional("permission"), project=fields.optional("project"), agreed=fields.or("agreed", false), dry_run=fields.or("dry_run", false))
    ("flow", Some("check")) =>
      Flow(Check, name=fields.optional("name"), project=fields.optional("project"))
    ("flow", Some("play")) =>
      Flow(Play, name=fields.optional("name"), project=fields.optional("project"))
    ("flow", Some("record")) =>
      Flow(Record, name=fields.optional("name"), project=fields.optional("project"))
    ("evidence", Some("take")) =>
      Evidence(Take, device=fields.need("device"), far=fields.optional("far"), count=fields.or("count", 5), project=fields.optional("project"))
    ("measure", Some("take")) =>
      Measure(Take(seconds=fields.or("seconds", 6), repeat=fields.or("repeat", 5)), project=fields.optional("project"))
    ("measure", Some("compare")) =>
      Measure(Compare(against=fields.or("against", "last")), project=fields.optional("project"))
    ("finding", Some("add")) =>
      Finding(Add(from=fields.or("from", "-"), dry_run=fields.or("dry_run", false)))
    ("finding", Some("list")) => Finding(List)
    ("finding", Some("show")) => Finding(Show(id=fields.need("id")))
    ("finding", Some("waiting")) =>
      Finding(Waiting(id=fields.need("id"), version=fields.need("version"), dry_run=fields.or("dry_run", false)))
    ("finding", Some("retest")) =>
      Finding(Retest(id=fields.need("id"), outcome=fields.need("outcome"), dry_run=fields.or("dry_run", false)))
    ("finding", Some("withdraw")) =>
      Finding(Withdraw(id=fields.need("id"), why=fields.need("why"), dry_run=fields.or("dry_run", false)))
    ("report", None) =>
      Report(language=fields.optional("language"), project=fields.optional("project"), dry_run=fields.or("dry_run", false))
    ("changes", None) => Changes(since=fields.optional("since"))
    ("db", Some("export")) => Db(Export)
    (command, verb) => raise fields.unknown(command, verb)
  }
  fields.end()
  request
}
