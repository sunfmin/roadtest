///|
/// A host with two made-up devices, `spare-desk` and `far-desk`, both with
/// the same app, which is only its `Info.plist`, and a
/// project whose app has a case in each area, all under one scratch
/// directory.
priv struct Host {
  root : String
  db : String
  project : String
}

///|
async fn with_host(body : async (Host) -> Unit) -> Unit {
  @scratch.with_dir("run", async fn(root) {
    let root = @fs.realpath(root)
    let host = { root, db: "\{root}/data/store.db", project: "\{root}/app", }
    @fs.mkdir("\{host.project}/roadtest/flows", recursive=true)
    let case_ = (id : String, area : String) => {
      let json : Json = {
        "id": id,
        "area": area,
        "situation": "Do \{id}",
        "expected": "It is done",
      }
      json
    }
    let app : Json = {
      "kind": "roadtest.app",
      "version": 1,
      "name": "Lantern",
      "platform": "mac",
      "bundle_id": "com.example.lantern",
      "installed": "~/Applications/Lantern.app",
      "far_side": true,
      "cases": [
        case_("first", "first_use"),
        case_("upgrade", "upgrade"),
        case_("open", "main"),
        case_("sleep", "trouble"),
        case_("older", "mixed_versions"),
        {
          "id": "alone",
          "area": "far_without_app",
          "does_not_apply": "it needs itself on both sides",
        },
        {
          "id": "speed",
          "area": "figures",
          "does_not_apply": "nothing is slow",
        },
      ],
    }
    @fs.write_text(
      "\{host.project}/roadtest/app.json",
      app.stringify(),
      create_mode=CreateNew,
    )
    for name in ["spare-desk", "far-desk"] {
      host.done(add_desk(name)) |> ignore
    }
    body(host)
  })
}

///|
fn add_desk(name : String, dry_run~ : Bool = false) -> @core.Request {
  Device(
    Add(
      name~,
      platform=Mac,
      tier=Connect,
      reach=Local,
      address=None,
      password_command=None,
      dry_run~,
    ),
  )
}

///|
/// What `request` answers, as JSON; every answer reads back as itself.
async fn Host::ask(self : Host, request : @core.Request) -> Json {
  let env = @env.get_env_vars()
  env["HOME"] = self.root
  let json = ToJson::to_json(handle_in(env, request, db=self.db))
  let back : @core.Answer = @json.from_json(json)
  assert_eq(ToJson::to_json(back), json)
  json
}

///|
/// What `request` answers when it is not refused.
async fn Host::done(self : Host, request : @core.Request) -> Json {
  let json = self.ask(request)
  assert_false(json is { "faults": _, .. }, msg=json.stringify())
  json
}

///|
/// The code `request` is refused for.
async fn Host::refused(self : Host, request : @core.Request) -> String {
  match self.ask(request) {
    { "faults": [{ "code": String(code), .. }, ..], .. } => code
    json => json.stringify()
  }
}

///|
async fn Host::installs(
  self : Host,
  version : String,
  number~ : String = "7",
) -> Unit {
  let at = "\{self.root}/Applications/Lantern.app/Contents"
  @fs.mkdir(at, recursive=true, allow_existing=true)
  @fs.write_text(
    "\{at}/Info.plist",
    "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>com.example.lantern</string><key>CFBundleShortVersionString</key><string>\{version}</string><key>CFBundleVersion</key><string>\{number}</string></dict></plist>",
    create_mode=CreateOrTruncate,
  )
}

///|
/// Figures taken now, on the build that the open run is of.
async fn Host::measured(self : Host, figures : Json) -> Unit {
  self.write(tx => {
    guard open_run(tx) is Some(run) && run.build is Some(build) else {
      fail("no run of a build")
    }
    add_figures(tx, run=run.id, figures~, line=None, build=There(build))
  })
  |> ignore
}

