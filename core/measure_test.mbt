///|
test "measure answers its figures beside the bare line and the comparison beside the release" {
  let took = @core.Answer::Measured(
    measured="{\"run\":7,\"figures\":{},\"line\":null}",
  )
  let compared = @core.Answer::Compared(
    compared="{\"against\":\"1.2\",\"comparisons\":[]}",
  )
  assert_eq(Json(took), {
    "run": 7,
    "figures": Json::empty_object(),
    "line": Json::null(),
  })
  assert_eq(Json(compared), { "against": "1.2", "comparisons": [] })
  for answer in [took, compared] {
    assert_eq(@json.from_json(Json(answer)), answer)
    assert_eq(answer.exit_code().get(), 0)
  }
}
