///|
/// Stop this bench's command once the detached process has handed the
/// cut or sleep to the stand-in, while the device still looks unchanged.
async fn Bench::cut_during(
  self : Bench,
  condition : String,
  tool : String,
  when : String,
) -> Unit {
  self.on_call(
    tool,
    0,
    (
      $|if \{when}; then
      $|  touch "$HOME/begun"
      $|  sleep 2
      $|  "$HOME/../bin/\{tool}" "$@"
      $|  touch "$HOME/done"
      $|  exit 0
      $|fi
    ),
  )
  self.sh(
    (
      $|cd project
      $|\{@device.quoted(binary.wait())} --json disturb \{condition} --device spare &
      $|pid=$!
      $|for i in $(seq 200); do test -e "$HOME/begun" && break; sleep 0.05; done
      $|kill -KILL "$pid"
      $|wait "$pid"
    ),
  )
  |> ignore
  assert_true(@fs.exists("\{self.root}/home/begun"))
  assert_eq(self.undo(), 0)
  self.sh(
    "for i in $(seq 100); do test -e home/done && break; sleep 0.05; done",
  )
  |> ignore
  assert_true(@fs.exists("\{self.root}/home/done"))
}

///|
async test "the network cannot go off after undo stopped its detached helper" {
  with_bench(async fn(bench) {
    bench.cut_during(
      "network-off", "networksetup", "test \"$1\" = -setairportpower && test \"$3\" = off",
    )
    assert_true(bench.mac() is { "wifi": { "en0": Number(1, ..), .. }, .. })
  })
}

///|
async test "a sleep already handed to pmset does not lose its scheduled wake" {
  with_bench(async fn(bench) {
    bench.cut_during("sleep", "pmset", "test \"$1\" = sleepnow")
    let mac = bench.mac()
    assert_false(mac is { "lost": _, .. })
    assert_true(mac is { "locked": Number(0, ..), "wakes": [], .. })
  })
}