///|
fn Host::start_request(
  self : Host,
  version : String,
  kind~ : @run.Kind = Full,
  dry_run~ : Bool = false,
) -> @core.Request {
  Run(
    Start(
      kind~,
      version~,
      device="spare-desk",
      far=Some("far-desk"),
      project=Some(self.project),
      dry_run~,
    ),
  )
}

///|
async fn Host::start(
  self : Host,
  version : String,
  kind~ : @run.Kind = Full,
) -> Unit {
  self.installs(version)
  self.done(self.start_request(version, kind~)) |> ignore
}

///|
async fn Host::page(self : Host, language? : String) -> String {
  guard self.done(Report(language~, project=None, dry_run=false))
    is { "report": String(path), .. } else {
    fail("no report")
  }
  @fs.read_text(path)
}

///|
fn result(
  case : String,
  outcome : @run.Outcome,
  why? : String,
  finding? : Int32,
  evidence? : Int32,
) -> @core.Request {
  Result(case~, outcome~, why~, finding~, evidence~, dry_run=false)
}

///|
/// Every case passes, but `except`.
async fn Host::pass(self : Host, except~ : String = "") -> Unit {
  for case in ["first", "upgrade", "open", "sleep", "older"] {
    if case != except {
      self.done(result(case, Passed)) |> ignore
    }
  }
}

///|
/// Writes to the store what only a real device gives.
async fn[T] Host::write(self : Host, body : (@db.Tx) -> T raise) -> T {
  let store = @db.open(self.db, migrations=@core.migrations)
  defer store.close()
  store.write(dry_run=false, body).0
}

///|
/// Evidence of the open run: one picture's file, and its path.
async fn Host::evidence(self : Host, name : String) -> String {
  let dir = "\{self.root}/data/evidence/\{name}"
  @fs.mkdir(dir, recursive=true)
  let path = "\{dir}/spare-desk-0-1.jpg"
  @fs.write_text(path, "a picture", create_mode=CreateNew)
  self.write(tx => {
    add_evidence(
      tx,
      run=open_run(tx).map(run => run.id),
      finding=None,
      device="spare-desk",
      files=[path],
      status=None,
    )
  })
  |> ignore
  path
}

///|
/// Records a finding of `open`, seen in `version`: its id.
async fn Host::find(
  self : Host,
  version : String,
  evidence : String,
  grave~ : Bool = true,
  device~ : String = "spare-desk",
) -> Int32 {
  let record : Json = {
    "title": "It stays black",
    "grave": grave,
    "case": "open",
    "device": device,
    "version": version,
    "situation": "a fresh install",
    "steps": ["open it"],
    "seen": "a black window",
    "expected": "a picture",
    "evidence": [evidence],
    "fixed_means": "the picture shows",
  }
  let from = "\{self.root}/finding.json"
  @fs.write_text(from, record.stringify(), create_mode=CreateOrTruncate)
  match self.done(Finding(Add(from~, dry_run=false))) {
    { "finding": { "id": Number(id, ..), .. }, .. } => id.to_int()
    json => fail(json.stringify())
  }
}

///|
/// The verdict of the last run, or the one the open run would end with now.
async fn Host::verdict(self : Host) -> String {
  match self.ask(Run(End(dry_run=true))) {
    { "would": { "run": { "verdict": String(verdict), .. }, .. }, .. } =>
      verdict
    _ =>
      match self.done(Run(Show(id=None))) {
        { "run": { "verdict": String(verdict), .. }, .. } => verdict
        json => json.stringify()
      }
  }
}

///|
/// The command `next` answers.
async fn Host::next(self : Host) -> String {
  match self.done(Next(project=None)) {
    { "command": String(command), .. } => command
    { "command": Null, .. } => "none"
    json => json.stringify()
  }
}

