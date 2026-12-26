///|
/// What a command does to a device: what its tier is asked about.
#derive(Eq, Debug)
pub(all) enum Act {
  /// Reads its state: the app's version, its status, a picture.
  Read
  /// Lets the app of another device connect to it.
  Connect
  /// Puts the app on it.
  Install
  /// Presses and types in the app, step by step.
  Play
  /// Takes the app off it.
  RemoveApp
  /// Moves the app's data away.
  MoveData
  /// Puts a disturbance on it.
  Disturb(Condition)
}

///|
/// What a tier says of an act.
#derive(Eq, Debug)
pub(all) enum Permit {
  /// At once.
  Now
  /// A step that needs the front waits until the person's keyboard and
  /// mouse have been idle.
  WhenIdle
  /// Not on this device.
  Never
}

///|
/// Whether a device of this tier allows `act`: the one place that says so,
/// which every command that acts on a device asks first. Only `free` allows
/// what takes something away or disturbs. Killing the app under test is not
/// allowed on `own` either, since its person may be using it, unless they
/// `agreed` to this one call: then what touches the app alone is, and still
/// nothing that disturbs the rest of their Mac.
pub fn Tier::permits(
  self : Tier,
  act : Act,
  agreed~ : Bool,
) -> Permit where {
  proof_ensure: result => connect(self) → never(result) || harmless(act),
  proof_ensure: result => {
    own(self) && at_once(result) && takes_away(act) → agreed && app_alone(act)
  },
  proof_ensure: result => {
    takes_away(act) →
    never(result) || free(self) || (own(self) && agreed && app_alone(act))
  },
  proof_ensure: result => free(self) → at_once(result),
} {
  match self {
    Free => Now
    Connect =>
      match act {
        Read | Connect => Now
        Install | Play | RemoveApp | MoveData | Disturb(_) => Never
      }
    Own =>
      match act {
        Read | Connect | Install => Now
        Play => WhenIdle
        RemoveApp | MoveData | Disturb(Kill) => if agreed { Now } else { Never }
        Disturb(_) => Never
      }
  }
}

///|
/// `act` as a refusal words it.
fn Act::words(self : Act) -> String {
  match self {
    Read => "reading its state"
    Connect => "connecting to it"
    Install => "installing the app"
    Play => "playing a flow"
    RemoveApp => "removing the app"
    MoveData => "moving the app's data"
    Disturb(condition) => "the disturbance `\{@help.Table::code(condition)}`"
  }
}

///|
/// A registered device. Only [Device::new] makes one, so its name and its
/// address are safe to give to a program as an argument.
#derive(Eq, Debug)
pub struct Device {
  name : String
  platform : Platform
  tier : Tier
  reach : Reach
  address : String?
  password_command : String?
}

///|
/// What `act` waits for on this device, and what to ask, where the yes of
/// its person would allow it and nothing else does; `None` where it is
/// allowed as it is, or never.
pub fn Device::needs_yes(self : Device, act : Act) -> (String, String)? {
  guard self.tier.permits(act, agreed=false) is Never &&
    !(self.tier.permits(act, agreed=true) is Never) else {
    return None
  }
  let ask = match act {
    MoveData =>
      "May I close the app on this Mac and put its data aside, so that it starts as for a new user? You cannot use it as yours meanwhile; your data comes back, checked, when I am done."
    RemoveApp =>
      "May I close the app on this Mac and remove it for a test? You cannot use it meanwhile; a checked copy is kept and put back when I am done."
    _ =>
      "May I kill the app on this Mac now, as a crash would? What you have not saved in it is lost; I open it again after."
  }
  Some(
    (
      "`\{self.name}` is the Mac its person works at (`\{@help.Table::code(self.tier)}`): \{act.words()} needs their yes, each time",
      "ask the person, in their language: \"\{ask}\" Only when they answer yes in this conversation, say so with this one command's `--agreed`; on a no, or no answer, record the case `untested` with that as its reason",
    ),
  )
}

