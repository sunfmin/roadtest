///|
async fn Measuring::scene(
  self : Measuring,
  name : String,
  far~ : Bool = false,
) -> Unit {
  let side = if far { "far" } else { "near" }
  @fs.write_text(
    "\{self.root}/\{side}/scene",
    name + "\n",
    create_mode=CreateOrTruncate,
  )
}

///|
async test "before it measures and as it ends the tool looks on each device for observers" {
  measuring(far=true, async fn(m) {
    m.start("2.0", far=true)
    let take = m.take(1)
    assert_true(
      take
      is {
        "observed": False,
        "observers": [],
        "observer_check": { "unseen": [], .. },
        ..
      },
      msg=take.stringify(),
    )
    for side in ["near", "far"] {
      assert_eq(@fs.read_text("\{m.root}/\{side}/scans"), "scan 0\nscan 3\n")
    }
  })
}

///|
async test "the tool names the observer here and never ends another's session" {
  measuring(async fn(m) {
    m.scene("client")
    m.start("1.0")
    let take = m.take(1)
    guard take
      is {
        "observed": True,
        "observers": [
          {
            "device": String("private-one"),
            "process": String("Screen Sharing"),
            "kib_s": 8,
            "kind": String("screen_sharing"),
            "when": String("before"),
            ..
          },
          { "when": String("after"), .. },
        ],
        "fix": String(fix),
        ..
      } else {
      fail(take.stringify())
    }
    assert_true(fix.contains("you started") && fix.contains("anyone else's"))
    assert_false(@fs.exists("\{m.root}/near/changes"))
    assert_false(@fs.exists("\{m.root}/near/signals"))
  })
}

///|
async test "a process moving much over the line on the far side is an observer" {
  measuring(far=true, async fn(m) {
    m.scene("busy", far=true)
    m.start("1.0", far=true)
    let take = m.take(1)
    guard take
      is {
        "observed": True,
        "observers": [
          {
            "device": String("private-two"),
            "process": String("Other"),
            "kib_s": 1048576,
            "kind": String("traffic"),
            ..
          },
          { "device": String("private-two"), .. },
        ],
        "observer_check": {
          "limit_kib_s": Number(limit, ..),
          "why": String(why),
          ..
        },
        "line": { "kib_s": Number(speed, ..), .. },
        ..
      } else {
      fail(take.stringify())
    }
    assert_eq(limit.to_int(), (speed.to_int() - 1) / 20 + 1)
    assert_true(why.contains("twentieth"))
    assert_false(@fs.exists("\{m.root}/far/changes"))
    assert_false(@fs.exists("\{m.root}/far/signals"))
  })
}

///|
async test "a recording that starts midway is an observer when the take ends" {
  measuring(async fn(m) {
    m.scene("late")
    m.start("1.0")
    let take = m.take(1)
    assert_true(
      take
      is {
        "observed": True,
        "observers": [
          {
            "when": String("after"),
            "kind": String("screen_recording"),
            "process": String("Recorder"),
            "kib_s": Null,
            ..
          },
        ],
        ..
      },
      msg=take.stringify(),
    )
  })
}

///|
async test "the app's own traffic is no observer, including a busy helper" {
  measuring(async fn(m) {
    m.scene("own")
    m.start("1.0")
    let take = m.take(1)
    assert_true(
      take
      is {
        "observed": False,
        "observers": [],
        "observer_check": { "unseen": [], .. },
        ..
      },
      msg=take.stringify(),
    )
  })
}

///|
async test "an established server session and the tool's own evidence and transfers are observers" {
  measuring(async fn(m) {
    m.scene("server")
    m.start("1.0")
    let first = m.take(1)
    assert_true(
      first
      is {
        "observers": [
          {
            "kind": String("screen_sharing"),
            "process": String("screensharingd"),
            ..
          },
          ..,
        ],
        ..
      },
      msg=first.stringify(),
    )
    m.scene("jobs")
    let second = m.take(1)
    assert_true(
      second
      is {
        "observers": [
          { "kind": String("evidence"), .. },
          { "kind": String("transfer"), .. },
          ..,
        ],
        ..
      },
      msg=second.stringify(),
    )
    assert_false(@fs.exists("\{m.root}/near/changes"))
  })
}

///|
async test "measure says when it cannot see the byte counts" {
  measuring(async fn(m) {
    m.scene("blind")
    m.start("1.0")
    let take = m.take(1)
    assert_true(
      take
      is {
        "observer_check": {
          "unseen": [
            { "device": String("private-one"), "unseen": [String(why)], .. },
            ..,
          ],
          ..
        },
        ..
      } &&
      why.contains("nettop"),
      msg=take.stringify(),
    )
  })
}

