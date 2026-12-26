///|
/// The binary's name, as its messages write it.
pub let binary : String = "roadtest"

///|
/// What `doctor` found this machine lacks, which tests that leaves out, and
/// the fix. No finding of a run: that is a problem of the app.
#derive(Eq, Debug)
pub(all) struct Lack {
  finding : String
  leaves_out : String
  fix : String
}

///|
/// Why `roadtest` refused a command.
#derive(Eq, Debug)
pub(all) enum Refusal {
  /// The arguments do not parse.
  Usage
  /// The store cannot be opened, read or written.
  BadStore
  /// The store is at a version newer than this binary knows.
  StoreNewer
  /// `changes --since` names a cursor older than the changes kept.
  CursorExpired
  /// A step on this machine or a device failed.
  Failed
  /// The device is not registered.
  UnknownDevice
  /// The name is taken by a device registered otherwise.
  DeviceExists
  /// The tier of the device does not allow the act.
  TierForbids
  /// A change to the device has not been put back.
  UndoOpen
  /// The device does not answer.
  Unreachable
  /// An iPhone lacks what the command needs.
  NotOnIphone
  /// No command prints the password the device asks for.
  NoPassword
  /// The project has no file that describes its app.
  NoProject
  /// The file that describes the app has faults.
  BadProject
  /// The command needs an open run, and there is none.
  NoRun
  /// The project has no flow of that name, or the name is none.
  NoFlow
  /// A flow has faults, and nothing of it was played.
  BadFlow
  /// A run is open already, and one is at a time.
  RunOpen
  /// The run, the case or the finding named is not there.
  NotThere
  /// A finding lacks a part, or names what is not there.
  BadFinding
  /// The finding may not go from where it stands to where it was sent.
  FindingStays
  /// The package holds no such app, or not the project's.
  BadPackage
  /// Another build than the run is of is on its device, or in the package.
  OtherBuild
  /// A flow was played, and a step of it failed. Its answer has the steps.
  FlowFailed
  /// A flow was played to a step that could not be tried, or proved nothing.
  FlowUntested
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  [
    Usage,
    BadStore,
    StoreNewer,
    CursorExpired,
    Failed,
    UnknownDevice,
    DeviceExists,
    TierForbids,
    UndoOpen,
    Unreachable,
    NotOnIphone,
    NoPassword,
    NoProject,
    BadProject,
    NoRun,
    NoFlow,
    BadFlow,
    RunOpen,
    NotThere,
    BadFinding,
    FindingStays,
    BadPackage,
    OtherBuild,
    FlowFailed,
    FlowUntested,
  ]
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  match self {
    Usage => "usage"
    BadStore => "bad_store"
    StoreNewer => "store_newer"
    CursorExpired => "cursor_expired"
    Failed => "failed"
    UnknownDevice => "unknown_device"
    DeviceExists => "device_exists"
    TierForbids => "tier_forbids"
    UndoOpen => "undo_open"
    Unreachable => "unreachable"
    NotOnIphone => "not_on_iphone"
    NoPassword => "no_password"
    NoProject => "no_project"
    BadProject => "bad_project"
    NoRun => "no_run"
    NoFlow => "no_flow"
    BadFlow => "bad_flow"
    RunOpen => "run_open"
    NotThere => "not_there"
    BadFinding => "bad_finding"
    FindingStays => "finding_stays"
    BadPackage => "bad_package"
    OtherBuild => "other_build"
    FlowFailed => "flow_failed"
    FlowUntested => "flow_untested"
  }
}

