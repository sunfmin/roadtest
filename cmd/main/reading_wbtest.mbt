///|
/// Substitute one reply before falling through to the scratch Mac.
async fn Bench::on_call(
  self : Bench,
  tool : String,
  call : Int32,
  script : String,
) -> Unit {
  let dir = "\{self.root}/replies"
  @fs.mkdir(dir, allow_existing=true)
  let wrapper =
    $|#!/bin/sh
    $|set -eu
    $|count="$HOME/../calls-\{tool}"
    $|printf . >> "$count"
    $|if test \{call} = 0 || test "$(wc -c < "$count")" -eq \{call}; then
    $|  \{script}
    $|fi
    $|exec "$HOME/../bin/\{tool}" "$@"
  @fs.write_text(
    "\{dir}/\{tool}",
    wrapper,
    permission=0o755,
    create_mode=CreateNew,
  )
  self.env["PATH"] = "\{dir}:\{self.root}/bin:/usr/bin:/bin"
}

///|
fn disturb_on_bench(condition : String) -> Array[String] {
  ["disturb", condition, "--device", "spare"]
}

///|
async test "a late lock, input switch or permission change after the first reading is put back" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("lock")) |> ignore
    bench.on_call(
      "ioreg", 1, "echo '<key>IOConsoleLocked</key><false/>'; exit 0",
    )
    assert_eq(bench.undo(), 0)
    assert_true(bench.mac() is { "locked": Number(0, ..), .. })
    bench.did(disturb_on_bench("input-method")) |> ignore
    bench.on_call(
      "osascript", 1, "echo '{\"now\":\"com.example.abc\"}'; exit 0",
    )
    assert_eq(bench.undo(), 0)
    assert_true(bench.mac() is { "input": String("com.example.abc"), .. })
    bench.did(disturb_on_bench("permission-off")) |> ignore
    bench.on_call(
      "macpermit",
      1,
      (
        #|echo '{"holds":[{"permission":"accessibility","state":"on"},{"permission":"screen_recording","state":"on"}]}'; exit 0
      ),
    )
    assert_eq(bench.undo(), 0)
    assert_true(
      bench.mac()
      is {
        "permits": {
          "accessibility": String("on"),
          "screen_recording": String("on"),
          ..
        },
        ..
      },
    )
  })
}

///|
async test "a missing screen state is never proof of an unlocked screen" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("lock")) |> ignore
    bench.on_call("ioreg", 0, "echo '<dict/>'; exit 0")
    bench.still_owed()
    assert_true(bench.mac() is { "locked": Number(1, ..), .. })
    bench.env["PATH"] = "\{bench.root}/bin:/usr/bin:/bin"
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "missing permission status never authorizes a grant" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("permission-off")) |> ignore
    bench.on_call("macpermit", 1, "echo '{}'; exit 0")
    bench.still_owed()
    assert_true(
      bench.mac()
      is { "permits": { "screen_recording": String("off"), .. }, .. },
    )
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "a limited permission is not expanded to put back a previous grant" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("permission-off")) |> ignore
    bench.set_mac("$s->{permits}{accessibility} = \"limited\"")
    bench.still_owed()
    assert_true(
      bench.mac()
      is { "permits": { "accessibility": String("limited"), .. }, .. },
    )
    bench.set_mac("$s->{permits}{accessibility} = \"on\"")
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "a later input choice is left for the person who made it" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("input-method")) |> ignore
    bench.set_mac("$s->{input} = \"com.example.new\"")
    bench.still_owed()
    assert_true(bench.mac() is { "input": String("com.example.new"), .. })
    bench.set_mac("$s->{input} = \"com.example.abc\"")
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "a new input method between planning and recording prevents the change" {
  with_bench(async fn(bench) {
    bench.on_call(
      "osascript", 2, "echo '{\"now\":\"com.example.new\"}'; exit 0",
    )
    bench.refused(disturb_on_bench("input-method")) |> ignore
    assert_true(bench.mac() is { "input": String("com.example.abc"), .. })
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "a permission that became limited before recording is never switched off" {
  with_bench(async fn(bench) {
    bench.on_call(
      "macpermit",
      2,
      (
        #|echo '{"holds":[{"permission":"accessibility","state":"limited"},{"permission":"screen_recording","state":"on"}]}'; exit 0
      ),
    )
    bench.refused(disturb_on_bench("permission-off")) |> ignore
    assert_true(
      bench.mac() is { "permits": { "accessibility": String("on"), .. }, .. },
    )
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "a network already off when recorded must never be turned on by undo" {
  with_bench(async fn(bench) {
    bench.on_call("networksetup", 3, "echo 'Wi-Fi Power (en0): Off'; exit 0")
    bench.refused([..disturb_on_bench("network-off"), "--seconds", "5"])
    |> ignore
    assert_false(bench.mac().stringify().contains("-setairportpower"))
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "a screen unlocked while waking is never sent the password" {
  with_bench(async fn(bench) {
    bench.did(disturb_on_bench("lock")) |> ignore
    bench.on_call(
      "caffeinate",
      1,
      (
        #|/usr/bin/perl -MJSON::PP -0777 -i -pe 'my $s = decode_json($_); $s->{locked} = 0; $_ = encode_json($s)' "$ROADTEST_MAC"
      ),
    )
    assert_eq(bench.undo(), 0)
    let mac = bench.mac()
    assert_true(mac is { "locked": Number(0, ..), .. })
    // Before it locked, `type-env` was tried with no password and no server.
    assert_false(mac.stringify().contains("\"type-env\",\"CUA_VNC_PASSWORD\""))
    assert_false(mac is { "typed_unlocked": _, .. })
  })
}

///|
async test "a permission reply for another app never authorizes changing this one" {
  with_bench(async fn(bench) {
    bench.on_call(
      "macpermit",
      1,
      (
        #|echo '{"app":{"path":"/other/Example.app"},"holds":[{"permission":"accessibility","state":"on"}]}'; exit 0
      ),
    )
    bench.refused(disturb_on_bench("permission-off")) |> ignore
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    assert_true(
      bench.mac() is { "permits": { "accessibility": String("on"), .. }, .. },
    )
  })
}

///|
async test "the screen sharing check takes its picture privately without replacing an existing file" {
  with_bench(async fn(bench) {
    bench.on_call(
      "cua-driver",
      1,
      (
        #|test "$3" = shot
        #|echo keep > "$HOME/previous"
        #|ln "$HOME/previous" "$HOME/../tmp/roadtest-$PPID.png"
        #|stat -f %Lp "$(dirname "$4")" > "$HOME/mode"
        #|printf %s "$4" > "$HOME/picture"
      ),
    )
    bench.did(disturb_on_bench("lock")) |> ignore
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh("cat home/previous"), "keep\n")
    assert_eq(bench.sh("cat home/mode"), "700\n")
    assert_false(@fs.exists(@fs.read_text("\{bench.root}/home/picture")))
  })
}
