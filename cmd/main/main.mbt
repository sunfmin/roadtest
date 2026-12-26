///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Device
  Project
  Run
  Next
  Result
  App
  State
  Undo
  Disturb
  Flow
  Evidence
  Measure
  Finding
  Report
  Changes
  Db
  Help
}

///|
/// The device a command acts on.
fn device_arg(help : String, verbs~ : Array[String] = []) -> @help.Arg {
  @help.Arg::option("device", help~, value_name="NAME", field=Text, verbs~)
}

///|
/// The far side, for an app that works between two devices.
fn far_arg(verbs~ : Array[String] = []) -> @help.Arg {
  @help.Arg::option(
    "far",
    help="The far side: the registered device a result is read on, for an app that works between two.",
    value_name="NAME",
    field=Optional(Text),
    verbs~,
  )
}

///|
/// The project of a command that works without a run.
fn project_arg(verbs~ : Array[String] = []) -> @help.Arg {
  @help.Arg::option(
    "project",
    help="The directory of the app's repository, which holds `roadtest/`; when not given, the open run's, else the current one.",
    value_name="DIR",
    field=Optional(Text),
    verbs~,
  )
}

///|
impl @help.Command for Command with fn help(self) {
  match self {
    Doctor =>
      @help.CommandHelp::new(
        "doctor",
        group=by_the_agent,
        text=(
          #|Says what this machine lacks to run `roadtest`, which tests that leaves out, and the fix.
        ),
        args=[project_arg()],
      )
    Device =>
      @help.CommandHelp::new(
        "device",
        group=by_the_agent,
        text=(
          #|Registers the real devices tests may touch, each with the tier its person gave it.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("add", "Registers a device."),
            ("list", "Lists the registered devices."),
            ("remove", "Forgets a device; the device itself is not touched."),
            (
              "check", "Reads whether a device answers, and changes nothing on it.",
            ),
          ]),
          @help.Arg::positional(
            "name",
            help="The name it is registered by.",
            required=false,
            field=Text,
            verbs=["add", "remove", "check"],
          ),
          @help.Arg::option(
            "platform",
            help="What kind of device it is.",
            values=@codes.values(@device.Platform::all()),
            field=Code("@device.Platform"),
            verbs=["add"],
          ),
          @help.Arg::option(
            "tier",
            help="What may be done to it, as its person says.",
            values=@codes.values(@device.Tier::all()),
            field=Code("@device.Tier"),
            verbs=["add"],
          ),
          @help.Arg::option(
            "reach",
            help="How it is spoken to.",
            values=@codes.values(@device.Reach::all()),
            field=Code("@device.Reach"),
            verbs=["add"],
          ),
          @help.Arg::option(
            "address",
            help="Where it is: `user@host` or an SSH alias for `ssh`, the iPhone's identifier for `usb`.",
            field=Optional(Text),
            verbs=["add"],
          ),
          @help.Arg::option(
            "password-command",
            help="A command of this machine that prints the device's password; run only by a test that must type it. Never the password itself.",
            value_name="COMMAND",
            field=Optional(Text),
            verbs=["add"],
          ),
          @help.Arg::flag(
            "dry-run",
            help="Answer what it would do, and write nothing.",
            field=Switch,
            verbs=["add", "remove"],
          ),
        ],
      )
    Project =>
      @help.CommandHelp::new(
        "project",
        group=by_the_agent,
        text=(
          #|Reads what the app's repository says to test, `roadtest/app.json`, and names every fault in it.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("check", "Reads and checks the project's files, changing nothing."),
          ]),
          project_arg(),
        ],
      )
    Run =>
      @help.CommandHelp::new(
        "run",
        group=by_the_agent,
        text=(
          #|Starts, shows or ends a run: one go at testing one version of the app.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("start", "Starts a run of one version."),
            ("show", "Shows a run: its cases, outcomes and verdict."),
            ("end", "Ends the open run."),
          ]),
          @help.Arg::positional(
            "id",
            help="For `show`, the run; the open one, else the last, when not given.",
            required=false,
            field=Optional(Whole),
            verbs=["show"],
          ),
          @help.Arg::option(
            "kind",
            help="What the run is for.",
            values=@codes.values(@run.Kind::all()),
            field=Code("@run.Kind"),
            verbs=["start"],
          ),
          @help.Arg::option(
            "version",
            help="The version of the app under test.",
            field=Text,
            verbs=["start"],
          ),
          device_arg("The registered device the app is tested on.", verbs=[
            "start",
          ]),
          far_arg(verbs=["start"]),
          project_arg(verbs=["start"]),
        ],
      )
    Next =>
      @help.CommandHelp::new(
        "next",
        group=by_the_agent,
        text=(
          #|Answers the one thing to do now, with its command or the topic to read.
        ),
        args=[project_arg()],
      )
    Result =>
      @help.CommandHelp::new(
        "result",
        group=by_the_agent,
        text=(
          #|Records what became of a case of the open run.
        ),
        args=[
          @help.Arg::positional("case", help="The case, by its id.", field=Text),
          @help.Arg::option(
            "outcome",
            help="What became of it.",
            values=@codes.values(@run.Outcome::all()),
            field=Code("@run.Outcome"),
          ),
          @help.Arg::option(
            "why",
            help="Why it is untested, or what was seen.",
            value_name="TEXT",
            field=Optional(Text),
          ),
          @help.Arg::option(
            "finding",
            help="The finding a failed case left.",
            value_name="ID",
            field=Optional(Whole),
          ),
        ],
      )
    App =>
      @help.CommandHelp::new(
        "app",
        group=by_the_agent,
        text=(
          #|Installs or removes the app under test on a device, or reads its version there.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("install", "Installs the app from its package, as a user would."),
            ("remove", "Removes the app, once a verified copy is kept."),
            ("version", "Reads the version installed."),
          ]),
          @help.Arg::positional(
            "path",
            help="For `install`, the package that will be released.",
            required=false,
            field=Text,
            verbs=["install"],
          ),
          device_arg("The registered device."),
          project_arg(),
        ],
      )
    State =>
      @help.CommandHelp::new(
        "state",
        group=by_the_agent,
        text=(
          #|Moves the app's data on a device aside, so that it starts as for a new user, and puts it back.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("aside", "Moves the data to a verified copy."),
            ("restore", "Puts the data back and verifies it."),
            ("status", "Says what is aside, changing nothing."),
          ]),
          device_arg("The registered device."),
          project_arg(),
        ],
      )
    Undo =>
      @help.CommandHelp::new(
        "undo",
        group=by_the_agent,
        text=(
          #|Lists the open undos, or puts back what commands changed on devices, last first.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "Lists the open undos, the next to be done first."),
            ("all", "Does each open undo, last first."),
          ]),
          @help.Arg::option(
            "device",
            help="Only this device's; every device's when not given.",
            value_name="NAME",
            field=Optional(Text),
          ),
        ],
      )
    Disturb =>
      @help.CommandHelp::new(
        "disturb",
        group=by_the_agent,
        text=(
          #|Puts a device in trouble on purpose, for a time, with its way back set first.
        ),
        args=[
          @help.Arg::positional(
            "condition",
            help="The disturbance.",
            values=@codes.values(@device.Condition::all()),
            field=Code("@device.Condition"),
          ),
          device_arg("The registered device."),
          @help.Arg::option(
            "seconds",
            help="How long, before it is put back.",
            value_name="SECONDS",
            field=Optional(Whole),
          ),
          project_arg(),
        ],
      )
    Flow =>
      @help.CommandHelp::new(
        "flow",
        group=by_the_agent,
        text=(
          #|Checks, plays or records a flow: a file of steps, each checked by its result.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            (
              "check", "Reads the project's flows and names every fault, playing nothing.",
            ),
            ("play", "Plays a flow on the open run's devices."),
            ("record", "Writes a flow from what is done in the app."),
          ]),
          @help.Arg::positional(
            "name",
            help="The flow, by its file's name; for `check`, every flow when not given.",
            required=false,
            field=Optional(Text),
          ),
          project_arg(),
        ],
      )
    Evidence =>
      @help.CommandHelp::new(
        "evidence",
        group=by_the_agent,
        text=(
          #|Takes a quick series of pictures, and the app's status, from every device of a case.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("take", "Takes the pictures and the status now."),
          ]),
          device_arg("The registered device."),
          far_arg(),
          @help.Arg::option(
            "count",
            help="How many pictures of each device.",
            value_name="N",
            default="5",
            field=Whole,
          ),
          project_arg(),
        ],
      )
    Measure =>
      @help.CommandHelp::new(
        "measure",
        group=by_the_agent,
        text=(
          #|Measures the app beside its bare line, and compares its figures with another version's.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("take", "Measures the app on the open run's devices."),
            ("compare", "Compares the open run's figures with a version's."),
          ]),
          @help.Arg::option(
            "seconds",
            help="How long each repeat measures.",
            value_name="N",
            default="20",
            field=Whole,
            verbs=["take"],
          ),
          @help.Arg::option(
            "repeat",
            help="How many times, which the margin comes from.",
            value_name="N",
            default="5",
            field=Whole,
            verbs=["take"],
          ),
          @help.Arg::option(
            "against",
            help="The version to compare with.",
            value_name="VERSION",
            field=Text,
            verbs=["compare"],
          ),
          project_arg(),
        ],
      )
    Finding =>
      @help.CommandHelp::new(
        "finding",
        group=by_the_agent,
        text=(
          #|Records a problem so that another agent can see it again, and follows it to its retest.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("add", "Records a finding, read as one JSON object."),
            ("list", "Lists the findings not closed."),
            ("show", "Shows one finding whole."),
            ("waiting", "Says a version fixes it: it waits for its retest."),
            ("retest", "Records its own case played again on its own device."),
            ("withdraw", "Takes back a finding that was none."),
          ]),
          @help.Arg::positional(
            "id",
            help="The finding.",
            required=false,
            field=Whole,
            verbs=["show", "waiting", "retest", "withdraw"],
          ),
          @help.Arg::option(
            "from",
            help="The file holding the record; `-` is stdin.",
            value_name="PATH",
            default="-",
            field=Text,
            verbs=["add"],
          ),
          @help.Arg::option(
            "version",
            help="The version that holds the fix.",
            field=Text,
            verbs=["waiting"],
          ),
          @help.Arg::option(
            "outcome",
            help="What became of the retest: only `passed` closes the finding.",
            values=@codes.values([@run.Outcome::Passed, Failed]),
            field=Code("@run.Outcome"),
            verbs=["retest"],
          ),
          @help.Arg::option(
            "why",
            help="Why it is no finding.",
            value_name="TEXT",
            field=Text,
            verbs=["withdraw"],
          ),
        ],
      )
    Report =>
      @help.CommandHelp::new(
        "report",
        group=by_the_agent,
        text=(
          #|Writes the one page a person reads after a run, its verdict first, and answers its path.
        ),
        args=[
          @help.Arg::option(
            "language",
            help="The person's language, such as `en` or `zh-Hans`.",
            value_name="TAG",
            field=Optional(Text),
          ),
          project_arg(),
        ],
      )
    Changes =>
      @help.CommandHelp::new(
        "changes",
        group=by_the_agent,
        text=(
          #|Lists the store's changes after a cursor: reads the store, changes nothing.
          #|
          #|Every write that changed something appends one change per thing it changed, in its own transaction; a read answers the store's cursor beside its data. Read once whole, then `roadtest changes --since <its cursor>`, missing no change and seeing none twice.
          #|
          #|Answers `{"changes": [{"cursor": "…", "at": "…", "kind": "…", "id": "…", "from": … | null, "to": … | null}], "cursor": "…"}`: `from` is the thing's JSON before, `to` after, `null` for one created or deleted. Changes are kept for the retention the store's `store_config` holds, 30 days unless set; a `--since` older than that is refused `cursor_expired`.
        ),
        args=[
          @help.Arg::option(
            "since",
            help="A cursor `roadtest` answered; opaque. Every change kept when not given.",
            value_name="CURSOR",
            field=Optional(Text),
          ),
        ],
        json=true,
      )
    Db =>
      @help.CommandHelp::new(
        "db",
        group=by_the_agent,
        text=(
          #|Answers the store whole, so it is never a file only `roadtest` understands: reads it, changes nothing.
          #|
          #|`roadtest db export` answers `{"version": 1, "tables": {"<table>": [{"<column>": …}]}}`, `version` the schema's, every table by its rows.
        ),
        args=[
          @help.Arg::positional("verb", help="What of the store.", values=[
            ("export", "The whole store as JSON."),
          ]),
        ],
        json=true,
      )
    Help =>
      @help.CommandHelp::new(
        "help",
        group=by_the_agent,
        text="Shows one topic of this manual, or all of it.",
        args=[
          @help.Arg::positional(
            "topic",
            help="The topic, or `all` for the whole manual; none answers the index.",
            required=false,
          ),
        ],
        request=false,
      )
  }
}

