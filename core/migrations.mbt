///|
/// The store's migration steps, in order: step `n` takes it from
/// `user_version` `n - 1` to `n`, each in a transaction of its own, run as
/// the store is opened (`tide-cli help database`). Only ever appended: a
/// released step is never edited, since stores past it never run it again.
/// The runtime keeps its own tables, `changes` and `store_config`, beside
/// these.
pub let migrations : Array[String] = [
  "CREATE TABLE devices (name TEXT PRIMARY KEY, platform TEXT NOT NULL, tier TEXT NOT NULL, reach TEXT NOT NULL, address TEXT, password_command TEXT)",
  // `read`, `back` and `clean` are programs: JSON lists of arguments.
   "CREATE TABLE undos (id INTEGER PRIMARY KEY AUTOINCREMENT, device TEXT NOT NULL, what TEXT NOT NULL, state TEXT NOT NULL, before TEXT NOT NULL, read TEXT NOT NULL, back TEXT NOT NULL, clean TEXT NOT NULL, password INTEGER NOT NULL, owner TEXT NOT NULL, problem TEXT NOT NULL, at TEXT NOT NULL)",
  "CREATE TABLE runs (id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, version TEXT NOT NULL, device TEXT NOT NULL, far TEXT, project TEXT NOT NULL, started_at TEXT NOT NULL, ended_at TEXT)",
  // One run is open at a time.
   "CREATE UNIQUE INDEX one_open_run ON runs ((1)) WHERE ended_at IS NULL", "CREATE TABLE results (run INTEGER NOT NULL REFERENCES runs (id), case_id TEXT NOT NULL, outcome TEXT NOT NULL, why TEXT, finding INTEGER, at TEXT NOT NULL, PRIMARY KEY (run, case_id))",
  // `record` is the finding as it was written, one JSON object.
   "CREATE TABLE findings (id INTEGER PRIMARY KEY AUTOINCREMENT, run INTEGER, state TEXT NOT NULL, record TEXT NOT NULL, fixed_in TEXT, why TEXT, at TEXT NOT NULL)",
  // `figures` and `line` are JSON: a run's figures by name, and the bare
  // line of the same minute.
   "CREATE TABLE figures (id INTEGER PRIMARY KEY AUTOINCREMENT, run INTEGER NOT NULL REFERENCES runs (id), figures TEXT NOT NULL, line TEXT, at TEXT NOT NULL)",
  // `status` is what the app's status command answered, `files` a JSON list
  // of paths.
   "CREATE TABLE evidence (id INTEGER PRIMARY KEY AUTOINCREMENT, run INTEGER, finding INTEGER, device TEXT NOT NULL, files TEXT NOT NULL, status TEXT, at TEXT NOT NULL)",
  // One opaque key per registration, so a project can compare devices
  // without ever learning their names, addresses or users.
   "ALTER TABLE devices ADD COLUMN figure_key TEXT NOT NULL DEFAULT ''; UPDATE devices SET figure_key = lower(hex(randomblob(16))); CREATE UNIQUE INDEX figure_keys ON devices(figure_key)",
  // Which build of the app was on the devices, as JSON: the one a run is of,
  // what its device held as it ended, and what was there as each thing was
  // recorded. Null for what is from before this was kept.
   "ALTER TABLE runs ADD COLUMN build TEXT; ALTER TABLE runs ADD COLUMN far_build TEXT; ALTER TABLE runs ADD COLUMN end_build TEXT; ALTER TABLE results ADD COLUMN build TEXT; ALTER TABLE results ADD COLUMN far_build TEXT; ALTER TABLE figures ADD COLUMN build TEXT; ALTER TABLE figures ADD COLUMN far_build TEXT; ALTER TABLE evidence ADD COLUMN build TEXT",
  // A flow that passed whole, once for each build: `steps` is what it does
  // and checks, so that a changed one is another. A later failure of the same
  // speaks for the app.
   "CREATE TABLE flows_passed (id INTEGER PRIMARY KEY AUTOINCREMENT, app TEXT NOT NULL, flow TEXT NOT NULL, steps TEXT NOT NULL, build TEXT NOT NULL, at TEXT NOT NULL)",
  // What kind of device the run and its far side had as it began, and their
  // macOS, as JSON; which evidence shows a result.
   "ALTER TABLE runs ADD COLUMN systems TEXT; ALTER TABLE results ADD COLUMN evidence INTEGER",
]
