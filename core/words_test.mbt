///|
test "an answer in words is to be read as it is: a sentence, or its fields, a refusal its error and fix lines" {
  assert_eq(@core.Answer::Doctor(findings=[]).words(), "nothing to fix")
  // A kind with no words of its own has its fields', and no `\n` escaped.
  assert_eq(
    @core.Answer::Doctor(findings=[
      { finding: "two\nlines", leaves_out: "o", fix: "x", },
    ]).words(),
    "findings:\n  - finding:\n      two\n      lines\n    leaves_out: o\n    fix: x",
  )
  assert_eq(
    @core.Answer::usage("no command `x`").words(),
    "error: no command `x`\nfix: run `roadtest --help`, then the command with what it takes",
  )
}