///|
async test "the verdict is computed from what was recorded: untested, failed and grave each hold a release back" {
  with_host(async fn(host) {
    host.start("2.4")
    assert_eq(host.verdict(), "cannot_say")
    host.pass()
    assert_eq(host.verdict(), "ready")
    host.done(result("sleep", Untested, why="its person was there")) |> ignore
    assert_eq(host.verdict(), "cannot_say")
    host.done(result("sleep", Failed)) |> ignore
    assert_eq(host.verdict(), "not_ready")
    host.done(result("sleep", Passed)) |> ignore
    let small = host.find("2.4", host.evidence("a"), grave=false)
    assert_eq(host.verdict(), "ready")
    host.done(Finding(Withdraw(id=small, why="no problem", dry_run=false)))
    |> ignore
    host.find("2.4", host.evidence("b")) |> ignore
    assert_eq(host.verdict(), "not_ready")
  })
}

///|
async test "a quick run never answers ready, and writes no release" {
  with_host(async fn(host) {
    host.start("2.4", kind=Quick)
    host.pass()
    assert_eq(host.verdict(), "cannot_say")
    assert_true(host.done(Run(End(dry_run=false))) is { "release": Null, .. })
    assert_false(@fs.exists("\{host.project}/roadtest/releases"))
  })
}

///|
async test "an untested case is recorded with its reason, and no case the project has not" {
  with_host(async fn(host) {
    assert_eq(host.refused(result("open", Passed)), "no_run")
    host.start("2.4")
    assert_eq(host.refused(result("open", Untested, why=" ")), "usage")
    assert_eq(host.refused(result("nosuch", Passed)), "not_there")
    assert_eq(host.refused(result("alone", Passed)), "not_there")
    assert_eq(host.refused(result("open", Failed, finding=9)), "not_there")
  })
}

///|
async test "a finding is closed only by a passed retest in a newer version on its own device" {
  with_host(async fn(host) {
    let retest = (id, outcome) => {
      @core.Request::Finding(Retest(id~, outcome~, dry_run=false))
    }
    let waiting = (id, version) => {
      @core.Request::Finding(Waiting(id~, version~, dry_run=false))
    }
    host.start("2.4")
    let id = host.find("2.4", host.evidence("a"))
    assert_eq(host.refused(retest(id, Passed)), "finding_stays")
    assert_eq(host.refused(waiting(id, "2.4")), "finding_stays")
    host.done(waiting(id, "2.5")) |> ignore
    // The same version, and one before the fix, show nothing.
    assert_eq(host.refused(retest(id, Passed)), "finding_stays")
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.4.1")
    assert_eq(host.refused(retest(id, Passed)), "finding_stays")
    host.done(Run(End(dry_run=false))) |> ignore
    // Another device shows nothing either.
    host.done(add_desk("third-desk")) |> ignore
    host.installs("2.5")
    host.done(
      Run(
        Start(
          kind=Quick,
          version="2.5",
          device="far-desk",
          far=Some("third-desk"),
          project=Some(host.project),
          dry_run=false,
        ),
      ),
    )
    |> ignore
    assert_eq(host.refused(retest(id, Passed)), "finding_stays")
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.5")
    let closed = host.done(retest(id, Passed))
    assert_true(
      closed is { "finding": { "state": String("closed"), .. }, .. },
      msg=closed.stringify(),
    )
    assert_true(
      host
      .done(Run(Show(id=None)))
      .stringify()
      .contains("\"case\":\"open\",\"area\":\"main\",\"outcome\":\"passed\""),
    )
    // Closed is for good.
    assert_eq(host.refused(retest(id, Failed)), "finding_stays")
  })
}

