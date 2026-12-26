///|
fn app_with(fields : String) -> String {
  (
    $|{"kind":"roadtest.app","version":1,"platform":"mac","name":"Fixture",
    $|"bundle_id":"invalid.fixture","installed":"/Applications/Fixture.app",
    $|\{fields}}
  )
}

///|
test "the project names each status figure by a JSON path, its unit and better direction" {
  let text = app_with(
    (
      #|"status":["fixture","status"],"far_side":true,
      #|"figures":[
      #|  {"name":"rate","path":"links.0.frames","unit":"frames/s","better":"higher","per_second":true},
      #|  {"name":"lag","path":"timing.p95","unit":"ms","better":"lower","on":"far"}
      #|],"floors":[{"figure":"rate","at_least":25},{"figure":"lag","at_most":30}]
    ),
  )
  guard @project.App::read(text) is Ok(app) else {
    fail("the project's figures were refused")
  }
  assert_eq(app.figures[0].on, Device)
  assert_eq(app.figures[0].path, "links.0.frames")
  assert_true(app.figures[0].per_second)
  assert_eq(app.figures[1].on, Far)
  assert_false(app.figures[1].per_second)
  assert_eq(app.floors[0].at_least, Some(25))
  assert_eq(app.floors[1].at_most, Some(30))
  assert_eq(@project.App::read(ToJson::to_json(app).stringify()), Ok(app))
}

///|
test "status figures need a command, a distinct name, a usable path and the named side" {
  let bad = app_with(
    (
      #|"figures":[
      #|  {"name":"cpu","path":"a..b","unit":"ms","better":"either","on":"both"},
      #|  {"name":"cpu","path":"a","unit":"ms","better":"higher","per_second":"no"}
      #|]
    ),
  )
  guard @project.App::read(bad) is Err(errors) else { fail("bad figures") }
  for
    why in [
      "status", "distinct", "second figure", "path", "better", "far side", "per_second",
    ] {
    assert_true(errors.iter().any(e => e.contains(why)), msg=why)
  }
}

///|
test "a status figure may have a title and unit words in each language, and needs neither" {
  let figure = (more : String) => {
    app_with(
      (
        $|"status":["fixture","status"],"figures":[{"name":"frames","path":"a",
        $|"unit":"frames/s","better":"higher"\{more}}]
      ),
    )
  }
  guard @project.App::read(
      figure(
        (
          #|,"title":{"en":"Frame rate","zh-Hans":"画面帧率"},"unit_words":{"zh-Hans":"帧/秒"}
        ),
      ),
    )
    is Ok(app) else {
    fail("the words were refused")
  }
  assert_eq(app.figures[0].title.get("zh-Hans"), Some("画面帧率"))
  assert_eq(app.figures[0].unit_words.get("zh-Hans"), Some("帧/秒"))
  assert_eq(@project.App::read(ToJson::to_json(app).stringify()), Ok(app))
  for
    more in [
      "", ",\"title\":null", ",\"title\":{}", ",\"title\":{\"ja\":\"x\"}",
    ] {
    assert_true(@project.App::read(figure(more)) is Ok(_), msg=more)
  }
  for
    more in [
      ",\"title\":\"Frame rate\"", ",\"title\":{\"en\":\" \"}", ",\"title\":{\"\":\"x\"}",
      ",\"unit_words\":{\"en\":1}", ",\"unit_words\":{\"en\":\"a\\nb\"}",
    ] {
    assert_true(@project.App::read(figure(more)) is Err(_), msg=more)
  }
}

///|
test "a floor is a bounded whole number in the unit of its figure" {
  for value in ["-1", "0.5", "2147483648", "null", "false"] {
    let text = app_with(
      (
        $|"floors":[{"figure":"memory","at_most":\{value}}]
      ),
    )
    assert_true(@project.App::read(text) is Err(_), msg=value)
  }
  let bad = app_with(
    (
      #|"floors":[{"figure":"memory","at_least":8,"at_most":7}]
    ),
  )
  assert_true(@project.App::read(bad) is Err(_))
}
