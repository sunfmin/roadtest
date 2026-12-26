///|
/// Every program touching the screen, a process or the line is a
/// stand-in. Each end of the SSH reach has its own home and counters.
priv struct Measuring {
  root : String
  program : String
  env : Map[String, String]
}

///|
async fn Measuring::ask(
  self : Measuring,
  args : Array[String],
  refused? : String,
) -> Json {
  let ran = @process.run(
    self.program,
    ["--json", "--db", "\{self.root}/store.db", ..args],
    extra_env=self.env,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.stderr_text(), "")
  let json = @json.parse(ran.stdout_text())
  let answer : @core.Answer = @json.from_json(json)
  assert_eq(Json(answer), json)
  match refused {
    Some(code) => {
      assert_true(ran.exit_code != 0)
      assert_eq(code_of(json), code)
    }
    None => assert_eq(ran.exit_code, 0, msg=json.stringify())
  }
  json
}

///|
async fn Measuring::start(
  self : Measuring,
  version : String,
  far~ : Bool = false,
) -> Unit {
  self.ask(
    [
      "run",
      "start",
      "--kind",
      "full",
      "--version",
      version,
      "--device",
      "private-one",
      "--project",
      self.root,
      ..if far {
        ["--far", "private-two"]
      } else {
        []
      },
    ],
  )
  |> ignore
}

///|
async fn Measuring::take(self : Measuring, count : Int32) -> Json {
  self.ask(["measure", "take", "--repeat", count.to_string(), "--seconds", "1"])
}

///|
let readings_script : String =
  #|#!/bin/sh
  #|set -eu
  #|cd "$HOME"
  #|case "$(basename "$0")" in
  #|  pgrep) test -f running || exit 1; printf '9999991\n9999992\n' ;;
  #|  ps) test "$5" = pid=,time=,rss=,comm=
  #|      i=$(cat tick); echo $((i+1)) > tick
  #|      echo "9999991 0:$i.00 80 $HOME/Applications/Fixture.app/Contents/MacOS/Main"
  #|      echo "9999992 0:00.10 20 $HOME/Applications/Fixture.app/Contents/Helpers/Worker" ;;
  #|  open) test "$1" = -g; test ! -e running; touch running; echo open >> changes ;;
  #|  kill) test "$*" = "-TERM 9999991 9999992"; mv running closed; echo close >> changes ;;
  #|  cua-driver) cat >/dev/null
  #|      case "$2" in
  #|        list_windows) echo '{"windows":[{"is_on_screen":true,"layer":0,"window_id":12}]}' ;;
  #|        end_session) echo '{}' ;;
  #|        *) exit 1 ;;
  #|      esac ;;
  #|  fixture-status) i=$(cat count); echo $((i+1)) > count
  #|      echo "{\"links\":[{\"frames\":$((100*i)),\"lag\":$(($(cat base)+i/2))}],\"other\":\"private-status\"}" ;;
  #|  route) test "$4" = 203.0.113.9; echo 'interface: en7' ;;
  #|  networksetup) printf 'Hardware Port: Wi-Fi\nDevice: en7\n' ;;
  #|  ping) test "$*" = "-n -c 20 -i 0.2 203.0.113.9"
  #|      i=1; while test "$i" -le 20; do
  #|        echo "icmp_seq=$i ttl=64 time=$i.000 ms"; i=$((i+1))
  #|      done ;;
  #|  *) exit 1 ;;
  #|esac

///|
async fn measuring(
  body : async (Measuring) -> Unit,
  tier~ : String = "free",
  running~ : Bool = true,
  far~ : Bool = false,
) -> Unit {
  let exe = binary()
  @scratch.with_dir("measure", async fn(root) {
    let root = @fs.realpath(root)
    @fs.mkdir("\{root}/bin")
    @fs.mkdir("\{root}/roadtest")
    @fs.symlink(target=@fs.realpath("tests/standins/ssh"), "\{root}/bin/ssh")
    assert_true(@fs.can_execute("\{root}/bin/ssh"))
    for
      name in [
        "pgrep", "ps", "open", "kill", "cua-driver", "fixture-status", "route", "networksetup",
        "ping",
      ] {
      let file = "\{root}/bin/\{name}"
      @fs.write_text(file, readings_script + "\n", permission=0o755)
      assert_true(@fs.can_execute(file))
    }
    for home in ["near", "far"] {
      let dir = "\{root}/\{home}"
      @fs.mkdir("\{dir}/Applications/Fixture.app", recursive=true)
      @fs.write_text("\{dir}/tick", "0")
      @fs.write_text("\{dir}/count", "0")
      @fs.write_text("\{dir}/base", if home == "near" { "5" } else { "11" })
      if running {
        @fs.write_text("\{dir}/running", "")
      }
    }
    let side = if far { "both" } else { "device" }
    let app =
      $|{"kind":"roadtest.app","version":1,"platform":"mac","name":"Fixture","bundle_id":"invalid.fixture",
      $|"installed":"~/Applications/Fixture.app","status":["fixture-status"],"far_side":\{far},
      $|"figures":[{"name":"rate","path":"links.0.frames","unit":"frames/s","per_second":true,"better":"higher"},
      $|{"name":"lag","path":"links.0.lag","unit":"ms","better":"lower","on":"\{side}"}],
      $|"floors":[{"figure":"lag","at_most":15}]}
    @fs.write_text("\{root}/roadtest/app.json", app)
    let remote : Json = {
      "home": Json("\{root}/far"),
      "shell": "/bin/sh",
      "log": [],
    }
    @fs.write_text("\{root}/ssh.json", remote.stringify())
    let m : Measuring = {
      program: exe,
      root,
      env: {
        "PATH": "\{root}/bin:/usr/bin:/bin",
        "HOME": "\{root}/near",
        "ROADTEST_SSH": "\{root}/ssh.json",
        "SSH_CONNECTION": "203.0.113.8 1010 203.0.113.9 22",
      },
    }
    m.ask([
      "device", "add", "private-one", "--platform", "mac", "--tier", tier, "--reach",
      "local",
    ])
    |> ignore
    if far {
      m.ask([
        "device", "add", "private-two", "--platform", "mac", "--tier", "connect",
        "--reach", "ssh", "--address", "fixture.invalid",
      ])
      |> ignore
    }
    body(m)
  })
}

