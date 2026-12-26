///|
/// The registered device `name`, once its tier allows `act`: every command
/// that touches a device gets it here and nowhere else. One not registered
/// is refused `unknown_device`, one whose tier forbids `act`
/// `tier_forbids`, unless its person `agreed` to this call and that is
/// enough.
fn World::device(
  self : World,
  name : String,
  act : @device.Act,
  agreed~ : Bool = false,
) -> @device.Device raise {
  let device = self.registered(name)
  if device.refusal(act, agreed~) is Some((message, fix)) {
    refuse(TierForbids, message, fix)
  }
  device
}

///|
/// The registered device `name`, whatever is to be done with it.
fn World::registered(self : World, name : String) -> @device.Device raise {
  match self.store.read(tx => device_row(tx, name)) {
    Some((device, _)) => device
    None =>
      refuse(
        UnknownDevice,
        "no device `\{name}` is registered",
        "run `\{@core.binary} device list` for those that are; a new one is registered by its person's word",
      )
  }
}

///|
/// The process at work, as `ps` tells it from any other, even one that has
/// its number later: `<pid> <when it started>`.
async fn World::me(self : World) -> String {
  let ran = piped(
    ["/bin/sh", "-c", "ps -o pid=,lstart= -p $PPID"],
    b"",
    self.env_of_ps(),
  )
  ran.out.trim().to_owned()
}

///|
/// Whether the process [World::me] named `owner` still runs.
async fn World::at_work(self : World, owner : String) -> Bool {
  if owner == "" {
    return false
  }
  let pid = owner.split(" ").next().unwrap_or("")
  let ran = piped(
    ["ps", "-o", "pid=,lstart=", "-p", pid.to_owned()],
    b"",
    self.env_of_ps(),
  )
  ran.out.trim() == owner
}

///|
/// The environment `ps` writes one same time in, whoever asks.
fn World::env_of_ps(self : World) -> Map[String, String] {
  let env = self.env.copy()
  env["LC_ALL"] = "C"
  env["TZ"] = "UTC"
  env["PATH"] = "/usr/bin:/bin"
  env
}

///|
/// Refuses `undo_open` while `device` has an undo left halfway, by an ended
/// command or one still at work.
async fn World::unblocked(self : World, device : String) -> Unit {
  let open = self.store
    .read(tx => open_undos(tx, Some(device)))
    .filter(undo => undo.state.blocks())
  let working = []
  for undo in open {
    if self.at_work(undo.owner) {
      working.push(undo.id)
    }
  }
  if @journal.refusal(open, device~, binary=@core.binary, at_work=undo => {
      working.contains(undo.id)
    })
    is Some((message, fix)) {
    refuse(UndoOpen, message, fix)
  }
}

///|
/// One change to a device and its way back: each program is safe to run
/// twice, and runs on the device by [World::run].
priv struct Change {
  /// What is changed, as a person reads it: "the app's data is aside".
  what : String
  /// Reads what is changed: the same answer before and after says it is as
  /// it was. It exits 0 whatever it finds.
  read : Array[String]
  /// Puts it back.
  back : Array[String]
  /// Then deletes the copy kept for `back`; empty when there is none.
  clean : Array[String]
  /// Whether `back` reads the device's password on its stdin.
  password : Bool
  /// Whether a change that came to its end is left, until its undo or the
  /// command that puts it back; else it is put back at once.
  left : Bool
}

///|
/// How long reading, changing or putting back may take on a device, in
/// seconds: an app's data may be large, and all of it is read twice.
let undo_limit : Int32 = 600

///|
/// Changes `device` by `body`, its way back written first: the device is
/// read, the undo committed, and only then does `body` run. A `body` that
/// fails is put back at once; so is one whose change is not `left`. Where
/// that cannot be done the undo stays open and the refusal says so. This is
/// the only way a command changes a device.
async fn[T] World::change(
  self : World,
  device : @device.Device,
  act : @device.Act,
  change : Change,
  body : async () -> T,
  agreed~ : Bool = false,
  expected? : String,
) -> T {
  self.change_from(device, act, change, agreed~, expected?, _ => body())
}

