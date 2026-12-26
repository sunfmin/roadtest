///|
/// `disturb`: puts a condition on a device.
async fn answer_disturb(
  world : World,
  condition~ : @device.Condition,
  device~ : String,
  seconds~ : Int32?,
  permission~ : @device.Permission?,
  project~ : String?,
  agreed~ : Bool,
  dry_run~ : Bool,
  asks~ : Ref[String?],
) -> @core.Answer {
  let device = world.device(
    device,
    Disturb(condition),
    agreed~,
    dry=(dry_run, asks),
  )
  let (_, app) = world.project(project)
  if condition.wrong_time(seconds) is Some(why) {
    return @core.Answer::usage(why, command="disturb")
  }
  if permission is Some(_) && !(condition is PermissionOff) {
    return @core.Answer::usage(
      "`--permission` is of `permission-off` alone",
      command="disturb",
    )
  }
  world.unblocked(device.name)
  let one = {
    world,
    device,
    condition,
    id: world.change_id(device),
    which: target(app),
    seconds: condition.time(seconds),
    agreed,
    dry_run,
  }
  match condition {
    Kill => one.kill()
    InputMethod => one.input_method()
    PermissionOff => one.permission_off(app, permission)
    Lock => one.lock()
    NetworkOff => one.network_off()
    Sleep => one.sleep()
  }
}

///|
/// One disturbance as it was asked for.
priv struct Trouble {
  world : World
  device : @device.Device
  condition : @device.Condition
  /// The change's name on the device.
  id : String
  /// Where the app is installed and how to recognize it.
  which : Array[String]
  /// How long it stays; until it is undone when `None`.
  seconds : Int32?
  agreed : Bool
  dry_run : Bool
}

///|
/// The answer: `read` is what the device showed while it was so.
fn Trouble::told(
  self : Trouble,
  read : String,
  changed~ : Bool = true,
) -> @core.Answer raise {
  let left = changed && self.seconds is None
  Written(
    written=Json::object({
      "disturbance": {
        "condition": ToJson::to_json(self.condition),
        "device": Json(self.device.name),
        "seconds": @help.nullable(self.seconds),
        "read": Json(read),
      },
    }).stringify(),
    changed~,
    undo=if left { self.world.put_back_by(self.device, self.id) } else { [] },
    irreversible=None,
  )
}

///|
/// The ordinary disturbances wait here and leave an undo only when
/// no time was given. Network and sleep carry their own return.
async fn Trouble::make(
  self : Trouble,
  verb : (String, Array[String]),
  answer : String,
  what~ : String,
  read~ : (String, Array[String]),
  back~ : (String, Array[String]),
  expected~ : String,
  password~ : Bool = false,
  first~ : async () -> Unit = () => (),
  fix? : String,
) -> @core.Answer {
  if self.dry_run {
    return self.told(answer)
  }
  let change = by_hand_change(
    self.id,
    what~,
    read~,
    back~,
    password~,
    left=self.seconds is None,
  )
  self.world.change(
    self.device,
    Disturb(self.condition),
    change,
    agreed=self.agreed,
    expected~,
    async fn(_) {
      first()
      self.world.by_hand(
        self.device,
        verb.0,
        [self.id, ..verb.1],
        what="the disturbance `\{@help.Table::code(self.condition)}`",
        limit=undo_limit,
        fix?,
      )
      |> ignore
      if self.seconds is Some(seconds) {
        @async.sleep(seconds * 1000)
      }
    },
  )
  self.told(answer)
}

///|
/// The app killed as by a crash; its way back opens it again.
async fn Trouble::kill(self : Trouble) -> @core.Answer {
  if !self.world.look(self.device, self.which).open {
    refuse(
      Failed,
      "the app is not open on `\{self.device.name}`: there is nothing to kill",
      "open it there, or play a flow, then the command again",
    )
  }
  self.make(
    ("kill", self.which),
    "its processes ended",
    what="the app was open, and was killed",
    read=("running", self.which),
    back=("open", self.which),
    expected="open\n",
  )
}

///|
/// Another input method chosen, of those its person has.
async fn Trouble::input_method(self : Trouble) -> @core.Answer {
  let found = self.world.asked(
    self.device,
    "input-look",
    [],
    what="reading its input methods",
  )
  guard found is { "now": String(now), "other": String(other), .. } else {
    refuse(
      Failed,
      "`\{self.device.name}` has one input method alone",
      "ask its person to add another, such as Pinyin: System Settings, Keyboard, Input Sources, Edit; until then record the case `untested`",
    )
  }
  self.make(
    ("input-other", [other, now]),
    "the input method is `\{other}`",
    what="the input method was `\{now}`, and is `\{other}`",
    read=("input", []),
    back=("input-back", [now, other]),
    expected="\{now}\n",
  )
}

