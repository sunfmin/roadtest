///|
/// A text column's value: `NULL` for none.
fn text(value : String?) -> @moondb.Value {
  match value {
    Some(value) => Text(value)
    None => Null
  }
}

///|
/// A whole number column's value: `NULL` for none.
fn whole(value : Int32?) -> @moondb.Value {
  match value {
    Some(value) => Int(value)
    None => Null
  }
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
/// Now, as the store writes every time.
fn now(tx : @db.Tx) -> String raise {
  tx.query("SELECT strftime('%Y-%m-%dT%H:%M:%SZ', 'now')", [])[0].text(0)
}

///|
/// The id of the row this transaction inserted last.
fn inserted(tx : @db.Tx) -> Int32 raise {
  tx.query("SELECT last_insert_rowid()", [])[0].int(0)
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
/// The device registered as `name`.
fn device_row(tx : @db.Tx, name : String) -> @device.Device? raise {
  match tx.query("SELECT * FROM devices WHERE name = ?", [Text(name)]) {
    [row, ..] => Some(device_of(row))
    _ => None
  }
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
      text(device.address),
      text(device.password_command),
    ],
  )
  tx.change(
    kind="device",
    id=device.name,
    from=None,
    to=Some(ToJson::to_json(device)),
  )
}

///|
/// Forgets `device`.
fn remove_device(tx : @db.Tx, device : @device.Device) -> Unit raise {
  tx.execute("DELETE FROM devices WHERE name = ?", [Text(device.name)])
  tx.change(
    kind="device",
    id=device.name,
    from=Some(ToJson::to_json(device)),
    to=None,
  )
}

///|
fn undo_of(row : @moondb.Row) -> @journal.Undo raise {
  let program = column => {
    let words : Array[String] = @json.from_json(json_of(row, column))
    FixedArray::from_array(words)
  }
  {
    id: row.int64_by("id"),
    device: row.text_by("device"),
    what: row.text_by("what"),
    state: coded(row, "state"),
    before: row.text_by("before"),
    read: program("read"),
    back: program("back"),
    clean: program("clean"),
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
    [text(device)],
  )
  .map(undo_of)
}

///|
/// The undo `id`, which the store holds.
fn undo_row(tx : @db.Tx, id : Int64) -> @journal.Undo raise {
  undo_of(tx.query("SELECT * FROM undos WHERE id = ?", [Int64(id)])[0])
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
  let program = (words : Array[String]) => {
    @moondb.Value::Text(ToJson::to_json(words).stringify())
  }
  tx.execute(
    "INSERT INTO undos (device, what, state, before, read, back, clean, password, owner, problem, at) VALUES (?, ?, 'halfway', ?, ?, ?, ?, ?, ?, '', ?)",
    [
      Text(device),
      Text(change.what),
      Text(before),
      program(change.read),
      program(change.back),
      program(change.clean),
      Int(if change.password { 1 } else { 0 }),
      Text(owner),
      Text(now(tx)),
    ],
  )
  let undo = undo_row(tx, inserted(tx).to_int64())
  tx.change(
    kind="undo",
    id=undo.id.to_string(),
    from=None,
    to=Some(ToJson::to_json(undo)),
  )
  undo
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
  let from = undo_row(tx, id)
  tx.execute(
    "UPDATE undos SET state = ?, owner = ?, problem = ? WHERE id = ?",
    [Text(@help.Table::code(state)), Text(owner), Text(problem), Int64(id)],
  )
  tx.change(
    kind="undo",
    id=id.to_string(),
    from=Some(ToJson::to_json(from)),
    to=Some(ToJson::to_json(undo_row(tx, id))),
  )
}

///|
/// Puts `owner` at work on `undo`, unless it was closed or taken since it
/// was read: whether it did.
fn claim_undo(tx : @db.Tx, undo : @journal.Undo, owner : String) -> Bool raise {
  let now = undo_row(tx, undo.id)
  if now.state is Closed || now.owner != undo.owner {
    return false
  }
  // Halfway from here on: cut off, it is no longer whole.
  set_undo(tx, undo.id, Halfway, owner~, problem=now.problem)
  true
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
  }
}

///|
/// What `column` says was on a device; `None` where nothing was kept.
fn seen_of(row : @moondb.Row, column : String) -> @run.Seen? raise {
  if row.is_null_by(column) {
    None
  } else {
    Some(@run.Seen::read(json_of(row, column)))
  }
}

///|
/// What was on a device when nothing says so.
fn unseen() -> @run.Seen {
  @run.Seen::read(Json::null())
}

///|
/// `value` as its JSON in a column, null for none.
fn[T : ToJson] kept(value : T?) -> @moondb.Value {
  text(value.map(value => ToJson::to_json(value).stringify()))
}