///|
async test "a failed retest opens the finding again with the new evidence" {
  with_host(async fn(host) {
    host.start("2.4")
    let old = host.evidence("a")
    let id = host.find("2.4", old)
    host.done(Finding(Waiting(id~, version="2.5", dry_run=false))) |> ignore
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.5")
    let retest = @core.Request::Finding(
      Retest(id~, outcome=Failed, dry_run=false),
    )
    assert_eq(host.refused(retest), "bad_finding")
    let new = host.evidence("b")
    let opened = host.done(retest)
    assert_true(
      opened
      is {
        "finding": {
          "state": String("open"),
          "record": { "evidence": [String(first), String(second)], .. },
          ..
        },
        ..
      } &&
      (first, second) == (new, old),
      msg=opened.stringify(),
    )
    assert_eq(host.verdict(), "not_ready")
  })
}

///|
async test "a finding is refused until it holds all of it, every fault at once" {
  with_host(async fn(host) {
    host.start("2.4")
    let from = "\{host.root}/finding.json"
    let add = @core.Request::Finding(Add(from~, dry_run=false))
    assert_eq(host.refused(add), "bad_finding")
    let invalid = async fn(text : String) -> Array[Json] {
      @fs.write_text(from, text, create_mode=CreateOrTruncate)
      guard host.ask(add) is { "faults": Array(faults), .. } else {
        fail("taken")
      }
      faults
    }
    assert_eq(invalid("{\"title\":\"x\"}").length(), 10)
    let unknown =
      #|{"title":"x","grave":true,"case":"nosuch","device":"nosuch","version":"2.4","situation":"x","steps":["x"],"seen":"x","expected":"x","evidence":["/nosuch.jpg"],"fixed_means":"x"}
    assert_eq(invalid(unknown).length(), 3)
    let mixed =
      #|{"title":"x","grave":true,"case":"nosuch","device":"no-desk","version":"2.4","situation":"x","steps":[],"seen":"x","evidence":["/nosuch.jpg"],"fixed_means":"x","more":1}
    let faults = invalid(mixed)
    let said = Json(faults).stringify()
    for
      part in [
        "`steps` is missing", "`expected` is missing", "no field `more`", "no case `nosuch`",
        "no device `no-desk`", "no evidence `/nosuch.jpg`",
      ] {
      assert_true(said.contains(part), msg="\{part}: \{said}")
    }
    assert_eq(faults.length(), 6)
    assert_true(host.done(Finding(List)) is { "unsolved": [], .. })
  })
}

///|
async test "next goes on where another session ended: the fix, the cases, the end, the report, and last the flow owed" {
  with_host(async fn(host) {
    assert_eq(host.next(), "none")
    host.start("2.4")
    host.pass()
    let id = host.find("2.4", host.evidence("a"))
    host.done(result("open", Failed)) |> ignore
    assert_eq(
      host.next(),
      "roadtest result open --outcome failed --finding <ID>",
    )
    host.done(result("open", Failed, finding=id)) |> ignore
    assert_eq(host.next(), "roadtest run end")
    // A page of the open run is not its report.
    host.done(Report(language=None, project=None, dry_run=false)) |> ignore
    host.done(Finding(Waiting(id~, version="2.5", dry_run=false))) |> ignore
    host.done(Run(End(dry_run=false))) |> ignore
    assert_eq(host.next(), "roadtest report --language <en|zh-Hans>")
    host.start("2.5")
    // The retest comes before every case nobody tried.
    let retest = "roadtest finding retest \{id} --outcome <passed|failed>"
    assert_eq(host.next(), retest)
    // An undo left halfway comes before the retest, a kept one after
    // the end, since the app under test may be part of it.
    let change : Change = {
      what: "the network is off",
      read: ["/usr/bin/true"],
      back: ["/usr/bin/true"],
      clean: [],
      password: false,
      left: false,
    }
    let half = host.write(tx => add_undo(tx, "spare-desk", change, "", ""))
    let put_back = "roadtest undo all --device spare-desk"
    assert_eq(host.next(), "roadtest undo one \{half.id}")
    host.write(tx => set_undo(tx, half.id, Kept, owner="", problem=""))
    assert_eq(host.next(), retest)
    host.done(Finding(Retest(id~, outcome=Passed, dry_run=false))) |> ignore
    assert_true(host.next().has_prefix("roadtest result first --outcome"))
    host.pass(except="open")
    assert_eq(host.next(), "roadtest run end")
    host.done(Run(End(dry_run=false))) |> ignore
    assert_eq(host.next(), put_back)
    host.write(tx => set_undo(tx, half.id, Closed, owner="", problem=""))
    host.done(Report(language=None, project=None, dry_run=false)) |> ignore
    assert_eq(host.next(), "roadtest flow record open")
    @fs.write_text(
      "\{host.project}/roadtest/flows/open.flow",
      "",
      create_mode=CreateNew,
    )
    assert_eq(host.next(), "none")
  })
}