///|
/// The binary's manual, assembled from the help written on each type.
fn manual() -> @help.Help[Command] {
  @help.Help::new(
    @core.binary,
    text=(
      #|Tests an installed macOS or iOS app on real devices before a release, for an agent: it installs, plays the app's flows, puts a device in trouble on purpose, reads the result where it shows, measures, puts everything back, and says whether the version is ready.
      #|
      #|It keeps its data in its own SQLite store, `$XDG_DATA_HOME/roadtest/roadtest.db` (`~/.local/share` when unset), or `--db`, or `ROADTEST_DB`; opening it migrates it. Every write is one `BEGIN IMMEDIATE` transaction, and its `--dry-run` runs it and rolls it back. A read answers the store's cursor, which `roadtest changes --since` follows on from.
      #|
      #|Every command answers in words on stdout, to be read as they are; with `--json`, one JSON object, for a program. Each command's page gives its answer as that object, whose fields its words hold too. A refusal in words is an `error:` and a `fix:` line for each fault; with `--json` it is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`. Its exit code, the same either way, is the first fault's; each code is one of:
      #|
      #|{table:refusal}
      #|
      #|What a program reads is JSON without the flag too: the commands `--json` names below.
      #|
      #|Run `roadtest doctor` first on a new host.
    ),
    args=[
      @help.Arg::option(
        "db",
        help="The SQLite store; made, with its directory, when first opened. `$XDG_DATA_HOME/roadtest/roadtest.db` when not given.",
        value_name="PATH",
        env="ROADTEST_DB",
      ),
    ],
    commands=[
      // in the order `help` lists them
      Doctor,
      Device,
      Project,
      Run,
      Next,
      Result,
      App,
      State,
      Undo,
      Disturb,
      Flow,
      Evidence,
      Measure,
      Finding,
      Report,
      Changes,
      Db,
      Help,
    ],
  ).table("refusal", @core.Refusal::all())
}

