///|
let state_status : Array[String] = ["state", "status", "--device", "spare"]

///|
async fn Bench::second_store(self : Bench) -> Unit {
  self.env["ROADTEST_DB"] = "\{self.root}/second.db"
  self.did([
    "device", "add", "spare", "--platform", "mac", "--tier", "free", "--reach", "local",
  ])
  |> ignore
}

///|
async test "a second store cannot claim that data moved by the first is back" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.second_store()
    for args in [state_status, restore, [..aside, "--dry-run"]] {
      assert_eq(bench.refused(args).0, "undo_open")
    }
    bench.env["ROADTEST_DB"] = "\{bench.root}/store.db"
    bench.did(restore) |> ignore
    assert_eq(bench.home(), before)
  })
}

///|
async test "a second store cannot put a walk aside again even if the marker is lost" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh(
      "mv \{held_at}/aside/* mark; mkdir home/.example; echo newer > home/.example/config",
    )
    |> ignore
    bench.second_store()
    bench.refused(aside) |> ignore
    assert_eq(bench.sh("cat home/.example/config"), "newer\n")
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    bench.env["ROADTEST_DB"] = "\{bench.root}/store.db"
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "a kept undo alone cannot say the device is still aside" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mv \{held_at} saved") |> ignore
    for args in [aside, state_status] {
      assert_eq(bench.refused(args).0, "undo_open")
    }
    bench.sh("mv saved \{held_at}") |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "an aside for different project paths cannot vouch for the current ones" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.project_file(
      bench_project.replace(old="~/.example", new="~/.example/other"),
    )
    for args in [aside, state_status] {
      assert_eq(bench.refused(args).0, "undo_open")
    }
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "clean only expires empty completion markers made by roadtest" {
  with_bench(async fn(bench) {
    let ended = "\{held_at}/ended"
    bench.sh(
      "mkdir -p \{ended}; cd \{ended}; echo keep > note; echo keep > roadtest-123; touch roadtest-456; touch -t 200101010000 *",
    )
    |> ignore
    bench.did(["disturb", "input-method", "--device", "spare"]) |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(
      bench.sh("cat \{ended}/note \{ended}/roadtest-123"),
      "keep\nkeep\n",
    )
    assert_false(@fs.exists("\{bench.root}/\{ended}/roadtest-456"))
  })
}
