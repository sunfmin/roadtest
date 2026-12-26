///|
async fn full_at(verb : String) -> Map[String, String] {
  {
    "PERL5OPT": "-MFull",
    "PERL5LIB": @fs.realpath("tests/cut"),
    "FULL_AT": verb,
  }
}

///|
async test "a failed sync of the copy prevents the move" {
  with_bench(async fn(bench) {
    let before = bench.home()
    let (code, _) = bench.tell(aside, more=full_at("aside"))
    assert_true(code != 0)
    assert_eq(bench.home(), before)
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "a failed sync of the walk leaves its live preferences in place" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("bin/defaults write com.example.app Name -string New") |> ignore
    let (code, _) = bench.tell(restore, more=full_at("back"))
    assert_true(code != 0)
    assert_true(
      bench.sh("bin/defaults export com.example.app -").contains("New"),
    )
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
    assert_true(bench.sh("cat \{held_at}/new-user/*/*/*.plist").contains("New"))
  })
}

///|
async test "a package that did not sync is never installed" {
  with_bench(async fn(bench) {
    let (code, _) = bench.tell(bench.install_new(), more=full_at("receive"))
    assert_true(code != 0)
    assert_eq(bench.version(), "1.0")
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "the network comes back even if the disk filled just after the cut" {
  with_bench(async fn(bench) {
    let cut = ["disturb", "network-off", "--device", "spare", "--seconds", "5"]
    let result = @async.with_timeout_opt(12000, () => {
      bench.tell(cut, more=full_at("net-cut"))
    })
    let mac = bench.mac()
    assert_true(mac.stringify().contains("-setairportpower"))
    assert_true(mac is { "wifi": { "en0": Number(1, ..), .. }, .. })
    assert_true(result is Some((code, _)) && code != 0)
    assert_eq(bench.undo(), 0)
  })
}
