///|
async test "a package path with a dash, spaces, quotes and non-ASCII letters survives packing" {
  with_bench(async fn(bench) {
    let app = "-One 'é' 二.app"
    bench.sh("mv new/Example.app \"new/\{app}\"") |> ignore
    let path = "\{bench.root}/new/\{app}"
    bench.did(["app", "install", path, "--device", "spare"]) |> ignore
    assert_eq(bench.version(), "2.0")
    assert_eq(bench.undo(), 0)
    assert_eq(bench.version(), "1.0")
  })
}

///|
async test "the path given back for a walk is the one inside this home" {
  with_bench(async fn(bench) {
    let name = "home - 'é' 二"
    bench.sh("mv home \"\{name}\"") |> ignore
    let home = "\{bench.root}/\{name}"
    bench.env["HOME"] = home
    let before = bench.home()
    bench.did(aside) |> ignore
    bench.sh("mkdir \"$HOME/.example\"; echo newer > \"$HOME/.example/config\"")
    |> ignore
    guard bench.did(restore) is { "state": { "walks": [String(at)], .. }, .. } else {
      fail("missing walk")
    }
    assert_true(at.has_prefix(home))
    assert_eq(@fs.read_text("\{at}/1-.example/config"), "newer\n")
    assert_eq(bench.home(), before)
  })
}

///|
async test "a data directory with a dash, quotes and spaces returns to the same path" {
  with_bench(async fn(bench) {
    let sub = "-One 'é' 二"
    bench.project_file(
      bench_project.replace(old="~/.example", new="~/.example/\{sub}"),
    )
    bench.sh(
      "mkdir \"home/.example/\{sub}\"; mv home/.example/config \"home/.example/\{sub}/\"",
    )
    |> ignore
    let before = bench.home()
    bench.did(aside) |> ignore
    assert_false(@fs.exists("\{bench.root}/home/.example/\{sub}"))
    bench.did(restore) |> ignore
    assert_eq(bench.home(), before)
  })
}

///|
async test "the service name selected for a cut round trips through JSON" {
  with_bench(async fn(bench) {
    let name = "-Lab 'é' 二"
    bench.on_call(
      "networksetup",
      1,
      (
        $|echo "(1) \{name}"
        $|echo "(Hardware Port: Ethernet, Device: en0)"
        $|exit 0
      ),
    )
    let answer = bench.did([..disturb_on_bench("network-off"), "--dry-run"])
    guard answer
      is { "would": { "disturbance": { "read": String(read), .. }, .. }, .. } else {
      fail("no reading")
    }
    assert_true(read.has_prefix(name))
  })
}

///|
async test "a service name split over two lines cannot target the first line alone" {
  with_bench(async fn(bench) {
    bench.set_mac(
      "$s->{services}[0]{name} = \"One\\nTwo\"; $s->{services}[0]{port} = \"Ethernet\"",
    )
    bench.refused([..disturb_on_bench("network-off"), "--dry-run"]) |> ignore
    assert_false(bench.mac().stringify().contains("-setnetworkserviceenabled"))
  })
}
