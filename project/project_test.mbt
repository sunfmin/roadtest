///|
/// A whole file, `more` added to its fields or in place of them.
fn file(more : Map[String, Json]) -> String {
  let fields : Map[String, Json] = {
    "kind": "roadtest.app",
    "version": 1,
    "name": "Example",
    "platform": "mac",
    "bundle_id": "com.example.app",
    "installed": "/Applications/Example.app",
    "data": ["~/Library/Application Support/Example"],
    "defaults": ["com.example.app"],
    "status": ["example", "status", "--json"],
    "far_side": true,
    "users_have": ["1.0"],
    "cases": [
      {
        "id": "first-open",
        "area": "first_use",
        "on": "both",
        "situation": "no data",
        "expected": "the welcome window",
      },
      { "id": "phone", "area": "main", "does_not_apply": "it has none" },
    ],
    "floors": [{ "figure": "launch_ms", "at_most": 1500 }],
  }
  for key, value in more {
    fields[key] = value
  }
  Json::object(fields).stringify()
}

///|
/// The faults of the file with `more`.
fn faults(more : Map[String, Json]) -> Array[String] {
  match @project.App::read(file(more)) {
    Ok(_) => []
    Err(faults) => faults
  }
}

///|
test "a whole file is read, and written as it was" {
  guard @project.App::read(file({})) is Ok(app) else {
    fail(faults({}).join("; "))
  }
  assert_eq(app.cases.length(), 2)
  assert_eq(app.cases[1].does_not_apply, Some("it has none"))
  let written = ToJson::to_json(app).stringify()
  guard @project.App::read(written) is Ok(again) else { fail(written) }
  assert_eq(again, app)
}

///|
test "the project's files hold no device's name, user or address: a key that would name one is refused" {
  for key in ["device", "far", "address", "user", "password_command"] {
    let found = faults(Map([(key, Json::string("somebody@somewhere"))]))
    assert_eq(found.length(), 1)
    assert_true(found[0].contains("there is no `\{key}`"), msg=found[0])
  }
  let found = faults({
    "cases": [
      {
        "id": "a",
        "area": "main",
        "on": "a-mac",
        "situation": "s",
        "expected": "e",
      },
    ],
  })
  assert_eq(found, [
    "roadtest/app.json: case `a`: `on` is one of `device`, `far`, `both`, not `a-mac`",
  ])
}

///|
test "a case says in each language what it tests, and one without a title is read all the same" {
  let titled = (title : Json) => {
    let cases : Json = [
      {
        "id": "first-open",
        "title": title,
        "area": "first_use",
        "situation": "no data",
        "expected": "the welcome window",
      },
    ]
    file({ "cases": cases })
  }
  let title : Json = { "en": "The first start", "zh-Hans": "第一次打开" }
  guard @project.App::read(titled(title)) is Ok(app) else { fail("refused") }
  assert_eq(app.cases[0].title.get("zh-Hans"), Some("第一次打开"))
  guard @project.App::read(titled(Json::null())) is Ok(app) else {
    fail("refused without a title")
  }
  assert_true(app.cases[0].title.is_empty())
  for bad in [Json("The first start"), { "en": "" }, { "e n": "x" }] {
    guard @project.App::read(titled(bad)) is Err(faults) else { fail("taken") }
    assert_true(faults[0].contains("case `first-open`: `title`"), msg=faults[0])
  }
}

///|
test "every fault is named at once" {
  let found = faults({
    "platform": "watch",
    "bundle_id": "x y",
    "far_side": "yes",
    "cases": [{ "id": "a", "area": "main" }],
    "floors": [{ "figure": "f" }],
  })
  // The case lacks its situation and what should be seen.
  assert_eq(found.length(), 6)
}

///|
test "data that others share, or that is not under the home, is refused: a test moves it away whole" {
  for
    at in [
      "~", "~/", "/", "/Library/Application Support/Example", "~/Library", "~/Library/Application Support",
      "~/library/Caches", "~/Library/Application Support/", "~/Documents", "~/.config",
      "~/.ssh", "~/Library/Application Support/../..", "~/a//b", "Example",
    ] {
    assert_eq(faults({ "data": [Json::string(at)] }).length(), 1, msg=at)
  }
  for at in ["~/.example", "~/Library/Containers/com.example.app"] {
    assert_eq(faults({ "data": [Json::string(at)] }), [], msg=at)
  }
}

