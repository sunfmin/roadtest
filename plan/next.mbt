///|
/// An undo that is open.
#derive(Eq, Debug)
pub(all) struct Way {
  id : Int64
  device : String
  what : String
  /// Left on purpose, such as data aside, and not halfway.
  kept : Bool
}

///|
/// A finding by what `next` needs of it.
#derive(Eq, Debug)
pub(all) struct Known {
  id : Int32
  title : String
  case_id : String
  device : String
}

///|
/// All `next` reads. It keeps nothing: a new session goes on from here.
#derive(Debug)
pub(all) struct Now {
  kind : @run.Kind
  needs : Array[Need]
  /// The open undos, the next to be done first.
  ways : Array[Way]
  /// Findings said to be fixed in the version under test, on its devices.
  retests : Array[Known]
  /// Closed grave findings whose case is no flow of the project yet.
  unflowed : Array[Known]
  /// The project's flows, by name: a case with a flow of its name is played
  /// by it.
  flows : Array[String]
  /// How many findings of the project are not solved.
  unsolved : Int32
  /// What may be done to the run's device, and to its far side.
  tier : @device.Tier
  far_tier : @device.Tier?
  /// Whether any run was ever started.
  begun : Bool
  ended : Bool
  reported : Bool
}

///|
/// The one thing to do now.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct Next {
  /// What to do, in a sentence.
  what : String
  /// The command that does it, or records it once it is done; none when
  /// there is nothing to do.
  command : String?
  /// The page of the manual to read first, as a command; none when the
  /// command says it all.
  read : String?
}

///|
/// What to do now. Commands are written for `binary`.
pub fn Now::next(self : Now, binary : String) -> Next {
  let halfway = self.ways.filter(it => !it.kept)
  let aside = self.ways.filter(it => it.kept)
  let untried = self.needs.filter(it => !it.recorded)
  let unrecorded = self.needs.filter(it => {
    it.outcome is Failed && it.finding is None
  })
  let answer = (what, command, read) => {
    what,
    command: Some("\{binary} \{command}"),
    read,
  }
  let page = command => Some("\{binary} \{command} --help")
  let topic = (guide : @guide.Guide) => Some(guide.command(binary))
  let put_back = (way : Way, command : String) => {
    answer("Put `\{way.device}` back as it was: \{way.what}.", command, None)
  }
  let all_of = (way : Way) => "undo all --device \{way.device}"
  let next = match
    @run.turn(
      halfway=halfway.length(),
      retests=self.retests.length(),
      untried=untried.length(),
      unrecorded=unrecorded.length(),
      aside=aside.length(),
      unflowed=self.unflowed.length(),
      ended=self.ended,
      reported=self.reported,
    ) {
    Restore => put_back(halfway[0], "undo one \{halfway[0].id}")
    PutBack => put_back(aside[0], all_of(aside[0]))
    Retest => {
      let known = self.retests[0]
      let how = if self.flows.contains(flow_name(known.case_id)) {
        "play its flow, `\{binary} flow play \{flow_name(known.case_id)}`"
      } else {
        "follow the steps `\{binary} finding show \{known.id}` answers"
      }
      answer(
        "Test finding \{known.id} again on `\{known.device}`, \{known.title}: \{how}. Then record what became of it.",
        "finding retest \{known.id} --outcome <passed|failed>",
        topic(Fixing),
      )
    }
    Try => self.try_case(untried[0], binary)
    Record => {
      let need = unrecorded[0]
      let id = need.case_id.unwrap_or("")
      answer(
        "The case `\{id}` failed and has no finding. Doubt the script before the app; when it is the app, record a finding with `\{binary} finding add`, as `\{@guide.Guide::WriteFinding.command(binary)}` says, then name it on the case.",
        "result \{id} --outcome failed --finding <ID>",
        topic(Doubt),
      )
    }
    End => {
      let untested = if self.untested() is Some(named) {
        " Untested is not passed, and keeps the verdict from `ready`: \{named}.\{self.to_try_again()}"
      } else {
        ""
      }
      let what = match self.kind {
        Full =>
          "Every required case is recorded: \{self.counted()}.\{untested} Then end the run, which writes its verdict into the project."
        Quick =>
          "Recorded so far: \{self.counted()}.\{untested} Try whatever else this version changed, recording each case with `\{binary} result`. Then end the run."
      }
      answer(what, "run end", None)
    }
    Report =>
      answer(
        "Write the page for the person, in their language, and show it to them.",
        "report --language <en|zh-Hans>",
        topic(Telling),
      )
    MakeFlow => {
      let known = self.unflowed[0]
      answer(
        "Finding \{known.id} was grave and is closed: make its case `\{known.case_id}` a flow of the project, so that it is never missed again.",
        "flow record \{flow_name(known.case_id)}",
        page("flow"),
      )
    }
    Rest if !self.begun =>
      {
        what: "No run was ever started here. Get the devices and the project ready; a run is then started by a person's word, or by an agent told to release.",
        command: None,
        read: topic(Begin),
      }
    Rest if self.unsolved > 0 =>
      {
        what: "\{self.over()} Findings not solved: \{self.unsolved}. Hand each to whoever changes the app, `\{binary} finding list` names them; once a version holds a fix, say so with `\{binary} finding waiting`, and start a run of it.",
        command: None,
        read: topic(Fixing),
      }
    Rest =>
      {
        what: "\{self.over()} A new run is started by a person's word, or by an agent told to release.",
        command: None,
        read: page("run"),
      }
  }
  // What was left on purpose is never out of sight, whatever comes first.
  if aside.is_empty() || next.command == Some("\{binary} \{all_of(aside[0])}") {
    return next
  }
  let named = aside
    .map(way => {
      "`\{way.device}`: \{way.what}, by `\{binary} undo one \{way.id}`"
    })
    .join("; ")
  let when = if self.ended {
    ""
  } else {
    ", each as soon as its case is over, the app under test only once the run has ended"
  }
  { ..next, what: "\{next.what} Still to put back\{when}: \{named}.", }
}

