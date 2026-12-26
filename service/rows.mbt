///|
/// A change keeps the same JSON as the command that shows the row.
fn[Id : Show, T : ToJson] record_change(
  tx : @db.Tx,
  kind : String,
  id : Id,
  from? : T,
  to? : T,
) -> Unit raise {
  tx.change(
    kind~,
    id=id.to_string(),
    from=from.map(ToJson::to_json),
    to=to.map(ToJson::to_json),
  )
}

///|
/// The value of the closed list whose code or JSON text the column holds.
fn[T : @json.FromJson] coded(row : @moondb.Row, column : String) -> T raise {
  @json.from_json(Json::string(row.text_by(column)))
}

///|
/// The JSON the column holds.
fn json_of(row : @moondb.Row, column : String) -> Json raise {
  @json.parse(row.text_by(column))
}

///|
/// The store writes UTC times to the second.
let utc_now : String = "strftime('%Y-%m-%dT%H:%M:%SZ', 'now')"

///|
fn today(tx : @db.Tx) -> String raise {
  tx.query("SELECT date('now')", [])[0].text(0)
}

///|
/// For tables with a generated id, log exactly the row the store accepted.
fn[T : ToJson] insert_row(
  tx : @db.Tx,
  kind : String,
  read : (@moondb.Row) -> T raise,
  sql : String,
  params : Array[@moondb.Value],
) -> T raise {
  guard tx.query(sql + " RETURNING *", params) is [row] else {
    fail("the store returned no \{kind}")
  }
  let value = read(row)
  record_change(tx, kind, row.int64_by("id"), to=value)
  value
}

///|
fn device_of(row : @moondb.Row) -> @device.Device raise {
  let fields : Map[String, Json] = {
    "name": Json::string(row.text_by("name")),
    "platform": Json::string(row.text_by("platform")),
    "tier": Json::string(row.text_by("tier")),
    "reach": Json::string(row.text_by("reach")),
    "address": @help.nullable((row.read_by("address") : String?)),
    "password_command": @help.nullable(
      (row.read_by("password_command") : String?),
    ),
  }
  @json.from_json(Json(fields)) catch {
    // An older registration may contain a literal password. Never repeat
    // or run that command. Its other undos are still owed.
    _ => {
      fields.remove("password_command")
      @json.from_json(Json(fields))
    }
  }
}

///|
/// The registered devices, by name.
fn device_rows(tx : @db.Tx) -> Array[@device.Device] raise {
  tx.query("SELECT * FROM devices ORDER BY name", []).map(device_of)
}

///|
/// The registration includes the key that belongs to this use of the name.
fn device_row(tx : @db.Tx, name : String) -> (@device.Device, String)? raise {
  tx
  .query("SELECT * FROM devices WHERE name = ?", [Text(name)])
  .get(0)
  .map(row => (device_of(row), row.text_by("figure_key")))
}

///|
/// Registers `device`, whose name no other has.
fn add_device(tx : @db.Tx, device : @device.Device) -> Unit raise {
  tx.execute(
    "INSERT INTO devices (name, platform, tier, reach, address, password_command, figure_key) VALUES (?, ?, ?, ?, ?, ?, lower(hex(randomblob(16))))",
    [
      Text(device.name),
      Text(@help.Table::code(device.platform)),
      Text(@help.Table::code(device.tier)),
      Text(@help.Table::code(device.reach)),
      @moondb.ToValue::to_value(device.address),
      @moondb.ToValue::to_value(device.password_command),
    ],
  )
  record_change(tx, "device", device.name, to=device)
}

///|
/// Forgets `device`.
fn remove_device(tx : @db.Tx, device : @device.Device) -> Unit raise {
  tx.execute("DELETE FROM devices WHERE name = ?", [Text(device.name)])
  record_change(tx, "device", device.name, from=device)
}