///|
/// A permission of the app switched off by `macpermit`, on the device.
async fn Trouble::permission_off(
  self : Trouble,
  app : @project.App,
  permission : @device.Permission?,
) -> @core.Answer {
  let by_hand = "ask its person to switch it off for `\{app.name}` in System Settings, Privacy & Security, and on again after; `macpermit doctor` there says what it lacks to do it itself"
  let found = self.world.asked(
    self.device,
    "permit-look",
    self.which,
    what="reading the app's permissions",
    limit=undo_limit,
    fix=by_hand,
  )
  let state = (permission : @device.Permission) => {
    guard found is Object(holds) &&
      holds.get(permission.macpermit()) is Some(String(state)) else {
      return "absent"
    }
    state
  }
  let wanted = match permission {
    Some(permission) => [permission]
    None => @device.Permission::all().filter(it => state(it) != "absent")
  }
  // macOS has no way to a limited entry but a person's.
  if wanted.iter().any(it => state(it) == "limited") {
    refuse(
      Failed,
      "Accessibility is limited to some apps for `\{app.name}`: taken away, it could not be put back as it was",
      by_hand,
    )
  }
  let on = wanted
    .filter(it => state(it) == "on")
    .map(permission => permission.macpermit())
  if on.is_empty() {
    refuse(
      Failed,
      "`\{app.name}` has no such permission switched on on `\{self.device.name}`",
      "nothing is to be switched off: test it as it is, or ask its person to grant the permission first",
    )
  }
  let names = on.join(" and ")
  let which = [..self.which, ..on]
  self.make(
    ("permit-off", which),
    "\{names} off; the app sees it once it is opened again",
    what="the app's permission \{names} was on, and is off",
    read=("permits", which),
    back=("permit-on", which),
    expected=on.map(name => "\{name} on\n").join(""),
    fix=by_hand,
  )
}

///|
/// Check that the screen can be unlocked with nobody there: with the
/// `secret` all that it needs is tried, but nothing typed; without, for a dry
/// run, only what can be read is.
async fn Trouble::unlocks(self : Trouble, secret : Secret?) -> Unit {
  let see = async fn(verb, rest, secret : Secret?) {
    self.world.by_hand(
      self.device,
      verb,
      rest,
      what="seeing that the screen could be unlocked again",
      secret?,
      code=NoPassword,
      fix="ask its person to turn on Screen Sharing there (System Settings, General, Sharing) for their own user, and to install Cua Driver: the password is typed through both; until then record the case `untested`",
    )
    |> ignore
  }
  if secret is None {
    see("unlock-look", [], None)
  } else {
    see("can-unlock", [self.id], secret)
    see("can-type", [self.id], None)
  }
}

///|
async fn Trouble::screen(self : Trouble) -> String {
  self.world
  .by_hand(
    self.device,
    "screen",
    [self.id],
    what="reading whether the screen is locked",
  )
  .trim()
  .to_owned()
}

///|
async fn Trouble::lock(self : Trouble) -> @core.Answer {
  if self.screen() == "locked" {
    return self.told("the screen was locked already", changed=false)
  }
  let secret = self.secret()
  if self.dry_run {
    self.unlocks(None)
  }
  self.make(
    ("lock", []),
    "the screen is locked",
    what="the screen was unlocked, and is locked",
    read=("screen", []),
    back=("unlock", []),
    password=true,
    expected="unlocked\n",
    // In the change, so that what a check cut off leaves there is put away.
    first=() => self.unlocks(secret),
  )
}

///|
/// Waits until `verb` of [hand] says `done` on the device, which may be out
/// of reach meanwhile; answers the last it said when `limit` seconds are
/// over first.
async fn Trouble::until_said(
  self : Trouble,
  verb : String,
  done : (String) -> Bool,
  limit~ : Int32,
) -> String {
  let mut said = "it does not answer"
  @async.with_timeout_opt(limit * 1000, async fn() {
    while true {
      let now = Some(
        self.world.by_hand(
          self.device,
          verb,
          [self.id],
          what="reading what became of it",
          limit=20,
        ),
      ) catch {
        Refuse(Refused(faults~, ..)) if faults.length() > 0 &&
          faults[0].code is (Unreachable | Failed) => None
        error => raise error
      }
      if now is Some(now) {
        said = now
        if done(now) {
          break
        }
      }
      @async.sleep(1000)
    }
  })
  |> ignore
  said
}