///|
async test "figures taken beside an observer are kept as observed and compare as not_comparable" {
  measuring(async fn(m) {
    m.scene("client")
    m.start("1.0")
    let take = m.take(3)
    assert_true(
      take
      is {
        "observed": True,
        "figures": { "lag": { "count": 3, "median": 6, .. }, .. },
        ..
      },
      msg=take.stringify(),
    )
    let answer = m.ask(["measure", "compare"])
    assert_true(
      answer
      is {
        "observed": True,
        "observers": [_, _],
        "comparisons": {
          "lag": {
            "comparison": String("not_comparable"),
            "reason": String(why),
            ..
          },
          ..
        },
        ..
      } &&
      why.contains("observer"),
      msg=answer.stringify(),
    )
    m.ask(["run", "end"]) |> ignore
    let file = @fs.read_text("\{m.root}/roadtest/releases/1.0.json")
    assert_true(
      @json.parse(file)
      is {
        "figures": {
          "observed": True,
          "values": { "lag": { "median": 6, .. }, .. },
          ..
        },
        ..
      },
      msg=file,
    )
    for
      private in [
        "Screen Sharing", "private-one", "observers", "observer_check",
      ] {
      assert_false(file.contains(private), msg=file)
    }
    m.scene("none")
    m.start("2.0")
    m.take(3) |> ignore
    let next = m.ask(["measure", "compare"])
    guard next
      is {
        "previous_observed": True,
        "observed": False,
        "comparisons": Object(comparisons),
        ..
      } else {
      fail(next.stringify())
    }
    for name in ["lag", "rate"] {
      assert_true(
        comparisons.get(name)
        is Some({ "comparison": String("not_comparable"), .. }),
        msg=next.stringify(),
      )
    }
  })
}

///|
/// The fixture's app states nothing of a line, and no case applies to it: its
/// verdict rests on its launch, CPU and memory alone.
async fn Measuring::uses_no_network(self : Measuring) -> Unit {
  let file = "\{self.root}/roadtest/app.json"
  guard @json.parse(@fs.read_text(file)) is Object(app) else { fail("no app") }
  for key in ["figures", "floors"] {
    app.remove(key)
  }
  app["cases"] = Json(
    @project.Area::required(far_side=false).map(area => {
      let one : Json = {
        "id": Json(@help.Table::code(area)),
        "area": Json(area),
        "does_not_apply": "it is made up",
      }
      one
    }),
  )
  @fs.write_text(file, Json(app).stringify(), create_mode=CreateOrTruncate)
}

///|
async test "a quiet Screen Sharing session changes the figures of the line alone: an app without a network still reaches ready, and the session is named" {
  measuring(async fn(m) {
    m.uses_no_network()
    m.scene("still")
    m.start("1.0")
    let take = m.take(3)
    assert_true(
      take
      is {
        "observed": False,
        "fix": Null,
        "observers": [
          {
            "process": String("Screen Sharing"),
            "kib_s": 0,
            "cpu_percent": 0,
            "observes": String("line_figures"),
            ..
          },
          _,
        ],
        "figures": { "memory": { "observed": False, .. }, .. },
        ..
      },
      msg=take.stringify(),
    )
    let ended = m.ask(["run", "end"])
    assert_true(
      ended is { "run": { "verdict": String("ready"), .. }, .. },
      msg=ended.stringify(),
    )
    guard m.ask(["report"]) is { "report": String(path), .. } else {
      fail("no report")
    }
    assert_true(@fs.read_text(path).contains("Screen Sharing"))
    m.start("2.0")
    m.take(3) |> ignore
    let next = m.ask(["measure", "compare"])
    assert_true(
      next
      is {
        "comparisons": { "memory": { "comparison": String("same"), .. }, .. },
        ..
      },
      msg=next.stringify(),
    )
  })
}

///|
async test "CPU and memory are observed by a session that is hot, moves much or records the screen, never by a quiet one" {
  measuring(async fn(m) {
    m.start("1.0")
    for
      scene, all in {
        "still": false,
        "client": false,
        "hot": true,
        "busy": true,
        "recording": true,
      } {
      m.scene(scene)
      let take = m.take(1)
      assert_true(
        take
        is {
          "observed": True,
          "figures": {
            "lag": { "observed": True, .. },
            "memory": { "observed": memory, .. },
            ..
          },
          ..
        } &&
        memory == Json(all),
        msg="\{scene}: \{take.stringify()}",
      )
    }
  })
}

///|
async test "a figure the project says is not of the line is not observed by a quiet session" {
  measuring(async fn(m) {
    let file = "\{m.root}/roadtest/app.json"
    let text = @fs.read_text(file).replace(
      old="\"name\":\"lag\",",
      new="\"name\":\"lag\",\"line\":false,",
    )
    @fs.write_text(file, text, create_mode=CreateOrTruncate)
    m.scene("still")
    m.start("1.0")
    let take = m.take(1)
    assert_true(
      take
      is {
        "figures": {
          "lag": { "observed": False, .. },
          "rate": { "observed": True, .. },
          ..
        },
        ..
      },
      msg=take.stringify(),
    )
  })
}