///|
fn undo_of(row : @moondb.Row) -> @journal.Undo raise {
  {
    id: row.int64_by("id"),
    device: row.text_by("device"),
    what: row.text_by("what"),
    state: coded(row, "state"),
    before: row.text_by("before"),
    read: @json.from_json(json_of(row, "read")),
    back: @json.from_json(json_of(row, "back")),
    clean: @json.from_json(json_of(row, "clean")),
    password: row.int_by("password") != 0,
    owner: row.text_by("owner"),
    problem: row.text_by("problem"),
    at: row.text_by("at"),
  }
}

///|
/// The open undos, of `device` when one is given.
fn open_undos(tx : @db.Tx, device : String?) -> Array[@journal.Undo] raise {
  tx
  .query(
    "SELECT * FROM undos WHERE state <> 'closed' AND (?1 IS NULL OR device = ?1) ORDER BY id",
    [@moondb.ToValue::to_value(device)],
  )
  .map(undo_of)
}

///|
fn undo_row(tx : @db.Tx, id : Int64) -> @journal.Undo? raise {
  tx.query("SELECT * FROM undos WHERE id = ?", [Int64(id)]).get(0).map(undo_of)
}

///|
/// Records the way back from `change` of `device`, halfway, `owner` at work
/// on it.
fn add_undo(
  tx : @db.Tx,
  device : String,
  change : Change,
  before : String,
  owner : String,
) -> @journal.Undo raise {
  insert_row(
    tx,
    "undo",
    undo_of,
    "INSERT INTO undos (device, what, state, before, read, back, clean, password, owner, problem, at) VALUES (?, ?, 'halfway', ?, ?, ?, ?, ?, ?, '', \{utc_now})",
    [
      Text(device),
      Text(change.what),
      Text(before),
      kept(Some(change.read)),
      kept(Some(change.back)),
      kept(Some(change.clean)),
      Int(if change.password { 1 } else { 0 }),
      Text(owner),
    ],
  )
}

///|
/// Takes the undo `id` to `state`, `owner` at work on it, `problem` why it
/// could not be done.
fn set_undo(
  tx : @db.Tx,
  id : Int64,
  state : @journal.State,
  owner~ : String,
  problem~ : String,
) -> Unit raise {
  guard undo_row(tx, id) is Some(from) else { fail("undo \{id} is not there") }
  tx.execute(
    "UPDATE undos SET state = ?, owner = ?, problem = ? WHERE id = ?",
    [Text(@help.Table::code(state)), Text(owner), Text(problem), Int64(id)],
  )
  record_change(tx, "undo", id, from~, to={ ..from, state, owner, problem, })
}

///|
/// A run, as the store holds it.
priv struct RunRow {
  id : Int32
  kind : @run.Kind
  version : String
  device : String
  far : String?
  project : String
  started_at : String
  ended_at : String?
  /// The build it is of, once the first of its version was seen.
  build : @run.Build?
  /// What the far side held as it started; never held to the run's.
  far_build : @run.Seen?
  /// What its device held as it ended.
  end_build : @run.Seen?
  /// The kind of its device and of its far side, and their macOS, by
  /// `device` and `far`, as [World::system] read them when it started.
  systems : Json
}

///|
impl ToJson for RunRow with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "kind": ToJson::to_json(self.kind),
    "version": ToJson::to_json(self.version),
    "device": ToJson::to_json(self.device),
    "far": @help.nullable(self.far),
    "project": ToJson::to_json(self.project),
    "started_at": ToJson::to_json(self.started_at),
    "ended_at": @help.nullable(self.ended_at),
    "build": @help.nullable(self.build),
    "far_build": @help.nullable(self.far_build),
    "end_build": @help.nullable(self.end_build),
    "systems": self.systems,
  }
}

///|
fn run_of(row : @moondb.Row) -> RunRow raise {
  {
    id: row.int_by("id"),
    kind: coded(row, "kind"),
    version: row.text_by("version"),
    device: row.text_by("device"),
    far: row.read_by("far"),
    project: row.text_by("project"),
    started_at: row.text_by("started_at"),
    ended_at: row.read_by("ended_at"),
    build: match seen_of(row, "build") {
      Some(There(build)) => Some(build)
      _ => None
    },
    far_build: seen_of(row, "far_build"),
    end_build: seen_of(row, "end_build"),
    systems: if row.read_by("systems") is Some(text) {
      @json.parse((text : String))
    } else {
      Json::null()
    },
  }
}

