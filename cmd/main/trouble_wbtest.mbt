///|
/// A Mac of a test's own: a home in a scratch directory, a small app built
/// and signed for it, and a stand-in for every program that would change
/// the real one.
priv struct Bench {
  root : String
  env : Map[String, String]
}

///|
/// The programs `tests/standins/mac` stands in for. One left out would be
/// the real one.
let stood_in : Array[String] = [
  "networksetup", "ifconfig", "sudo", "pmset", "sysctl", "sysadminctl", "ioreg",
  "osascript", "caffeinate", "cua-driver", "macpermit", "open", "defaults", "launchctl",
  "nc", "dseditgroup",
]

///|
/// The Mac the stand-ins start from.
let a_mac : String =
  #|{"log":[],"wifi":{"en0":1},"services":[{"name":"Wi-Fi","port":"Wi-Fi","dev":"en0","on":1,"ip":"192.0.2.2"},{"name":"Office VPN","port":"com.example.vpn","dev":"","on":1}],"password":"open sesame","admin":1,"wakes":[],"slept":0,"asks":1,"locked":0,"jobs":{},"sharing":1,"input":"com.example.abc","inputs":["com.example.abc","com.example.pinyin"],"permits":{"accessibility":"on","screen_recording":"on"}}

///|
/// The app: it writes to its data as it opens, as for a new user, and stays.
let an_app : String =
  #|#include <stdio.h>
  #|#include <stdlib.h>
  #|#include <unistd.h>
  #|#include <sys/stat.h>
  #|int main(void) {
  #|  char at[4096];
  #|  snprintf(at, sizeof at, "%s/Library/Application Support/Example", getenv("HOME"));
  #|  mkdir(at, 0755);
  #|  snprintf(at, sizeof at, "%s/Library/Application Support/Example/opened", getenv("HOME"));
  #|  fclose(fopen(at, "a"));
  #|  for (;;) pause();
  #|}

///|
/// Makes the bench in `$1`: the app 1.0 installed and 2.0 in `new/`, data in
/// two directories and a defaults domain, the project, and the stand-ins.
let bench_script : String =
  #|set -eu
  #|cd "$1"
  #|mkdir -p tmp home/Library/Preferences home/Library/Caches home/Applications new project/roadtest scratch
  #|/usr/bin/cc -x c -o example app.c
  #|app() {
  #|  mkdir -p "$1/Contents/MacOS" "$1/Contents/Resources"
  #|  cp example "$1/Contents/MacOS/example"
  #|  echo "$2" > "$1/Contents/Resources/what is new.txt"
  #|  ln -s "what is new.txt" "$1/Contents/Resources/link"
  #|  printf '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>example</string><key>CFBundleIdentifier</key><string>%s</string><key>CFBundleShortVersionString</key><string>%s</string><key>CFBundleVersion</key><string>7</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' "$3" "$2" > "$1/Contents/Info.plist"
  #|  /usr/bin/codesign -s - "$1" 2>/dev/null
  #|}
  #|app home/Applications/Example.app 1.0 com.example.app
  #|app new/Example.app 2.0 com.example.app
  #|app other/Example.app 2.0 com.example.other
  #|data="home/Library/Application Support/Example"
  #|mkdir -p "$data/deep" home/.example
  #|echo mine > "$data/deep/notes"; ln -s deep/notes "$data/link"; chmod 600 "$data/deep/notes"
  #|echo set > home/.example/config

///|
/// The project of the bench's app.
let bench_project : String =
  #|{"kind":"roadtest.app","version":1,"name":"Example","platform":"mac","bundle_id":"com.example.app","installed":"~/Applications/Example.app","data":["~/Library/Application Support/Example","~/.example","~/Library/Caches/com.example.app"],"defaults":["com.example.app"]}

///|
/// What of the home a person would miss: every file with its mode and
/// contents, `roadtest`'s own and the caches of `defaults` apart, and the
/// app's defaults.
let home_script : String =
  #|/usr/bin/perl -MFile::Find -MDigest::SHA -e '
  #|  chdir $ENV{HOME} or die;
  #|  my @all; find({ no_chdir => 1, wanted => sub {
  #|    if ($_ eq "./.local" || $_ eq "./Library/Preferences") { $File::Find::prune = 1; return }
  #|    push @all, $_ } }, ".");
  #|  for (sort @all) {
  #|    my @s = lstat or die "$_: $!";
  #|    printf "%s %o %s\n", $_, $s[2], -l _ ? readlink : -f _ ? Digest::SHA->new(256)->addfile($_, "b")->hexdigest : "" }'
  #|defaults export com.example.app -