///|
/// Prints `answer` and exits with its code.
fn finish(answer : @core.Answer) -> Unit {
  @output.words(printed(answer))
  exit(answer)
}

///|
/// `answer` as this run prints it: in words, or its one JSON object when
/// its arguments ask for JSON or its command always answers it.
fn printed(answer : @core.Answer) -> String {
  if manual().json(@env.args()[1:].to_owned()) {
    ToJson::to_json(answer).stringify()
  } else {
    answer.words()
  }
}

///|
/// Exits with `answer`'s code, once it is printed.
fn exit(answer : @core.Answer) -> Unit {
  let code = answer.exit_code().get()
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Answers `help`: the index with no topic, else the topic, `all` the whole
/// manual.
fn help(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  let topic = value(args, "topic")
  let answer = try {
    if topic == "" {
      manual.index()
    } else {
      manual.topic_help(topic)
    }
  } catch {
    Faults(faults) => return finish(@core.Answer::usage(faults.join("; ")))
  }
  @output.markdown(answer)
}

///|
/// Entry point: parse argv into a `Request`, carry it to `handle`, print its
/// `Answer` with the exit code it derives.
async fn main {
  let argv = @env.args()[1:].to_owned()
  if argv == ["--version"] {
    @output.markdown("\{@core.binary} \{version}")
    return
  }
  let manual = manual()
  match manual.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) =>
      finish(@core.Answer::usage(why, command?=manual.command_named(argv)))
    Run(Help, args) => help(manual, args)
    // Every other command: its `Request`, read as its help declares it.
    Run(command, args) => {
      guard request(manual, command, args) is Some(request) else { return }
      finish(carry(request, args))
    }
  }
}

///|
/// `command`'s `Request`, read from `args` as its help declares each
/// field; `None` once the refusal of what it lacks is printed.
fn request(
  manual : @help.Help[Command],
  command : Command,
  args : @argparse.Matches,
) -> @core.Request? {
  let refused = match manual.request(command, args) {
    Ok(json) =>
      try {
        return Some(@json.from_json(json))
      } catch {
        error => error.to_string()
      }
    Err(why) => why
  }
  finish(@core.Answer::usage(refused))
  None
}

///|
/// The one value an argument was given; empty when it was given none.
fn value(args : @argparse.Matches, name : String) -> String {
  match args.values.get(name) {
    Some([value, ..]) => value
    _ => ""
  }
}

///|
/// Carries `request` to `handle`, in this process, on the store `--db`
/// names.
async fn carry(
  request : @core.Request,
  args : @argparse.Matches,
) -> @core.Answer {
  @service.handle(request, db=store(args))
}

///|
/// The store's path: `--db` or `ROADTEST_DB`, else in the XDG data directory.
fn store(args : @argparse.Matches) -> String {
  @db.path(value(args, "db"), name=@core.binary, env=@env.get_env_vars())
}
