///|
/// One device a flow is played on or read on.
priv struct Side {
  device : @device.Device
  cua : Cua
  app : @project.App
  /// How long an `own` device must have been idle before a step takes its
  /// front, and how long to wait for that, in milliseconds.
  quiet : Int32
  patience : Int32
  /// What the step being played cost its person: how long it waited for the
  /// device to be idle, in milliseconds, and whether it took the front.
  mut waited : Int32
  mut fronted : Bool
  /// How long the driver took to carry its act out, in milliseconds.
  mut acted : Int32
}

///|
/// How long an `own` device has to be left alone before its front is taken.
let quiet : Int32 = 10000

///|
/// How long a step waits for that before it is untested.
let patience : Int32 = 120000

///|
/// How long to sleep between two looks at the app.
let every : Int32 = 150

///|
/// How long an app brought to the front gets to enable what it disables
/// behind.
let settle : Int32 = 500

///|
/// What became of one step.
priv enum Came {
  Passed
  /// Its failure, and what was read instead.
  Failed(@flow.Failure, String)
  /// It could not be tried, and why.
  Untested(String)
  /// A step before it did not pass.
  NotPlayed
}

///|
/// One step as it was played.
priv struct Played {
  step : @flow.Step
  came : Came
  /// From the first look for its control until its result was read.
  ms : Int32
  /// The check that was not so, by its line.
  line : Int32
  /// The likelier cause of its failure, and why.
  cause : (@flow.Cause, String)?
  /// What was already so before the act, which then proves little.
  already : Bool
  /// It showed that something came to be so: a check that was not so before
  /// the act or, of a step that only waits, at the first look.
  proves : Bool
  /// How much of `ms` the driver took for the act, it waited for the devices
  /// to be left alone, and it waited for the result; the rest it looked for
  /// the control.
  acted : Int32
  waited : Int32
  resulted : Int32
  /// It took the front of a device.
  fronted : Bool
}

///|
/// Raised where a step ends without passing.
priv suberror Stop {
  Stop(Came)
}

///|
/// Milliseconds since `start`.
fn since(start : Int64) -> Int32 {
  (@async.now() - start).to_int()
}

///|
/// Runs `call`, its time counted as the driver's for the act.
async fn[T] Side::acting(self : Side, call : async () -> T) -> T {
  let start = @async.now()
  defer {
    self.acted += since(start)
  }
  call()
}

///|
/// The app's process on this side; the step fails when it is not running.
async fn Side::pid(self : Side) -> Int32 {
  match self.cua.pid(self.app.bundle_id) {
    Some(pid) => pid
    None =>
      raise Stop(Failed(NotRunning, "the app is not running on this device"))
  }
}

///|
/// Waits until this side's front may be taken: at once on a `free` device; on
/// an `own` one once its person has left it alone.
async fn Side::may_front(self : Side) -> Unit {
  match self.device.tier.permits(Play, agreed=false) {
    Now => ()
    Never =>
      raise Stop(Untested("a `connect` device is only read, never pressed"))
    WhenIdle => {
      let start = @async.now()
      let waited = self.waited
      defer {
        self.waited = waited + since(start)
      }
      while self.cua.world.idle(self.device) < self.quiet {
        guard since(start) < self.patience else {
          raise Stop(
            Untested(
              "the step needs the front, and the keyboard and mouse were in use for \{self.patience / 1000} s",
            ),
          )
        }
        @async.sleep(if self.patience < 1000 { self.patience } else { 1000 })
      }
    }
  }
}

///|
/// Brings the app to the front, once this side's front may be taken, and lets
/// it settle there: some controls are disabled only while it is behind.
async fn Side::to_front(self : Side) -> Unit {
  self.may_front()
  let pid = self.pid()
  let windows = self.cua.windows(pid)
  guard windows.get(0) is Some((window, _)) else {
    raise Stop(
      Failed(NotFound, "the app shows no window to bring to the front"),
    )
  }
  self.fronted = true
  self.acting(() => {
    self.cua.to_front(pid, window)
    @async.sleep(settle)
  })
}

