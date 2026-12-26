///|
/// What the binary answers `args` with `--json` on the store `db`, this
/// test's stand-ins alone on its `PATH`: its exit code and its JSON.
async fn told(
  exe : String,
  db : String,
  args : Array[String],
  path~ : String = "/usr/bin:/bin",
) -> (Int32, Json) {
  let ran = @process.run(
    exe,
    ["--json", "--db", db, ..args],
    extra_env={ "PATH": path },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.stderr_text(), "")
  let json = @json.parse(ran.stdout_text())
  // Every answer reads back as the one it is.
  let answer : @core.Answer = @json.from_json(json)
  assert_eq(ToJson::to_json(answer), json)
  (ran.exit_code, json)
}

///|
/// The code of a refusal's first fault.
fn code_of(json : Json) -> String {
  match json {
    { "faults": [{ "code": String(code), .. }, ..], .. } => code
    _ => json.stringify()
  }
}

///|
async test "a device is added once, listed, and removed, each write answering the command that takes it back" {
  let exe = binary()
  with_store(async fn(db) {
    let add = [
      "device", "add", "spare", "--platform", "mac", "--tier", "free", "--reach",
      "local",
    ]
    let (_, dry) = told(exe, db, [..add, "--dry-run"])
    assert_true(dry is { "would": { "changed": True, .. }, .. })
    assert_true(told(exe, db, ["device", "list"]).1 is { "devices": [], .. })
    let (code, first) = told(exe, db, add)
    assert_eq(code, 0)
    assert_true(
      first
      is {
        "changed": True,
        "undo": [String("roadtest device remove spare")],
        "device": { "tier": String("free"), .. },
        ..
      },
      msg=first.stringify(),
    )
    let (_, again) = told(exe, db, add)
    assert_true(
      again is { "changed": False, .. } && !again.stringify().contains("undo"),
    )
    let (code, other) = told(exe, db, [
      "device", "add", "spare", "--platform", "mac", "--tier", "own", "--reach",
      "local",
    ])
    assert_eq((code, code_of(other)), (9, "device_exists"))
    let (_, checked) = told(exe, db, ["device", "check", "spare"])
    assert_true(checked is { "answers": True, "why": Null, .. })
    let (_, removed) = told(exe, db, ["device", "remove", "spare"])
    assert_true(
      removed
      is {
        "undo": [
          String(
            "roadtest device add spare --platform mac --tier free --reach local",
          ),
        ],
        ..
      },
      msg=removed.stringify(),
    )
    let (code, gone) = told(exe, db, ["device", "check", "spare"])
    assert_eq((code, code_of(gone)), (8, "unknown_device"))
  })
}

///|
async test "which devices there are is in the host's store and never in the project" {
  let exe = binary()
  @scratch.with_dir("project", async fn(root) {
    let (db, project) = ("\{root}/store.db", "\{root}/project")
    @fs.mkdir("\{project}/roadtest", recursive=true)
    let file = "\{project}/roadtest/app.json"
    @fs.write_text(
      file,
      "{\"kind\":\"roadtest.app\",\"version\":1,\"name\":\"Example\",\"platform\":\"mac\",\"bundle_id\":\"com.example.app\",\"installed\":\"/Applications/Example.app\"}",
      create_mode=CreateNew,
    )
    let before = @fs.read_text(file)
    told(exe, db, [
      "device", "add", "spare", "--platform", "mac", "--tier", "free", "--reach",
      "local",
    ])
    |> ignore
    let (code, checked) = told(exe, db, [
      "project", "check", "--project", project,
    ])
    assert_eq(code, 0)
    assert_true(
      checked is { "app": { "name": String("Example"), .. }, .. },
      msg=checked.stringify(),
    )
    assert_eq(@fs.read_text(file), before)
    assert_eq(@fs.readdir(project), ["roadtest"])
    assert_eq(@fs.readdir("\{project}/roadtest"), ["app.json"])
  })
}

///|
async test "a project with faults is refused with one for each, a directory that is none no_project" {
  let exe = binary()
  @scratch.with_dir("project", async fn(root) {
    let db = "\{root}/store.db"
    let check = ["project", "check", "--project", root]
    let (code, none) = told(exe, db, check)
    assert_eq((code, code_of(none)), (15, "no_project"))
    @fs.mkdir("\{root}/roadtest")
    @fs.write_text(
      "\{root}/roadtest/app.json",
      "{\"kind\":\"roadtest.app\",\"version\":1,\"platform\":\"iphone\",\"bundle_id\":\"com.example.app\",\"spare\":1}",
      create_mode=CreateNew,
    )
    let (code, bad) = told(exe, db, check)
    assert_eq((code, code_of(bad)), (16, "bad_project"))
    assert_true(bad is { "faults": [_, _], .. }, msg=bad.stringify())
    // `doctor` names them too.
    let (code, lacks) = told(exe, db, ["doctor", "--project", root])
    assert_eq(code, 0)
    assert_true(lacks.stringify().contains("there is no `spare`"))
  })
}

///|
async test "undo all with nothing open does nothing, and an unknown device is refused" {
  let exe = binary()
  with_store(async fn(db) {
    assert_eq(told(exe, db, ["undo", "all"]), (0, { "done": [], "left": [] }))
    let (_, undos) = told(exe, db, ["undo", "list"])
    assert_true(undos is { "undos": [], .. })
    let (code, refused) = told(exe, db, ["undo", "list", "--device", "nosuch"])
    assert_eq((code, code_of(refused)), (8, "unknown_device"))
  })
}

///|
test "the example of the project's file in the help is one that passes" {
  let page = manual().command_help("project")
  guard page.split_once("```json\n") is Some((_, rest)) &&
    rest.split_once("\n```") is Some((example, _)) else {
    fail("no example")
  }
  match @project.App::read(example.to_owned()) {
    Ok(_) => ()
    Err(faults) => fail(faults.join("; "))
  }
}