///|
/// The refusal's message and fix where the device's tier does not allow
/// `act`, its person having `agreed` to this call or not; `None` where it
/// does. The fix is a person's word, never a command: where their yes would
/// do, it is what to ask them.
pub fn Device::refusal(
  self : Device,
  act : Act,
  agreed~ : Bool,
) -> (String, String)? {
  guard self.tier.permits(act, agreed~) is Never else { return None }
  if self.needs_yes(act) is Some(needed) {
    return Some(needed)
  }
  Some(
    (
      "`\{self.name}` is registered `\{@help.Table::code(self.tier)}`, which does not allow \{act.words()}",
      "use a device whose tier allows it, or record the case `untested` with this as its reason; only the person whose device it is may raise its tier",
    ),
  )
}

///|
/// The device as registered, or every fault of what was given.
pub fn Device::new(
  name~ : String,
  platform~ : Platform,
  tier~ : Tier,
  reach~ : Reach,
  address~ : String?,
  password_command~ : String?,
) -> Result[Device, Array[(String, String)]] {
  let faults = []
  if !plain(name, "-_") {
    faults.push(
      (
        "`\{name}` is no name for a device",
        "name it with letters, digits, `-` and `_`, a letter or digit first",
      ),
    )
  }
  match (platform, reach) {
    (Mac, Usb) =>
      faults.push(
        ("a Mac is not reached by `usb`", "give `--reach local` or `ssh`"),
      )
    (IPhone, Local | Ssh) =>
      faults.push(("an iPhone is reached by `usb` alone", "give `--reach usb`"))
    _ => ()
  }
  match (reach, address) {
    (Local, Some(_)) =>
      faults.push(("this Mac itself has no address", "leave `--address` out"))
    (Ssh, None) =>
      faults.push(
        (
          "a Mac over SSH needs its address", "give `--address user@host`, or its alias in the SSH configuration",
        ),
      )
    (Usb, None) =>
      faults.push(("an iPhone needs its identifier", "give it as `--address`"))
    (Ssh | Usb, Some(address)) if !plain(address, "-_.@:%") =>
      faults.push(
        (
          "`\{address}` is no address",
          "give `user@host` or an alias, of letters, digits and `-_.@:%`, a letter or digit first",
        ),
      )
    _ => ()
  }
  if password_command is Some(command) && prints_a_password(command) {
    faults.push(
      (
        "the password command would hold the password itself", "give a command that fetches it from where it is kept, such as a keychain",
      ),
    )
  }
  if faults.is_empty() {
    Ok({ name, platform, tier, reach, address, password_command, })
  } else {
    Err(faults)
  }
}

///|
/// Whether `text` is of letters, digits and the characters of `also`, a
/// letter or digit first: what no program reads as an option, and no shell
/// as anything but itself.
fn plain(text : String, also : String) -> Bool {
  for i, c in text {
    let letter = c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9')
    if !letter && (i == 0 || !also.contains_char(c)) {
      return false
    }
  }
  text != ""
}

///|
/// Whether `command` only prints what it was given, or is empty.
fn prints_a_password(command : String) -> Bool {
  if command.contains("\u{0}") {
    return true
  }
  let words = command
    .replace_all(old="\t", new=" ")
    .replace_all(old="\n", new=" ")
    .split(" ")
  for word in words {
    let name = word.trim().trim(chars="'\"\\")
    if name == "" || name.has_prefix("-") {
      continue
    }
    // Look through the usual wrappers, stopping at the provider itself.
    match name.split("/").to_array().last() {
      Some("command" | "builtin" | "exec" | "env" | "sh" | "bash" | "zsh") =>
        continue
      Some("echo" | "printf") => return true
      _ => return false
    }
  }
  true
}

///|
/// The device as an answer shows it, its fields as `device add` takes them.
pub impl ToJson for Device with fn to_json(self) {
  {
    "name": ToJson::to_json(self.name),
    "platform": ToJson::to_json(self.platform),
    "tier": ToJson::to_json(self.tier),
    "reach": ToJson::to_json(self.reach),
    "address": @help.nullable(self.address),
    "password_command": @help.nullable(self.password_command),
  }
}