///|
pub impl @help.Table for Refusal with fn help(self) {
  match self {
    Usage =>
      "The arguments do not parse: the message names what is wrong, and the command's `--help` says what it takes."
    BadStore =>
      "The store (`--db`, `ROADTEST_DB`) cannot be opened, read or written: the message names the file and SQLite's reason."
    StoreNewer =>
      "The store is at a version newer than this binary knows: upgrade `roadtest`; an older binary never writes it."
    CursorExpired =>
      "`changes --since` names a cursor older than the changes the store keeps: read the store whole again, then follow on from the cursor it answers."
    Failed =>
      "A step on this machine or a device failed: the message says which, and why."
    UnknownDevice =>
      "No device of that name is registered, and one that is not is never touched."
    DeviceExists =>
      "A device of that name is registered already, and otherwise."
    TierForbids =>
      "The device's tier does not allow it. Only the person whose device it is may raise its tier."
    UndoOpen =>
      "The device is not as it was: a change to it has not been put back, or a later one rests on it. The fix names what puts it back."
    Unreachable => "The device does not answer."
    NotOnIphone =>
      "It is done on a Mac only: this version cannot do it on an iPhone."
    NoPassword => "The device's password is needed, and no command prints it."
    NoProject => "There is no `roadtest/app.json` where the project should be."
    BadProject =>
      "The project's `roadtest/app.json` is not as `project --help` says; each fault is named."
    NoRun => "The command works on the open run's devices, and no run is open."
    NoFlow =>
      "The project has no `roadtest/flows/<name>.flow`, or the name is not of letters, digits, `-` and `_`."
    BadFlow =>
      "A flow has faults, each named with its line: nothing of it was played."
    RunOpen =>
      "A run is open already, and one is at a time: go on with it (`roadtest next`), or end it."
    NotThere =>
      "The run, the case or the finding named is not there: the message says where it was looked for."
    BadFinding =>
      "The finding lacks a part, or names what is not there: one fault for each, all at once."
    FindingStays =>
      "The finding may not make this move from where it stands: the message says why, the fix what comes first."
    BadPackage =>
      "The package cannot be read, or its app is not the project's by its bundle identifier or its signature: the device was not touched."
    OtherBuild =>
      "The run is of one build, and this is another: the message names both, the fix says how to go on."
    FlowFailed =>
      "`flow play` or `flow record` played the flow, and a step of it failed. No refusal: the answer has every step beside `error` and `faults`."
    FlowUntested =>
      "The same, where no step failed and one could not be tried, or no check proves anything: nothing is known of the app by it."
  }
}

///|
/// One reason a command was refused: its code, what happened, its fix.
#derive(Eq, Debug)
pub(all) struct Fault {
  code : Refusal
  message : String
  fix : String
}

///|
/// What a command answers: it prints its words (`words`), or its one JSON
/// object with `--json`. Its lists are
/// `FixedArray`s: `moon prove` 0.1.20261207 cannot read an `Array` in an
/// enum's payload.
#derive(Eq, Debug)
pub(all) enum Answer {
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Lack])
  /// `changes`' answer: each change after `--since`, and the store's cursor
  /// to follow on from. Each change is its JSON as text: `moon prove`
  /// cannot read a `Json`.
  Changes(changes~ : FixedArray[String], cursor~ : String)
  /// `db export`'s answer: the whole store, its JSON as text.
  Exported(store~ : String)
  /// What a command given `--dry-run` answers, whichever it is: `would` is
  /// its answer had it been done, one JSON object as text. Nothing was.
  /// `needs_yes` is what to ask the person whose Mac it is before it is.
  DryRun(would~ : String, needs_yes~ : String?)
  /// A refusal, naming every fault at once.
  Refused(error~ : String, faults~ : FixedArray[Fault])
  /// `device add` and `remove`: the device, whether the store changed, and
  /// the commands that take that back.
  DeviceSet(
    device~ : @device.Device,
    changed~ : Bool,
    undo~ : FixedArray[String],
  )
  /// `device list`: the registered devices.
  Devices(devices~ : FixedArray[@device.Device], cursor~ : String)
  /// `device check`: whether it answers, its system, else why not.
  DeviceChecked(
    name~ : String,
    answers~ : Bool,
    system~ : String?,
    why~ : String?,
  )
  /// `project check`: where the project is, and its app, JSON as text.
  Project(dir~ : String, app~ : String)
  /// `flow check`: each flow with its number of steps, JSON as text.
  FlowsChecked(flows~ : String)
  /// `flow play` and `record`: what became of each step, JSON as text, and
  /// why the flow did not pass, when it did not.
  FlowPlayed(played~ : String, fault~ : Fault?)
  /// `evidence take`: what was taken of each device, JSON as text.
  EvidenceTaken(evidence~ : String)
  /// `measure take`: the run's figures and its bare line, JSON as text.
  Measured(measured~ : String)
  /// `measure compare`: the figures beside the release's, JSON as text.
  Compared(compared~ : String)
  /// `undo list`: the open undos, the next to be done first.
  Undos(undos~ : FixedArray[@journal.Undo], cursor~ : String)
  /// `undo one`, `undo all`: the undos it did, and those still open.
  Undone(done~ : FixedArray[@journal.Undo], left~ : FixedArray[@journal.Undo])
  /// `app version`: the app on a device, JSON as text.
  AppShown(app~ : String)
  /// `state status`: where the app's data is, JSON as text.
  StateShown(state~ : String)
  /// `run show`: a run with its cases and its verdict, JSON as text.
  RunShown(run~ : String)
  /// `next`: the one thing to do now, the command for it, and the page to
  /// read first.
  Next(what~ : String, command~ : String?, read~ : String?)
  /// `finding list`: the findings not solved, JSON as text.
  Unsolved(unsolved~ : String, cursor~ : String)
  /// `finding show`: one finding whole, JSON as text.
  FindingShown(finding~ : String)
  /// A write of `run`, `result`, `finding`, `report`, `app`, `state` or
  /// `disturb`: what it wrote, one JSON object as text, whether anything changed, the commands that take
  /// it back, and, where none do, why.
  Written(
    written~ : String,
    changed~ : Bool,
    undo~ : FixedArray[String],
    irreversible~ : String?,
  )
}

