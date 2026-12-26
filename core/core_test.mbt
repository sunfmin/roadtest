///|
/// `value` written as JSON, then read back.
fn[T : ToJson + @json.FromJson] round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(ToJson::to_json(value).stringify()))
}

///|
test "a request is its command under `command`" {
  let doctor = @core.Request::Doctor(project=None)
  assert_eq(
    ToJson::to_json(doctor).stringify(),
    "{\"command\":\"doctor\",\"project\":null}",
  )
  assert_eq(round_trip(doctor), doctor)
}

///|
test "an answer is its fields alone, and reads back" {
  let found = @core.Answer::Doctor(findings=[
    { finding: "f", leaves_out: "o", fix: "x", },
  ])
  assert_eq(
    ToJson::to_json(found).stringify(),
    "{\"findings\":[{\"finding\":\"f\",\"leaves_out\":\"o\",\"fix\":\"x\"}]}",
  )
  assert_eq(round_trip(found), found)
  let refused = @core.Answer::usage("no command `x`")
  assert_eq(
    ToJson::to_json(refused).stringify(),
    "{\"error\":\"no command `x`\",\"faults\":[{\"code\":\"usage\",\"message\":\"no command `x`\",\"fix\":\"run `roadtest --help`, then the command with what it takes\"}]}",
  )
  assert_eq(round_trip(refused), refused)
}

///|
test "a refusal exits with its code, an answer 0" {
  assert_eq(@core.Answer::usage("x").exit_code().get(), 2)
  assert_eq(@core.Answer::Doctor(findings=[]).exit_code().get(), 0)
}

///|
test "a flow that did not pass answers its steps in a refusal's shape, and exits with its own code" {
  let played = "{\"flow\":\"a\",\"steps\":[],\"evidence\":[]}"
  let passed = @core.Answer::FlowPlayed(played~, fault=None)
  assert_eq(passed.exit_code().get(), 0)
  assert_eq(ToJson::to_json(passed).stringify(), played)
  assert_eq(round_trip(passed), passed)
  let codes = []
  for code in [@core.Refusal::FlowFailed, FlowUntested] {
    let answer = @core.Answer::FlowPlayed(
      played~,
      fault=Some({ code, message: "it failed", fix: "mend it", }),
    )
    assert_eq(round_trip(answer), answer)
    assert_true(
      answer.words().has_prefix("error: it failed\nfix: mend it\nflow: a\n"),
      msg=answer.words(),
    )
    guard ToJson::to_json(answer)
      is Object({ "error": "it failed", "faults": Array([_]), "steps": _, .. }) else {
      fail("not both")
    }
    codes.push(answer.exit_code().get())
  }
  // No other refusal exits with either.
  for refusal in @core.Refusal::all() {
    let times = codes.filter(code => code == refusal.exit_code().get()).length()
    assert_eq(times, if refusal is (FlowFailed | FlowUntested) { 1 } else { 0 })
  }
}

///|
/// A variant with an optional field, its JSON written as `Request` and
/// `Answer` write theirs: by `@help.nullable` and
/// `@core.optional_from`.
#derive(Eq, Debug)
enum Shape {
  Add(text~ : String, id~ : Int32?)
}

///|
impl ToJson for Shape with fn to_json(self) {
  match self {
    Add(text~, id~) =>
      { "text": ToJson::to_json(text), "id": @help.nullable(id) }
  }
}

///|
impl @json.FromJson for Shape with fn from_json(json, path) {
  guard json is Object(object) && object.get("text") is Some(String(text)) else {
    raise path.error("an add is `{\"text\", \"id\"}`")
  }
  Add(text~, id=@core.optional_from(object.get("id"), path))
}

///|
test "an optional field is its value or null, never MoonBit's array" {
  let set = Shape::Add(text="t", id=Some(4))
  assert_eq(ToJson::to_json(set).stringify(), "{\"text\":\"t\",\"id\":4}")
  assert_eq(round_trip(set), set)
  let unset = Shape::Add(text="t", id=None)
  assert_eq(ToJson::to_json(unset).stringify(), "{\"text\":\"t\",\"id\":null}")
  assert_eq(round_trip(unset), unset)
}

///|
test "the store's requests and answers read back" {
  for
    request in [
      @core.Request::Changes(since=Some("3")),
      Changes(since=None),
      Db(Export),
    ] {
    assert_eq(round_trip(request), request)
  }
  assert_eq(
    ToJson::to_json(@core.Request::Db(Export)).stringify(),
    "{\"command\":\"db\",\"verb\":\"export\"}",
  )
  let changes = @core.Answer::Changes(
    changes=["{\"cursor\":\"1\"}"],
    cursor="1",
  )
  assert_eq(
    ToJson::to_json(changes).stringify(),
    "{\"changes\":[{\"cursor\":\"1\"}],\"cursor\":\"1\"}",
  )
  assert_eq(round_trip(changes), changes)
  let exported = @core.Answer::Exported(store="{\"version\":0,\"tables\":{}}")
  assert_eq(round_trip(exported), exported)
  assert_eq(exported.exit_code().get(), 0)
}
