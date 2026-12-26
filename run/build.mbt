///|
/// What identifies a build of the app: two of one version are told apart
/// by the signature of their code.
#derive(Eq, Debug)
pub(all) struct Build {
  version : String
  /// The build number, for an app that has one.
  number : String?
  /// The hash its code signature holds, one for each processor it is built
  /// for; of its files where no signature covers them.
  signature : String
}

///|
/// The app on a device at one moment.
#derive(Eq, Debug)
pub(all) enum Seen {
  There(Build)
  /// It was not installed.
  Absent
  /// The device could not be read, and why.
  Unread(String)
}

///|
/// What the device of a run held as the run ended.
#derive(Eq, Debug)
pub(all) enum AtEnd {
  /// The run has not ended, so what it will end on is not known.
  StillOpen
  /// The build the run is of.
  Tested
  /// Another one, or none.
  Another
  /// It could not be read, so nothing shows that it was the one tested.
  Unknown
}

///|
/// Why what was recorded beside `self` does not count for a run of `version`,
/// whose build is `build` once one was seen; `None` when it counts. Only the
/// very build of the run counts.
pub fn Seen::uncounted(
  self : Seen,
  version~ : String,
  build~ : Build?,
) -> String? {
  match self {
    There(one) if build == Some(one) => None
    There(one) if one.version == version =>
      Some(
        "It was tried on another build of \{version}, and what this run passed was passed by other code: end the run, and start a new one for that build.",
      )
    There(one) =>
      Some("It was tried on \{one.version}, and the run is of \{version}.")
    Absent =>
      Some(
        "The app was not installed on the run's device when it was recorded.",
      )
    Unread(_) =>
      Some(
        "The app on the run's device could not be read when it was recorded, so nothing shows which build it was.",
      )
  }
}

///|
/// What a run of `version` whose build is `build` ended on.
pub fn Seen::at_end(self : Seen, version~ : String, build~ : Build?) -> AtEnd {
  match self {
    Unread(_) => Unknown
    _ => if self.uncounted(version~, build~) is None { Tested } else { Another }
  }
}

///|
/// The build a run of `version` is of, once `self` is seen: the first of that
/// version, and that one until the run ends.
pub fn Seen::settles(self : Seen, version~ : String, build~ : Build?) -> Build? {
  match (build, self) {
    (None, There(one)) if one.version == version => Some(one)
    _ => build
  }
}

///|
/// A build is `{"version", "build", "signature"}`.
pub impl ToJson for Build with fn to_json(self) {
  {
    "version": Json(self.version),
    "build": @help.nullable(self.number),
    "signature": Json(self.signature),
  }
}

///|
/// What was seen is the build, `{"installed": false}`, or
/// `{"unread": "<why>"}`.
pub impl ToJson for Seen with fn to_json(self) {
  match self {
    There(build) => Json(build)
    Absent => { "installed": false }
    Unread(why) => { "unread": Json(why) }
  }
}

///|
/// Reads what [Seen] writes; anything else is a device not read.
pub fn Seen::read(json : Json) -> Seen {
  match json {
    { "version": String(version), "signature": String(signature), .. } =>
      There({
        version,
        number: if json is { "build": String(number), .. } {
          Some(number)
        } else {
          None
        },
        signature,
      })
    { "installed": False, .. } => Absent
    { "unread": String(why), .. } => Unread(why)
    _ => Unread("no build was recorded")
  }
}
