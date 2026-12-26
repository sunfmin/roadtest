///|
/// An app that works between two devices, with a case in each area but
/// trouble, and one area that does not apply.
fn app(far_side~ : Bool = true) -> @project.App raise {
  let cases : Array[Json] = [
    case_("first", "first_use"),
    case_("upgrade", "upgrade"),
    case_("open", "main"),
    case_("save", "main"),
    case_("speed", "figures"),
  ]
  if far_side {
    cases.push(case_("older", "mixed_versions"))
    cases.push({
      "id": "alone",
      "area": "far_without_app",
      "does_not_apply": "it needs itself on both sides",
    })
  }
  let file : Json = {
    "kind": "roadtest.app",
    "version": 1,
    "name": "Lantern",
    "platform": "mac",
    "bundle_id": "com.example.lantern",
    "installed": "/Applications/Lantern.app",
    "far_side": far_side,
    "cases": cases,
  }
  match @project.App::read(file.stringify()) {
    Ok(app) => app
    Err(faults) => fail(faults.join("; "))
  }
}

///|
fn case_(id : String, area : String) -> Json {
  { "id": id, "area": area, "situation": "Do \{id}", "expected": "It is done" }
}

///|
fn result(case_id : String, outcome : @run.Outcome) -> @plan.Result {
  { case_id, outcome, why: Some("so"), finding: None, }
}

///|
/// Each need as `area/case/outcome`.
fn shown(needs : Array[@plan.Need]) -> Array[String] {
  needs.map(it => {
    "\{@help.Table::code(it.area)}/\{it.case_id.unwrap_or("-")}/\{@help.Table::code(it.outcome)}"
  })
}

///|
test "a full run covers every area, and one without a case is untested" {
  let needs = @plan.plan(Full, app(), [result("first", Passed)], waiting=[])
  assert_eq(shown(needs), [
    "first_use/first/passed", "upgrade/upgrade/untested", "main/open/untested", "main/save/untested",
    "trouble/-/untested", "figures/speed/untested", "mixed_versions/older/untested",
  ])
}

///|
test "an app on one device needs no far side" {
  assert_eq(
    shown(@plan.plan(Full, app(far_side=false), [], waiting=[])).last(),
    Some("figures/speed/untested"),
  )
}

///|
test "a quick run covers one main case, the retests waiting and what was recorded" {
  assert_eq(shown(@plan.plan(Quick, app(), [], waiting=["upgrade"])), [
    "upgrade/upgrade/untested", "main/open/untested",
  ])
  assert_eq(
    shown(
      @plan.plan(
        Quick,
        app(),
        [result("save", Passed), result("first", Failed)],
        waiting=[],
      ),
    ),
    ["first_use/first/failed", "main/save/passed"],
  )
}

///|
test "next answers open undos first, then retests, then the cases not tried, then the end, the report and the flow owed" {
  let known : @plan.Known = {
    id: 7,
    title: "It stays black",
    case_id: "open",
    device: "spare",
  }
  let half : @plan.Way = {
    id: 4,
    device: "spare",
    what: "the network off",
    kept: false,
  }
  let aside : @plan.Way = {
    id: 3,
    device: "spare",
    what: "data aside",
    kept: true,
  }
  let need : @plan.Need = {
    area: Main,
    case_id: Some("open"),
    on: Device,
    situation: "Open a file",
    expected: "It shows",
    outcome: Untested,
    why: None,
    finding: None,
    recorded: false,
  }
  let failed = { ..need, outcome: Failed, recorded: true, }
  let passed = { ..need, outcome: Passed, recorded: true, }
  let all : @plan.Now = {
    kind: Full,
    needs: [need],
    ways: [aside, half],
    retests: [known],
    unflowed: [known],
    flows: [],
    unsolved: 0,
    tier: Free,
    far_tier: None,
    begun: true,
    ended: false,
    reported: false,
  }
  let command = (now : @plan.Now) => now.next("roadtest").command
  assert_eq(command(all), Some("roadtest undo one 4"))
  let now = { ..all, ways: [aside], }
  assert_eq(
    command(now),
    Some("roadtest finding retest 7 --outcome <passed|failed>"),
  )
  let now = { ..now, retests: [], }
  assert_eq(
    command(now),
    Some("roadtest result open --outcome <passed|failed|untested> --why <TEXT>"),
  )
  assert_eq(
    command({ ..now, flows: ["open"], }),
    Some("roadtest flow play open"),
  )
  assert_eq(
    command({ ..now, needs: [failed], }),
    Some("roadtest result open --outcome failed --finding <ID>"),
  )
  let now = { ..now, needs: [passed], }
  // The end reads which build is there, and an undo may take it away.
  assert_eq(command(now), Some("roadtest run end"))
  let now = { ..now, ended: true, }
  assert_eq(command(now), Some("roadtest undo all --device spare"))
  let now = { ..now, ways: [], }
  assert_eq(command(now), Some("roadtest report --language <en|zh-Hans>"))
  let now = { ..now, reported: true, }
  assert_eq(command(now), Some("roadtest flow record open"))
  assert_eq(command({ ..now, unflowed: [], }), None)
}