///|
/// What `column` says was on a device; `None` where nothing was kept.
fn seen_of(row : @moondb.Row, column : String) -> @run.Seen? raise {
  let text : String? = row.read_by(column)
  text.map(text => @run.Seen::read(@json.parse(text)))
}

///|
/// What was on a device when nothing says so.
fn unseen() -> @run.Seen {
  @run.Seen::read(Json::null())
}

///|
/// `value` as its JSON in a column, null for none.
fn[T : ToJson] kept(value : T?) -> @moondb.Value {
  @moondb.ToValue::to_value(value.map(v => Json(v).stringify()))
}

///|
/// The open run, of which there is at most one.
fn open_run(tx : @db.Tx) -> RunRow? raise {
  tx.query("SELECT * FROM runs WHERE ended_at IS NULL", []).get(0).map(run_of)
}

///|
fn run_row(tx : @db.Tx, id : Int32) -> RunRow? raise {
  tx.query("SELECT * FROM runs WHERE id = ?", [Int(id)]).get(0).map(run_of)
}

///|
fn last_run(tx : @db.Tx, project? : String) -> RunRow? raise {
  tx
  .query(
    "SELECT * FROM runs WHERE ?1 IS NULL OR project = ?1 ORDER BY id DESC LIMIT 1",
    [@moondb.ToValue::to_value(project)],
  )
  .get(0)
  .map(run_of)
}

///|
/// Starts a run. The store holds one open run at most: its caller has read
/// that there is none.
fn add_run(
  tx : @db.Tx,
  kind~ : @run.Kind,
  version~ : String,
  device~ : String,
  far~ : String?,
  project~ : String,
  build? : @run.Build,
  far_build? : @run.Seen,
  systems? : Json,
) -> RunRow raise {
  insert_row(
    tx,
    "run",
    run_of,
    "INSERT INTO runs (kind, version, device, far, project, started_at, build, far_build, systems) VALUES (?, ?, ?, ?, ?, \{utc_now}, ?, ?, ?)",
    [
      Text(@help.Table::code(kind)),
      Text(version),
      Text(device),
      @moondb.ToValue::to_value(far),
      Text(project),
      kept(build),
      kept(far_build),
      kept(systems),
    ],
  )
}

///|
/// Ends `run`, whose device held `seen` then.
fn end_run(tx : @db.Tx, run : RunRow, seen : @run.Seen) -> RunRow raise {
  let run = settle_build(tx, run, seen)
  let stored = tx.query(
    "UPDATE runs SET ended_at = \{utc_now}, end_build = ? WHERE id = ? RETURNING *",
    [kept(Some(seen)), Int(run.id)],
  )
  guard stored is [row] else { fail("run \{run.id} is not there") }
  let ended = run_of(row)
  record_change(tx, "run", run.id, from=run, to=ended)
  ended
}

///|
/// The build `run` is of, now that `seen` was on its device: kept the first
/// time, and never changed after.
fn settle_build(tx : @db.Tx, run : RunRow, seen : @run.Seen) -> RunRow raise {
  let build = seen.settles(version=run.version, build=run.build)
  if build == run.build {
    return run
  }
  tx.execute("UPDATE runs SET build = ? WHERE id = ?", [
    kept(build),
    Int(run.id),
  ])
  let settled = { ..run, build, }
  record_change(tx, "run", run.id, from=run, to=settled)
  settled
}

///|
/// Why what was recorded beside `seen` does not count for `run`; `None` when
/// it does.
fn RunRow::uncounted(self : RunRow, seen : @run.Seen) -> String? {
  seen.uncounted(version=self.version, build=self.build)
}

