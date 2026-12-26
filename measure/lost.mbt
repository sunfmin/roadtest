///|
/// Why a figure was not measured. The answer says it with its details, the
/// report in its reader's language.
#derive(Eq, Debug)
pub(all) enum Lost {
  /// The device's tier does not allow closing and opening the app.
  NoReopening
  /// The app was open already, so its start could not be timed.
  Running
  /// The app was closed, and might not be opened.
  Closed
  /// Its first window did not show in time.
  NoWindow
  /// The minute was over before its turn.
  NoTime
  /// It could not be read.
  Unread
}

///|
/// Every one, in no order that matters.
pub fn Lost::all() -> Array[Lost] {
  [NoReopening, Running, Closed, NoWindow, NoTime, Unread]
}

///|
/// How the store keeps it.
pub fn Lost::code(self : Lost) -> String {
  match self {
    NoReopening => "no_reopening"
    Running => "running"
    Closed => "closed"
    NoWindow => "no_window"
    NoTime => "no_time"
    Unread => "unread"
  }
}

///|
/// The one kept as `code`; `None` for what is none.
pub fn Lost::read(code : String) -> Lost? {
  Lost::all().iter().find_first(it => it.code() == code)
}
