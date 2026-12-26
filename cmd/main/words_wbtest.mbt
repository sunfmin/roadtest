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
      assert_eq(run([..args, "--db", db], words=true), (0, words, ""))
    }
  })
}

///|
async test "a refusal in words is an error and a fix line, a text of several lines as many, the exit code --json's" {
  assert_eq(run(["nosuch"], words=true).0, 2)
  let (code, out, err) = run(["help", "no\nsuch"], words=true)
  assert_eq((code, err), (2, ""))
  let lines = out.split("\n").map(line => line.to_owned()).collect()
  assert_eq(lines[:2].to_owned(), ["error:", "  no topic `no"])
  assert_true(lines[2].has_prefix("  such`; topics are "), msg=out)
  assert_eq(lines[3:].to_owned(), [
    "fix: run `\{@core.binary} --help`, then the command with what it takes",
    "",
  ])
}
