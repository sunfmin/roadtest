///|
/// Where an undo is. All but `Closed` are open.
#derive(Eq, Debug)
pub(all) enum State {
  /// Written before the change, which has not come to its end: its command
  /// is at work, or was cut off, or could not put it back.
  Halfway
  /// The change is whole and left on purpose, such as data aside, until it
  /// is put back.
  Kept
  /// The device was read again and found as it was.
  Closed
}

///|
/// Every state, in the order the manual lists them.
pub fn State::all() -> Array[State] {
  [Halfway, Kept, Closed]
}

///|
pub impl @help.Table for State with fn code(self) {
  match self {
    Halfway => "halfway"
    Kept => "kept"
    Closed => "closed"
  }
}

///|
pub impl @help.Table for State with fn help(self) {
  match self {
    Halfway =>
      "Its command is still at work, was cut off, or could not put the device back: until this is done, commands that change the device are refused."
    Kept =>
      "The change is whole and left on purpose, such as data aside, until it is put back."
    Closed => "The device was read again and found as it was."
  }
}

///|
pub impl ToJson for State with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for State with fn from_json(json, path) {
  @codes.read(State::all(), json, path, "state of an undo")
}

///|
/// The state once the change came to its end, `left` in place on purpose.
/// One not left stays halfway: only [State::read_again] closes it.
pub fn State::changed(
  self : State,
  left~ : Bool,
) -> State where {
  proof_ensure: result => closed(result) == closed(self),
  proof_ensure: result => kept(result) → left || kept(self),
} {
  match self {
    Halfway => if left { Kept } else { Halfway }
    Kept => Kept
    Closed => Closed
  }
}

///|
/// The state once the device was read again after its way back, `as_it_was`
/// or not: the only step that closes an undo.
pub fn State::read_again(
  self : State,
  as_it_was~ : Bool,
) -> State where {
  proof_ensure: result => closed(result) → as_it_was || closed(self),
  proof_ensure: result => as_it_was → closed(result),
  proof_ensure: result => kept(result) → false,
} {
  match self {
    Closed => Closed
    Halfway | Kept => if as_it_was { Closed } else { Halfway }
  }
}

///|
/// Whether an undo in this state refuses another command's change to its
/// device. One left on purpose does not: an install after data was put
/// aside is what it was put aside for.
pub fn State::blocks(
  self : State,
) -> Bool where {
  proof_ensure: result => result == halfway(self),
} {
  match self {
    Halfway => true
    Kept | Closed => false
  }
}

///|
/// One recorded way back from one change to a device, whole in itself: any
/// later command can do it. The programs run on the device, each safe to
/// run twice.
#derive(Eq, Debug)
pub(all) struct Undo {
  id : Int64
  /// The device changed.
  device : String
  /// What was changed, as a person reads it.
  what : String
  state : State
  /// What `read` answered before the change.
  before : String
  /// The program that reads what was changed.
  read : FixedArray[String]
  /// The program that puts it back.
  back : FixedArray[String]
  /// The program that then deletes what was kept for it; none when empty.
  clean : FixedArray[String]
  /// Whether `back` reads the device's password on its stdin.
  password : Bool
  /// The process at work on it; empty when none is.
  owner : String
  /// Why it could not be done the last time; empty when it was not tried.
  problem : String
  at : String
}

///|
/// The undo as an answer shows it. What it runs and what it read are left
/// out: they are for the tool.
pub impl ToJson for Undo with fn to_json(self) {
  {
    "id": Json::string(self.id.to_string()),
    "device": ToJson::to_json(self.device),
    "what": ToJson::to_json(self.what),
    "state": ToJson::to_json(self.state),
    "problem": if self.problem == "" {
      Json::null()
    } else {
      Json::string(self.problem)
    },
    "at": ToJson::to_json(self.at),
  }
}

///|
/// The undo as [ToJson] shows it, what it does not show empty.
pub impl @json.FromJson for Undo with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("id") is Some(String(id)) &&
    object.get("device") is Some(String(device)) &&
    object.get("what") is Some(String(what)) &&
    object.get("state") is Some(state) &&
    object.get("at") is Some(String(at)) else {
    raise path.error("an undo is an object")
  }
  {
    id: @string.parse_int64(id) catch {
      _ => raise path.error("an undo's `id` is a number as text")
    },
    device,
    what,
    state: @json.from_json(state, path~),
    before: "",
    read: [],
    back: [],
    clean: [],
    password: false,
    owner: "",
    problem: match object.get("problem") {
      Some(String(problem)) => problem
      _ => ""
    },
    at,
  }
}

///|
/// `undos` in the order they are done: the last recorded first, since a
/// later change was made on top of an earlier one.
pub fn order(undos : Array[Undo]) -> Array[Undo] {
  let undos = undos.copy()
  undos.sort_by((a, b) => b.id.compare(a.id))
  undos
}

///|
/// The refusal's message and fix where `open`, the open undos of `device`,
/// refuse a change to it; `None` where they do not. `at_work` says whether
/// an undo's command still runs.
pub fn refusal(
  open : Array[Undo],
  device~ : String,
  binary~ : String,
  at_work~ : (Undo) -> Bool,
) -> (String, String)? {
  for undo in order(open) {
    if undo.device != device || !undo.state.blocks() {
      continue
    }
    if at_work(undo) {
      return Some(
        (
          "another command is changing `\{device}` now: \{undo.what}",
          "wait until it ends, then the command again",
        ),
      )
    }
    return Some(
      (
        "`\{device}` is not as it was: an ended command left this halfway: \{undo.what}",
        "run `\{binary} undo all --device \{device}`, then the command again",
      ),
    )
  }
  None
}
