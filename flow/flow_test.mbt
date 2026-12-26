///|
/// The steps of `text`, which has no fault.
fn steps(text : String) -> FixedArray[@flow.Step] raise {
  match @flow.parse(text) {
    Steps(steps) => steps
    Faults(faults) => fail("faults: \{faults.length()}")
  }
}

///|
/// The faults of `text`, each as `line: message`.
fn faults(text : String) -> Array[String] raise {
  match @flow.parse(text) {
    Steps(_) => fail("no fault")
    Faults(faults) =>
      faults.iter().map(fault => "\{fault.line}: \{fault.message}").collect()
  }
}

///|
test "a flow is its acts, each with what must then be true and by when" {
  let read = steps(
    (
      #|# The picture follows the choice.
      #|wait-until see "Connected" within 30s
      #|
      #|pick quality "High, 60 fps" within 800ms   # by identifier
      #|  then value quality "High, 60 fps"
      #|  then far status link.quality high within 2m
      #|key cmd+shift+s in "Full \"name\""
      #|then gone "a\nb"
    ),
  )
  assert_eq(read.length(), 3)
  assert_eq(read[0].act, Wait)
  assert_eq(read[0].expects[0].check, See("Connected"))
  assert_eq(read[0].expects[0].limit.get(), 30000)
  assert_eq(read[1].line, 4)
  assert_eq(read[1].act, Pick("quality", "High, 60 fps"))
  assert_eq(read[1].limit.get(), 800)
  assert_eq(read[1].expects.length(), 2)
  assert_false(read[1].expects[0].far)
  assert_eq(read[1].expects[0].limit.get(), @flow.usual)
  assert_true(read[1].expects[1].far)
  assert_eq(read[1].expects[1].check, Status("link.quality", "high"))
  assert_eq(read[1].expects[1].limit.get(), 120000)
  assert_eq(read[2].act, Key("cmd+shift", "s", Some("Full \"name\"")))
  assert_eq(read[2].expects[0].check, Gone("a\nb"))
  assert_true(@flow.needs_far(read))
  assert_true(@flow.needs_status(read))
}

///|
test "a flow with an act and no expected result is refused before it is played" {
  assert_eq(faults("press Save\npress Close\nthen gone Save\n"), [
    "1: `press Save` names nothing that must then be true: add a line `then …`",
  ])
}

///|
test "every fault of a flow is named at once, each with its line" {
  assert_eq(
    faults(
      (
        #|then see x
        #|push Save
        #|then see x
        #|press "Save
        #|press Save within 11m
        #|then see "…"
        #|press Save as
        #|then status a..b 1
        #|key cmd+cmd+s
        #|then value a "" within
        #|set a ""
      ),
    ),
    [
      "1: `then` comes after an act, and there is none yet", "2: `push` is no act: press, press-first, pick, set, type, type-secret, key, menu, status-item or wait-until",
      "4: a quote is opened and never closed", "5: `11m` is out of bounds: a limit is 1ms to 10m",
      "6: `see`: any text fits `…`", "7: `press` takes a control; quote what holds a space",
      "8: `a..b` is no field: names joined by dots, as in `link.state`", "9: `cmd` is there twice",
      "10: `within` needs a time: `within 10s`", "11: `set a \"\"` names nothing that must then be true: add a line `then …`",
    ],
  )
  assert_eq(faults("# nothing\n"), ["1: the flow has no step"])
}

///|
test "only the steps that passed are kept, as they were written" {
  let text =
    #|# first
    #|press a
    #|  then see A
    #|press b
    #|  then see B
    #|# third
    #|wait-until see C
  let read = steps(text)
  assert_eq(
    @flow.kept(read, [true, false, true]),
    "# first\npress a\n  then see A\n# third\nwait-until see C\n",
  )
  assert_eq(@flow.kept(read, [true]), "# first\npress a\n  then see A\n")
}

///|
test "a pause never passes the limit and is none when the time is up" {
  let limit = @flow.Limit::new(1000)
  assert_eq(limit.pause(0, 150), 150)
  assert_eq(limit.pause(900, 150), 100)
  assert_eq(limit.pause(1000, 150), 0)
  assert_eq(limit.pause(5000, 150), 0)
}

///|
test "the manual's example is a flow" {
  assert_eq(steps(@flow.example).length(), 4)
}

///|
test "a menu's item and a status item's are named by the titles down to them" {
  let read = steps(
    "menu Tools More Deep…\nthen see x\nstatus-item\nthen see x\nstatus-item \"Pause now\" within 1s\nthen see x\n",
  )
  assert_eq(read[0].act, Menu(["Tools", "More", "Deep…"]))
  assert_eq(read[1].act, StatusItem([]))
  assert_eq(read[2].act, StatusItem(["Pause now"]))
  assert_eq(faults("menu Tools\nthen see x\nstatus-item \"\"\nthen see x\n"), [
    "1: `menu` takes a menu's title and then its item's", "3: `status-item`: a title is empty",
  ])
}

///|
test "a flow is the same one whatever its comments and blank lines, and another when a check changes" {
  let essence = text => @flow.essence(steps(text))
  let one = essence("press Go\n  then see Up\nwait-until see Down\n")
  assert_eq(
    essence("# why\n\npress Go\n  then see Up\n\nwait-until see Down\n"),
    one,
  )
  assert_true(
    essence("press Go\n  then see Down\nwait-until see Down\n") != one,
  )
}

///|
test "press-first takes two names or more" {
  assert_eq(
    steps("press-first Clear \"All Clear\"\nthen see 0\n")[0].act,
    PressFirst(["Clear", "All Clear"]),
  )
  assert_eq(faults("press-first Clear\nthen see 0\n"), [
    "1: `press-first` takes two controls or more: `press` takes one",
  ])
}