///|
test "next sends a new project to how to begin, and names the findings not solved before it rests" {
  let rest : @plan.Now = {
    kind: Full,
    needs: [],
    ways: [],
    retests: [],
    unflowed: [],
    flows: [],
    unsolved: 0,
    tier: Free,
    far_tier: None,
    begun: false,
    ended: true,
    reported: true,
  }
  assert_eq(rest.next("roadtest").read, Some("roadtest help begin"))
  let next = { ..rest, begun: true, unsolved: 2, }.next("roadtest")
  assert_true(next.what.contains("not solved: 2"))
  assert_eq(next.read, Some("roadtest help fixing"))
  let next = { ..rest, begun: true, }.next("roadtest")
  assert_true(next.what.contains("Nothing is left"))
}

///|
test "a case sends to the topic of its area, and one with a flow says how to record it" {
  let next = (area, flows) => {
    let now : @plan.Now = {
      kind: Full,
      needs: [
        {
          area,
          case_id: Some("it"),
          on: Device,
          situation: "So",
          expected: "Thus",
          outcome: Untested,
          why: None,
          finding: None,
          recorded: false,
        },
      ],
      ways: [],
      retests: [],
      unflowed: [],
      flows,
      unsolved: 0,
      tier: Free,
      far_tier: None,
      begun: true,
      ended: false,
      reported: false,
    }
    now.next("roadtest")
  }
  for
    area, read in {
      "first_use": "help new-user",
      "upgrade": "help new-user",
      "trouble": "help trouble",
      "figures": "help figures",
      "far_without_app": "help two-devices",
      "main": "result --help",
    } {
    guard @project.Area::all()
      .iter()
      .find_first(it => @help.Table::code(it) == area)
      is Some(area) else {
      fail(area)
    }
    assert_eq(next(area, []).read, Some("roadtest \{read}"))
  }
  assert_true(next(Main, ["it"]).what.contains("roadtest result it --outcome"))
}

///|
test "next names what was left on purpose in every answer, until it is put back" {
  let aside : @plan.Way = {
    id: 3,
    device: "spare",
    what: "data aside",
    kept: true,
  }
  let half : @plan.Way = {
    id: 4,
    device: "other",
    what: "no network",
    kept: false,
  }
  let known : @plan.Known = {
    id: 7,
    title: "t",
    case_id: "c",
    device: "spare",
  }
  let now : @plan.Now = {
    kind: Full,
    needs: @plan.plan(Full, app(), [], waiting=[]),
    ways: [half, aside],
    retests: [known],
    unflowed: [known],
    flows: [],
    unsolved: 0,
    tier: Free,
    far_tier: None,
    begun: true,
    ended: false,
    reported: false,
  }
  for
    now in [
      now,
      { ..now, ways: [aside], },
      { ..now, ways: [aside], retests: [], },
      { ..now, ways: [aside], retests: [], needs: [], },
      { ..now, ways: [aside], ended: true, },
    ] {
    let what = now.next("roadtest").what
    assert_true(what.contains("data aside"), msg=what)
  }
  assert_false(
    { ..now, ways: [half], }.next("roadtest").what.contains("Still to put back"),
  )
}

///|
test "a case recorded untested with its reason is not asked for again, one without a case is" {
  let now : @plan.Now = {
    kind: Full,
    needs: @plan.plan(
      Full,
      app(),
      ["first", "upgrade", "open", "save"].map(id => result(id, Untested)),
      waiting=[],
    ),
    ways: [],
    retests: [],
    unflowed: [],
    flows: [],
    unsolved: 0,
    tier: Free,
    far_tier: None,
    begun: true,
    ended: false,
    reported: false,
  }
  let next = now.next("roadtest")
  assert_true(next.what.contains("no case for the area `trouble`"))
  assert_eq(next.command, Some("roadtest project check"))
}

///|
test "a case the tier forbids is never asked to be tried again: next says it needs another device" {
  let need = (id : String, area : @project.Area) => @plan.Need::{
    area,
    case_id: Some(id),
    on: Device,
    situation: "So",
    expected: "Thus",
    outcome: Untested,
    why: Some("so"),
    finding: None,
    recorded: true,
  }
  let now : @plan.Now = {
    kind: Full,
    needs: [
      need("first", FirstUse),
      need("open", Main),
      need("dark", Trouble),
      need("speed", Figures),
    ],
    ways: [],
    retests: [],
    unflowed: [],
    flows: [],
    unsolved: 0,
    tier: Connect,
    far_tier: None,
    begun: true,
    ended: false,
    reported: false,
  }
  let what = now.next("roadtest").what
  assert_true(
    what.contains("Try again what can be tried now: `speed`."),
    msg=what,
  )
  assert_true(
    what.contains(
      "`first`, `open`, `dark`: the tier `connect` of this run's device does not allow what this needs",
    ),
    msg=what,
  )
  // The Mac its person works at: data goes aside with their yes, and of
  // every trouble only the kill is theirs to allow.
  let what = { ..now, tier: Own, }.next("roadtest").what
  assert_true(
    what.contains("Try again what can be tried now: `first`, `open`, `speed`."),
    msg=what,
  )
  assert_true(
    what.contains("`dark`: of all troubles the tier `own` allows only `kill`"),
    msg=what,
  )
  let what = { ..now, tier: Free, }.next("roadtest").what
  assert_true(what.contains("`dark`, `speed`."), msg=what)
  assert_false(what.contains("another device"), msg=what)
  // One not tried yet is told so too, before anybody tries it.
  let untried = { ..need("dark", Trouble), why: None, recorded: false, }
  let what = { ..now, tier: Own, needs: [untried], }.next("roadtest").what
  assert_true(what.contains("allows only `kill`"), msg=what)
}