///|
async test "only the verdict and the figures of a release are written into the project, with no device's name" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    host.find("2.4", host.evidence("a")) |> ignore
    host.measured(started(900))
    let ended = host.done(Run(End(dry_run=false)))
    let path = "\{host.project}/roadtest/releases/2.4.json"
    assert_true(ended is { "release": String(at), .. } && at == path)
    let there = @fs.readdir("\{host.project}/roadtest")
    // Texts are in order of their length first.
    there.sort()
    assert_eq(there, ["flows", "app.json", "releases"])
    assert_eq(@fs.readdir("\{host.project}/roadtest/releases"), ["2.4.json"])
    let text = @fs.read_text(path)
    guard @json.parse(text) is Object(file) else { fail(text) }
    assert_eq(file.keys().collect(), [
      "kind", "version", "app_version", "day", "verdict", "reasons", "figures",
    ])
    assert_eq(file.get("verdict"), Some("not_ready"))
    assert_eq(file.get("figures"), Some(started(900)))
    for private in ["spare-desk", "far-desk", host.root, "black"] {
      assert_false(text.contains(private), msg=private)
    }
  })
}

///|
/// What `measure take` leaves: the time to start, three times, in ms.
fn started(
  median : Int32,
  line~ : Int32 = 5000,
  observed~ : Bool = false,
) -> Json {
  let figures = @measure.Figures::{
    conditions: {
      devices: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      line: @measure.bare_line(
        kind="wired",
        p50_us=line,
        p95_us=line * 2,
        kib_s=50000,
        elapsed_ms=30000,
      ),
    },
    values: [
      {
        name: "launch",
        unit: "ms",
        better: Lower,
        repeats: @measure.repeats([median - 10, median, median + 10]).unwrap(),
        observed,
      },
    ],
  }
  figures.release()
}

///|
async test "a figure is compared only with the last release's on the same line, and a worse one is not ready" {
  with_host(async fn(host) {
    host.start("2.9")
    host.pass()
    host.measured(started(900))
    // No earlier release: nothing it could be worse than.
    assert_eq(host.verdict(), "ready")
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.10")
    host.pass()
    host.measured(started(1200, line=9000))
    assert_eq(host.verdict(), "cannot_say")
    host.measured(started(910))
    assert_eq(host.verdict(), "ready")
    host.measured(started(1200))
    assert_eq(host.verdict(), "not_ready")
    let html = host.page()
    for part in ["1200 ms", "900 ms", ">2.9<", "1 measurement is worse"] {
      assert_true(html.contains(part), msg=part)
    }
  })
}

///|
async test "the evidence of the oldest runs is removed as new ones come, never that of an open finding" {
  with_host(async fn(host) {
    host.start("1.0")
    let shown = host.evidence("shown")
    host.find("1.0", shown) |> ignore
    let old = host.evidence("old")
    host.done(Run(End(dry_run=false))) |> ignore
    for version in ["1.1", "1.2", "1.3", "1.4"] {
      host.start(version)
      host.done(Run(End(dry_run=false))) |> ignore
    }
    assert_true(@fs.exists(old))
    host.start("1.5")
    let dry = host.done(Run(End(dry_run=true)))
    assert_true(
      dry is { "would": { "evidence_removed": Number(1, ..), .. }, .. },
    )
    assert_true(@fs.exists(old))
    host.done(Run(End(dry_run=false))) |> ignore
    assert_false(@fs.exists(old))
    assert_true(@fs.exists(shown))
  })
}

