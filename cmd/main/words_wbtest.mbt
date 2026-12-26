///|
/// What the real binary answers `args` alone, no `--json` added: its exit
/// code, stdout and stderr. Its own, not `run`'s, so it compiles beside a
/// `main_wbtest.mbt` the tool keeps.
async fn in_words(args : Array[String]) -> (Int32, String, String) {
  let ran = @process.run(
    binary(),
    args,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
async test "an empty list is answered in words" {
  with_store(db => {
    for
      args, words in {
        "device list": "no device is registered\n",
        "undo list": "no undo is open\n",
        "undo all": "nothing to put back\n",
      } {
      let args = args.split(" ").map(word => word.to_owned()).collect()
      assert_eq(in_words([..args, "--db", db]), (0, words, ""))
    }
  })
}

///|
async test "a refusal in words is an error and a fix line, a text of several lines as many, the exit code --json's" {
  assert_eq(in_words(["nosuch"]).0, 2)
  let (code, out, err) = in_words(["help", "no\nsuch"])
  assert_eq((code, err), (2, ""))
  let lines = out.split("\n").map(line => line.to_owned()).collect()
  assert_eq(lines[:2].to_owned(), ["error:", "  no topic `no"])
  assert_true(lines[2].has_prefix("  such`; topics are "), msg=out)
  assert_eq(lines[3:].to_owned(), [
    "fix: run `\{@core.binary} --help`, then the command with what it takes",
    "",
  ])
}