///|
/// The required cases by their outcome, such as `2 passed, 3 untested`.
fn Now::counted(self : Now) -> String {
  if self.needs.is_empty() {
    return "none"
  }
  @run.Outcome::all()
  .filter_map(outcome => {
    let count = self.needs.filter(it => it.outcome == outcome).length()
    if count > 0 {
      Some("\{count} \{@help.Table::code(outcome)}")
    } else {
      None
    }
  })
  .join(", ")
}

///|
/// The required cases that are untested, by id, an area without a case by
/// its name; `None` when there is none.
fn Now::untested(self : Now) -> String? {
  let named = self.needs
    .filter(it => it.outcome is Untested)
    .map(it => {
      match it.case_id {
        Some(id) => "`\{id}`"
        None => "the area `\{@help.Table::code(it.area)}`, which has no case"
      }
    })
  if named.is_empty() {
    None
  } else {
    Some(named.join(", "))
  }
}

///|
/// What a case of `need` does to its device, as far as its area says: any
/// one of these will do. None where the area does not say, such as for a far
/// side that may be old already.
fn Need::acts(self : Need) -> Array[@device.Act] {
  match self.area {
    FirstUse => [MoveData]
    Upgrade => [Install]
    Main => [Play]
    Trouble =>
      @device.Condition::all().map(condition => @device.Act::Disturb(condition))
    Figures => [Read]
    MixedVersions | FarWithoutApp => []
  }
}

///|
/// Why the tier of its device keeps `need` from being tried in this run, as
/// the words after its name: the whole of it, or all but one trouble; `None`
/// when nothing does.
fn Now::barred(self : Now, need : Need) -> String? {
  let (tier, whose) = match (need.on, self.far_tier) {
    (Far, Some(tier)) => (tier, "far side")
    _ => (self.tier, "device")
  }
  let acts = need.acts()
  let allowed = acts.filter(act => !(tier.permits(act, agreed=true) is Never))
  let code = @help.Table::code(tier)
  if allowed.length() == acts.length() {
    None
  } else if allowed is [Disturb(only), ..] {
    Some(
      "of all troubles the tier `\{code}` allows only `\{@help.Table::code(only)}`, with its person's yes; any other needs another device, a `free` one",
    )
  } else {
    Some(
      "the tier `\{code}` of this run's \{whose} does not allow what this needs: it takes another device, a `free` one",
    )
  }
}