///|
/// The first run `sql` answers.
fn one_run(
  tx : @db.Tx,
  sql : String,
  params : Array[@moondb.Value],
) -> RunRow? raise {
  match tx.query(sql, params) {
    [row, ..] => Some(run_of(row))
    _ => None
  }
}

///|
/// The open run: there is one at most.
fn open_run(tx : @db.Tx) -> RunRow? raise {
  one_run(tx, "SELECT * FROM runs WHERE ended_at IS NULL", [])
}

///|
/// The run `id`.
fn run_row(tx : @db.Tx, id : Int32) -> RunRow? raise {
  one_run(tx, "SELECT * FROM runs WHERE id = ?", [Int(id)])
}

///|
/// The run started last, open or not.
fn last_run(tx : @db.Tx) -> RunRow? raise {
  one_run(tx, "SELECT * FROM runs ORDER BY id DESC LIMIT 1", [])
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
) -> RunRow raise {
  tx.execute(
    "INSERT INTO runs (kind, version, device, far, project, started_at, build, far_build) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    [
      Text(@help.Table::code(kind)),
      Text(version),
      Text(device),
      text(far),
      Text(project),
      Text(now(tx)),
      kept(build),
      kept(far_build),
    ],
  )
  let id = inserted(tx)
  guard run_row(tx, id) is Some(run) else { fail("run \{id} is not there") }
  tx.change(
    kind="run",
    id=id.to_string(),
    from=None,
    to=Some(ToJson::to_json(run)),
  )
  run
}

///|
/// Ends `run`, whose device held `seen` then.
fn end_run(tx : @db.Tx, run : RunRow, seen : @run.Seen) -> RunRow raise {
  let run = settle_build(tx, run, seen)
  let at = now(tx)
  tx.execute("UPDATE runs SET ended_at = ?, end_build = ? WHERE id = ?", [
    Text(at),
    kept(Some(seen)),
    Int(run.id),
  ])
  let ended = { ..run, ended_at: Some(at), end_build: Some(seen), }
  tx.change(
    kind="run",
    id=run.id.to_string(),
    from=Some(ToJson::to_json(run)),
    to=Some(ToJson::to_json(ended)),
  )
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
  tx.change(
    kind="run",
    id=run.id.to_string(),
    from=Some(ToJson::to_json(run)),
    to=Some(ToJson::to_json(settled)),
  )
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
    "at": ToJson::to_json(self.at),
    "build": Json(self.build),
    "far_build": @help.nullable(self.far_build),
  }
}

///|
/// The results of `run`, in the order recorded.
fn result_rows(tx : @db.Tx, run : Int32) -> Array[ResultRow] raise {
  tx
  .query("SELECT * FROM results WHERE run = ? ORDER BY rowid", [Int(run)])
  .map(row => {
    run: row.int_by("run"),
    case_id: row.text_by("case_id"),
    outcome: coded(row, "outcome"),
    why: row.read_by("why"),
    finding: row.read_by("finding"),
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
    far_build: seen_of(row, "far_build"),
  })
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
  build~ : @run.Seen = unseen(),
  far_build? : @run.Seen,
) -> ResultRow raise {
  let from = result_rows(tx, run)
    .iter()
    .find_first(row => row.case_id == case_id)
  if from is Some(row) &&
    row.outcome == outcome &&
    row.why == why &&
    row.finding == finding &&
    row.build == build &&
    row.far_build == far_build {
    return row
  }
  let row = {
    run,
    case_id,
    outcome,
    why,
    finding,
    at: now(tx),
    build,
    far_build,
  }
  tx.execute(
    "INSERT OR REPLACE INTO results (run, case_id, outcome, why, finding, at, build, far_build) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    [
      Int(run),
      Text(case_id),
      Text(@help.Table::code(outcome)),
      text(why),
      whole(finding),
      Text(row.at),
      kept(Some(build)),
      kept(far_build),
    ],
  )
  tx.change(
    kind="result",
    id="\{run}/\{case_id}",
    from=from.map(row => ToJson::to_json(row)),
    to=Some(ToJson::to_json(row)),
  )
  row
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
/// Every finding, in the order recorded.
fn finding_rows(tx : @db.Tx) -> Array[FindingRow] raise {
  tx.query("SELECT * FROM findings ORDER BY id", []).map(finding_of)
}

///|
/// The finding `id`.
fn finding_row(tx : @db.Tx, id : Int32) -> FindingRow? raise {
  match tx.query("SELECT * FROM findings WHERE id = ?", [Int(id)]) {
    [row, ..] => Some(finding_of(row))
    _ => None
  }
}