///|
/// Gives the change the very reading committed to the store. A move can
/// then verify that the copies still match it before moving anything.
async fn[T] World::change_from(
  self : World,
  device : @device.Device,
  act : @device.Act,
  change : Change,
  body : async (String) -> T,
  agreed~ : Bool = false,
  expected? : String,
) -> T {
  if self.device(device.name, act, agreed~) != device {
    refuse(
      UndoOpen,
      "the registration of `\{device.name}` changed during this command",
      "check which device is registered, then the command again",
    )
  }
  self.unblocked(device.name)
  let prior = self.store.read(tx => open_undos(tx, Some(device.name)))
  let before = self.must(
    device,
    change.read,
    what="reading what is to be changed",
    limit=undo_limit,
  )
  // The way back was chosen from a previous reading. It must still
  // describe exactly what we are about to record.
  if expected is Some(was) && before != was {
    refuse(
      Failed,
      "the state of `\{device.name}` changed before it could be recorded",
      "check its current state before trying again",
    )
  }
  let owner = self.me()
  // Two commands at once: the store lets one of them in.
  let undo = self.store.write(dry_run=false, tx => {
      guard device_row(tx, device.name) is Some((there, _)) &&
        there == device &&
        !prior.iter().any(undo => undo.state.blocks()) &&
        open_undos(tx, Some(device.name)) == prior else {
        return None
      }
      Some(add_undo(tx, device.name, change, before, owner))
    }).0
  guard undo is Some(undo) else {
    refuse(
      UndoOpen,
      "another command changed `\{device.name}` or its registration just now",
      "wait until it ends, then the command again",
    )
  }
  let mut stays : String? = None
  let answer = try {
    // Ended from outside, it puts the device back all the same.
    errdefer @async.protect_from_cancel(() => stays = self.put_back(undo))
    body(before)
  } catch {
    error if stays is Some(problem) => {
      let (code, why) = match error {
        Refuse(Refused(faults~, ..)) if faults.length() > 0 =>
          (faults[0].code, faults[0].message)
        error => (@core.Refusal::Failed, error.to_string())
      }
      refuse(
        code,
        "\{why}; and it could not be put back: \{problem}",
        "run `\{@core.binary} undo one \{undo.id}`",
      )
    }
    error => raise error
  }
  if change.left {
    self.store.write(dry_run=false, tx => {
      set_undo(tx, undo.id, undo.state.changed(left=true), owner="", problem="")
    })
    |> ignore
  } else if self.put_back(undo) is Some(problem) {
    refuse(
      UndoOpen,
      "it was done, and could not be put back: \{problem}",
      "run `\{@core.binary} undo one \{undo.id}`",
    )
  }
  answer
}

///|
/// Puts back what `undo` recorded, and closes it once the device is read
/// again and found as it was: then only is the kept copy deleted. Answers
/// why it could not be, and the undo stays open. A device already as it was
/// is left alone.
async fn World::put_back(self : World, undo : @journal.Undo) -> String? {
  let problem = self.try_back(undo) catch {
    Refuse(Refused(error~, ..)) => Some(error)
    error if @async.is_being_cancelled() => raise error
    error => Some(error.to_string())
  }
  self.store.write(dry_run=false, tx => {
    set_undo(
      tx,
      undo.id,
      undo.state.read_again(as_it_was=problem is None),
      owner="",
      problem=problem.unwrap_or(""),
    )
  })
  |> ignore
  problem
}

///|
async fn World::try_back(
  self : World,
  undo : @journal.Undo,
  again~ : Bool = true,
) -> String? {
  // Whatever its tier now says, what was changed is owed back.
  let device = self.registered(undo.device)
  if closed_for(undo) is Some(move_id) &&
    self.store.read(tx => {
      open_undos(tx, Some(device.name))
      .iter()
      .any(item => item.read is [.., "placed", id, _] && id == move_id)
    }) {
    return Some("the app or its data must be put back before opening it")
  }
  let as_it_was = async fn() {
    let now = self.must(
      device,
      [..undo.read],
      what="checking the device against its undo",
      limit=undo_limit,
    )
    now == undo.before
  }
  if !as_it_was() {
    let secret = if undo.password { Some(self.password(device)) } else { None }
    let ran = self.run(device, [..undo.back], limit=undo_limit, secret?)
    if !as_it_was() {
      return Some(
        if ran.code == 0 {
          "it was put back, and is not as it was"
        } else {
          "putting it back exited \{ran.code}: \{last_line(ran.err)}"
        },
      )
    }
  }
  let cleaned = if undo.clean.length() > 0 {
    Some(self.run(device, [..undo.clean], limit=undo_limit))
  } else {
    None
  }
  // A process left behind can act between the last read and clean.
  // Clean stops later acts but can succeed even after such a change.
  if !as_it_was() {
    if again {
      return self.try_back(undo, again=false)
    }
    return Some("the device changed again while its undo was being closed")
  }
  if cleaned is Some(ran) && ran.code != 0 {
    return Some(
      "it is back as it was, and its copy could not be deleted: \{last_line(ran.err)}",
    )
  }
  None
}
