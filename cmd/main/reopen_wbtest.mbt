///|
async fn Bench::running(self : Bench) -> Bool {
  self.sh(
    "/usr/bin/pgrep -f \"^$HOME/Applications/Example.app/Contents/MacOS/\"",
  ) !=
  ""
}

///|
async test "a failed copy reopens the app it closed for the move" {
  with_bench(async fn(bench) {
    bench.start_app()
    bench.after_copy("echo broken >> \"$f\"")
    bench.refused(aside) |> ignore
    assert_eq(bench.sh("cat '\{notes}'"), "mine\n")
    assert_true(bench.running())
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "restore also puts back the app that was open before the walk" {
  with_bench(async fn(bench) {
    bench.start_app()
    bench.did(aside) |> ignore
    assert_false(bench.running())
    bench.did(restore) |> ignore
    assert_true(bench.running())
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "an app stays closed until its missing original data is back" {
  with_bench(async fn(bench) {
    bench.start_app()
    bench.did(aside) |> ignore
    bench.sh("mv \{held_at}/kept/*/original/0 saved") |> ignore
    bench.still_owed()
    assert_false(bench.running())
    assert_true(bench.did(["undo", "list"]) is { "undos": [_, _], .. })
    bench.sh("for d in \{held_at}/kept/*/original; do mv saved \"$d/0\"; done")
    |> ignore
    assert_eq(bench.undo(), 0)
    assert_true(bench.running())
    assert_eq(bench.sh("cat '\{notes}'"), "mine\n")
  })
}

///|
async test "on own a yes to move data never closes an app reopened during the walk" {
  with_bench(tier="own", async fn(bench) {
    bench.did([..aside, "--agreed"]) |> ignore
    bench.start_app()
    bench.refused(restore) |> ignore
    bench.still_owed()
    assert_true(bench.running())
    assert_false(@fs.exists("\{bench.root}/\{notes}"))
    bench.sh(
      "/usr/bin/pkill -TERM -f \"^$HOME/Applications/Example.app/Contents/MacOS/\"",
    )
    |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh("cat '\{notes}'"), "mine\n")
  })
}

///|
async test "an app restarting during a copy is detected before the first move" {
  with_bench(async fn(bench) {
    bench.after_copy(
      (
        #|"$HOME/../bin/open" -g "$HOME/Applications/Example.app"
        #|for i in $(seq 100); do
        #|  test ! -f "$HOME/Library/Application Support/Example/opened" || break
        #|  sleep .02
        #|done
      ),
    )
    bench.refused(aside) |> ignore
    assert_true(bench.running())
    assert_eq(bench.sh("cat '\{notes}'"), "mine\n")
    assert_eq(bench.sh("cat home/.example/config"), "set\n")
    assert_true(
      bench.sh("bin/defaults export com.example.app -").contains("Mine"),
    )
  })
}
