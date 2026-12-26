///|
/// Every program touching the screen, a process or the line is a
/// stand-in. Each end of the SSH reach has its own home and counters.
priv struct Measuring {
  root : String
  far : Bool
  env : Map[String, String]
}

///|
async fn Measuring::ask(
  self : Measuring,
  args : Array[String],
  refused? : String,
) -> Json {
  let (exit, json) = told("\{self.root}/store.db", args, env=self.env)
  match refused {
    Some(code) => {
      assert_true(exit != 0)
      assert_eq(code_of(json), code, msg=json.stringify())
    }
    None => assert_eq(exit, 0, msg=json.stringify())
  }
  json
}

///|
async fn Measuring::start(
  self : Measuring,
  version : String,
  there~ : String = version,
) -> Unit {
  for home, version in { "near": version, "far": there } {
    @fs.write_text(
      "\{self.root}/\{home}/version",
      version,
      create_mode=CreateOrTruncate,
    )
  }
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
      ..if self.far {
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
  #|scene=none
  #|if test -f scene; then read -r scene <scene; fi
  #|if test "$scene" = late; then
  #|  read -r n <tick || test -n "$n"
  #|  if test "$n" -gt 0; then scene=recording; fi
  #|fi
  #|case "${0##*/}" in
  #|  plutil) case "$2" in
  #|        CFBundleIdentifier) read -r id <"$6"; echo "$id" ;;
  #|        CFBundleShortVersionString|CFBundleVersion) read -r id <version || test -n "$id"; echo "$id" ;;
  #|        *) exit 1 ;;
  #|      esac ;;
  #|  pgrep) if test "$1" = -f; then
  #|        case "$scene/$2" in
  #|          jobs/*-evidence*) echo 85 ;;
  #|          jobs/*-transfer*) echo 86 ;;
  #|          *) exit 1 ;;
  #|        esac
  #|        exit 0
  #|      fi
  #|      test -f running || exit 1; printf '9999991\n9999992\n' ;;
  #|  nettop) test "$*" = "-P -n -x -t external -L 2 -s 1 -J bytes_in,bytes_out"
  #|      read -r i <tick || test -n "$i"; echo "scan $i" >> scans
  #|      test "$scene" != blind || exit 1
  #|      echo 'time,,bytes_in,bytes_out,'
  #|      for i in 0 1; do
  #|        echo "10:00:0$i.000000,Quiet.80,$((i*256)),0,"
  #|        case "$scene" in
  #|          client) echo "10:00:0$i.000000,Screen Sharing.81,$((i*8192)),0," ;;
  #|          still|hot) echo "10:00:0$i.000000,Screen Sharing.81,0,0," ;;
  #|          busy) echo "10:00:0$i.000000,Other.82,0,$((i*1073741824))," ;;
  #|          own) echo "10:00:0$i.000000,Main.9999991,0,$((i*1073741824)),"
  #|               echo "10:00:0$i.000000,Worker.9999992,$((i*1073741824)),0," ;;
  #|        esac
  #|      done ;;
  #|  lsof) test "$scene" = server || exit 1; printf 'p83\ncscreensharingd\n' ;;
  #|  pmset) if test "$scene" = recording; then echo 'pid 84(Recorder): Screen recording'; fi ;;
  #|  ps) if test "$1" = -axww; then
  #|        test "$*" = "-axww -o pid=,pcpu=,comm="
  #|        echo "9999991 90.0 $HOME/Applications/Fixture.app/Contents/MacOS/Main"
  #|        echo "9999992 90.0 $HOME/Applications/Fixture.app/Contents/Helpers/Worker"
  #|        echo '80   0.0 /bin/Quiet'
  #|        echo '82   0.0 /bin/Other'
  #|        echo '83   0.0 /bin/screensharingd'
  #|        echo '84   0.0 /bin/Recorder'
  #|        echo '85   0.0 /bin/roadtest'
  #|        echo '86   0.0 /bin/ssh'
  #|        case "$scene" in
  #|          client|still) echo '81   0.4 /bin/Screen Sharing' ;;
  #|          hot) echo '81  45.2 /bin/Screen Sharing' ;;
  #|        esac
  #|        exit 0
  #|      fi
  #|      test "$5" = pid=,time=,rss=,comm=
  #|      read -r i <tick || test -n "$i"; echo $((i+1)) > tick
  #|      echo "9999991 0:$i.00 80 $HOME/Applications/Fixture.app/Contents/MacOS/Main"
  #|      echo "9999992 0:00.10 20 $HOME/Applications/Fixture.app/Contents/Helpers/Worker" ;;
  #|  open) test "$1" = -g; test ! -e running; : >running; echo open >> changes ;;
  #|  kill) echo "$*" >> signals; test "$*" = "-TERM 9999991 9999992"; mv running closed; echo close >> changes ;;
  #|  cua-driver) read -r args || test -n "$args"
  #|      case "$2" in
  #|        list_windows) echo '{"windows":[{"is_on_screen":true,"layer":0,"window_id":12}]}' ;;
  #|        end_session) echo '{}' ;;
  #|        *) exit 1 ;;
  #|      esac ;;
  #|  fixture-status) read -r i <count || test -n "$i"; echo $((i+1)) > count
  #|      read -r base <base || test -n "$base"
  #|      if test -f replaced; then echo invalid.other >Applications/Fixture.app/Contents/Info.plist; fi
  #|      frames=$((100*i)); if test -f no-counter; then frames=null; fi
  #|      echo "{\"links\":[{\"frames\":$frames,\"lag\":$((base+i/2))}],\"other\":\"private-status\"}" ;;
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
  with_fixture("measure", async fn(root) {
    @fs.mkdir("\{root}/roadtest")
    for
      name in [
        "pgrep", "ps", "open", "kill", "cua-driver", "fixture-status", "route", "networksetup",
        "ping", "plutil", "nettop", "lsof", "pmset",
      ] {
      let file = "\{root}/bin/\{name}"
      @fs.write_text(file, readings_script + "\n", permission=0o755)
      assert_true(@fs.can_execute(file))
    }
    for home in ["near", "far"] {
      let dir = "\{root}/\{home}"
      let contents = "\{dir}/Applications/Fixture.app/Contents"
      @fs.mkdir(contents, recursive=true)
      @fs.write_text("\{contents}/Info.plist", "invalid.fixture\n")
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
      far,
      root,
      env: {
        "PATH": "\{root}/bin:/usr/bin:/bin",
        "TMPDIR": root,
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
    m.start("1.0")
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
    for
      part in [
        "Compression=no", "roadtest-transfer", "wc", "SSH_CONNECTION", "fixture.invalid",
      ] {
      assert_true(ssh.contains(part), msg=part)
    }
    assert_false(@fs.exists("\{m.root}/near/changes"))
    assert_false(@fs.exists("\{m.root}/far/changes"))
  })
}

///|
async test "the far side's build is kept with the figures and never held to the run's" {
  measuring(far=true, async fn(m) {
    m.start("2.0", there="1.0")
    let take = m.take(1)
    assert_true(
      take
      is {
        "build": { "version": String("2.0"), .. },
        "far_build": { "version": String("1.0"), .. },
        "uncounted": Null,
        ..
      },
      msg=take.stringify(),
    )
    let shown = m.ask(["run", "show"])
    assert_true(
      shown
      is { "run": { "far_build": { "version": String("1.0"), .. }, .. }, .. },
      msg=shown.stringify(),
    )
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

///|
/// Write a previous release into this test's project. Its registration
/// keys come through the binary, as do the take and the comparison.
async fn Measuring::beside(
  self : Measuring,
  median~ : Int32 = 2,
  spread~ : Int32 = 0,
  line~ : Json = { "kind": "local" },
  swapped~ : Bool = false,
) -> Json {
  let store = self.ask(["db", "export"])
  guard store is { "tables": { "devices": Array(rows), .. }, .. } else {
    fail("no registrations")
  }
  let keys : Map[String, String] = Map([])
  for row in rows {
    guard row is { "name": String(name), "figure_key": String(key), .. } else {
      fail("a device without a key")
    }
    keys[name] = key
  }
  let near = keys["private-one"]
  let far = keys.get("private-two").unwrap_or("")
  let figures : Json = {
    "devices": Json(if swapped { far + near } else { near + far }),
    "line": line,
    "values": {
      "lag": {
        "unit": "ms",
        "better": "lower",
        "median": Json(median),
        "count": 3,
        "spread": Json(spread),
        "margin": 9999,
      },
    },
  }
  let release : Json = {
    "kind": "roadtest.release",
    "version": 1,
    "app_version": "1.0",
    "figures": figures,
  }
  let dir = "\{self.root}/roadtest/releases"
  @fs.mkdir(dir, allow_existing=true)
  @fs.write_text(
    "\{dir}/1.0.json",
    release.stringify(),
    create_mode=CreateOrTruncate,
  )
  let answer = self.ask(["measure", "compare"])
  guard answer
    is { "against": String("1.0"), "comparisons": { "lag": lag, .. }, .. } else {
    fail(answer.stringify())
  }
  lag
}

///|
async test "measure compare compares only the same devices, the same kind of line and a like bare line" {
  measuring(far=true, async fn(m) {
    m.start("2.0")
    guard m.take(3) is { "line": Object(line), .. } else {
      fail("no bare line")
    }
    assert_true(
      m.beside(line=Json(line)) is { "comparison": String("worse"), .. },
    )
    let other = m.beside(line=Json(line), swapped=true)
    assert_true(
      other
      is { "comparison": String("not_comparable"), "reason": String(why), .. } &&
      why.contains("devices"),
    )
    let different : Array[(String, Json, String)] = [
      ("kind", "ethernet", "kinds"),
      ("p50_us", 15000, "p50"),
      ("p95_us", 30000, "p95"),
      ("kib_s", 1, "speed"),
      ("elapsed_ms", 60001, "not measured"),
    ]
    for change in different {
      let before = line.copy()
      before[change.0] = change.1
      let answer = m.beside(line=Json(before))
      assert_true(
        answer
        is { "comparison": String("not_comparable"), "reason": String(why), .. } &&
        why.contains(change.2),
        msg=answer.stringify(),
      )
    }
  })
}

///|
async test "otherwise measure compare answers not_comparable, neither better nor worse" {
  measuring(far=true, async fn(m) {
    m.start("2.0")
    m.env["SSH_CONNECTION"] = "no endpoint"
    assert_true(
      m.take(3) is { "line": Null, "line_reason": String(why), .. } &&
      why.contains("SSH"),
    )
    for earlier in [1, 1000] {
      let lag = m.beside(median=earlier, line=Json::null())
      assert_true(
        lag
        is {
          "comparison": String("not_comparable"),
          "under_floor": False,
          "reason": String(why),
          ..
        } &&
        why.contains("bare line"),
        msg=lag.stringify(),
      )
    }
  })
}

///|
async test "measure compare takes the margin from repeated runs, never from a guess" {
  measuring(async fn(m) {
    m.start("2.0")
    m.take(3) |> ignore
    let first = m.beside(spread=5)
    assert_true(
      first
      is {
        "now": 6,
        "before": 2,
        "margin": 5,
        "comparison": String("same"),
        ..
      },
      msg=first.stringify(),
    )
    let second = m.beside(spread=1)
    assert_true(
      second
      is {
        "now": 6,
        "before": 2,
        "margin": 2,
        "comparison": String("worse"),
        ..
      },
      msg=second.stringify(),
    )
  })
}

///|
async test "with too few repeats there is no margin and measure compare says so" {
  measuring(async fn(m) {
    m.start("2.0")
    m.take(1) |> ignore
    let last = m.take(2)
    assert_true(
      last
      is {
        "too_short": True,
        "figures": { "lag": { "margin": Null, "count": 2, .. }, .. },
        ..
      },
    )
    let lag = m.beside()
    assert_true(
      lag
      is {
        "comparison": String("not_comparable"),
        "margin": Null,
        "reason": String(why),
        ..
      } &&
      why.contains("too few repeats for a margin (2 of 3)"),
      msg=lag.stringify(),
    )
  })
}

///|
async test "a project's floor holds whatever the margin in measure compare" {
  measuring(async fn(m) {
    m.start("2.0")
    @fs.write_text("\{m.root}/near/base", "16", create_mode=CreateOrTruncate)
    m.take(1) |> ignore
    assert_true(
      m.beside(median=15) is { "margin": Null, "under_floor": True, .. },
    )
    m.take(3) |> ignore
    let lag = m.beside(median=15, spread=8)
    assert_true(
      lag
      is { "comparison": String("same"), "margin": 8, "under_floor": True, .. },
      msg=lag.stringify(),
    )
  })
}

///|
async test "a figure missing this time is not comparable in the verdict as in measure compare" {
  measuring(async fn(m) {
    m.start("1.0")
    m.take(3) |> ignore
    m.ask(["run", "end"]) |> ignore
    @fs.write_text("\{m.root}/near/no-counter", "")
    m.start("2.0")
    m.take(3) |> ignore
    let comparison = m.ask(["measure", "compare"])
    assert_true(
      comparison
      is {
        "comparisons": {
          "rate": { "comparison": String("not_comparable"), .. },
          ..
        },
        ..
      },
      msg=comparison.stringify(),
    )
    let shown = m.ask(["run", "show"])
    assert_true(
      shown is { "run": { "reasons": Array(reasons), .. }, .. } &&
      reasons
      .iter()
      .any(r => r is { "reason": String("figures_not_comparable"), .. }),
      msg=shown.stringify(),
    )
  })
}

///|
async test "where the tier forbids opening and closing the app, that is why launch is not measured, open or closed" {
  for tier in ["own", "connect"] {
    for running in [true, false] {
      measuring(running~, tier~, async fn(m) {
        m.start("1.0")
        let take = m.take(1)
        assert_true(
          take is { "without": { "launch": String(why), .. }, .. } &&
          why.has_prefix("the tier `\{tier}` does not allow") &&
          why.contains("quitting it first does not help"),
          msg=take.stringify(),
        )
      })
    }
  }
  // On a free Mac quitting it is what helps.
  measuring(async fn(m) {
    m.start("1.0")
    let take = m.take(1)
    assert_true(
      take is { "without": { "launch": String(why), .. }, .. } &&
      why.contains("already open") &&
      why.contains("quit it"),
      msg=take.stringify(),
    )
  })
}

///|
async test "measure never opens a closed app on an own or connect device" {
  for tier in ["own", "connect"] {
    measuring(running=false, tier~, async fn(m) {
      m.start("1.0")
      let take = m.take(1)
      guard take
        is {
          "figures": Object(values),
          "without": { "launch": String(why), .. },
          "windows": [],
          ..
        } else {
        fail(take.stringify())
      }
      assert_true(values.is_empty() && why.contains("tier"))
      // Nothing was measured, whatever the number of repeats: that is said,
      // and why, and not that they were too few.
      assert_true(
        take is { "too_short": False, "reason": String(reason), .. } &&
        reason.has_prefix("nothing was measured: ") &&
        reason.contains("the app is closed"),
        msg=take.stringify(),
      )
      assert_false(@fs.exists("\{m.root}/near/changes"))
      let comparison = m.ask(["measure", "compare"])
      assert_true(
        comparison
        is {
          "comparisons": {
            "lag": {
              "comparison": String("not_comparable"),
              "under_floor": Null,
              "floor": { "at_most": 15, .. },
              ..
            },
            ..
          },
          ..
        },
        msg=comparison.stringify(),
      )
    })
  }
}

///|
async test "measure needs the open run and refuses an unbounded take before reading the app" {
  measuring(async fn(m) {
    m.ask(["measure", "take"], refused="no_run") |> ignore
    m.start("1.0")
    m.ask(["measure", "compare"], refused="not_there") |> ignore
    for pair in [("0", "1"), ("1", "21"), ("10", "5"), ("2147483647", "2")] {
      m.ask(
        ["measure", "take", "--seconds", pair.0, "--repeat", pair.1],
        refused="usage",
      )
      |> ignore
    }
    assert_eq(@fs.read_text("\{m.root}/near/tick"), "0")
    assert_eq(@fs.read_text("\{m.root}/near/count"), "0")
  })
}

///|
async test "measure opens only the installed app and never closes a replacement at the same path" {
  measuring(running=false, async fn(m) {
    m.start("1.0")
    let home = "\{m.root}/near"
    let file = "\{home}/Applications/Fixture.app/Contents/Info.plist"
    let take = ["measure", "take", "--seconds", "1", "--repeat", "1"]
    @fs.write_text(file, "invalid.other\n", create_mode=CreateOrTruncate)
    let refused = m.ask(take, refused="failed")
    assert_true(refused.stringify().contains("not the project's app"))
    assert_false(@fs.exists("\{home}/changes"))
    @fs.write_text(file, "invalid.fixture\n", create_mode=CreateOrTruncate)
    @fs.write_text("\{home}/replaced", "")
    let left = m.ask(take, refused="undo_open")
    assert_true(left.stringify().contains("not the project's app"))
    assert_eq(@fs.read_text("\{home}/changes"), "open\n")
    @fs.write_text(file, "invalid.fixture\n", create_mode=CreateOrTruncate)
    m.ask(["undo", "all", "--device", "private-one"]) |> ignore
    assert_eq(@fs.read_text("\{home}/changes"), "open\nclose\n")
  })
}