///|
/// `body` on a bench of its own, `spare` its registered device.
async fn with_bench(
  body : async (Bench) -> Unit,
  tier~ : String = "free",
) -> Unit {
  with_fixture("trouble", async fn(root) {
    @fs.write_text("\{root}/app.c", an_app, create_mode=CreateNew)
    let made = @process.run(
      "/bin/sh",
      ["-c", bench_script, "sh", root],
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq((made.exit_code, made.stderr_text()), (0, ""))
    let mac = @fs.realpath("tests/standins/mac")
    for name in stood_in {
      @fs.symlink(target=mac, "\{root}/bin/\{name}")
      guard @fs.can_execute("\{root}/bin/\{name}") else {
        fail("the real `\{name}` would run")
      }
    }
    @fs.write_text("\{root}/mac.json", a_mac, create_mode=CreateNew)
    @fs.write_text(
      "\{root}/project/roadtest/app.json",
      bench_project,
      create_mode=CreateNew,
    )
    let bench : Bench = {
      root,
      env: {
        "PATH": "\{root}/bin:/usr/bin:/bin",
        "HOME": "\{root}/home",
        "TMPDIR": "\{root}/tmp",
        "TIDE_CLI_SCRATCH": "\{root}/scratch",
        "ROADTEST_MAC": "\{root}/mac.json",
        "ROADTEST_DB": "\{root}/store.db",
      },
    }
    defer @async.protect_from_cancel(() => bench.end())
    bench.sh(
      "bin/defaults write com.example.app Name -string Mine; bin/defaults write com.example.app Count -integer 3",
    )
    |> ignore
    bench.did([
      "device",
      "add",
      "spare",
      "--platform",
      "mac",
      "--tier",
      tier,
      "--reach",
      "local",
      "--password-command",
      "cat \{root}/password",
    ])
    |> ignore
    @fs.write_text("\{root}/password", "open sesame\n", create_mode=CreateNew)
    body(bench)
  })
}

///|
/// Runs a shell line in the bench's environment.
async fn Bench::sh(self : Bench, line : String) -> String {
  @process.run(
    "/bin/sh",
    ["-c", line],
    extra_env=self.env,
    cwd=self.root,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  ).stdout_text()
}

///|
/// Ends every app the bench's stand-in opened, and waits for what a command
/// cut off left at work, which would write into a directory being removed.
async fn Bench::end(self : Bench) -> Unit {
  self.sh(
    (
      $|/usr/bin/pkill -KILL -f '^\{self.root}/home/Applications/'
      $|for i in $(seq 100); do
      $|  /usr/sbin/lsof -w -a -d cwd -u "$(id -u)" -Fn | grep -q '^n\{self.root}/project' || break
      $|  sleep 0.1
      $|done
    ),
  )
  |> ignore
}

///|
/// What the binary answers `args` on the bench: its exit code and JSON,
/// `null` when it was cut off.
async fn Bench::tell(
  self : Bench,
  args : Array[String],
  more~ : Map[String, String] = Map([]),
) -> (Int32, Json) {
  let env = self.env.copy()
  for key, value in more {
    env[key] = value
  }
  let (code, out, _) = run(args, env~, cwd="\{self.root}/project")
  let json = @json.parse(out) catch { _ => Json::null() }
  if json is Object(_) {
    let answer : @core.Answer = @json.from_json(json)
    assert_eq(ToJson::to_json(answer), json)
  }
  (code, json)
}

///|
/// The JSON of `args`, which must be done.
async fn Bench::did(self : Bench, args : Array[String]) -> Json {
  let (code, json) = self.tell(args)
  guard code == 0 else {
    fail("\{args.join(" ")} exited \{code}: \{json.stringify()}")
  }
  json
}

///|
/// The code and the fix `args` are refused with.
async fn Bench::refused(self : Bench, args : Array[String]) -> (String, String) {
  let (code, json) = self.tell(args)
  guard code != 0 && json is { "faults": [{ "fix": String(fix), .. }, ..], .. } else {
    fail("\{args.join(" ")} was not refused: \{json.stringify()}")
  }
  (code_of(json), fix)
}

///|
/// The home as [home_script] tells it.
async fn Bench::home(self : Bench) -> String {
  self.sh(home_script)
}

///|
/// The stand-ins' Mac now.
async fn Bench::mac(self : Bench) -> Json {
  @json.parse(@fs.read_text("\{self.root}/mac.json"))
}

///|
/// Changes the stand-ins' Mac: `line` is Perl on `$s`.
async fn Bench::set_mac(self : Bench, line : String) -> Unit {
  self.sh(
    "/usr/bin/perl -MJSON::PP -0777 -i -pe 'my $s = decode_json($_); \{line}; $_ = encode_json($s)' mac.json",
  )
  |> ignore
}

///|
/// The version `app version` reads.
async fn Bench::version(self : Bench) -> String {
  match self.did(["app", "version", "--device", "spare"]) {
    { "app": { "version": String(version), .. }, .. } => version
    { "app": { "installed": False, .. }, .. } => "none"
    json => json.stringify()
  }
}

///|
/// Does every open undo and answers how many are left.
async fn Bench::undo(self : Bench) -> Int32 {
  match self.did(["undo", "all"]) {
    { "left": Array(left), .. } => {
      if !left.is_empty() {
        println(Json(left).stringify())
      }
      left.length()
    }
    json => fail(json.stringify())
  }
}

///|
let aside : Array[String] = ["state", "aside", "--device", "spare"]

///|
let restore : Array[String] = ["state", "restore", "--device", "spare"]

///|
async test "the data goes aside and comes back as it was, what a new user's walk made kept beside and never mixed in" {
  with_bench(async fn(bench) {
    let before = bench.home()
    // Asked what it would do, it does nothing.
    let dry = bench.did([..aside, "--dry-run"])
    assert_true(
      dry is { "would": { "changed": True, "undo": [_], .. }, .. },
      msg=dry.stringify(),
    )
    assert_eq(bench.home(), before)
    let answer = bench.did(aside)
    assert_true(
      answer
      is {
        "changed": True,
        "state": { "aside": True, "walks": [], .. },
        "undo": [String("roadtest state restore --device spare")],
        ..
      },
      msg=answer.stringify(),
    )
    let now = bench.home()
    assert_false(now.contains("notes"), msg=now)
    assert_false(now.contains(".example"), msg=now)
    assert_false(now.contains("Mine"), msg=now)
    // Aside already, it changes nothing.
    assert_true(bench.did(aside) is { "changed": False, .. })
    // A new user's walk: the app opened, and a setting of theirs.
    bench.sh(
      "bin/open -g \"$PWD/home/Applications/Example.app\"; bin/defaults write com.example.app Name -string New; mkdir -p home/Library/Caches/com.example.app; sleep 0.5",
    )
    |> ignore
    assert_true(
      bench.did(["state", "status", "--device", "spare"])
      is { "state": { "aside": True, "since": String(_), .. }, .. },
    )
    let answer = bench.did(restore)
    guard answer
      is {
        "changed": True,
        "undo": Null,
        "state": { "aside": False, "walks": [String(walk)], .. },
        ..
      } else {
      fail(answer.stringify())
    }
    assert_eq(bench.home(), before)
    assert_true(@fs.exists("\{walk}/0-Example/opened"))
    assert_true(@fs.exists("\{walk}/2-com.example.app"))
    assert_true(@fs.read_text("\{walk}/com.example.app.plist").contains("New"))
    // The copy is gone once the data is back, and a second time does nothing.
    assert_eq(bench.sh("ls home/.local/share/roadtest/kept"), "")
    assert_true(bench.did(restore) is { "changed": False, .. })
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "what is replaced or deleted is copied first, and the copy is verified" {
  with_bench(async fn(bench) {
    let before = bench.home()
    // A `ditto` that says it went well and lost a byte.
    bench.sh(
      "printf '#!/bin/sh\\n/usr/bin/ditto \"$@\" || exit $?\\nfor to; do :; done\\nchmod -R u+w \"$to\"\\nfind \"$to\" -type f -name notes -o -type f -name \"what is new.txt\" | while read -r f; do echo x >> \"$f\"; done\\n' > bin/ditto; chmod +x bin/ditto",
    )
    |> ignore
    for args in [aside, ["app", "remove", "--device", "spare"]] {
      let (code, json) = bench.tell(args)
      assert_eq((code, code_of(json)), (7, "failed"))
      assert_true(
        json.stringify().contains("is not the same as it"),
        msg=json.stringify(),
      )
      assert_eq(bench.home(), before)
    }
    @fs.remove("\{bench.root}/bin/ditto")
    // The copy is whole before the original leaves its place.
    bench.did(["app", "remove", "--device", "spare"]) |> ignore
    assert_eq(bench.version(), "none")
    assert_eq(
      bench.sh(
        "for v in copy original; do cat home/.local/share/roadtest/kept/*/$v/0/Contents/Resources/link; done",
      ),
      "1.0\n1.0\n",
    )
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
  })
}

///|
async test "the app is installed from a .app, a .zip and a .dmg, an older version too, and the one that was there comes back" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.sh(
      "/usr/bin/ditto -c -k --keepParent new/Example.app new.zip; /usr/bin/hdiutil create -quiet -fs HFS+ -srcfolder new new.dmg; /usr/bin/ditto home/Applications/Example.app old/Example.app",
    )
    |> ignore
    assert_true(
      bench.did([..bench.install(from="new.zip"), "--dry-run"])
      is {
        "would": {
          "changed": True,
          "app": { "version": String("2.0"), .. },
          ..
        },
        ..
      },
    )
    assert_eq(bench.home(), before)
    let answer = bench.did(bench.install(from="new.zip"))
    assert_true(
      answer
      is {
        "changed": True,
        "before": String("1.0"),
        "app": { "version": String("2.0"), "signature": String("whole"), .. },
        "undo": [String("roadtest undo one 1")],
        ..
      },
      msg=answer.stringify(),
    )
    assert_true(bench.did(bench.install()) is { "changed": False, .. })
    // An older one, and the new one again, from its disk image.
    bench.did(bench.install(from="old/Example.app")) |> ignore
    assert_eq(bench.version(), "1.0")
    bench.did(bench.install(from="new.dmg")) |> ignore
    assert_eq(bench.version(), "2.0")
    assert_eq(bench.undo(), 0)
    assert_eq(bench.home(), before)
    assert_eq(
      bench.sh("ls scratch home/.local/share/roadtest/kept"),
      "home/.local/share/roadtest/kept:\n\nscratch:\n",
    )
  })
}

///|
async test "a package that is not the project's app by its identifier or signature is refused, the device untouched" {
  with_bench(async fn(bench) {
    let before = bench.home()
    bench.sh(
      "/usr/bin/ditto new/Example.app broken/Example.app; echo more >> 'broken/Example.app/Contents/Resources/what is new.txt'; mkdir empty; echo x > notes.txt",
    )
    |> ignore
    for
      path in [
        "other/Example.app", "broken/Example.app", "empty", "notes.txt", "none.zip",
      ] {
      let (code, _) = bench.refused(bench.install(from=path))
      assert_eq((path, code), (path, "bad_package"))
    }
    // The team is judged where the project names one.
    bench.project_file(
      bench_project.replace(
        old="\"installed\"",
        new="\"team\":\"ABCDE12345\",\"installed\"",
      ),
    )
    let (code, _) = bench.refused(bench.install())
    assert_eq(code, "bad_package")
    assert_eq(bench.home(), before)
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    assert_false(@fs.exists("\{bench.root}/home/.local"))
  })
}

///|
async test "an app that is a part of macOS is read, and neither installed nor removed" {
  with_bench(async fn(bench) {
    bench.project_file(
      bench_project.replace(old="~/Applications/", new="/System/Applications/"),
    )
    // Only the device sees the system path as the bench's installed copy.
    @fs.write_text(
      "\{bench.root}/SystemApp.pm",
      (
        #|for (@ARGV) { $_ = "$ENV{HOME}/Applications/Example.app" if $_ eq "/System/Applications/Example.app" }
        #|1;
      ),
    )
    bench.env["PERL5LIB"] = bench.root
    bench.env["PERL5OPT"] = "-MSystemApp"
    assert_eq(bench.version(), "1.0")
    for args in [["app", "remove", "--device", "spare"], bench.install()] {
      let (code, fix) = bench.refused(args)
      assert_eq(code, "failed")
      assert_true(fix.contains("does_not_apply"), msg=fix)
    }
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "on its person's own Mac their yes is asked for each time, and covers one call" {
  with_bench(tier="own", async fn(bench) {
    let before = bench.home()
    let kill = ["disturb", "kill", "--device", "spare"]
    let remove = ["app", "remove", "--device", "spare"]
    for args in [aside, remove, kill] {
      let (code, fix) = bench.refused(args)
      assert_eq(code, "tier_forbids")
      assert_true(fix.contains("ask the person"), msg=fix)
    }
    bench.did([..aside, "--agreed"]) |> ignore
    // What was moved is owed back, and needs no yes; the next call does.
    bench.did(restore) |> ignore
    assert_eq(bench.refused(aside).0, "tier_forbids")
    bench.did([..remove, "--agreed"]) |> ignore
    assert_eq(bench.undo(), 0)
    for
      condition in [
        "network-off", "lock", "sleep", "input-method", "permission-off",
      ] {
      let (code, _) = bench.refused([
        "disturb", condition, "--device", "spare", "--agreed",
      ])
      assert_eq((condition, code), (condition, "tier_forbids"))
    }
    assert_eq(bench.home(), before)
  })
}

///|
async test "on its person's own Mac a dry run without their yes answers what would be done and what to ask them, and changes nothing" {
  with_bench(tier="own", async fn(bench) {
    bench.start_app()
    let before = bench.home()
    let kill = ["disturb", "kill", "--device", "spare"]
    for args in [aside, ["app", "remove", "--device", "spare"], kill] {
      let dry = bench.did([..args, "--dry-run"])
      guard dry
        is {
          "written": False,
          "would": { "changed": True, .. },
          "needs_yes": String(asks),
          ..
        } else {
        fail(dry.stringify())
      }
      assert_true(asks.contains("ask the person"), msg=asks)
      assert_true(asks.contains("--agreed"), msg=asks)
      // The dry run lent no yes to the command itself.
      assert_eq(bench.refused(args).0, "tier_forbids")
      let agreed = bench.did([..args, "--dry-run", "--agreed"])
      assert_true(agreed is { "needs_yes": Null, .. }, msg=agreed.stringify())
    }
    for condition in ["network-off", "lock", "sleep", "input-method"] {
      let (code, _) = bench.refused([
        "disturb", condition, "--device", "spare", "--dry-run",
      ])
      assert_eq((condition, code), (condition, "tier_forbids"))
    }
    assert_eq(bench.home(), before)
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "a killed app is opened again, and one that was open is closed before its data moves" {
  with_bench(async fn(bench) {
    let kill = ["disturb", "kill", "--device", "spare"]
    assert_eq(bench.refused(kill).0, "failed")
    let open = "bin/open -g \"$PWD/home/Applications/Example.app\"; sleep 0.5"
    let running = "/usr/bin/pgrep -f '^\{bench.root}/home/Applications/' | wc -l | tr -d ' \\n'"
    bench.sh(open) |> ignore
    assert_true(
      bench.did([..kill, "--dry-run"])
      is { "would": { "changed": True, .. }, .. },
    )
    assert_eq(bench.sh(running), "1")
    let answer = bench.did(kill)
    assert_true(
      answer is { "changed": True, "undo": [_], .. },
      msg=answer.stringify(),
    )
    assert_eq(bench.sh(running), "0")
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh(running), "1")
    // For a time, it is back when the command ends.
    assert_true(
      bench.did([..kill, "--seconds", "1"])
      is { "undo": [], "disturbance": { "seconds": Number(1, ..), .. }, .. },
    )
    assert_eq(bench.sh(running), "1")
    bench.did(aside) |> ignore
    assert_eq(bench.sh(running), "0")
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh(running), "1")
  })
}

///|
async test "a change that cuts the way to the device carries its own return on it, set before the cut" {
  with_bench(async fn(bench) {
    // Another Mac: SSH to it is down while its network is off.
    @fs.write_text(
      "\{bench.root}/ssh.json",
      "{\"home\":\"\{bench.root}/home\",\"shell\":\"/bin/zsh\",\"down\":false,\"log\":[]}",
      create_mode=CreateNew,
    )
    bench.env["ROADTEST_SSH"] = "\{bench.root}/ssh.json"
    bench.did([
      "device", "add", "far", "--platform", "mac", "--tier", "free", "--reach", "ssh",
      "--address", "user@far.example",
    ])
    |> ignore
    let cut = ["disturb", "network-off", "--device", "far", "--seconds", "5"]
    assert_true(
      bench.did([..cut, "--dry-run"])
      is { "would": { "changed": True, .. }, .. },
    )
    assert_true(bench.mac() is { "wifi": { "en0": Number(1, ..), .. }, .. })
    // Its command killed once the network is off, nobody is left to call it back.
    @async.with_task_group(group => {
      group.spawn_bg(allow_failure=true, () => bench.tell(cut) |> ignore)
      bench.sh(
        "for i in $(seq 200); do grep -q '\"en0\":0' mac.json && break; sleep 0.05; done; /usr/bin/pkill -KILL -f '^\{binary.wait()} --json disturb network-off --device far'",
      )
      |> ignore
    })
    assert_true(bench.mac() is { "wifi": { "en0": Number(0, ..), .. }, .. })
    let (_, left) = bench.tell(["undo", "all", "--device", "far"])
    guard left is { "left": [{ "problem": String(problem), .. }], .. } else {
      fail(left.stringify())
    }
    assert_true(problem.contains("cannot be reached"), msg=problem)
    bench.sh(
      "for i in $(seq 200); do grep -q '\"en0\":1' mac.json && break; sleep 0.05; done",
    )
    |> ignore
    assert_true(bench.mac() is { "wifi": { "en0": Number(1, ..), .. }, .. })
    assert_eq(bench.undo(), 0)
    // Left alone, the command waits for the return and closes its undo.
    let answer = bench.did(cut)
    assert_true(
      answer is { "changed": True, "undo": [], .. },
      msg=answer.stringify(),
    )
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    // The cut came after the return was at work, and once each time.
    guard bench.mac() is { "log": Array(log), .. } else { fail("no log") }
    assert_eq(
      log
      .filter(call => call is [_, String("-setairportpower"), ..])
      .map(call => {
        match call {
          [.., String(to)] => to
          _ => ""
        }
      }),
      ["off", "on", "off", "on"],
    )
  })
}

///|
async test "a wired network is cut by an administrator's password alone, which is in no argument, answer or file" {
  with_bench(async fn(bench) {
    bench.set_mac(
      "push @{$s->{services}}, {name=>\"Office LAN\",port=>\"Ethernet\",dev=>\"en7\",on=>1,ip=>\"192.0.2.3\"}; $s->{admin} = 0",
    )
    let cut = ["disturb", "network-off", "--device", "spare", "--seconds", "5"]
    let (code, fix) = bench.refused(cut)
    assert_eq(code, "no_password")
    assert_true(fix.contains("administrator"), msg=fix)
    assert_true(bench.mac() is { "wifi": { "en0": Number(1, ..), .. }, .. })
    bench.set_mac("$s->{admin} = 1")
    bench.did(cut) |> ignore
    guard bench.mac() is { "services": Array(services), "log": log, .. } else {
      fail("no services")
    }
    assert_true(
      services.iter().all(service => service is { "on": Number(1, ..), .. }),
    )
    assert_true(log.stringify().contains("-setnetworkserviceenabled"))
    assert_false(log.stringify().contains("sesame"))
    assert_eq(bench.sh("grep -rl sesame home store.db* tmp scratch"), "")
  })
}

///|
async test "a screen is locked only where it can be unlocked with nobody there, and is unlocked again" {
  with_bench(async fn(bench) {
    let lock = ["disturb", "lock", "--device", "spare"]
    bench.set_mac("$s->{sharing} = 0")
    let (code, fix) = bench.refused(lock)
    assert_eq(code, "no_password")
    assert_true(fix.contains("Screen Sharing"), msg=fix)
    assert_true(bench.mac() is { "locked": Number(0, ..), .. })
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    bench.set_mac("$s->{sharing} = 1")
    bench.did([..lock, "--dry-run"]) |> ignore
    assert_true(bench.mac() is { "locked": Number(0, ..), .. })
    bench.did(lock) |> ignore
    assert_true(bench.mac() is { "locked": Number(1, ..), .. })
    assert_true(bench.did(lock) is { "changed": False, .. })
    assert_eq(bench.undo(), 0)
    assert_true(bench.mac() is { "locked": Number(0, ..), .. })
    // The driver would refuse to type for want of its log: seen beforehand.
    bench.set_mac("$s->{no_log} = 1")
    let (code, json) = bench.tell(lock)
    assert_eq((code, code_of(json)), (14, "no_password"))
    assert_true(json.stringify().contains("approval log"), msg=json.stringify())
    assert_true(
      bench.mac() is { "locked": Number(0, ..), "jobs": Object(jobs), .. } &&
      jobs.is_empty(),
    )
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    assert_false(bench.mac() is { "typed_unlocked": _, .. })
  })
}

///|
async test "over SSH a screen is locked by a job of its own session, gone after; a refusal says the number macOS answered" {
  with_bench(async fn(bench) {
    let lock = ["disturb", "lock", "--device", "spare"]
    let left = "ls home/.local/share/roadtest/kept/*/ | grep -v '^$'"
    bench.did(lock) |> ignore
    let mac = bench.mac()
    guard mac is { "log": Array(log), "jobs": Object(jobs), .. } else {
      fail(mac.stringify())
    }
    assert_true(mac is { "locked": Number(1, ..), .. })
    assert_true(jobs.is_empty(), msg=mac.stringify())
    // The change's id is the job's label.
    guard log.iter().find_first(it => it is [_, String("bootstrap"), ..])
      is Some([_, _, String(domain), String(_)]) else {
      fail(mac.stringify())
    }
    assert_true(domain.has_prefix("gui/"), msg=domain)
    assert_true(
      log
      .iter()
      .any(it => {
        it is [_, String("bootout"), String(label)] &&
        label.has_prefix("\{domain}/roadtest-")
      }),
      msg=mac.stringify(),
    )
    assert_eq(bench.sh(left), "")
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh("ls home/.local/share/roadtest/kept"), "")
    bench.set_mac("$s->{lock_answer} = 5")
    let (code, json) = bench.tell(lock)
    assert_eq((code, code_of(json)), (7, "failed"))
    assert_true(json.stringify().contains("answered 5"), msg=json.stringify())
    assert_true(
      bench.mac() is { "jobs": Object(jobs), "locked": Number(0, ..), .. } &&
      jobs.is_empty(),
    )
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    assert_eq(bench.sh("ls home/.local/share/roadtest/kept"), "")
  })
}

///|
async test "a dry run of a lock or a sleep says what is missing, with no password asked for and nothing typed" {
  with_bench(async fn(bench) {
    // Asked for, the password would be refused: there is none now.
    @fs.write_text("\{bench.root}/password", "", create_mode=CreateOrTruncate)
    for condition in ["lock", "sleep"] {
      let dry = ["disturb", condition, "--device", "spare", "--dry-run"]
      bench.did(dry) |> ignore
      for
        entry in [
          ("no_driver", "1", "0", "cua-driver"),
          ("sharing", "0", "1", "Screen Sharing"),
        ] {
        let (key, missing, there, word) = entry
        bench.set_mac("$s->{\{key}} = \{missing}")
        let (code, json) = bench.tell(dry)
        assert_eq((key, code, code_of(json)), (key, 14, "no_password"))
        assert_true(json.stringify().contains(word), msg=json.stringify())
        bench.set_mac("$s->{\{key}} = \{there}")
      }
    }
    // Sleep is an administrator's; one that asks for nothing after needs no unlock.
    let sleep = ["disturb", "sleep", "--device", "spare", "--dry-run"]
    bench.set_mac("$s->{admin} = 0")
    let (code, fix) = bench.refused(sleep)
    assert_eq(code, "no_password")
    assert_true(fix.contains("administrator"), msg=fix)
    bench.set_mac("$s->{admin} = 1; $s->{asks} = 0; $s->{no_driver} = 1")
    bench.did(sleep) |> ignore
    let mac = bench.mac()
    assert_true(mac is { "locked": Number(0, ..), "slept": Number(0, ..), .. })
    assert_false(mac.stringify().contains("\"vnc\""))
    assert_false(mac.stringify().contains("\"sudo\""))
    assert_false(@fs.exists("\{bench.root}/home/.local"))
    // Without a password command there is nothing to unlock it with.
    bench.did([
      "device", "add", "bare", "--platform", "mac", "--tier", "free", "--reach",
      "local",
    ])
    |> ignore
    for condition in ["lock", "sleep"] {
      let (code, fix) = bench.refused([
        "disturb", condition, "--device", "bare", "--dry-run",
      ])
      assert_eq((condition, code), (condition, "no_password"))
      assert_true(fix.contains("--password-command"), msg=fix)
    }
  })
}

///|
async test "a password a program takes from its environment alone is there for that one call, and nowhere else" {
  with_bench(async fn(bench) {
    bench.did(["disturb", "lock", "--device", "spare", "--seconds", "1"])
    |> ignore
    let mac = bench.mac()
    // It unlocked the screen, so the one program had it.
    assert_true(mac is { "locked": Number(0, ..), "log": _, .. })
    assert_false(mac is { "leaked": _, .. }, msg=mac.stringify())
    guard mac is { "log": log, .. } else { fail("no log") }
    assert_true(log.stringify().contains("\"type-env\",\"CUA_VNC_PASSWORD\""))
    // The log it typed under is gone, and nothing was typed at an open screen.
    assert_false(mac is { "typed_unlocked": _, .. }, msg=mac.stringify())
    assert_eq(
      bench.sh("ls home/.local/share/roadtest/kept tmp; ls home/.cache"),
      "home/.local/share/roadtest/kept:\n\ntmp:\n",
    )
    assert_false(log.stringify().contains("sesame"))
    assert_eq(bench.sh("grep -rl sesame home store.db* tmp scratch"), "")
  })
}

///|
async test "a device sleeps once the time it wakes at is set, and is unlocked after" {
  with_bench(async fn(bench) {
    let sleep = ["disturb", "sleep", "--device", "spare"]
    assert_eq(bench.refused([..sleep, "--seconds", "3"]).0, "usage")
    bench.did([..sleep, "--dry-run"]) |> ignore
    assert_true(bench.mac() is { "slept": Number(0, ..), .. })
    let answer = bench.did(sleep)
    assert_true(
      answer is { "changed": True, "undo": [], .. },
      msg=answer.stringify(),
    )
    let mac = bench.mac()
    assert_true(
      mac is { "slept": Number(slept, ..), "locked": Number(0, ..), .. } &&
      slept > 0,
      msg=mac.stringify(),
    )
    // The stand-in marks a sleep with no time to wake at.
    assert_false(mac.stringify().contains("\"lost\""))
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
  })
}

///|
async test "another input method is taken and the person's own comes back; with one alone the fix says what to add" {
  with_bench(async fn(bench) {
    let other = ["disturb", "input-method", "--device", "spare"]
    bench.did(other) |> ignore
    assert_true(bench.mac() is { "input": String("com.example.pinyin"), .. })
    assert_eq(bench.undo(), 0)
    assert_true(bench.mac() is { "input": String("com.example.abc"), .. })
    bench.set_mac("$s->{inputs} = [\"com.example.abc\"]")
    let (code, fix) = bench.refused(other)
    assert_eq(code, "failed")
    assert_true(fix.contains("Input Sources"), msg=fix)
  })
}

///|
async test "a permission is switched off by macpermit and on again; what it cannot put back is not switched off" {
  with_bench(async fn(bench) {
    let off = ["disturb", "permission-off", "--device", "spare"]
    bench.did([..off, "--permission", "screen-recording"]) |> ignore
    assert_true(
      bench.mac()
      is {
        "permits": {
          "accessibility": String("on"),
          "screen_recording": String("off"),
          ..
        },
        ..
      },
    )
    assert_eq(bench.undo(), 0)
    bench.did(off) |> ignore
    assert_true(
      bench.mac()
      is {
        "permits": {
          "accessibility": String("absent"),
          "screen_recording": String("off"),
          ..
        },
        ..
      },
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
    // It stopped short: nothing is claimed, and a person is told what to do.
    bench.set_mac("$s->{stuck} = \"the page asks a question\"")
    let (code, fix) = bench.refused(off)
    assert_eq(code, "failed")
    assert_true(fix.contains("Privacy & Security"), msg=fix)
    assert_true(bench.did(["undo", "list"]) is { "undos": [], .. })
    bench.set_mac(
      "delete $s->{stuck}; $s->{permits}{accessibility} = \"limited\"",
    )
    assert_eq(bench.refused(off).0, "failed")
  })
}