///|
/// What became of a case in a run, as the store holds it: the last word on
/// it, an earlier one kept in `changes`.
priv struct ResultRow {
  run : Int32
  case_id : String
  outcome : @run.Outcome
  why : String?
  finding : Int32?
  /// The evidence that shows it.
  evidence : Int32?
  at : String
  /// What was on the run's device then, and on the far side.
  build : @run.Seen
  far_build : @run.Seen?
}

///|
impl ToJson for ResultRow with fn to_json(self) {
  {
    "run": ToJson::to_json(self.run),
    "case": ToJson::to_json(self.case_id),
    "outcome": ToJson::to_json(self.outcome),
    "why": @help.nullable(self.why),
    "finding": @help.nullable(self.finding),
    "evidence": @help.nullable(self.evidence),
    "at": ToJson::to_json(self.at),
    "build": Json(self.build),
    "far_build": @help.nullable(self.far_build),
  }
}

///|
fn result_rows(
  tx : @db.Tx,
  run : Int32,
  case_id? : String,
) -> Array[ResultRow] raise {
  tx
  .query(
    "SELECT * FROM results WHERE run = ?1 AND (?2 IS NULL OR case_id = ?2) ORDER BY rowid",
    [Int(run), @moondb.ToValue::to_value(case_id)],
  )
  .map(result_of)
}

///|
fn result_of(row : @moondb.Row) -> ResultRow raise {
  {
    run: row.int_by("run"),
    case_id: row.text_by("case_id"),
    outcome: coded(row, "outcome"),
    why: row.read_by("why"),
    finding: row.read_by("finding"),
    evidence: row.read_by("evidence"),
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
    far_build: seen_of(row, "far_build"),
  }
}

///|
/// Records what became of a case, in place of what was recorded before.
/// The same said again on the same builds changes nothing, its time
/// included.
fn set_result(
  tx : @db.Tx,
  run~ : Int32,
  case_id~ : String,
  outcome~ : @run.Outcome,
  why~ : String?,
  finding~ : Int32?,
  evidence? : Int32,
  build~ : @run.Seen = unseen(),
  far_build? : @run.Seen,
) -> (ResultRow?, ResultRow) raise {
  let from = result_rows(tx, run, case_id~).get(0)
  if from is Some(row) &&
    row.outcome == outcome &&
    row.why == why &&
    row.finding == finding &&
    row.evidence == evidence &&
    row.build == build &&
    row.far_build == far_build {
    return (from, row)
  }
  let stored = tx.query(
    "INSERT OR REPLACE INTO results (run, case_id, outcome, why, finding, evidence, at, build, far_build) VALUES (?, ?, ?, ?, ?, ?, \{utc_now}, ?, ?) RETURNING *",
    [
      Int(run),
      Text(case_id),
      Text(@help.Table::code(outcome)),
      @moondb.ToValue::to_value(why),
      @moondb.ToValue::to_value(finding),
      @moondb.ToValue::to_value(evidence),
      kept(Some(build)),
      kept(far_build),
    ],
  )
  guard stored is [row] else { fail("the store returned no result") }
  let row = result_of(row)
  record_change(tx, "result", "\{run}/\{case_id}", from?, to=row)
  (from, row)
}

///|
/// A finding, as the store holds it.
priv struct FindingRow {
  id : Int32
  /// The run it was seen in; none outside of one.
  run : Int32?
  state : @finding.State
  record : @finding.Record
  /// The version that holds the fix, once one is said to.
  fixed_in : String?
  /// Why it was withdrawn.
  why : String?
  at : String
}

///|
/// The finding's record, with where it stands beside it.
impl ToJson for FindingRow with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "run": @help.nullable(self.run),
    "state": ToJson::to_json(self.state),
    "record": ToJson::to_json(self.record),
    "fixed_in": @help.nullable(self.fixed_in),
    "why": @help.nullable(self.why),
    "at": ToJson::to_json(self.at),
  }
}

