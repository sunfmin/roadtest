///|
test "the evidence of the oldest runs is removed as new ones come, never that of an open finding" {
  assert_false(@run.evidence_goes(newer=4, unsolved=false))
  assert_true(@run.evidence_goes(newer=5, unsolved=false))
  assert_false(@run.evidence_goes(newer=500, unsolved=true))
  assert_eq(@run.KEPT_RUNS, 5)
}

///|
test "a version names a file in its directory and no other" {
  assert_eq(@run.file_name("2.4-beta.1 (12)"), Some("2.4-beta.1 (12).json"))
  for version in ["", "../2.4", ".2", "2/4", "2.4 ", "2\n4"] {
    assert_eq(@run.file_name(version), None)
  }
}

///|
test "a release's file holds its version, day, verdict, reasons and figures, and nothing else" {
  let text = @run.Release::{
    version: "2.4",
    day: "2026-03-09",
    verdict: CannotSay,
    reasons: [CasesUntested(1)],
    figures: "{\"launch\":900}",
  }.text()
  assert_eq(@json.parse(text), {
    "kind": "roadtest.release",
    "version": 1,
    "app_version": "2.4",
    "day": "2026-03-09",
    "verdict": "cannot_say",
    "reasons": [{ "reason": "cases_untested", "count": 1 }],
    "figures": { "launch": 900 },
  })
}