///|
async test "a second word on a case answers the command that takes it back, the same word changes nothing" {
  with_host(async fn(host) {
    host.start("2.4")
    let first = host.done(result("open", Untested, why="it's late"))
    assert_true(first is { "undo": Null, "irreversible": String(_), .. })
    let same = host.done(result("open", Untested, why="it's late"))
    assert_true(same is { "changed": False, .. })
    let second = host.done(result("open", Passed))
    assert_true(
      second is { "undo": [String(command)], .. } &&
      command ==
      "roadtest result open --outcome untested --why 'it'\"'\"'s late'",
      msg=second.stringify(),
    )
  })
}

///|
async test "the report stays on the host: one page beside the store, in the language asked for" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    let report = (language : String) => {
      @core.Request::Report(
        language=Some(language),
        project=None,
        dry_run=false,
      )
    }
    assert_eq(host.refused(report("fr")), "usage")
    host.done(Run(End(dry_run=false))) |> ignore
    guard host.done(report("zh-Hans")) is { "report": String(path), .. } else {
      fail("no path")
    }
    assert_eq(path, "\{host.root}/data/reports/run-1.html")
    let html = @fs.read_text(path)
    assert_true(html.contains("可以发布"))
    assert_true(html.contains("it needs itself on both sides"))
    // The app has no status command: the run says so.
    assert_true(html.contains("只能根据窗口显示的内容判断"))
    assert_eq(@fs.readdir("\{host.root}/data/reports"), ["run-1.html"])
  })
}

///|
async test "a figure the project names is shown in the report's language, else by its own name" {
  with_host(async fn(host) {
    let file = "\{host.project}/roadtest/app.json"
    guard @json.parse(@fs.read_text(file)) is Object(app) else {
      fail("no app")
    }
    let figure = (name : String, words : Map[String, Json]) => {
      let json : Map[String, Json] = {
        "name": Json(name),
        "path": "a",
        "unit": "frames/s",
        "better": "higher",
        "on": "both",
      }
      for key, value in words {
        json[key] = value
      }
      Json(json)
    }
    app["status"] = ["lantern", "status"]
    app["figures"] = [
      figure("frames", {
        "title": { "zh-Hans": "画面帧率" },
        "unit_words": { "zh-Hans": "帧/秒" },
      }),
      figure("drops", {}),
    ]
    @fs.write_text(file, Json(app).stringify(), create_mode=CreateOrTruncate)
    host.start("2.4")
    host.pass()
    let value = (name : String) => @measure.Figure::{
      name,
      unit: "frames/s",
      better: Higher,
      repeats: @measure.repeats([40, 41, 42]).unwrap(),
      observed: false,
    }
    let figures = @measure.Figures::{
      conditions: { devices: "0123456789abcdef0123456789abcdef", line: Local, },
      values: [value("frames"), value("far.frames"), value("drops")],
    }
    host.measured(figures.release())
    let chinese = host.page(language="zh-Hans")
    for
      part in [
        ">画面帧率<", ">画面帧率（另一台设备）<", "41 帧/秒", ">drops<",
        "41 frames/s",
      ] {
      assert_true(chinese.contains(part), msg=part)
    }
    assert_false(chinese.contains(">frames<"))
    let english = host.page(language="en")
    assert_true(english.contains(">frames<"))
    assert_false(english.contains("帧"))
  })
}