///|
fn finding_of(row : @moondb.Row) -> FindingRow raise {
  let record = match @finding.Record::read(json_of(row, "record")) {
    Ok(record) => record
    Err(faults) => fail("a finding in the store: \{faults.join("; ")}")
  }
  {
    id: row.int_by("id"),
    run: row.read_by("run"),
    state: coded(row, "state"),
    record,
    fixed_in: row.read_by("fixed_in"),
    why: row.read_by("why"),
    at: row.text_by("at"),
  }
}

///|
/// A run only sees findings of its project up to and including that run.
fn finding_rows(tx : @db.Tx, through? : RunRow) -> Array[FindingRow] raise {
  let rows = match through {
    None => tx.query("SELECT * FROM findings ORDER BY id", [])
    Some(run) =>
      tx.query(
        "SELECT f.* FROM findings f JOIN runs r ON r.id = f.run WHERE r.project = ? AND r.id <= ? ORDER BY f.id",
        [Text(run.project), Int(run.id)],
      )
  }
  rows.map(finding_of)
}

///|
fn finding_row(tx : @db.Tx, id : Int32) -> FindingRow? raise {
  tx
  .query("SELECT * FROM findings WHERE id = ?", [Int(id)])
  .get(0)
  .map(finding_of)
}

///|
/// Records a finding, open.
fn add_finding(
  tx : @db.Tx,
  record : @finding.Record,
  run~ : Int32?,
) -> FindingRow raise {
  insert_row(
    tx,
    "finding",
    finding_of,
    "INSERT INTO findings (run, state, record, at) VALUES (?, 'open', ?, \{utc_now})",
    [@moondb.ToValue::to_value(run), kept(Some(record))],
  )
}

///|
/// Writes `to`, the finding `from` after a step its state allowed.
fn set_finding(tx : @db.Tx, from : FindingRow, to : FindingRow) -> Unit raise {
  tx.execute(
    "UPDATE findings SET state = ?, record = ?, fixed_in = ?, why = ? WHERE id = ?",
    [
      Text(@help.Table::code(to.state)),
      kept(Some(to.record)),
      @moondb.ToValue::to_value(to.fixed_in),
      @moondb.ToValue::to_value(to.why),
      Int(from.id),
    ],
  )
  record_change(tx, "finding", from.id, from~, to~)
}

///|
/// The figures one `measure take` left, and the bare line of the same
/// minute, each as JSON.
priv struct FiguresRow {
  id : Int32
  run : Int32
  figures : Json
  line : Json?
  at : String
  /// What was on the run's device then, and on the far side.
  build : @run.Seen
  far_build : @run.Seen?
}

///|
impl ToJson for FiguresRow with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "run": ToJson::to_json(self.run),
    "figures": self.figures,
    "line": @help.nullable(self.line),
    "at": ToJson::to_json(self.at),
    "build": Json(self.build),
    "far_build": @help.nullable(self.far_build),
  }
}

///|
/// The figures of `run`, in the order taken.
fn figures_rows(tx : @db.Tx, run : Int32) -> Array[FiguresRow] raise {
  tx
  .query("SELECT * FROM figures WHERE run = ? ORDER BY id", [Int(run)])
  .map(figures_of)
}

///|
fn figures_of(row : @moondb.Row) -> FiguresRow raise {
  {
    id: row.int_by("id"),
    run: row.int_by("run"),
    figures: json_of(row, "figures"),
    line: (row.read_by("line") : String?).map(text => @json.parse(text)),
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
    far_build: seen_of(row, "far_build"),
  }
}

///|
/// Records what one `measure take` measured.
fn add_figures(
  tx : @db.Tx,
  run~ : Int32,
  figures~ : Json,
  line~ : Json?,
  build~ : @run.Seen = unseen(),
  far_build? : @run.Seen,
) -> FiguresRow raise {
  insert_row(
    tx,
    "figures",
    figures_of,
    "INSERT INTO figures (run, figures, line, at, build, far_build) VALUES (?, ?, ?, \{utc_now}, ?, ?)",
    [
      Int(run),
      Text(figures.stringify()),
      kept(line),
      kept(Some(build)),
      kept(far_build),
    ],
  )
}