///|
/// Which of the untested cases are worth another try in this run, and which
/// need another device.
fn Now::to_try_again(self : Now) -> String {
  let open : Array[String] = []
  let barred : Map[String, Array[String]] = Map([])
  for need in self.needs {
    guard need.outcome is Untested && need.case_id is Some(id) else { continue }
    match self.barred(need) {
      Some(why) => barred.get_or_init(why, () => []).push("`\{id}`")
      None => open.push("`\{id}`")
    }
  }
  let parts = []
  if !open.is_empty() {
    parts.push(
      " Try again what can be tried now: \{open.join(", ")}. Record each again.",
    )
  }
  for why, ids in barred {
    parts.push(" \{ids.join(", ")}: \{why}.")
  }
  parts.join("")
}

///|
/// What is said of a run that has ended, with its page written.
fn Now::over(self : Now) -> String {
  match self.untested() {
    Some(named) =>
      "The run is over, and this stayed untested: \{named}. Only another run can test it."
    None => "Nothing is left to do in the last run."
  }
}

///|
fn Now::try_case(self : Now, need : Need, binary : String) -> Next {
  let area = @help.Table::code(need.area)
  guard need.case_id is Some(id) else {
    return {
      what: "The project has no case for the area `\{area}`: \{need.situation} Write one into `\{@project.path}`, or one that says in `does_not_apply` why this app needs none.",
      command: Some("\{binary} project check"),
      read: Some("\{binary} project --help"),
    }
  }
  // Recorded, and still to be tried: on another build than the run's.
  let again = match need.why {
    Some(why) => " What was recorded of it does not count: \{why}"
    None => ""
  }
  let bar = match self.barred(need) {
    Some(why) =>
      " First: \{why}. Where that is so, record it `untested` with that reason."
    None => ""
  }
  let first = "Case `\{id}` (`\{area}`). \{sentence(need.situation)} What should be seen: \{sentence(need.expected)}\{again}\{bar}"
  if self.flows.contains(flow_name(id)) {
    {
      what: "\{first} Play its flow, then record what became of it: `\{binary} result \{id} --outcome <passed|failed|untested>`.",
      command: Some("\{binary} flow play \{flow_name(id)}"),
      read: None,
    }
  } else if need.area is Figures {
    {
      what: "\{first} Measure, compare with `\{binary} measure compare`, then record it: `\{binary} result \{id} --outcome <passed|failed|untested>`.",
      command: Some("\{binary} measure take"),
      read: Some(@guide.Guide::Figures.command(binary)),
    }
  } else {
    {
      what: "\{first} Try it in the app as its user would, then record what became of it.",
      command: Some(
        "\{binary} result \{id} --outcome <passed|failed|untested> --why <TEXT>",
      ),
      read: Some(
        match need.area {
          FirstUse | Upgrade => @guide.Guide::NewUser.command(binary)
          Trouble => @guide.Guide::Trouble.command(binary)
          MixedVersions | FarWithoutApp =>
            @guide.Guide::TwoDevices.command(binary)
          Main | Figures => "\{binary} result --help"
        },
      ),
    }
  }
}

///|
/// `text` with a full stop at its end, when it has none.
fn sentence(text : String) -> String {
  let text = text.trim().to_owned()
  if text.has_suffix(".") || text.has_suffix("。") || text.has_suffix("!") {
    text
  } else {
    "\{text}."
  }
}

///|
/// The name of the flow that plays the case `id`: the same, with a `-` for
/// each `.`, which a flow's name has none of.
pub fn flow_name(id : String) -> String {
  id.replace_all(old=".", new="-")
}