///|
/// An exit code: 0 for an answer, 1 to 125 for a refusal, so it never reads
/// as a signal or a shell's own code. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct ExitCode {
  code : Int32
}

///|
/// The only way to make an exit code: `moon prove` refuses one past 125.
pub fn ExitCode::new(
  code : Int32,
) -> ExitCode where {
  proof_require: 0 <= code && code <= 125,
} {
  { code, }
}

///|
/// The code, for the process to exit with.
pub fn ExitCode::get(self : ExitCode) -> Int32 {
  self.code
}

///|
/// The exit code a command refused for this reason exits with.
pub fn Refusal::exit_code(
  self : Refusal,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Usage => ExitCode::new(2)
    BadStore => ExitCode::new(3)
    StoreNewer => ExitCode::new(4)
    CursorExpired => ExitCode::new(5)
    Failed => ExitCode::new(7)
    UnknownDevice => ExitCode::new(8)
    DeviceExists => ExitCode::new(9)
    TierForbids => ExitCode::new(10)
    UndoOpen => ExitCode::new(11)
    Unreachable => ExitCode::new(12)
    NotOnIphone => ExitCode::new(13)
    NoPassword => ExitCode::new(14)
    NoProject => ExitCode::new(15)
    BadProject => ExitCode::new(16)
    NoRun => ExitCode::new(17)
    NoFlow => ExitCode::new(18)
    BadFlow => ExitCode::new(19)
    RunOpen => ExitCode::new(20)
    NotThere => ExitCode::new(21)
    BadFinding => ExitCode::new(22)
    FindingStays => ExitCode::new(23)
    BadPackage => ExitCode::new(24)
    OtherBuild => ExitCode::new(25)
    FlowFailed => ExitCode::new(26)
    FlowUntested => ExitCode::new(27)
  }
}

///|
/// The answer when the arguments did not parse: `message` says why; its fix
/// points at the help of `command`, the command they name, else the index.
pub fn Answer::usage(message : String, command? : String) -> Answer {
  let help = match command {
    Some(command) => "\{binary} \{command} --help"
    None => "\{binary} --help"
  }
  Answer::refuse(
    Usage,
    message,
    "run `\{help}`, then the command with what it takes",
  )
}

///|
/// The answer refusing for `code`: `message` says what happened, `fix` what
/// to do.
pub fn Answer::refuse(code : Refusal, message : String, fix : String) -> Answer {
  Refused(error=message, faults=[{ code, message, fix, }])
}

///|
/// The answer refusing for each of `faults`, which are not none.
pub fn Answer::refuse_all(faults : Array[Fault]) -> Answer {
  Refused(
    error=faults.map(fault => fault.message).join("; "),
    faults=FixedArray::from_array(faults),
  )
}

///|
/// The exit code: derived here, from the first fault's refusal.
pub fn Answer::exit_code(
  self : Answer,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(1)
      }
    FlowPlayed(fault=Some(fault), ..) => fault.code.exit_code()
    _ => ExitCode::new(0)
  }
}
