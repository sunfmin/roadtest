///|
/// What kind of device it is.
#derive(Eq, Debug)
pub(all) enum Platform {
  Mac
  IPhone
}

///|
/// Every platform, in the order the manual lists them.
pub fn Platform::all() -> Array[Platform] {
  [Mac, IPhone]
}

///|
pub impl @help.Table for Platform with fn code(self) {
  match self {
    Mac => "mac"
    IPhone => "iphone"
  }
}

///|
pub impl @help.Table for Platform with fn help(self) {
  match self {
    Mac => "A Mac."
    IPhone => "An iPhone paired with this Mac."
  }
}

///|
pub impl ToJson for Platform with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Platform with fn from_json(json, path) {
  @codes.read(Platform::all(), json, path, "platform")
}

///|
/// What may be done to a device, as a person said when they registered it.
#derive(Eq, Debug)
pub(all) enum Tier {
  Free
  Connect
  Own
}

///|
/// Every tier, in the order the manual lists them.
pub fn Tier::all() -> Array[Tier] {
  [Free, Connect, Own]
}

///|
pub impl @help.Table for Tier with fn code(self) {
  match self {
    Free => "free"
    Connect => "connect"
    Own => "own"
  }
}

///|
pub impl @help.Table for Tier with fn help(self) {
  match self {
    Free => "Anything that can be put back."
    Connect =>
      "Only connect to it from another device, and read its state: nothing is installed, changed or pressed there."
    Own =>
      "The Mac its person works at: installing and playing flows, and nothing that interrupts them."
  }
}

///|
pub impl ToJson for Tier with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Tier with fn from_json(json, path) {
  @codes.read(Tier::all(), json, path, "tier")
}

///|
/// How a device is spoken to.
#derive(Eq, Debug)
pub(all) enum Reach {
  Local
  Ssh
  Usb
}

///|
/// Every reach, in the order the manual lists them.
pub fn Reach::all() -> Array[Reach] {
  [Local, Ssh, Usb]
}

///|
pub impl @help.Table for Reach with fn code(self) {
  match self {
    Local => "local"
    Ssh => "ssh"
    Usb => "usb"
  }
}

///|
pub impl @help.Table for Reach with fn help(self) {
  match self {
    Local => "This Mac itself."
    Ssh => "A Mac over SSH, at `--address`, with a key that asks nothing."
    Usb => "An iPhone, over the cable or network it is paired by."
  }
}

///|
pub impl ToJson for Reach with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Reach with fn from_json(json, path) {
  @codes.read(Reach::all(), json, path, "reach")
}

///|
/// A disturbance: a condition put on a device on purpose.
#derive(Eq, Debug)
pub(all) enum Condition {
  NetworkOff
  Lock
  Sleep
  Kill
  InputMethod
  PermissionOff
}

///|
/// Every condition, in the order the manual lists them.
pub fn Condition::all() -> Array[Condition] {
  [NetworkOff, Lock, Sleep, Kill, InputMethod, PermissionOff]
}

///|
pub impl @help.Table for Condition with fn code(self) {
  match self {
    NetworkOff => "network-off"
    Lock => "lock"
    Sleep => "sleep"
    Kill => "kill"
    InputMethod => "input-method"
    PermissionOff => "permission-off"
  }
}

///|
pub impl @help.Table for Condition with fn help(self) {
  match self {
    NetworkOff => "The device's network off."
    Lock => "The screen locked."
    Sleep => "The device asleep."
    Kill => "The app killed, as by a crash."
    InputMethod => "Another input method chosen."
    PermissionOff => "A permission of the app switched off."
  }
}

///|
pub impl ToJson for Condition with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Condition with fn from_json(json, path) {
  @codes.read(Condition::all(), json, path, "condition")
}
