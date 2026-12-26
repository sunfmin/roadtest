///|
/// How many points a command was cut at: every one there is, shared out
/// among `lanes`, each on a bench of its own: about ten to a lane, so that
/// no command's are still at work long after the others'.
///
/// `args` is run on a bench that `ready` made, and killed at its next point
/// by `tests/cut/Cut.pm`, with what runs on the device or, `only`, without;
/// then `undo all` has to put the Mac back as `before` says, whatever was
/// done of it. `again`, when given, checks before that what a second try
/// makes of it. The last point is the one past the end: nothing is cut there.
async fn every_point(
  args : (Bench) -> Array[String],
  ready~ : async (Bench) -> Unit,
  again? : async (Bench) -> Unit,
  only~ : Bool = false,
  lanes~ : Int32,
) -> Int32 {
  let lane = async fn(first : Int32) {
    let cuts = Ref(0)
    with_bench(async fn(bench) {
      let before = (bench.home(), told_of(bench.mac()))
      let mut at = first
      while true {
        ready(bench)
        // With CUT_ONLY, a previous process can still be counting its
        // last points while this command starts.
        let count = "\{bench.root}/count-\{at}"
        @fs.write_text(count, "", create_mode=CreateNew)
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
        if again is Some(again) {
          again(bench)
        }
        let left = bench.did(["undo", "all"])
        assert_true(
          left is { "left": [], .. },
          msg="cut at \{at}: \{left.stringify()}",
        )
        let now = (bench.home(), told_of(bench.mac()))
        assert_eq((at, now), (at, before))
        for own in ["kept", "aside"] {
          let own = "\{bench.root}/home/.local/share/roadtest/\{own}"
          if @fs.exists(own) {
            let left = @fs.readdir(own).filter(it => it.contains("roadtest-"))
            assert_eq((at, left), (at, []))
          }
        }
        if past {
          break
        }
        cuts.val += 1
        at += lanes
      }
    })
    cuts.val
  }
  @async.all(Array::makei(lanes, i => () => lane(i + 1))).fold(init=0, (sum, n) => {
    sum + n
  })
}

///|
/// What a disturbance changes of the stand-ins' Mac.
fn told_of(mac : Json) -> String {
  guard mac is Object(mac) else { return "" }
  ["wifi", "locked", "input", "permits", "wakes", "jobs", "typed_unlocked"]
  .map(key => mac.get(key).unwrap_or(Json::null()).stringify())
  .join(" ")
}

///|
async test "cut off at any point, putting data aside is undone whole" {
  let cuts = every_point(_ => aside, ready=_ => (), lanes=3)
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off at any point, putting data back is finished whole" {
  let cuts = every_point(_ => restore, lanes=4, ready=async fn(bench) {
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
  let cuts = every_point(bench => bench.install(), ready=_ => (), lanes=8)
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off while its program on the device goes on, a change is still undone whole" {
  let cuts = every_point(_ => aside, ready=_ => (), only=true, lanes=3)
  assert_true(cuts > 20, msg="\{cuts} points")
}

///|
async test "cut off at any point, a lock, an input method and a permission are put back" {
  let each = async fn(entry : (String, Int32)) {
    let cuts = every_point(
      _ => ["disturb", entry.0, "--device", "spare"],
      lanes=2,
      ready=_ => (),
    )
    assert_true(cuts > entry.1, msg="\{entry.0}: \{cuts} points")
  }
  @async.all([
    () => each(("lock", 10)),
    () => each(("input-method", 5)),
    () => each(("permission-off", 5)),
  ])
  |> ignore
}

///|
/// Cuts `condition`, which ends by typing the password, at every point: the
/// screen is unlocked after, and no job or log is left.
async fn unlocked_after(
  condition : String,
  seconds : String,
  lanes : Int32,
) -> Unit {
  let locked = Ref(0)
  let cuts = every_point(
    _ => ["disturb", condition, "--device", "spare", "--seconds", seconds],
    lanes~,
    ready=_ => (),
    again=async fn(bench) {
      if bench.mac() is { "locked": Number(1, ..), .. } {
        locked.val += 1
      }
    },
  )
  assert_true(cuts > 10, msg="\{cuts} points")
  // At several of them the screen was locked and its command gone.
  assert_true(locked.val > 2, msg="\{locked.val} locked")
}

///|
async test "cut off between a lock and its unlock, or as the password is typed, the screen is unlocked" {
  unlocked_after("lock", "1", 5)
}

///|
async test "cut off as it sleeps or once it woke locked, a device is awake and unlocked" {
  unlocked_after("sleep", "60", 10)
}