///|
async test "the first release's figures are held to the floors alone, and the report says there was nothing to compare them with" {
  with_host(async fn(host) {
    let file = "\{host.project}/roadtest/app.json"
    guard @json.parse(@fs.read_text(file)) is Object(app) else {
      fail("no app")
    }
    app["floors"] = [{ "figure": "launch", "at_most": 1000 }]
    @fs.write_text(file, Json(app).stringify(), create_mode=CreateOrTruncate)
    host.start("1.0")
    host.pass()
    for entry in [(900, "ready"), (1200, "not_ready"), (900, "ready")] {
      host.measured(started(entry.0))
      assert_eq(host.verdict(), entry.1)
    }
    assert_true(
      host.page(language="en").contains("Nothing to compare with yet"),
    )
  })
}

///|
/// The project's file changed by `change`.
async fn Host::describes(
  self : Host,
  change : (Map[String, Json]) -> Unit raise,
) -> Unit {
  let file = "\{self.project}/roadtest/app.json"
  guard @json.parse(@fs.read_text(file)) is Object(app) else { fail("no app") }
  change(app)
  @fs.write_text(file, Json(app).stringify(), create_mode=CreateOrTruncate)
}

///|
async test "the report heads a case by what it tests, with its notes, what was expected and a small picture of one that passed" {
  with_host(async fn(host) {
    host.describes(app => {
      guard app.get("cases") is Some(Array(cases)) else { fail("no cases") }
      guard cases[2] is Object(open) else { fail("no case") }
      open["title"] = { "en": "Opening a file", "zh-Hans": "打开文件" }
      // Nobody wrote a case for this one.
      app["cases"] = Json(
        cases.filter(it => !(it is { "area": String("mixed_versions"), .. })),
      )
    })
    host.start("2.4")
    // One pixel.
    let pixel = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
    let path = "\{host.root}/data/shown.png"
    @fs.write_binary(path, @base64.decode(pixel), create_mode=CreateNew)
    let shown = host.write(tx => {
      add_evidence(
        tx,
        run=Some(1),
        finding=None,
        device="spare-desk",
        files=[path],
        status=None,
      )
    })
    assert_eq(host.refused(result("open", Passed, evidence=99)), "not_there")
    let passed = host.done(
      result("open", Passed, why="It took a second", evidence=shown.id),
    )
    assert_true(
      passed is { "result": { "evidence": Number(1, ..), .. }, .. },
      msg=passed.stringify(),
    )
    host.done(result("sleep", Untested, why="nobody was there")) |> ignore
    let page = host.page(language="en")
    for
      part in [
        "<h3>Opening a file</h3>", "It took a second", "class=\"small\"", "<h3>sleep</h3>",
        "nobody was there", "<h3>Different versions on the two devices</h3>", "Nobody has written a test for this yet.",
        ", macOS ", "2.4 (7)",
      ] {
      assert_true(page.contains(part), msg=part)
    }
    // It may be kept with the project: no device's own name is in it.
    for name in ["spare-desk", "far-desk"] {
      assert_false(page.contains(name), msg=name)
    }
    let page = host.page(language="zh-Hans")
    for
      part in [
        "打开文件", "两台设备上的版本不同", "还没有人为这一项写测试。",
      ] {
      assert_true(page.contains(part), msg=part)
    }
  })
}

///|
async test "a figure that was not measured is told in the report with its cause, and is no reason against the release" {
  with_host(async fn(host) {
    host.describes(app => {
      app["floors"] = [{ "figure": "launch", "at_most": 1500 }]
    })
    host.start("2.4")
    host.pass()
    guard started(900) is Object(figures) else { fail("no figures") }
    figures["without"] = { "cpu": "a long reason", "memory": "another" }
    figures["lost"] = { "cpu": "no_time", "memory": "no_such_code" }
    host.measured(Json(figures))
    assert_eq(host.verdict(), "ready")
    let page = host.page(language="en")
    for
      part in [
        "Must be at most 1500 ms.", "Processor use", "Not measured", "The time ran out before its turn.",
      ] {
      assert_true(page.contains(part), msg=part)
    }
    assert_false(page.contains("a long reason"))
  })
}