///|
/// Presses the app's status item or, by `titles`, an item of its menu.
///
/// The driver reaches it in front only, and what it answers says little: the
/// menu it opened is read. The icon is pressed once, since one with no menu
/// acts by the press.
async fn Side::status_item(
  self : Side,
  titles : FixedArray[String],
  limit : @flow.Limit,
) -> Unit {
  // Looks until `pick` finds its entry, or the limit is up.
  let look : async ((@flow.Screen) -> @flow.FoundEntry) -> @flow.Entry = pick => {
    let start = @async.now()
    for ;; {
      match pick(self.cua.screen(self.pid())) {
        Entry(entry) => return entry
        NoEntry(failure, why) => {
          let pause = limit.pause(since(start), every)
          if pause == 0 {
            raise Stop(Failed(failure, why))
          }
          @async.sleep(pause)
        }
      }
    }
  }
  look(screen => screen.status_item()) |> ignore
  self.may_front()
  // The wait may have been long: what was read before it is old.
  let icon = look(screen => screen.status_item())
  let pid = self.pid()
  self.fronted = true
  let sent = self.acting(() => self.cua.open(pid, icon))
  // An open menu holds the app and the person's screen: never left behind.
  let close : async () -> Bool = () => {
    let screen = self.cua.screen(pid)
    if screen.status_item() is Entry(icon) && screen.is_open(icon) {
      self.cua.close_menu(pid, icon.window)
      true
    } else {
      false
    }
  }
  if titles.length() == 0 {
    if !close() && !sent {
      raise Stop(Failed(Refused, "the driver could not press the status item"))
    }
    return
  }
  try {
    for depth in 0..<titles.length() {
      // Each reading retires the tokens of the last, so the way down is
      // walked again on each.
      let item = look(screen => {
        let mut at = screen.status_item()
        for title in titles[:depth + 1] {
          match at {
            Entry(parent) =>
              at = if screen.is_open(parent) {
                screen.item(parent, title)
              } else {
                NoEntry(NotFound, "no menu is open to look for \"\{title}\" in")
              }
            NoEntry(_, _) => break
          }
        }
        at
      })
      if depth + 1 == titles.length() {
        self.acting(() => self.cua.choose(pid, item))
      } else {
        self.acting(() => self.cua.open(pid, item)) |> ignore
      }
    }
  } catch {
    Stop(_) | NotSent(..) as error => {
      (close() |> ignore) catch {
        Stop(_) | NotSent(..) => ()
        error => raise error
      }
      raise error
    }
    error => raise error
  }
  // The driver also says "sent" of a choice the menu did not take. Whether it
  // did is for the step's result to say; the menu is closed in any case.
  // It gets a while to go by itself: the key that closes it would also close
  // a dialog the item opened.
  for _ in 0..<4 {
    @async.sleep(settle / 2)
    let screen = self.cua.screen(pid) catch {
      // The item may have ended the app.
      NotSent(..) => return
      error => raise error
    }
    guard screen.status_item() is Entry(icon) && screen.is_open(icon) else {
      return
    }
  }
  close() |> ignore
}

///|
/// Sends the step's act to `control` or, for a key with none, to a window.
async fn Side::send(
  self : Side,
  pid : Int32,
  screen : @flow.Screen,
  act : @flow.Act,
  control : @flow.Control?,
  delivery : Delivery,
) -> Unit {
  match (act, control) {
    (Press(_) | PressFirst(_), Some(control)) =>
      self.cua.press(pid, control, delivery)
    (Pick(_, value) | Set(_, value), Some(control)) =>
      self.cua.set(pid, control, value, delivery)
    (Type(_, text), Some(control)) =>
      self.cua.type_(pid, control, text, delivery)
    (TypeSecret(name), Some(control)) => {
      guard control.secure else {
        raise Stop(Failed(NotSecure, "\"\{name}\" shows what is typed into it"))
      }
      let secret = self.cua.world.password(self.device)
      self.cua.type_secret(pid, control, secret, delivery)
    }
    (Key(held, key, _), control) => {
      let window = match control {
        Some(control) => control.window
        None =>
          if screen.windows.length() > 0 {
            screen.windows[0]
          } else {
            raise Stop(
              Failed(NotFound, "the app shows no window to send a key to"),
            )
          }
      }
      let held = held
        .split("+")
        .filter(held => held != "")
        .map(held => held.to_owned())
        .collect()
      self.cua.key(pid, window, control, held, key, delivery)
    }
    (_, _) => ()
  }
}

///|
/// The control an act is for, and what it must be able to do.
fn wanted(act : @flow.Act) -> (String, @flow.Need)? {
  match act {
    Press(name) => Some((name, ToPress))
    Pick(name, _) => Some((name, ToPick))
    Set(name, _) => Some((name, ToSet))
    Type(name, _) | TypeSecret(name) => Some((name, ToType))
    Key(_, _, Some(name)) => Some((name, ToKey))
    PressFirst(_) | Key(_, _, None) | Menu(_) | StatusItem(_) | Wait => None
  }
}

