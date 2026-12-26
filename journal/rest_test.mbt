///|
test "a change rests on an earlier one only where it was made on top of it, by way of another too" {
  let app = "~/Applications/Example.app"
  let data = "~/Library/Application Support/Example"
  let install : Array[@journal.Touch] = [Installed(app), Place(app)]
  let aside : Array[@journal.Touch] = [Closes(app), Place(data)]
  let first = (on : Array[@journal.Touch], later : Array[Array[@journal.Touch]]) => {
    @journal.goes_first(
      on,
      later.mapi((i, touches) => (undo(i.to_int64() + 1, "a", Kept), touches)),
    ).map(undo => undo.id)
  }
  // Apart from each other: any may be put back alone.
  assert_eq(first(install, [aside, [Input], [Screen], [Network("wifi:en0")]]), [])
  assert_eq(first(aside, [[Running(app)], [Permission(app, "x")], install]), [])
  // On top of it: another install, a kill or a permission of that app.
  assert_eq(
    first(install, [install, [Running(app)], [Input], [Permission(app, "x")]]),
    [4, 2, 1],
  )
  // Data moved back closes the app that an earlier undo opened.
  assert_eq(first([Running(app)], [aside]), [1])
  // By way of another: the data rests on the kill, the kill on the install.
  assert_eq(first(install, [[Running(app)], aside]), [2, 1])
  assert_eq(first([Input], [[Screen]]), [1])
  // Places inside each other, whatever the capitals; not those beside.
  assert_eq(first([Place("~/.a")], [[Place("~/.A/b")], [Place("~/.ab")]]), [1])
  assert_eq(first([Place("~/.a")], [[Place("/Users/b/.a")]]), [1])
  // One that nothing is known of may rest on anything.
  assert_eq(first([Input], [[Anything]]), [1])
}