///|
async test "measure take counts the app and its helpers and puts a fresh launch back as it was" {
  measuring(running=false, async fn(m) {
    m.start("1.0")
    let take = m.take(1)
    guard take
      is {
        "too_short": True,
        "figures": {
          "launch": { "median": Number(launch, ..), "unit": String("ms"), .. },
          "cpu": { "median": Number(cpu, ..), .. },
          "memory": { "median": Number(100, ..), .. },
          "rate": { "median": Number(rate, ..), .. },
          ..
        },
        "windows": [{ "processes": [_, _], .. }],
        ..
      } else {
      fail(take.stringify())
    }
    assert_true(launch > 0 && cpu > 0 && rate > 0)
    assert_eq(@fs.read_text("\{m.root}/near/changes"), "open\nclose\n")
    assert_false(@fs.exists("\{m.root}/near/running"))
    assert_false(take.stringify().contains("private-status"))
  })
}

///|
async test "measure take measures the bare line in the same minute as the app" {
  measuring(far=true, async fn(m) {
    m.start("1.0", far=true)
    let take = m.take(1)
    guard take
      is {
        "line": {
          "kind": String("wi-fi"),
          "p50_us": Number(10500, ..),
          "p95_us": Number(19000, ..),
          "kib_s": Number(speed, ..),
          "elapsed_ms": Number(elapsed, ..),
          ..
        },
        "elapsed_ms": Number(whole, ..),
        "figures": {
          "lag": { "median": Number(5, ..), .. },
          "far.lag": { "median": Number(11, ..), .. },
          "far.memory": { "median": Number(100, ..), .. },
          ..
        },
        "windows": [_, _],
        ..
      } else {
      fail(take.stringify())
    }
    assert_true(
      elapsed == whole && whole >= 1000 && whole <= 60000 && speed > 0,
    )
    let ssh = @fs.read_text("\{m.root}/ssh.json")
    for part in ["Compression=no", "wc", "SSH_CONNECTION", "fixture.invalid"] {
      assert_true(ssh.contains(part), msg=part)
    }
    assert_false(@fs.exists("\{m.root}/near/changes"))
    assert_false(@fs.exists("\{m.root}/far/changes"))
  })
}

///|
async test "the figures of a release are kept in the project, small and without device names, for measure compare" {
  measuring(async fn(m) {
    m.start("1.0")
    let take = m.take(3)
    assert_true(
      take
      is {
        "too_short": False,
        "figures": {
          "lag": {
            "samples": [5, 6, 7],
            "median": 6,
            "spread": 2,
            "margin": 2,
            ..
          },
          ..
        },
        ..
      },
      msg=take.stringify(),
    )
    m.ask(["run", "end"]) |> ignore
    let path = "\{m.root}/roadtest/releases/1.0.json"
    let release = @fs.read_text(path)
    guard @json.parse(release)
      is {
        "figures": {
          "values": { "lag": { "median": 6, "count": 3, "spread": 2, .. }, .. },
          ..
        },
        ..
      } else {
      fail(release)
    }
    for
      secret in [
        "private-one",
        "private-status",
        "samples",
        "processes",
        "windows",
        "pid",
        m.root,
      ] {
      assert_false(release.contains(secret), msg=release)
    }
    @fs.write_text("\{m.root}/near/base", "25", create_mode=CreateOrTruncate)
    @fs.write_text("\{m.root}/near/count", "0", create_mode=CreateOrTruncate)
    m.start("2.0")
    m.take(3) |> ignore
    let comparison = m.ask(["measure", "compare"])
    assert_true(
      comparison
      is {
        "against": String("1.0"),
        "comparisons": {
          "lag": {
            "now": 26,
            "before": 6,
            "margin": 2,
            "comparison": String("worse"),
            "under_floor": True,
            ..
          },
          ..
        },
        ..
      },
      msg=comparison.stringify(),
    )
    assert_eq(m.ask(["measure", "compare", "--against", "1.0"]), comparison)
    m.ask(["measure", "compare", "--against", "../elsewhere"], refused="usage")
    |> ignore
  })
}