///|
/// Does the step's act once: looks until its control is there and can be
/// used, then sends it. A refusal sends nothing, so trying again after one
/// never acts twice.
async fn Side::act(self : Side, step : @flow.Step) -> Unit {
  if step.act is Wait {
    return
  }
  if step.act is StatusItem(titles) {
    self.status_item(titles, step.limit)
    return
  }
  let start = @async.now()
  let mut fronted = false
  let mut delivery = Behind
  let mut busy = false
  for ;; {
    let pid = self.pid()
    let screen = self.cua.screen(pid)
    let found = match (step.act, wanted(step.act)) {
      (Menu(path), _) =>
        match screen.windows.get(0) {
          None =>
            Err(
              (
                @flow.Failure::OutOfReach,
                "the app shows no window, and the driver reaches a menu only by one",
              ),
            )
          Some(window) =>
            match self.acting(() => self.cua.menu(pid, window, path)) {
              None => return
              Some(failure) => Err(failure)
            }
        }
      (PressFirst(names), _) =>
        match screen.first(names, ToPress) {
          One(control) => Ok(Some(control))
          NotOne(failure, why) => Err((failure, why))
        }
      (_, None) => Ok(None)
      (_, Some((name, need))) =>
        match screen.find(name, need) {
          One(control) => Ok(Some(control))
          NotOne(failure, why) => Err((failure, why))
        }
    }
    let (failure, why) = match found {
      Ok(control) =>
        try
          self.acting(() => self.send(pid, screen, step.act, control, delivery))
        catch {
          NotSent(code~, front=true, ..) if delivery is Behind &&
            code != "stale_element_token" => {
            self.may_front()
            self.fronted = true
            delivery = Front
            continue
          }
          // It may have been sent all the same: never sent twice.
          NotSent(code="driver_failed", why~, ..) =>
            raise Stop(Failed(Refused, why))
          NotSent(code~, why~, ..) => {
            busy = code == "user_busy"
            (@flow.Failure::Refused, why)
          }
          error => raise error
        } noraise {
          _ => return
        }
      Err(failure) => failure
    }
    let pause = step.limit.pause(since(start), every)
    if pause == 0 {
      // Disabled perhaps only because the app is behind: the driver does not
      // tell the two apart, the front does.
      if failure is Disabled && !fronted {
        self.to_front()
        fronted = true
        continue
      }
      raise Stop(
        if busy && failure is Refused {
          Untested("the keyboard and mouse were in use the whole time")
        } else {
          Failed(failure, why)
        },
      )
    }
    @async.sleep(pause)
  }
}

///|
/// What one check reads now, on this side.
async fn Side::judge(self : Side, check : @flow.Check) -> @flow.Seen {
  if check is Status(_, _) {
    check.judge(
      @flow.Screen::read([]),
      self.cua.world.status(self.device, self.app),
    )
  } else {
    let screen = self.cua.screen(self.pid())
    check.judge(screen, Unread("the status was not asked for"))
  }
}

///|
/// The side a check is read on.
fn read_on(expect : @flow.Expect, here : Side, far : Side?) -> Side raise {
  if expect.far {
    match far {
      Some(far) => far
      None =>
        raise Stop(Untested("the check is on the far side, and there is none"))
    }
  } else {
    here
  }
}

///|
/// Whether everything the step wants is so already. What cannot be read is
/// not.
async fn already(step : @flow.Step, here : Side, far : Side?) -> Bool {
  for expect in step.expects {
    let seen = read_on(expect, here, far).judge(expect.check) catch {
      Stop(_) | NotSent(..) => return false
      error => raise error
    }
    if !seen.so {
      return false
    }
  }
  true
}

///|
/// Whether the app's status and its window contradict each other on what
/// `failed` wants: another check of the step wants the same of the other of
/// the two, on the same side, and has it.
async fn contradicted(
  step : @flow.Step,
  failed : @flow.Expect,
  here : Side,
  far : Side?,
) -> Bool {
  for other in step.expects {
    if other.far == failed.far && other.check.same_of_other(failed.check) {
      let seen = read_on(other, here, far).judge(other.check) catch {
        Stop(_) | NotSent(..) => continue
        error => raise error
      }
      if seen.so {
        return true
      }
    }
  }
  false
}

