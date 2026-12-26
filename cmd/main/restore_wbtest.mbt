///|
let held_at : String = "home/.local/share/roadtest"

///|
let notes : String = "home/Library/Application Support/Example/deep/notes"

///|
async fn Bench::still_owed(self : Bench) -> Unit {
  let answer = self.did(["undo", "all"])
  assert_true(
    answer is { "left": [{ "problem": String(_), .. }, ..], .. },
    msg=answer.stringify(),
  )
}

///|
async test "losing the aside marker cannot authorize deleting the only original" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mv \{held_at}/aside/* mark") |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh("cat '\{notes}'"), "mine\n")
    assert_eq(bench.home(), before)
  })
}

///|
async test "missing instructions leave both copies and the undo open" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mv \{held_at}/kept/*/manifest saved") |> ignore
    bench.still_owed()
    assert_eq(
      bench.sh("cat \{held_at}/kept/*/{copy,original}/0/deep/notes"),
      "mine\nmine\n",
    )
    bench.sh("for d in \{held_at}/kept/*; do mv saved \"$d/manifest\"; done")
    |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "a missing original is not proof it was put back" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mv \{held_at}/kept/*/original/0 saved") |> ignore
    bench.still_owed()
    assert_eq(bench.sh("cat \{held_at}/kept/*/copy/0/deep/notes"), "mine\n")
    bench.sh("for d in \{held_at}/kept/*; do mv saved \"$d/original/0\"; done")
    |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "an undo from a different home cannot close on an empty device" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    let home = "\{bench.root}/home"
    @fs.mkdir("\{bench.root}/empty")
    bench.env["HOME"] = "\{bench.root}/empty"
    bench.still_owed()
    bench.env["HOME"] = home
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "a write through an open file after the move survives undo" {
  with_bench(async fn(bench) {
    bench.did(aside) |> ignore
    let original = "\{held_at}/kept/*/original/0/deep/notes"
    bench.sh("for f in \{original}; do echo late >> \"$f\"; done") |> ignore
    bench.still_owed()
    assert_eq(bench.sh("cat \{original}"), "mine\nlate\n")
    assert_eq(bench.sh("cat \{held_at}/kept/*/copy/0/deep/notes"), "mine\n")
  })
}

///|
async test "a newer app after removal is left intact and the old one is still owed" {
  with_bench(async fn(bench) {
    bench.did(["app", "remove", "--device", "spare"]) |> ignore
    bench.sh("mv new/Example.app home/Applications/") |> ignore
    bench.still_owed()
    assert_eq(bench.version(), "2.0")
    bench.sh("mv home/Applications/Example.app new/") |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.version(), "1.0")
  })
}

///|
async test "an installed app that has changed cannot be erased by undo" {
  with_bench(async fn(bench) {
    bench.did(bench.install_new()) |> ignore
    let extra = "home/Applications/Example.app/extra"
    bench.sh("echo newer > \{extra}") |> ignore
    bench.still_owed()
    assert_eq(bench.sh("cat \{extra}"), "newer\n")
    bench.sh("mv \{extra} saved") |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.version(), "1.0")
  })
}

///|
async test "a changed defaults copy cannot replace new preferences" {
  with_bench(async fn(bench) {
    bench.did(aside) |> ignore
    bench.sh(
      "bin/defaults write com.example.app Name -string New; for f in \{held_at}/kept/*/copy/*.plist; do mv \"$f\" saved; echo broken > \"$f\"; done",
    )
    |> ignore
    bench.still_owed()
    assert_true(
      bench.sh("bin/defaults export com.example.app -").contains("New"),
    )
    bench.sh(
      "for f in \{held_at}/kept/*/copy/*.plist; do mv saved \"$f\"; done",
    )
    |> ignore
    assert_eq(bench.undo(), 0)
    assert_true(
      bench.sh("bin/defaults export com.example.app -").contains("Mine"),
    )
  })
}

///|
async test "defaults reached through a linked directory stay outside the move" {
  with_bench(async fn(bench) {
    let path = "home/Library/Preferences"
    bench.sh("mv \{path} outside; ln -s \"$PWD/outside\" \{path}") |> ignore
    let before = bench.home()
    bench.refused(aside) |> ignore
    assert_true(@fs.exists("\{bench.root}/outside/com.example.app.plist"))
    assert_eq(bench.home(), before)
  })
}

///|
async test "a link to another defaults file is never removed as the app's" {
  with_bench(async fn(bench) {
    let path = "home/Library/Preferences/com.example.app.plist"
    bench.sh("mv \{path} outside.plist; ln -s \"$PWD/outside.plist\" \{path}")
    |> ignore
    bench.refused(aside) |> ignore
    assert_eq(bench.sh("test -L \{path} && echo linked"), "linked\n")
  })
}

///|
async test "a link put in place during a walk cannot redirect a preferences import" {
  with_bench(async fn(bench) {
    let path = "home/Library/Preferences"
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mv \{path} saved; mkdir outside; ln -s \"$PWD/outside\" \{path}")
    |> ignore
    assert_eq(bench.refused(restore).0, "undo_open")
    assert_eq(@fs.readdir("\{bench.root}/outside"), [])
    assert_false(@fs.exists("\{bench.root}/\{notes}"))
    bench.sh("unlink \{path}; mv saved \{path}") |> ignore
    bench.did(restore) |> ignore
    assert_eq(bench.home(), before)
  })
}

///|
async test "a preferences file with a second name is left whole" {
  with_bench(async fn(bench) {
    let path = "home/Library/Preferences/com.example.app.plist"
    bench.sh("ln \{path} outside.plist") |> ignore
    bench.refused(aside) |> ignore
    assert_eq(bench.sh("stat -f %l \{path}"), "2\n")
  })
}
