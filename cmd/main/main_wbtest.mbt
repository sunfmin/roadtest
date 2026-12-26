///|
/// All tests in the process wait for the same build.
let binary : @async.Lazy[String] = @async.Lazy(() => {
  let ran = @process.run(
    "moon",
    ["build", "--target", "native", "cmd/main"],
    stdout=Collect,
    stderr=Collect,
  )
  for line in ran.stdout_text().split("\n") {
    if line.trim().has_suffix("main.exe") &&
      line.trim().split(" ").to_array().last() is Some(path) {
      return @fs.realpath(path)
    }
  }
  fail("`moon build` named no main.exe: \{ran.stdout_text()}")
})

///|
async fn run(
  args : Array[String],
  words~ : Bool = false,
  env~ : Map[String, String] = Map([]),
  cwd? : StringView,
) -> (Int32, String, String) {
  let args = if words { args } else { ["--json", ..args] }
  let ran = @process.run(
    binary.wait(),
    args,
    extra_env=env,
    cwd?,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// Count every scratch device, including setup in each lane of a cut test.
/// More than the runner's ten tests at once can starve timed readings.
let at_once : @semaphore.Semaphore = @semaphore.Semaphore(10)

///|
async fn with_fixture(name : String, body : async (String) -> Unit) -> Unit {
  at_once.acquire()
  defer at_once.release()
  @scratch.with_dir(name, async fn(dir) {
    let root = @fs.realpath(dir)
    @fs.mkdir("\{root}/bin")
    @fs.symlink(target=@fs.realpath("tests/standins/ssh"), "\{root}/bin/ssh")
    assert_true(@fs.can_execute("\{root}/bin/ssh"))
    body(root)
  })
}

///|
async test "doctor answers its findings, exit 0" {
  let root = @scratch.dir("db")
  defer @async.protect_from_cancel(() => @scratch.remove(root))
  // The store's directory is made.
  let (code, out, err) = run(["doctor", "--db", "\{root}/data/roadtest.db"])
  assert_eq((code, err), (0, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Doctor(findings~) else { fail(out) }
  // What this host lacks differs; a new store has no device on any.
  assert_true(
    findings.iter().any(lack => lack.finding == "no device is registered"),
    msg=out,
  )
}

///|
async test "--version names the binary and its stamped version" {
  let (code, out, err) = run(["--version"], words=true)
  assert_eq((code, err), (0, ""))
  assert_true(out.has_prefix("\{@core.binary} 0.1.0"), msg=out)
}

///|
async test "--help answers the manual's index" {
  let (code, out, err) = run(["--help"])
  assert_eq((code, err), (0, ""))
  assert_eq(out, manual().index())
}

///|
async test "a command there is not is refused: usage, exit 2" {
  let (code, out, err) = run(["nosuch"])
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  assert_eq(faults[0].code, Usage)
  assert_eq(
    faults[0].fix,
    "run `\{@core.binary} --help`, then the command with what it takes",
  )
}

///|
async test "a command given an argument it does not take is refused: its own --help, in message and fix" {
  let (code, out, err) = run(["help", "--bogus"])
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  let help = "run `\{@core.binary} help --help`"
  assert_eq(faults[0].code, Usage)
  assert_eq(faults[0].fix, "\{help}, then the command with what it takes")
  assert_true(faults[0].message.contains(help), msg=out)
}

///|
test "the manual is whole" {
  @help.check(manual())
}

///|
/// A directory of its own for one test, which `body` uses and the test then
/// removes, given the path of a store in it.
async fn with_store(body : async (String) -> Unit) -> Unit {
  @scratch.with_dir("db", async fn(root) { body("\{root}/roadtest.db") })
}

///|
/// A write of the thing `id` to the store at `db`, recording its change.
async fn changed(db : String, id : String) -> Unit {
  let store = @db.open(db, migrations=@core.migrations)
  defer store.close()
  store.write(dry_run=false, tx => {
    tx.change(kind="thing", id~, from=None, to=Some(Json::string(id)))
  })
  |> ignore
}

///|
async test "changes --since a cursor answers each change after it once, and db export the store" {
  with_store(db => {
    changed(db, "a")
    let (code, out, err) = run(["changes", "--db", db])
    assert_eq((code, err), (0, ""))
    let answer : @core.Answer = @json.from_json(@json.parse(out))
    guard answer is Changes(changes~, cursor~) && changes.length() == 1 else {
      fail(out)
    }
    changed(db, "b")
    let (_, out, _) = run(["changes", "--db", db, "--since", cursor])
    let after : @core.Answer = @json.from_json(@json.parse(out))
    guard after is Changes(changes~, ..) &&
      changes.length() == 1 &&
      changes[0].contains("\"id\":\"b\"") else {
      fail(out)
    }
    let (code, out, _) = run(["db", "export", "--db", db])
    assert_eq(code, 0)
    assert_true(out.contains("\"tables\":{"), msg=out)
  })
}

///|
async test "changes and db export print the same JSON with and without --json, refused too" {
  with_store(db => {
    changed(db, "a")
    for
      args in [
        ["changes", "--db", db],
        ["changes", "--db", db, "--since", "nosuch"],
        ["changes", "--bogus"],
        ["db", "export", "--db", db],
      ] {
      let printed = run(args, words=true)
      assert_eq(printed, run(args))
      let answer : @core.Answer = @json.from_json(@json.parse(printed.1))
      assert_eq(printed.1, ToJson::to_json(answer).stringify() + "\n")
    }
  })
}

///|
async test "a store at a newer version is refused store_newer, exit 4, and not written" {
  with_store(db => {
    @db.open(db, migrations=[..@core.migrations, "SELECT 1"]).close()
    let before = @fs.read_binary(db)
    let (code, out, _) = run(["changes", "--db", db])
    assert_eq(code, 4)
    let answer : @core.Answer = @json.from_json(@json.parse(out))
    guard answer is Refused(faults~, ..) else { fail(out) }
    assert_eq(faults[0].code, StoreNewer)
    assert_eq(@fs.read_binary(db), before)
  })
}

///|
async test "a --since older than the retention is refused cursor_expired, exit 5" {
  with_store(db => {
    changed(db, "a")
    let store = @db.open(db, migrations=@core.migrations)
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE store_config SET value = 0 WHERE key = 'retention_seconds'",
        [],
      )
    })
    |> ignore
    store.close()
    // This write prunes the change before it.
    changed(db, "b")
    let (code, out, _) = run(["changes", "--db", db, "--since", "0"])
    assert_eq(code, 5)
    assert_true(out.contains("\"code\":\"cursor_expired\""), msg=out)
  })
}

///|
async test "a store that cannot be opened is refused bad_store; a cursor not handed out, usage" {
  let (code, out, _) = run(["doctor", "--db", "/dev/null/roadtest.db"])
  assert_eq(code, 3)
  assert_true(out.contains("\"code\":\"bad_store\""), msg=out)
  with_store(db => {
    assert_eq(run(["changes", "--db", db, "--since", "x"]).0, 2)
    assert_eq(run(["db", "nosuch", "--db", db]).0, 2)
  })
}

///|
/// The core's `Request`, as committed: generated from the manual, whose one
/// writer is the test below.
let request_path : String = "core/request.mbt"

///|
/// The command that writes `core/request.mbt` again from the manual.
let rewrite : String = "ROADTEST_REQUEST=write moon test --target native -p roadtest/cmd/main"

///|
async test "core/request.mbt is what the manual generates" {
  let generated = manual().request_source(rewrite~)
  if @env.get_env_var("ROADTEST_REQUEST") == Some("write") {
    @fs.write_text(request_path, generated)
  }
  // The skeleton's header, while it heads the file, is the skeleton's own
  // line, not the manual's.
  let committed = @fs.read_text(request_path)
  let committed = match committed.split_once("\n\n") {
    Some((first, rest)) if first.has_prefix("// tide-cli skeleton ") &&
      !first.contains("\n") => rest.to_owned()
    _ => committed
  }
  assert_true(
    committed == generated,
    msg="\{request_path} is not what the manual generates: run `\{rewrite}`",
  )
}

///|
async test "what has no undo is no command, and the manual tells the agent to ask the person each time" {
  for
    name in [
      "trial", "pay", "buy", "unpair", "sign-in", "sign-out", "send", "message",
      "invite", "call", "publish",
    ] {
    for args in [[name], ["app", name], ["state", name], ["disturb", name]] {
      assert_eq((args, run(args).0), (args, 2))
    }
  }
  let (code, out, _) = run(["help", "ask-first"], words=true)
  assert_eq(code, 0)
  for
    part in ["Ask each time", "a trial", "paying", "unpairing", "a real person"] {
    assert_true(out.contains(part), msg=part)
  }
}
