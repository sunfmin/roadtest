///|
/// What `request` answers, in words.
async fn Host::words(self : Host, request : @core.Request) -> String {
  let answer : @core.Answer = @json.from_json(self.done(request))
  answer.words()
}

///|
async test "next never says more than was recorded: an untested case is named before the end and after it" {
  with_host(async fn(host) {
    host.start("2.4")
    for case in ["first", "open"] {
      host.done(result(case, Passed)) |> ignore
    }
    for case in ["upgrade", "sleep", "older"] {
      host.done(result(case, Untested, why="nobody was there")) |> ignore
    }
    let next = host.words(Next(project=None))
    assert_true(next.contains("2 passed, 3 untested"), msg=next)
    assert_true(next.contains("`upgrade`, `sleep`, `older`"), msg=next)
    assert_false(next.contains("was tried"), msg=next)
    host.done(Run(End(dry_run=false))) |> ignore
    host.done(Report(language=None, project=None, dry_run=false)) |> ignore
    let rest = host.words(Next(project=None))
    assert_false(rest.contains("Nothing is left"), msg=rest)
    assert_true(rest.contains("`upgrade`, `sleep`, `older`"), msg=rest)
  })
}

///|
async test "a run that is still open is never ready: which build it ends on is not known" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    let open = host.done(Run(Show(id=None)))
    assert_true(
      open
      is {
        "run": {
          "verdict": String("cannot_say"),
          "reasons": [{ "reason": String("still_open"), .. }],
          ..
        },
        ..
      },
      msg=open.stringify(),
    )
    guard host.done(Report(language=Some("en"), project=None, dry_run=false))
      is { "report": String(path), .. } else {
      fail("no report")
    }
    let page = @fs.read_text(path)
    assert_true(page.contains("The test has not ended yet."))
    assert_false(page.contains("Ready to release"))
    host.done(Run(End(dry_run=false))) |> ignore
    assert_true(
      host.done(Run(Show(id=None)))
      is { "run": { "verdict": String("ready"), "reasons": [], .. }, .. },
    )
  })
}

///|
async test "every dry run says that nothing was written, in words and in JSON, one way for all" {
  with_host(async fn(host) {
    let start = @core.Request::Run(
      Start(
        kind=Full,
        version="2.4",
        device="spare-desk",
        far=Some("far-desk"),
        project=Some(host.project),
        dry_run=true,
      ),
    )
    let says = async fn(request : @core.Request) {
      let json = host.done(request)
      assert_true(
        json is { "dry_run": True, "written": False, "would": Object(_), .. } &&
        !(json is { "changed": _, .. }),
        msg=json.stringify(),
      )
      let words = host.words(request)
      assert_true(
        words.has_prefix("Nothing was written or changed: a dry run."),
        msg=words,
      )
    }
    host.installs("2.4")
    says(start)
    host.start("2.4")
    let path = host.evidence("a")
    let id = host.find("2.4", path)
    let before = host.done(Db(Export))
    for
      request in (
        [
          Device(
            Add(
              name="new-desk",
              platform=Mac,
              tier=Connect,
              reach=Local,
              address=None,
              password_command=None,
              dry_run=true,
            ),
          ),
          Device(Remove(name="far-desk", dry_run=true)),
          Result(
            case="open",
            outcome=Passed,
            why=None,
            finding=None,
            dry_run=true,
          ),
          Finding(Add(from="\{host.root}/finding.json", dry_run=true)),
          Finding(Waiting(id~, version="2.5", dry_run=true)),
          Finding(Withdraw(id~, why="none", dry_run=true)),
          Undo(All(device=None, dry_run=true)),
          Report(language=None, project=None, dry_run=true),
          Run(End(dry_run=true)),
        ] : Array[@core.Request]) {
      says(request)
    }
    assert_eq(host.done(Db(Export)), before)
    // One that is refused is refused as the command would be.
    assert_eq(host.refused(start), "run_open")
  })
}

///|
async test "a failed case without a finding is taken, and the answer names the finding as the next thing" {
  with_host(async fn(host) {
    host.start("2.4")
    let bare = host.done(result("open", Failed, why="a black window"))
    assert_true(
      bare is { "result": { "finding": Null, .. }, "next": String(next), .. } &&
      next.contains("roadtest finding add") &&
      next.contains("roadtest result open --outcome failed --finding <ID>"),
      msg=bare.stringify(),
    )
    let id = host.find("2.4", host.evidence("a"))
    for
      request in [
        result("open", Failed, finding=id),
        result("first", Passed),
        result("sleep", Untested, why="its person was there"),
      ] {
      let said = host.done(request)
      assert_true(said is { "next": Null, .. }, msg=said.stringify())
    }
  })
}

///|
async test "finding add names every fault at once, what the record lacks and what it names that is not there" {
  with_host(async fn(host) {
    host.start("2.4")
    let from = "\{host.root}/finding.json"
    @fs.write_text(
      from,
      "{\"title\":\"x\",\"grave\":true,\"case\":\"nosuch\",\"device\":\"no-desk\",\"version\":\"2.4\",\"situation\":\"x\",\"steps\":[],\"seen\":\"x\",\"evidence\":[\"/nosuch.jpg\"],\"fixed_means\":\"x\",\"more\":1}",
      create_mode=CreateOrTruncate,
    )
    guard host.ask(Finding(Add(from~, dry_run=false)))
      is { "faults": Array(faults), .. } else {
      fail("taken")
    }
    let said = Json(faults).stringify()
    for
      part in [
        "`steps` is missing", "`expected` is missing", "no field `more`", "no case `nosuch`",
        "no device `no-desk`", "no evidence `/nosuch.jpg`",
      ] {
      assert_true(said.contains(part), msg="\{part}: \{said}")
    }
    assert_eq(faults.length(), 6)
  })
}

///|
async test "the report says of each passed case what was expected, beside its situation" {
  with_host(async fn(host) {
    host.start("2.4")
    host.pass()
    guard host.done(Report(language=Some("en"), project=None, dry_run=false))
      is { "report": String(path), .. } else {
      fail("no report")
    }
    let page = @fs.read_text(path)
    assert_true(page.contains("<dt>Do open</dt><dd>It is done</dd>"), msg=page)
  })
}