///|
/// The evidence taken of one device at one moment.
priv struct EvidenceRow {
  id : Int32
  run : Int32?
  finding : Int32?
  device : String
  /// The pictures, by their paths on this host.
  files : Array[String]
  /// What the app's status command answered.
  status : String?
  at : String
  /// What was on that device then.
  build : @run.Seen
}

///|
impl ToJson for EvidenceRow with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "run": @help.nullable(self.run),
    "finding": @help.nullable(self.finding),
    "device": ToJson::to_json(self.device),
    "files": ToJson::to_json(self.files),
    "status": @help.nullable(self.status),
    "at": ToJson::to_json(self.at),
    "build": Json(self.build),
  }
}

///|
/// All the evidence kept, the oldest first.
fn evidence_rows(tx : @db.Tx) -> Array[EvidenceRow] raise {
  tx.query("SELECT * FROM evidence ORDER BY id", []).map(evidence_of)
}

///|
fn evidence_of(row : @moondb.Row) -> EvidenceRow raise {
  {
    id: row.int_by("id"),
    run: row.read_by("run"),
    finding: row.read_by("finding"),
    device: row.text_by("device"),
    files: @json.from_json(json_of(row, "files")),
    status: row.read_by("status"),
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
  }
}

///|
/// Records evidence taken of `device`.
fn add_evidence(
  tx : @db.Tx,
  run~ : Int32?,
  finding~ : Int32?,
  device~ : String,
  files~ : Array[String],
  status~ : String?,
  build~ : @run.Seen = unseen(),
) -> EvidenceRow raise {
  insert_row(
    tx,
    "evidence",
    evidence_of,
    "INSERT INTO evidence (run, finding, device, files, status, at, build) VALUES (?, ?, ?, ?, ?, \{utc_now}, ?)",
    [
      @moondb.ToValue::to_value(run),
      @moondb.ToValue::to_value(finding),
      Text(device),
      kept(Some(files)),
      @moondb.ToValue::to_value(status),
      kept(Some(build)),
    ],
  )
}

///|
/// The build the very flow `steps` last passed on, `None` when it never did.
fn flow_passed(
  tx : @db.Tx,
  app~ : String,
  flow~ : String,
  steps~ : String,
) -> @run.Seen? raise {
  let rows = tx.query(
    "SELECT build FROM flows_passed WHERE app = ? AND flow = ? AND steps = ? ORDER BY id DESC LIMIT 1",
    [Text(app), Text(flow), Text(steps)],
  )
  rows.get(0).bind(row => seen_of(row, "build"))
}

///|
/// Keeps that the flow passed on `build`, once for each build.
fn add_flow_passed(
  tx : @db.Tx,
  app~ : String,
  flow~ : String,
  steps~ : String,
  build~ : @run.Seen,
) -> Unit raise {
  let build = ToJson::to_json(build)
  let inserted = tx.query(
    (
      $|INSERT INTO flows_passed (app, flow, steps, build, at)
      $|SELECT ?1, ?2, ?3, ?4, \{utc_now}
      $|WHERE NOT EXISTS (
      $|  SELECT 1 FROM flows_passed
      $|  WHERE app = ?1 AND flow = ?2 AND steps = ?3 AND build = ?4
      $|) RETURNING id, at
    ),
    [Text(app), Text(flow), Text(steps), Text(build.stringify())],
  )
  guard inserted is [row] else { return }
  let id = row.int(0)
  let pass : Json = {
    "id": Json(id),
    "app": Json(app),
    "flow": Json(flow),
    "steps": Json(steps),
    "build": build,
    "at": Json(row.text_by("at")),
  }
  record_change(tx, "flow_passed", id, to=pass)
}

///|
/// Forgets evidence whose files are deleted.
fn remove_evidence(tx : @db.Tx, row : EvidenceRow) -> Unit raise {
  tx.execute("DELETE FROM evidence WHERE id = ?", [Int(row.id)])
  record_change(tx, "evidence", row.id, from=row)
}