///|
/// The network off for a time. A process of the device's own has the way
/// back before it cuts, and needs nobody to reach it.
async fn Trouble::network_off(self : Trouble) -> @core.Answer {
  let seconds = self.seconds.unwrap_or(0)
  let found = self.world.asked(
    self.device,
    "net-look",
    [],
    what="reading its network",
  )
  let things = []
  if found is Array(found) {
    for thing in found {
      if thing is String(thing) {
        things.push(thing)
      }
    }
  }
  if things.is_empty() {
    refuse(
      Failed,
      "`\{self.device.name}` has no network on to cut",
      "test it as it is, or ask its person to join a network",
    )
  }
  let names = things
    .map(thing => {
      match thing.split_once(":") {
        Some((_, name)) => name.to_owned()
        None => thing
      }
    })
    .join(", ")
  let read = "\{names} off for \{seconds} s, then on again"
  if self.dry_run {
    return self.told(read)
  }
  // Wi-Fi's power is its user's; another service is an administrator's.
  let secret = if things.iter().all(thing => thing.has_prefix("wifi:")) {
    None
  } else {
    self.administers()
  }
  let change = by_hand_change(
    self.id,
    what="the network (\{names}) was on, and is off",
    read=("net", things),
    back=("net-back", things),
    password=secret is Some(_),
    left=false,
  )
  let expected = things.map(thing => "\{thing} on\n").join("")
  self.world.change(self.device, Disturb(NetworkOff), change, expected~, _ => {
    self.world.by_hand(
      self.device,
      "net-cut",
      [self.id, seconds.to_string(), ..things],
      what="setting the network's way back",
      secret?,
    )
    |> ignore
    let said = self.until_said(
      "net-said",
      said => said == "back" || said.has_prefix("failed"),
      limit=seconds + 150,
    )
    if said != "back" {
      refuse(
        Failed,
        "the network of `\{self.device.name}` was not cut and brought back: \{said}",
        "see to its network there, then `\{@core.binary} undo list` for what is still to be put back",
      )
    }
  })
  self.told(read)
}

///|
/// The device's password; `None` in a dry run, which asks for none and only
/// sees that there is a command for it.
async fn Trouble::secret(self : Trouble) -> Secret? {
  if self.dry_run {
    password_command(self.device) |> ignore
    None
  } else {
    Some(self.world.password(self.device))
  }
}

///|
/// The device's password, once it is seen to be an administrator's there. A
/// dry run only reads whether its user is one.
async fn Trouble::administers(self : Trouble) -> Secret? {
  let secret = self.secret()
  self.world.by_hand(
    self.device,
    if secret is Some(_) {
      "can-admin"
    } else {
      "admin-look"
    },
    [],
    what="acting as an administrator",
    secret?,
    code=NoPassword,
    fix="ask its person to make the user it is reached as an administrator, or for the right password command; until then record the case `untested`",
  )
  |> ignore
  secret
}

///|
/// The device asleep for a time: when it wakes is set on it first.
async fn Trouble::sleep(self : Trouble) -> @core.Answer {
  let seconds = self.seconds.unwrap_or(0)
  let read = "asleep, and awake again after \{seconds} s"
  let secret = self.administers()
  let locked = self.screen()
  let asks = self.world.asked(
    self.device,
    "asks-after-sleep",
    [],
    what="reading whether it asks for a password after sleep",
  )
  let unlocking = locked == "unlocked" && asks is True
  if self.dry_run {
    if unlocking {
      self.unlocks(None)
    }
    return self.told(read)
  }
  let change = by_hand_change(
    self.id,
    what="it was awake and its screen \{locked}, and it sleeps",
    read=("awake", []),
    back=("sleep-back", [locked]),
    password=true,
    left=false,
  )
  let expected = "\{locked}, wake not set\n"
  self.world.change(self.device, Disturb(Sleep), change, expected~, _ => {
    if unlocking {
      self.unlocks(secret)
    }
    self.world.by_hand(
      self.device,
      "sleep",
      [self.id, seconds.to_string()],
      what="setting when it wakes",
      secret?,
    )
    |> ignore
    let slept = self.until_said(
      "slept",
      said => said == "yes",
      limit=seconds + 120,
    )
    if slept != "yes" {
      refuse(
        Failed,
        "`\{self.device.name}` did not sleep and wake as it was told: \{if slept == "no" { "it stayed awake" } else { slept }}",
        "see to it on the device: `pmset -g assertions` there names what keeps it awake; one that does not answer needs its person to wake it",
      )
    }
  })
  self.told(read)
}
