///|
fn undo(id : Int64, device : String, state : @journal.State) -> @journal.Undo {
  {
    id,
    device,
    what: "change \{id}",
    state,
    before: "b",
    read: ["r"],
    back: ["b"],
    clean: [],
    password: false,
    owner: "",
    problem: "",
    at: "2026-01-01T00:00:00Z",
  }
}

///|
test "only a device read again and found as it was closes an undo" {
  for state in [@journal.State::Halfway, Kept] {
    assert_eq(state.read_again(as_it_was=false), Halfway)
    assert_eq(state.read_again(as_it_was=true), Closed)
    assert_false(state.changed(left=true) is Closed)
    assert_false(state.changed(left=false) is Closed)
  }
}

///|
test "undos are ordered last first" {
  let undos = [undo(1, "a", Kept), undo(3, "a", Kept), undo(2, "b", Kept)]
  assert_eq(@journal.order(undos).map(undo => undo.id), [3, 2, 1])
  assert_eq(undos[0].id, 1)
}

///|
test "an undo left halfway refuses its own device alone, one left on purpose none" {
  let refused = (undos, device, at_work) => {
    @journal.refusal(undos, device~, binary="roadtest", at_work=_ => at_work)
  }
  let undos = [undo(1, "a", Halfway), undo(2, "b", Kept)]
  assert_eq(refused(undos, "b", false), None)
  guard refused(undos, "a", false) is Some((message, fix)) else {
    fail("not refused")
  }
  assert_true(message.contains("change 1"), msg=message)
  assert_eq(fix, "run `roadtest undo all --device a`, then the command again")
  // One at work is waited for, never undone under its command's hands.
  guard refused(undos, "a", true) is Some((_, fix)) else { fail("not refused") }
  assert_eq(fix, "wait until it ends, then the command again")
}

///|
test "an undo is shown without what it runs or what it read" {
  let json = ToJson::to_json(undo(7, "a", Kept))
  assert_eq(
    json.stringify(),
    "{\"id\":\"7\",\"device\":\"a\",\"what\":\"change 7\",\"state\":\"kept\",\"problem\":null,\"at\":\"2026-01-01T00:00:00Z\"}",
  )
  let back : @journal.Undo = @json.from_json(json)
  assert_eq((back.id, back.state, back.what), (7, Kept, "change 7"))
}
