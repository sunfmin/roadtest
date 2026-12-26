///|
/// The points a command is cut at, of `part` in 2: every one there is, two
/// halves beside each other.
///
/// `args` is run on a bench that `ready` made, and killed at its next point
/// by `tests/cut/Cut.pm`, with what runs on the device or, `only`, without;
/// then `undo all` has to put the Mac back as `before` says, whatever was
/// done of it. The last point is the one past the end: nothing is cut there.
async fn every_point(
  args : (Bench) -> Array[String],
  ready~ : async (Bench) -> Unit,
  only~ : Bool = false,
) -> Int32 {
  let half = async fn(part : Int32) {
    let cuts = Ref(0)
    with_bench(async fn(bench) {
      let before = (bench.home(), told_of(bench.mac()))
      let mut at = part + 1
      while true {
        ready(bench)
        let count = "\{bench.root}/count"
        @fs.write_text(count, "", create_mode=CreateOrTruncate)
        let more = {
          "PERL5OPT": "-MCut",
          "PERL5LIB": @fs.realpath("tests/cut"),
          "CUT": count,
          "CUT_AT": at.to_string(),
        }
        if only {
          more["CUT_ONLY"] = "1"
        }
        let (code, json) = bench.tell(args(bench), more~)
        let past = @fs.read_text(count).length() < at
        // A cut one answers nothing; one not cut ends well.
        assert_eq((at, past, json is Null), (at, code == 0, !past))
        let left = bench.did(["undo", "all"])
        assert_true(
          left is { "left": [], .. },
          msg="cut at \{at}: \{left.stringify()}",
        )
        let now = (bench.home(), told_of(bench.mac()))
        assert_eq((at, now), (at, before))
        assert_eq(
          bench.sh(
            "ls home/.local/share/roadtest/kept home/.local/share/roadtest/aside 2>/dev/null | grep roadtest-",
          ),
          "",
        )
        if past {
          break
        }
        cuts.val += 1
        at += 2
      }
    })
    cuts.val
  }
  let cuts = @async.all([() => half(0), () => half(1)])
  cuts[0] + cuts[1]
}

///|
/// What a disturbance changes of the stand-ins' Mac.
fn told_of(mac : Json) -> String {
  guard mac is Object(mac) else { return "" }
  ["wifi", "locked", "input", "permits", "wakes"]
  .map(key => mac.get(key).unwrap_or(Json::null()).stringify())
  .join(" ")
}

///|
async test "cut off at any point, putting data aside is undone whole" {
  let cuts = every_point(_ => aside, ready=_ => ())
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off at any point, putting data back is finished whole" {
  let cuts = every_point(_ => restore, ready=async fn(bench) {
    bench.did(aside) |> ignore
    bench.sh(
      "mkdir -p 'home/Library/Application Support/Example'; echo new > 'home/Library/Application Support/Example/walk'; bin/defaults write com.example.app Name -string New",
    )
    |> ignore
  })
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off at any point, an install is undone whole" {
  let cuts = every_point(
    bench => {
      ["app", "install", "\{bench.root}/new/Example.app", "--device", "spare"]
    },
    ready=_ => (),
  )
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off while its program on the device goes on, a change is still undone whole" {
  let cuts = every_point(_ => aside, ready=_ => (), only=true)
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off at any point, a lock, an input method and a permission are put back" {
  for entry in [("lock", 5), ("input-method", 5), ("permission-off", 5)] {
    let cuts = every_point(_ => ["disturb", entry.0, "--device", "spare"], ready=_ => {
      ()
    })
    assert_true(cuts > entry.1, msg="\{entry.0}: \{cuts} points")
  }
}