///|
/// Records a finding, open.
fn add_finding(
  tx : @db.Tx,
  record : @finding.Record,
  run~ : Int32?,
) -> FindingRow raise {
  tx.execute(
    "INSERT INTO findings (run, state, record, at) VALUES (?, 'open', ?, ?)",
    [whole(run), Text(ToJson::to_json(record).stringify()), Text(now(tx))],
  )
  let id = inserted(tx)
  guard finding_row(tx, id) is Some(row) else {
    fail("finding \{id} is not there")
  }
  tx.change(
    kind="finding",
    id=id.to_string(),
    from=None,
    to=Some(ToJson::to_json(row)),
  )
  row
}

///|
/// Writes `to`, the finding `from` after a step its state allowed.
fn set_finding(tx : @db.Tx, from : FindingRow, to : FindingRow) -> Unit raise {
  tx.execute(
    "UPDATE findings SET state = ?, record = ?, fixed_in = ?, why = ? WHERE id = ?",
    [
      Text(@help.Table::code(to.state)),
      Text(ToJson::to_json(to.record).stringify()),
      text(to.fixed_in),
      text(to.why),
      Int(from.id),
    ],
  )
  tx.change(
    kind="finding",
    id=from.id.to_string(),
    from=Some(ToJson::to_json(from)),
    to=Some(ToJson::to_json(to)),
  )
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
  .map(row => {
    id: row.int_by("id"),
    run: row.int_by("run"),
    figures: json_of(row, "figures"),
    line: if row.is_null_by("line") {
      None
    } else {
      Some(json_of(row, "line"))
    },
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
    far_build: seen_of(row, "far_build"),
  })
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
  let at = now(tx)
  tx.execute(
    "INSERT INTO figures (run, figures, line, at, build, far_build) VALUES (?, ?, ?, ?, ?, ?)",
    [
      Int(run),
      Text(figures.stringify()),
      text(line.map(line => line.stringify())),
      Text(at),
      kept(Some(build)),
      kept(far_build),
    ],
  )
  let row = { id: inserted(tx), run, figures, line, at, build, far_build, }
  tx.change(
    kind="figures",
    id=row.id.to_string(),
    from=None,
    to=Some(ToJson::to_json(row)),
  )
  row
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
  tx
  .query("SELECT * FROM evidence ORDER BY id", [])
  .map(row => {
    id: row.int_by("id"),
    run: row.read_by("run"),
    finding: row.read_by("finding"),
    device: row.text_by("device"),
    files: @json.from_json(json_of(row, "files")),
    status: row.read_by("status"),
    at: row.text_by("at"),
    build: seen_of(row, "build").unwrap_or(unseen()),
  })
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
  let at = now(tx)
  tx.execute(
    "INSERT INTO evidence (run, finding, device, files, status, at, build) VALUES (?, ?, ?, ?, ?, ?, ?)",
    [
      whole(run),
      whole(finding),
      Text(device),
      Text(ToJson::to_json(files).stringify()),
      text(status),
      Text(at),
      kept(Some(build)),
    ],
  )
  let row = {
    id: inserted(tx),
    run,
    finding,
    device,
    files,
    status,
    at,
    build,
  }
  tx.change(
    kind="evidence",
    id=row.id.to_string(),
    from=None,
    to=Some(ToJson::to_json(row)),
  )
  row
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
  match rows {
    [row, ..] => Some(@run.Seen::read(@json.parse(row.text_by("build"))))
    _ => None
  }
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
  let there = tx.query(
    "SELECT id FROM flows_passed WHERE app = ? AND flow = ? AND steps = ? AND build = ?",
    [Text(app), Text(flow), Text(steps), Text(build.stringify())],
  )
  if !there.is_empty() {
    return
  }
  let at = now(tx)
  tx.execute(
    "INSERT INTO flows_passed (app, flow, steps, build, at) VALUES (?, ?, ?, ?, ?)",
    [Text(app), Text(flow), Text(steps), Text(build.stringify()), Text(at)],
  )
  let id = inserted(tx)
  tx.change(
    kind="flow_passed",
    id=id.to_string(),
    from=None,
    to=Some({
      "id": Json(id),
      "app": Json(app),
      "flow": Json(flow),
      "steps": Json(steps),
      "build": build,
      "at": Json(at),
    }),
  )
}

///|
/// Forgets evidence whose files are deleted.
fn remove_evidence(tx : @db.Tx, row : EvidenceRow) -> Unit raise {
  tx.execute("DELETE FROM evidence WHERE id = ?", [Int(row.id)])
  tx.change(
    kind="evidence",
    id=row.id.to_string(),
    from=Some(ToJson::to_json(row)),
    to=None,
  )
}
