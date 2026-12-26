///|
async test "run start is refused while another version is installed, its fix naming both ways out" {
  with_host(async fn(host) {
    host.installs("2.4")
    let start = (version : String) => {
      @core.Request::Run(
        Start(
          kind=Full,
          version~,
          device="spare-desk",
          far=Some("far-desk"),
          project=Some(host.project),
          dry_run=false,
        ),
      )
    }
    guard host.ask(start("2.5"))
      is {
        "faults": [
          {
            "code": String("other_build"),
            "message": String(message),
            "fix": String(fix),
            ..
          },
        ],
        ..
      } else {
      fail("not refused")
    }
    assert_true(message.contains("2.4 (7), not 2.5"), msg=message)
    assert_true(fix.contains("roadtest app install"), msg=fix)
    assert_true(fix.contains("--version 2.4"), msg=fix)
    assert_eq(host.refused(Run(Show(id=None))), "not_there")
    // The run keeps what identifies the build that is there.
    let started = host.done(start("2.4"))
    assert_true(
      started
      is {
        "run": {
          "build": {
            "version": String("2.4"),
            "build": String("7"),
            "signature": String(_),
            ..
          },
          ..
        },
        ..
      },
      msg=started.stringify(),
    )
    // Another test build is another run, and the refusal says why.
    guard host.ask(start("2.4"))
      is {
        "faults": [{ "code": String("run_open"), "fix": String(fix), .. }],
        ..
      } else {
      fail("not refused")
    }
    assert_true(fix.contains("passed by other code"), msg=fix)
  })
}

///|
async test "a run begun without the app is of the first build of its version that is seen" {
  with_host(async fn(host) {
    let started = host.done(
      Run(
        Start(
          kind=Full,
          version="2.4",
          device="spare-desk",
          far=Some("far-desk"),
          project=Some(host.project),
          dry_run=false,
        ),
      ),
    )
    assert_true(started is { "run": { "build": Null, .. }, .. })
    // Tried with no app there, it is still to be tried.
    assert_true(
      host.done(result("first", Passed)) is { "uncounted": String(_), .. },
    )
    host.installs("2.3")
    assert_true(
      host.done(result("first", Passed)) is { "uncounted": String(_), .. },
    )
    assert_true(host.next().has_prefix("roadtest result first"))
    host.installs("2.4")
    host.pass()
    assert_eq(host.verdict(), "ready")
  })
}

///|
async test "a case tried on another build than the run's is untested and says why, until it is tried on the run's" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    assert_eq(host.verdict(), "ready")
    // An older version, then other code of the same one.
    for build in [("2.3", "7", "tried on 2.3"), ("2.4", "8", "start a new one")] {
      let (version, number, why) = build
      host.installs(version, number~)
      let said = host.done(result("upgrade", Passed))
      assert_true(
        said
        is {
          "result": { "build": { "version": String(there), .. }, .. },
          "uncounted": String(uncounted),
          ..
        } &&
        there == version &&
        uncounted.contains(why),
        msg=said.stringify(),
      )
      guard host.done(Run(Show(id=None)))
        is {
          "run": { "verdict": String(verdict), "cases": Array(cases), .. },
          ..
        } else {
        fail("no run")
      }
      assert_eq(verdict, "cannot_say")
      assert_true(
        cases
        .iter()
        .any(it => {
          it
          is {
            "case": String("upgrade"),
            "outcome": String("untested"),
            "why": String(text),
            ..
          } &&
          text.contains(why)
        }),
      )
      assert_true(host.next().has_prefix("roadtest result upgrade"))
    }
    // Neither does a failure of other code hold this one back.
    host.done(result("upgrade", Failed)) |> ignore
    assert_eq(host.verdict(), "cannot_say")
    // It counts by what is installed when it is recorded.
    host.installs("2.4")
    host.done(result("upgrade", Passed)) |> ignore
    assert_eq(host.verdict(), "ready")
  })
}

///|
async test "run end reads the device again: another build there, or one that cannot be read, is not ready, and the report says why" {
  for
    end in [
      (Some("8"), "another_build", "was not the one that was tested"),
      (None, "build_unread", "the device could not be read"),
    ] {
    let (number, code, words) = end
    with_host(async fn(host) {
      host.start("2.4")
      host.pass()
      assert_eq(host.verdict(), "ready")
      match number {
        Some(number) => host.installs("2.4", number~)
        None =>
          // Not the project's app any more, so nothing can be said of it.
          @fs.write_text(
            "\{host.root}/Applications/Lantern.app/Contents/Info.plist",
            "",
            create_mode=CreateOrTruncate,
          )
      }
      let ended = host.done(Run(End(dry_run=false)))
      assert_true(
        ended
        is {
          "run": {
            "verdict": String("cannot_say"),
            "reasons": [{ "reason": String(reason), .. }],
            ..
          },
          ..
        } &&
        reason == code,
        msg=ended.stringify(),
      )
      // Read later, the run says the same, whatever is there by then.
      host.installs("2.4")
      assert_eq(host.verdict(), "cannot_say")
      let release = @fs.read_text("\{host.project}/roadtest/releases/2.4.json")
      assert_true(release.contains(code) && release.contains("cannot_say"))
      guard host.done(Report(language=Some("en"), project=None, dry_run=false))
        is { "report": String(path), .. } else {
        fail("no report")
      }
      assert_true(@fs.read_text(path).contains(words))
    })
  }
}

///|
async test "figures taken on another build than the run's do not count, and the report says so" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    let other = @run.Seen::There({
      version: "2.4",
      number: Some("8"),
      signature: "sum:other",
    })
    host.write(tx => {
      guard open_run(tx) is Some(run) else { fail("no run") }
      add_figures(tx, run=run.id, figures=started(900), line=None, build=other)
    })
    |> ignore
    assert_eq(host.verdict(), "cannot_say")
    assert_eq(
      host.refused(Measure(Compare(against="last"), project=None)),
      "other_build",
    )
    guard host.done(Report(language=Some("en"), project=None, dry_run=false))
      is { "report": String(path), .. } else {
      fail("no report")
    }
    assert_true(
      @fs.read_text(path).contains("measured on another build of the app"),
    )
    host.measured(started(900))
    assert_eq(host.verdict(), "ready")
  })
}

///|
async test "a finding is not closed by a retest on another build than the run's" {
  with_host(async fn(host) {
    host.start("2.4")
    let id = host.find("2.4", host.evidence("a"))
    host.done(Finding(Waiting(id~, version="2.5", dry_run=false))) |> ignore
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.5")
    host.installs("2.4")
    let retest = @core.Request::Finding(
      Retest(id~, outcome=Passed, dry_run=false),
    )
    assert_eq(host.refused(retest), "other_build")
    assert_true(
      host.done(Finding(Show(id~)))
      is { "finding": { "state": String("waiting"), .. }, .. },
    )
    host.installs("2.5")
    host.done(retest) |> ignore
    assert_true(
      host.done(Finding(Show(id~)))
      is { "finding": { "state": String("closed"), .. }, .. },
    )
  })
}