///|
test "a directory or defaults of another app cannot be put aside" {
  for
    at in [
      "", "~/Library/Application Support/Other", "~/Library/Caches/com.example.other",
      "~/Library/Containers/com.example.other/Data", "~/Library/Group Containers/com.example.app",
      "~/Library/Preferences/com.example.app", "~/.local/share/roadtest/kept", "~/Applications/Example.app",
      "~/Documents/Other", "~/.ssh/Example", "~/.example/..", "~/.example/\n", "~/.example/\u{0}suffix",
    ] {
    assert_eq(faults({ "data": [Json(at)] }).length(), 1, msg=at)
  }
  assert_eq(faults({ "defaults": ["com.example.other"] }).length(), 1)
  assert_eq(
    faults({ "defaults": ["com.example.app", "com.example.app"] }).length(),
    1,
  )
}

///|
test "a matching app name cannot claim the person's Trash" {
  for at in ["~/.Trash", "~/.trash", "~/.Trash/items"] {
    assert_eq(faults({ "name": "Trash", "data": [Json(at)] }).length(), 1)
  }
}

///|
test "the same tree is never moved twice, even under another spelling" {
  for at in ["~/.example", "~/.Example", "~/.example/settings"] {
    for
      paths in [[Json(at), Json("~/.example")], [Json("~/.example"), Json(at)]] {
      assert_eq(faults({ "data": Json(paths) }).length(), 1, msg=at)
    }
  }
}

///|
test "an installed path is taken exactly and cannot reach into another app" {
  for
    at in [
      "/Applications/.app", "/Applications/Other.app/Contents/Example.app", "/Applications/Example.app\n",
      " /Applications/Example.app",
    ] {
    assert_eq(faults({ "installed": Json(at) }).length(), 1, msg=at)
  }
  assert_eq(
    faults({
      "name": "-One 'two'",
      "installed": "~/Applications/-One 'two'.app",
      "data": ["~/Library/Application Support/-One 'two'/a b"],
    }),
    [],
  )
}

///|
test "an app that is a part of macOS is taken, and told apart" {
  let installed = at => {
    let text = file({ "installed": Json::string(at) })
    @project.App::read(text).unwrap()
  }
  assert_true(installed("/System/Applications/Example.app").of_the_system())
  assert_false(installed("/Applications/Example.app").of_the_system())
}

///|
test "the settings of an app of Apple's are never moved: the refusal says so, and what to write instead" {
  let apple : Map[String, Json] = {
    "bundle_id": "com.apple.Example",
    "data": [],
    "defaults": ["com.apple.Example"],
  }
  guard faults(apple) is [fault] else { fail("not one fault") }
  assert_true(fault.contains("an app of Apple's"), msg=fault)
  assert_true(fault.contains("leave `defaults` empty"), msg=fault)
  apple["defaults"] = []
  assert_eq(faults(apple), [])
}

///|
test "defaults of the system and an app outside Applications are refused" {
  for domain in ["NSGlobalDomain", "com.apple.finder", "-g"] {
    assert_eq(faults({ "defaults": [Json::string(domain)] }).length(), 1)
  }
  for
    at in ["/tmp/Example.app", "/Applications/../x.app", "/Applications/.app/"] {
    assert_eq(faults({ "installed": Json::string(at) }).length(), 1, msg=at)
  }
}

///|
test "a file of another version, or that is not JSON, says so alone" {
  assert_eq(faults({ "version": 2, "new": 1 }), [
    "`roadtest/app.json` is of version 2, and this `roadtest` reads 1",
  ])
  assert_true(@project.App::read("{") is Err([_]))
}

///|
test "an app on one device has five areas to cover, one between two all seven" {
  assert_eq(@project.Area::required(far_side=false).length(), 5)
  assert_eq(@project.Area::required(far_side=true).length(), 7)
}

///|
test "an app without a far side may say why a case that needs one does not apply, and a fault names its case by its id" {
  let alone : Json = {
    "id": "alone",
    "area": "far_without_app",
    "does_not_apply": "the app works on one device",
  }
  let far : Json = {
    "id": "older",
    "area": "mixed_versions",
    "on": "far",
    "does_not_apply": "the app works on one device",
  }
  assert_eq(faults({ "far_side": false, "cases": [alone, far] }), [])
  let found = faults({
    "far_side": false,
    "cases": [
      alone,
      {
        "id": "pair",
        "area": "mixed_versions",
        "situation": "s",
        "expected": "e",
      },
    ],
  })
  assert_eq(found.length(), 1)
  assert_true(found[0].contains("case `pair`"), msg=found[0])
  assert_true(found[0].contains("does_not_apply"), msg=found[0])
}
