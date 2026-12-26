///|
/// The longest a step may wait, in milliseconds: ten minutes.
pub let longest : Int32 = 600000

///|
/// The limit of a step or a check that names none, in milliseconds.
pub let usual : Int32 = 5000

///|
/// How long something may take to be so. Its one constructor checks the
/// bound, so nothing waits for ever and nothing waits no time at all.
#derive(Eq, Debug)
pub struct Limit {
  ms : Int32
}

///|
/// The only way to make a limit: 1 ms to ten minutes.
pub fn Limit::new(
  ms : Int32,
) -> Limit where {
  proof_require: 1 <= ms && ms <= 600000,
  proof_ensure: result => result.ms == ms,
} {
  { ms, }
}

///|
/// The limit, in milliseconds.
pub fn Limit::get(self : Limit) -> Int32 {
  self.ms
}

///|
/// How long to sleep before looking again, `elapsed` ms after the first look:
/// `every` ms, less when the limit is nearer, and 0 when the time is up.
pub fn Limit::pause(
  self : Limit,
  elapsed : Int32,
  every : Int32,
) -> Int32 where {
  proof_require: 0 <= elapsed && 1 <= every && self.ms <= 600000,
  proof_ensure: result => {
    0 <= result &&
    result <= every &&
    (elapsed >= self.ms || elapsed + result <= self.ms) &&
    (elapsed < self.ms || result == 0)
  },
} {
  if elapsed >= self.ms {
    0
  } else if self.ms - elapsed < every {
    self.ms - elapsed
  } else {
    every
  }
}

///|
/// What a step does. A name is a control's identifier or its label.
#derive(Eq, Debug)
pub(all) enum Act {
  /// `press NAME`
  Press(String)
  /// `press-first NAME NAME…`: the first of them that is there, for a control
  /// whose name depends on what the app was left in.
  PressFirst(FixedArray[String])
  /// `pick NAME CHOICE`: one choice of a list.
  Pick(String, String)
  /// `set NAME VALUE`: a field or a slider, whatever it held before.
  Set(String, String)
  /// `type NAME TEXT`: added where the field's cursor is.
  Type(String, String)
  /// `type-secret NAME`: the device's password, into a secure field only.
  TypeSecret(String)
  /// `key CHORD`: its modifiers joined by `+`, then the key; the control it
  /// goes to, or the window.
  Key(String, String, String?)
  /// `menu TITLE TITLE…`: an item of the app's menus in the menu bar, by the
  /// titles down to it.
  Menu(FixedArray[String])
  /// `status-item TITLE…`: the app's icon at the right of the menu bar, or
  /// an item of its menu, by the titles down to it.
  StatusItem(FixedArray[String])
  /// `wait-until CHECK`: does nothing, and waits.
  Wait
}

///|
/// What must be true.
#derive(Eq, Debug)
pub(all) enum Check {
  /// `value NAME VALUE`
  Value(String, String)
  /// `see TEXT`: one whole text of a window, or a part of one where TEXT
  /// starts or ends with `…`.
  See(String)
  /// `gone TEXT`: in no text of any window, not even as a part.
  Gone(String)
  /// `usable NAME`
  Usable(String)
  /// `unusable NAME`: there, and disabled.
  Unusable(String)
  /// `status FIELD VALUE`: a field of the app's status, its path dotted.
  Status(String, String)
}

///|
/// One thing that must then be true: where it is read, and by when.
#derive(Eq, Debug)
pub(all) struct Expect {
  line : Int32
  text : String
  check : Check
  /// Read on the far side, not where the act was.
  far : Bool
  limit : Limit
}

///|
/// One act with what must be true after it: never without.
#derive(Eq, Debug)
pub(all) struct Step {
  line : Int32
  /// The act's line as it is written.
  text : String
  /// The step's lines as they are in the file, the comments above it too.
  source : String
  act : Act
  /// How long the act waits for its control to be there and usable.
  limit : Limit
  expects : FixedArray[Expect]
}

///|
/// What is wrong with one line of a flow.
#derive(Eq, Debug)
pub(all) struct Fault {
  line : Int32
  message : String
}

///|
/// A flow as read: its steps, or every fault of the file.
#derive(Eq, Debug)
pub(all) enum Parsed {
  Steps(FixedArray[Step])
  Faults(FixedArray[Fault])
}

///|
/// Whether any step or check of the flow reads the far side.
pub fn needs_far(steps : FixedArray[Step]) -> Bool {
  steps.iter().any(step => step.expects.iter().any(expect => expect.far))
}

///|
/// Whether any check of the flow reads the app's status.
pub fn needs_status(steps : FixedArray[Step]) -> Bool {
  steps
  .iter()
  .any(step => step.expects.iter().any(expect => expect.check is Status(_, _)))
}

///|
/// What the flow does and checks, without its comments and line numbers: two
/// flows of one such text are the same flow.
pub fn essence(steps : FixedArray[Step]) -> String {
  let out = StringBuilder()
  for step in steps {
    out.write_string(step.text)
    out.write_char('\n')
    if !(step.act is Wait) {
      for expect in step.expects {
        out.write_string("  \{expect.text}\n")
      }
    }
  }
  out.to_string()
}

///|
/// The flow made of those `steps` that passed, `passed` in the same order: a
/// step not played has not passed.
pub fn kept(steps : FixedArray[Step], passed : FixedArray[Bool]) -> String {
  let out = StringBuilder()
  for i, step in steps {
    if i < passed.length() && passed[i] {
      out.write_string(step.source)
      out.write_char('\n')
    }
  }
  out.to_string()
}

///|
/// A flow as the manual shows one.
pub let example : String =
  #|# The picture follows the choice, on both sides.
  #|wait-until see "Connected" within 30s
  #|press "Settings…"
  #|  then see "Picture quality"
  #|pick quality "High"
  #|  then value quality "High"
  #|  then far status link.quality "high" within 10s
  #|key escape
  #|  then gone "Picture quality"
