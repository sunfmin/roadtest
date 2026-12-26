///|
async fn Bench::project_file(self : Bench, text : String) -> Unit {
  @fs.write_text(
    "\{self.root}/project/roadtest/app.json",
    text,
    create_mode=TruncateExisting,
  )
}

///|
fn Bench::install(
  self : Bench,
  from~ : String = "new/Example.app",
) -> Array[String] {
  ["app", "install", "\{self.root}/\{from}", "--device", "spare"]
}

///|
async fn Bench::start_app(self : Bench) -> Unit {
  let opened = self.sh(
    (
      #|bin/open -g "$HOME/Applications/Example.app"
      #|for i in $(seq 100); do
      #|  if test -f "home/Library/Application Support/Example/opened"; then echo yes; break; fi
      #|  sleep 0.05
      #|done
    ),
  )
  assert_eq(opened, "yes\n")
}

///|
async test "another app at the installed path is left alone even with agreement" {
  with_bench(async fn(bench) {
    bench.sh(
      "mv home/Applications/Example.app first.app; mv other/Example.app home/Applications/",
    )
    |> ignore
    bench.start_app()
    let before = bench.home()
    for
      args in [
        [..aside, "--agreed"],
        ["app", "remove", "--device", "spare", "--agreed"],
        bench.install(),
        ["disturb", "kill", "--device", "spare", "--agreed"],
        ["disturb", "permission-off", "--device", "spare"],
      ] {
      bench.refused(args) |> ignore
      assert_eq(bench.home(), before)
      assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    }
    assert_false(bench.mac().stringify().contains("macpermit"))
    assert_true(bench.sh("pgrep -f \"^$HOME/Applications/\"") != "")
  })
}

///|
async test "an install cannot move an unrelated directory with an app suffix" {
  with_bench(async fn(bench) {
    bench.sh(
      "mv home/Applications/Example.app first.app; mkdir home/Applications/Example.app; echo mine > home/Applications/Example.app/note",
    )
    |> ignore
    let before = bench.home()
    bench.refused(bench.install()) |> ignore
    assert_eq(bench.home(), before)
  })
}

///|
async test "an install on own leaves a running app for its person to close" {
  with_bench(tier="own", async fn(bench) {
    bench.start_app()
    bench.refused(bench.install()) |> ignore
    assert_true(bench.sh("pgrep -f \"^$HOME/Applications/\"") != "")
    assert_eq(bench.version(), "1.0")
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "neither an app nor its data is reached through a link" {
  with_bench(async fn(bench) {
    for
      path in [
        "Applications", "Library/Application Support", "Library/Application Support/Example",
      ] {
      let at = "\{bench.root}/home/\{path}"
      bench.sh("mv '\{at}' '\{at}.outside'; ln -s '\{at}.outside' '\{at}'")
      |> ignore
      let before = bench.home()
      bench.refused(aside) |> ignore
      if path == "Applications" {
        bench.refused(["app", "remove", "--device", "spare"]) |> ignore
        bench.refused(bench.install()) |> ignore
      }
      assert_eq(bench.home(), before)
      bench.sh("unlink '\{at}'; mv '\{at}.outside' '\{at}'") |> ignore
    }
  })
}

///|
async test "a link made during the walk cannot redirect a restore" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    let support = "home/Library/Application Support"
    bench.sh(
      "mv '\{support}' saved; mkdir -p outside/Example; echo other > outside/Example/note; ln -s \"$PWD/outside\" '\{support}'",
    )
    |> ignore
    bench.refused(restore) |> ignore
    assert_eq(bench.sh("cat outside/Example/note"), "other\n")
    assert_false(@fs.exists("\{bench.root}/outside/Example/deep/notes"))
    bench.sh("unlink '\{support}'; mv saved '\{support}'") |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "the private copy directory must also stay in this home" {
  with_bench(async fn(bench) {
    bench.sh("mkdir outside; ln -s \"$PWD/outside\" home/.local") |> ignore
    bench.refused(aside) |> ignore
    assert_eq(@fs.readdir("\{bench.root}/outside"), [])
  })
}

///|
async test "a file at a data directory is never moved" {
  with_bench(async fn(bench) {
    bench.project_file(
      bench_project.replace(old="~/.example\"", new="~/.example/config\""),
    )
    let before = bench.home()
    bench.refused(aside) |> ignore
    assert_eq(bench.home(), before)
  })
}