///|
/// Plays one step to its result: `trouble` is called once when it fails, at
/// once, and takes the evidence. `passed` says on which build the very flow
/// passed before.
async fn play_step(
  step : @flow.Step,
  first : Bool,
  here : Side,
  far : Side?,
  passed : String?,
  trouble : async () -> Unit,
) -> Played {
  let start = @async.now()
  let sides = match far {
    Some(far) => [here, far]
    None => [here]
  }
  for side in sides {
    side.waited = 0
    side.fronted = false
    side.acted = 0
  }
  let spent = (of : (Side) -> Int32) => {
    sides.fold(init=0, (sum, side) => sum + of(side))
  }
  // What of the time went to the act and to idle by when the act was sent.
  let mut sent_at : (Int64, Int32)? = None
  let mut turned = false
  let mut line = step.line
  let mut there = true
  let mut close = false
  let mut pending : @flow.Expect? = None
  let mut before : @flow.Screen? = None
  let mut was = false
  let came : Came = try {
    if !(step.act is Wait) {
      was = already(step, here, far)
      before = Some(here.cua.screen(here.pid()))
    }
    here.act(step)
    let sent = @async.now()
    sent_at = Some((sent, spent(side => side.acted + side.waited)))
    for expect in step.expects {
      line = expect.line
      let side = read_on(expect, here, far)
      let mut fronted = false
      for ;; {
        let seen = side.judge(expect.check)
        // What rests on a disabled control is not known until the app is in
        // front: it may be disabled only because it is behind.
        let doubted = seen.greyed && !fronted
        if seen.so && !doubted {
          break
        }
        let pause = expect.limit.pause(since(sent), every)
        if doubted && (seen.so || pause == 0) {
          side.to_front()
          fronted = true
          continue
        }
        if pause == 0 {
          there = seen.there
          close = seen.close
          pending = Some(expect)
          let failure : @flow.Failure = if expect.check is Status(_, _) &&
            side.cua.world.status(side.device, side.app) is Unread(_) {
            NoStatus
          } else {
            NotSo
          }
          raise Stop(Failed(failure, seen.seen))
        }
        turned = true
        @async.sleep(pause)
      }
    }
    Passed
  } catch {
    Stop(came) => came
    NotSent(why~, ..) => Failed(Refused, why)
    // The device cannot be reached, or no password can be had: that says
    // nothing of the app.
    Refuse(Refused(error~, ..)) => Untested(error)
    error => raise error
  }
  let ms = since(start)
  let waited = spent(side => side.waited)
  let acted = spent(side => side.acted)
  let resulted = match sent_at {
    Some((sent, before)) =>
      ms - (sent - start).to_int() - (acted + waited - before)
    None => 0
  }
  let fronted = sides.any(side => side.fronted)
  let cause = match came {
    Failed(failure, _) => {
      trouble()
      // Read again after the evidence: a result that came late is told apart
      // from one that never came.
      let late = match pending {
        Some(expect) =>
          read_on(expect, here, far).judge(expect.check).so catch {
            Stop(_) | NotSent(..) => false
            error => raise error
          }
        None => false
      }
      let moved = match before {
        Some(before) =>
          before.differs(here.cua.screen(here.pid())) catch {
            Stop(_) | NotSent(..) => true
            error => raise error
          }
        // A wait sends no act that could have been lost.
        None => true
      }
      let contradicts = match pending {
        Some(expect) if !late => contradicted(step, expect, here, far)
        _ => false
      }
      let known : @flow.Known = {
        failure,
        first,
        there,
        close,
        moved,
        late,
        passed,
        contradicts,
      }
      Some(known.cause())
    }
    _ => None
  }
  {
    step,
    came,
    ms,
    line,
    cause,
    already: was && came is Passed,
    proves: came is Passed && (if step.act is Wait { turned } else { !was }),
    acted,
    waited,
    resulted,
    fronted,
  }
}

///|
/// Plays a flow's steps in order, and stops at the first that does not pass:
/// what comes after it would be tried from a place the flow does not know.
async fn play(
  steps : FixedArray[@flow.Step],
  here : Side,
  far : Side?,
  passed? : String,
  trouble : async () -> Unit,
) -> Array[Played] {
  let out : Array[Played] = []
  let mut stopped = false
  for i, step in steps {
    if stopped {
      out.push({
        step,
        came: NotPlayed,
        ms: 0,
        line: step.line,
        cause: None,
        already: false,
        proves: false,
        acted: 0,
        waited: 0,
        resulted: 0,
        fronted: false,
      })
      continue
    }
    let played = play_step(step, i == 0, here, far, passed, trouble)
    stopped = !(played.came is Passed)
    out.push(played)
  }
  out
}

///|
/// How long ago the device's keyboard or mouse was used, in milliseconds; 0,
/// as if just now, when it cannot be told.
async fn World::idle(self : World, device : @device.Device) -> Int32 {
  let ran = self.run(
    device,
    ["/bin/sh", "-c", "ioreg -c IOHIDSystem -r -d 1"],
    limit=10,
  )
  for line in ran.out.split("\n") {
    if line.contains("\"HIDIdleTime\" = ") && line.find(" = ") is Some(at) {
      let nanoseconds = @string.parse_int64(line[at + 3:].trim()) catch {
        _ => 0
      }
      let ms = nanoseconds / 1000000
      return if ms > 86400000 { 86400000 } else { ms.to_int() }
    }
  }
  0
}

///|
/// The app's status on `device`, by the project's own command there.
async fn World::status(
  self : World,
  device : @device.Device,
  app : @project.App,
) -> @flow.Status {
  if app.status.is_empty() {
    return Unread("the project names no status command")
  }
  let ran = self.run(device, app.status, limit=10)
  if ran.code != 0 {
    return Unread("the status command exited \{ran.code}")
  }
  if @json.valid(ran.out) {
    Read(ran.out)
  } else {
    Unread("the status command answered no JSON")
  }
}
