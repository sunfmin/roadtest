///|
/// The number of the open undo that says `what`.
async fn Bench::undo_of(self : Bench, what : String) -> String {
  guard self.did(["undo", "list"]) is { "undos": Array(undos), .. } else {
    fail("no list")
  }
  for undo in undos {
    if undo is { "id": String(id), "what": String(said), .. } &&
      said.contains(what) {
      return id
    }
  }
  fail("no undo of \{what}: \{Json(undos).stringify()}")
}

///|
let disturb_input : Array[String] = [
  "disturb", "input-method", "--device", "spare",
]

///|
fn Bench::install(self : Bench, from : String) -> Array[String] {
  ["app", "install", "\{self.root}/\{from}", "--device", "spare"]
}

///|
async test "one change is put back alone, and the app under test stays with every other" {
  with_bench(async fn(bench) {
    let before = (bench.home(), told_of(bench.mac()))
    bench.did(bench.install("new/Example.app")) |> ignore
    guard bench.did(disturb_input) is { "undo": [String(command)], .. } else {
      fail("no undo")
    }
    bench.did(aside) |> ignore
    let id = bench.undo_of("input")
    // The answer of the change names the very command.
    assert_eq(command, "roadtest undo one \{id}")
    let one = ["undo", "one", id]
    let mac = told_of(bench.mac())
    assert_true(
      bench.did([..one, "--dry-run"])
      is {
        "would": { "done": [{ "id": String(it), .. }], "left": [_, _], .. },
        ..
      } &&
      it == id,
    )
    assert_eq(told_of(bench.mac()), mac)
    let answer = bench.did(one)
    assert_true(
      answer is { "done": [_], "left": [_, _], .. },
      msg=answer.stringify(),
    )
    assert_eq(told_of(bench.mac()), before.1)
    assert_eq(bench.version(), "2.0")
    bench.undo_of("is aside") |> ignore
    // Again, it changes nothing.
    assert_true(bench.did(one) is { "done": [], "left": [_, _], .. })
    assert_eq(bench.undo(), 0)
    assert_eq((bench.home(), told_of(bench.mac())), before)
  })
}

///|
async test "undo one is refused while a later change of the device rests on it, and names those that go first" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.sh("/usr/bin/ditto home/Applications/Example.app old/Example.app")
    |> ignore
    bench.did(bench.install("new/Example.app")) |> ignore
    guard bench.did(["undo", "list"])
      is { "undos": [{ "id": String(first), .. }], .. } else {
      fail("not one undo")
    }
    bench.did(bench.install("old/Example.app")) |> ignore
    guard bench.did(["undo", "list"])
      is { "undos": [{ "id": String(second), .. }, _], .. } else {
      fail("not two undos")
    }
    let there = bench.home()
    for more in [[], ["--dry-run"]] {
      let (code, json) = bench.tell(["undo", "one", first, ..more])
      assert_eq((code != 0, code_of(json)), (true, "undo_open"))
      let said = json.stringify()
      assert_true(said.contains("roadtest undo one \{second}`"), msg=said)
    }
    assert_eq(bench.home(), there)
    bench.did(["undo", "one", second]) |> ignore
    assert_eq(bench.version(), "2.0")
    bench.did(["undo", "one", first]) |> ignore
    assert_eq(bench.home(), before)
    let (_, json) = bench.tell(["undo", "one", "99"])
    assert_eq(code_of(json), "not_there")
  })
}

///|
async test "an app closed for one change is opened again as that change alone is put back" {
  with_bench(async fn(bench) {
    bench.sh("bin/open -g \"$PWD/home/Applications/Example.app\"; sleep 0.5")
    |> ignore
    let open = async fn() {
      bench.did(["app", "version", "--device", "spare"]).stringify()
    }
    let before = open()
    assert_true(before.contains("\"open\":true"), msg=before)
    bench.did(disturb_input) |> ignore
    bench.did(aside) |> ignore
    // The closing rests with the move it was made for.
    let id = bench.undo_of("is aside")
    let (_, json) = bench.tell(["undo", "one", bench.undo_of("is closed")])
    assert_eq(code_of(json), "undo_open")
    assert_true(
      json.stringify().contains("roadtest undo one \{id}`"),
      msg=json.stringify(),
    )
    let answer = bench.did(["undo", "one", id])
    assert_true(
      answer is { "done": [_, _], "left": [_], .. },
      msg=answer.stringify(),
    )
    assert_eq(open(), before)
  })
}

///|
async test "cut off at any point, one change is put back whole when asked again, and a later one stays" {
  let ids : Map[String, String] = Map([])
  let cuts = every_point(
    bench => ["undo", "one", ids[bench.root]],
    lanes=4,
    ready=async fn(bench) {
      bench.did(aside) |> ignore
      bench.did(disturb_input) |> ignore
      ids[bench.root] = bench.undo_of("is aside")
    },
    again=async fn(bench) {
      let mac = told_of(bench.mac())
      let answer = bench.did(["undo", "one", ids[bench.root]])
      assert_true(answer is { "left": [_], .. }, msg=answer.stringify())
      assert_eq(told_of(bench.mac()), mac)
      bench.undo_of("input") |> ignore
    },
  )
  assert_true(cuts > 20, msg="\{cuts} points")
}