///|
pub impl @json.FromJson for Device with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("a device is an object")
  }
  let need = key => object.get(key).unwrap_or(Json::null())
  let text = key => {
    match object.get(key) {
      Some(String(text)) => Some(text)
      _ => None
    }
  }
  match
    Device::new(
      name=text("name").unwrap_or(""),
      platform=@json.from_json(need("platform"), path~),
      tier=@json.from_json(need("tier"), path~),
      reach=@json.from_json(need("reach"), path~),
      address=text("address"),
      password_command=text("password_command"),
    ) {
    Ok(device) => device
    Err(faults) => raise path.error(faults.map(f => f.0).join("; "))
  }
}

///|
/// The command that registers the device again as it is: the undo of its
/// removal.
pub fn Device::add_command(self : Device, binary : String) -> String {
  let words = [
    binary,
    "device add",
    self.name,
    "--platform",
    @help.Table::code(self.platform),
    "--tier",
    @help.Table::code(self.tier),
    "--reach",
    @help.Table::code(self.reach),
  ]
  if self.address is Some(address) {
    words.push("--address")
    words.push(address)
  }
  if self.password_command is Some(command) {
    words.push("--password-command")
    words.push(quoted(command))
  }
  words.join(" ")
}

///|
/// `text` as one word that a remote or local shell (`sh`, `bash`, `zsh`,
/// `fish`) reads back as itself, whatever it holds: plain text bare, else in
/// single quotes, a `'` or `\` in double ones of its own.
pub fn quoted(text : String) -> String {
  if plain(text, "-_./:@%+=,") {
    return text
  }
  let out = StringBuilder()
  out.write_char('\'')
  for c in text {
    match c {
      '\'' => out.write_string("'\"'\"'")
      '\\' => out.write_string("'\"\\\\\"'")
      c => out.write_char(c)
    }
  }
  out.write_char('\'')
  out.to_string()
}

///|
/// The least and the most seconds a disturbance may be asked for, and how
/// long it stays when not asked: `None` until it is undone. One that cuts
/// the way to the device always ends by itself.
fn Condition::times(self : Condition) -> (Int32, Int32, Int32?) {
  match self {
    NetworkOff => (5, 600, Some(30))
    // macOS wants the time to wake at to be some way off.
    Sleep => (30, 3600, Some(60))
    Lock | Kill | InputMethod | PermissionOff => (1, 3600, None)
  }
}

///|
/// How long it stays, `seconds` what was asked for.
pub fn Condition::time(self : Condition, seconds : Int32?) -> Int32? {
  match seconds {
    None => self.times().2
    seconds => seconds
  }
}

///|
/// Why `seconds` is no time for it; `None` when it is.
pub fn Condition::wrong_time(self : Condition, seconds : Int32?) -> String? {
  let (least, most, _) = self.times()
  match seconds {
    Some(n) if n < least || n > most =>
      Some(
        "`\{@help.Table::code(self)}` is for \{least} to \{most} seconds, not \{n}",
      )
    _ => None
  }
}

///|
/// A permission `permission-off` can switch off.
#derive(Eq, Debug)
pub(all) enum Permission {
  Accessibility
  ScreenRecording
}

///|
/// Every permission, in the order the manual lists them.
pub fn Permission::all() -> Array[Permission] {
  [Accessibility, ScreenRecording]
}

///|
/// Its name in what `macpermit` answers.
pub fn Permission::macpermit(self : Permission) -> String {
  match self {
    Accessibility => "accessibility"
    ScreenRecording => "screen_recording"
  }
}

///|
pub impl @help.Table for Permission with fn code(self) {
  match self {
    Accessibility => "accessibility"
    ScreenRecording => "screen-recording"
  }
}

///|
pub impl @help.Table for Permission with fn help(self) {
  match self {
    Accessibility => "Accessibility: reading and pressing other apps."
    ScreenRecording => "Screen Recording: seeing the screen."
  }
}

///|
pub impl ToJson for Permission with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Permission with fn from_json(json, path) {
  @codes.read(Permission::all(), json, path, "permission")
}
