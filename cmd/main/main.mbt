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
/// The person's yes to one call on the Mac they work at.
fn agreed_arg(verbs~ : Array[String] = []) -> @help.Arg {
  @help.Arg::flag(
    "agreed",
    help="The person whose Mac it is said yes to this, just now in this conversation; for this one call. Never pass it on your own, nor to see what happens: only after their yes.",
    field=Switch,
    verbs~,
  )
}

///|
/// The flag of a write that only answers what it would do.
fn dry_run_arg(verbs~ : Array[String] = []) -> @help.Arg {
  @help.Arg::flag(
    "dry-run",
    help="Write and change nothing: answer `\"dry_run\": true`, `\"written\": false`, and under `would` what the command would answer.",
    field=Switch,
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
          #|Run it first on a new host, and when a test could not be done. It opens the store, migrating it, and changes nothing else: it asks for no permission and runs no password command.
          #|
          #|It looks for Cua Driver with its two permissions, which flows and pictures need; `macpermit`; a registered device; each device over SSH; a password command where a disturbance would need one; an undo an ended command left halfway; and faults in the project's `roadtest/app.json`.
          #|
          #|A test it leaves out is recorded `untested` with that as its reason, never skipped in silence.
          #|
          #|## Answers
          #|
          #|`{"findings": [{"finding": "…", "leaves_out": "…", "fix": "…"}]}`, empty when nothing is missing. A permission is a person's to grant: ask for all of them at once, each with what it is for, as the fix says.
        ),
        args=[project_arg()],
      )
    Device =>
      @help.CommandHelp::new(
        "device",
        group=by_the_agent,
        text=(
          #|Registers the real devices tests may touch, each with the tier its person gave it.
          #|A device that is not registered is never touched. Register one only by its person's word, tier included: ask what may be done to it, and give exactly that. A refusal for the tier is no reason to register the device again with another.
          #|
          #|The registrations are in this host's store, never in a repository. A project's files say "the device" and "the far side", and a run says which these are.
          #|
          #|## Reaches
          #|
          #|- `local`: this Mac itself; no `--address`.
          #|- `ssh`: another Mac. `ssh` is run with no prompt, so its key and its host key must be accepted already: `ssh -o BatchMode=yes <address> true` ends well by hand first.
          #|- `usb`: an iPhone, by its identifier. What an iPhone cannot do yet is refused `not_on_iphone`.
          #|
          #|## A password
          #|
          #|`--password-command` is a command of this machine that prints the device's password, such as `security find-generic-password -w -s <item>`. It is run only when a test must type the password, and what it prints goes through a pipe to the one program that needs it: it is in no argument, no store, no answer and no log. A command that holds the password itself, by `echo`, is refused.
          #|
          #|## Answers
          #|
          #|- `add` and `remove`: `{"device": {"name", "platform", "tier", "reach", "address", "password_command"}, "changed": true, "undo": ["roadtest device remove spare"]}`. Added again as it is, `"changed": false` and no `undo`.
          #|- `list`: `{"devices": […], "cursor": "…"}`, by name.
          #|- `check`: `{"name": "spare", "answers": true, "system": "macOS 27.3", "why": null}`; one that is away has `"answers": false` and says `why`, which is no error.
          #|
          #|`add` is refused `device_exists` for a name registered otherwise; `remove` is refused `undo_open` while the device is not as it was.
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
          dry_run_arg(verbs=["add", "remove"]),
        ],
      )
    Project =>
      @help.CommandHelp::new(
        "project",
        group=by_the_agent,
        text=(
          #|Reads what the app's repository says to test, `roadtest/app.json`, and names every fault in it.
          #|Run it after each change to that file. It reads the file and changes nothing.
          #|
          #|The file is committed, so it holds no device's name, user or address: a case says `device` or `far`, and a run says which these are. A key it does not know is refused.
          #|
          #|## roadtest/app.json
          #|
          #|```json
          #|{
          #|  "kind": "{const:app_kind}",
          #|  "version": {const:app_version},
          #|  "name": "Example",
          #|  "platform": "mac",
          #|  "bundle_id": "com.example.app",
          #|  "installed": "/Applications/Example.app",
          #|  "data": ["~/Library/Application Support/Example"],
          #|  "defaults": ["com.example.app"],
          #|  "status": ["/Applications/Example.app/Contents/MacOS/example", "status", "--json"],
          #|  "far_side": true,
          #|  "users_have": ["1.4.2"],
          #|  "cases": [
          #|    {
          #|      "id": "first-open",
          #|      "title": {"en": "The first start", "zh-Hans": "第一次打开"},
          #|      "area": "first_use",
          #|      "on": "both",
          #|      "situation": "no data on either side, the app just installed",
          #|      "expected": "the far side lists this device within 10 s"
          #|    },
          #|    {"id": "printing", "area": "main", "does_not_apply": "the app prints nothing"}
          #|  ],
          #|  "figures": [
          #|    {"name": "frames", "path": "stream.frames", "unit": "frames/s", "better": "higher", "on": "far", "per_second": true,
          #|     "title": {"en": "Frame rate", "zh-Hans": "画面帧率"}, "unit_words": {"zh-Hans": "帧/秒"}}
          #|  ],
          #|  "floors": [{"figure": "frames", "at_least": 30}]
          #|}
          #|```
          #|
          #|- `team`: the ten characters of the team that signs it; when it is there, `app install` refuses an app another team signed.
          #|- `kind`, `version`, `name`, `platform` (`mac` or `iphone`) and `bundle_id` are needed; so is `installed` on a Mac: `/Applications/<name>.app`, or under `~/Applications/`. An app that is a part of macOS, under `/System/Applications/`, can be tested but not installed or removed.
          #|- `data` holds separate directories. The app's own directory must match its name or bundle identifier, for example `~/Library/Application Support/Example`, `~/Library/Caches/com.example.app` or `~/.example`. A subdirectory is enough. Check that no other app uses it before running `state aside`, which moves it whole. For `defaults`, give the app's bundle identifier once or leave the list empty. The settings of an app of Apple's (`com.apple.…`) are never moved: for one, leave it empty.
          #|- `status`: the program that answers the app's status, and its arguments. Left out, the app is judged by its windows alone, and the run says so.
          #|- `far_side`: `true` for an app that works between two devices; `false` when left out.
          #|- `users_have`: the versions users have, which it is upgraded from.
          #|- `cases`: each with an `id` of letters, digits, `-`, `_` and `.`, a `title`, its `area`, where it is played (`on`, `device` when left out), its `situation` and what is `expected`. One that does not apply says why in `does_not_apply`, and that is in the report; it may be of any area and side, also for an app without a far side. `title` says what it tests, a short text by language tag, for the person who reads the report: "The first start", never the situation. Without one the report has the `id`, its dashes as spaces.
          #|- `figures`: numbers to measure from the status, beside `launch`, `cpu` and `memory`: a `name`, its `path` in the status's JSON (names or indexes joined by dots), its `unit`, whether `lower` or `higher` is `better`, where it is read (`on`), and `per_second` for a counter, whose increase a second is the figure. `line`: `false` for a number that has nothing to do with the network, such as pages drawn; left out, it counts as one of the app's line, which any screen sharing session can change (`roadtest measure --help`). `title` and `unit_words` are what the report calls it and its unit, each a text by language tag; where the report's language has none, it shows `name` or `unit`. The report is written in `en` and `zh-Hans`.
          #|- `floors`: limits on figures, whatever the last release did: `at_least`, `at_most` or both, whole numbers in the figure's own unit. The report shows each beside its figure, both in one unit, so no case has to say the number again.
          #|
          #|The areas:
          #|
          #|{table:area}
          #|
          #|Where a case is played:
          #|
          #|{table:side}
          #|
          #|## Answers
          #|
          #|`{"project": "<its directory>", "app": {…}}`, the file as read. It is refused `no_project` where there is no such file, and `bad_project` with one fault for each thing wrong.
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
          #|A run is started by a person's word, or by an agent told to release; never on a timer. One is open at a time, and it outlives the session that began it: `roadtest next` says how to go on.
          #|
          #|## Kinds
          #|
          #|{table:kind}
          #|
          #|A full run needs every case the project has, in each of its areas, and an area without a case counts as untested. A case that says in `does_not_apply` why the app needs none is no need.
          #|
          #|## The verdict
          #|
          #|It is computed from what was recorded; no command sets it.
          #|
          #|{table:verdict}
          #|
          #|A finding said to be fixed counts as unsolved until its retest passed. A run that is still open is never `ready`, for the reason `still_open`: `run end --dry-run` answers the verdict it would end with now. The verdict is advice: the person decides.
          #|
          #|## What ending does
          #|
          #|`end` of a full run writes the verdict and the figures into the project, `roadtest/releases/<version>.json`, for the next release to be compared with: commit it. It names no device. Then it removes the evidence of all but the last {const:kept_runs} runs from this host, never that of a finding still unsolved.
          #|
          #|## The build
          #|
          #|A run is of one build, the very package to be released: its version, its build number and the hash in its code's signature. `start` reads the app on the device, and is refused `other_build` when another version is there: install the right package, or start the run of the version that is there. With no app there yet it starts, `build` is `null`, and the first one installed is held to the version.
          #|
          #|Each result, flow, piece of evidence and take of figures is kept with the build that was on the device then. On another build than the run's it does not count: the case stays untested and says why. So an upgrade starts from an older version, and its result is recorded once the new one is installed. The far side's build is kept too, as `far_build`, and never held to the run's.
          #|
          #|`end` reads the device again, before anything is put back: with another build there, none, or a device that cannot be read, the run is not `ready`, and its reasons say so. A new test build of the same version needs a new run, since what was passed was passed by other code.
          #|
          #|## Answers
          #|
          #|- `start`: `{"run": {"id", "kind", "version", "device", "far", "project", "started_at", "ended_at", "build", "far_build", "end_build", "systems"}, "changed": true, "undo": null, "irreversible": "…"}`.
          #|- `show`: `{"run": {…, "verdict", "reasons": [{"reason", "count"}], "cases": [{"case", "area", "outcome", "why", "finding"}]}}`; `case` is `null` for an area without one.
          #|- `end`: what `show` answers, with `"release"`, the file written, `null` for a quick run, and `"evidence_removed"`, how many pieces, beside `"changed"`.
          #|- `systems` has the kind and the macOS of the `device` and of the `far` side as the run began, for the report: `{"kind", "macos"}`, or `null` where it could not be read.
          #|- A build is `{"version", "build", "signature"}`. `far_build` and `end_build` may also be `{"installed": false}`, or `{"unread": "<why>"}`.
          #|
          #|`start` is refused `run_open` while a run is open; `end` is refused `no_run` when none is.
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
            help="The version of the app under test, as `app version` answers it. The app on the device is held to it.",
            field=Text,
            verbs=["start"],
          ),
          device_arg("The registered device the app is tested on.", verbs=[
            "start",
          ]),
          far_arg(verbs=["start"]),
          project_arg(verbs=["start"]),
          dry_run_arg(verbs=["start", "end"]),
        ],
      )
    Next =>
      @help.CommandHelp::new(
        "next",
        group=by_the_agent,
        text=(
          #|Answers the one thing to do now, with its command or the topic to read.
          #|It reads the run and keeps nothing, so a new session goes on where another ended. It changes nothing.
          #|
          #|The order: undos an ended command left halfway; findings said to be fixed in this version; required cases with nothing recorded that counts; failed cases without a finding; then `run end`, what was put aside on purpose, the report, and last a flow for the case of a grave finding that was closed. What was put aside is named in every answer until it is back. Cases recorded `untested` are not asked for one by one; `run end` names them, and so does the answer once the run is over.
          #|
          #|Answers `{"what": "<what to do>", "command": "…" | null, "read": "<the page to read first>" | null}`. A part of a command in `<…>` is yours to fill in. Do it, then ask again, until `command` is `null`.
        ),
        args=[project_arg()],
      )
    Result =>
      @help.CommandHelp::new(
        "result",
        group=by_the_agent,
        text=(
          #|Records what became of a case of the open run.
          #|What was not tested has not passed: record `untested` with its reason in `--why` rather than nothing. A second word on a case replaces the first.
          #|
          #|{table:outcome}
          #|
          #|The report shows `--why` with the case, whatever became of it: write it in the person's language, for them.
          #|
          #|Record it while the build it was tried on is still installed: the app on the device is read now. `uncounted` says why the result does not count for the run, when another build is there. `passed` and `failed` are refused where the device cannot be read; `untested` is not.
          #|
          #|A failed case leaves a finding. It is recorded without one too, since what failed must not wait for the writing: `next` in the answer then says how to add the finding and name it here in `--finding`, and `roadtest next` asks for it until it is named. `next` is `null` otherwise.
          #|
          #|Answers `{"result": {"run", "case", "outcome", "why", "finding", "evidence", "at", "build", "far_build"}, "uncounted": "<why>" | null, "next": "<what to do>" | null, "changed": true, "undo": […]}`: `undo` records what was there before, and is `null`, with `irreversible` saying why, for the first word on a case. It is refused `no_run` without an open run, and `not_there` for a case the project does not have.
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
          @help.Arg::option(
            "evidence",
            help="The `id` of evidence of this run that shows it. The report has one small picture of it beside a passed case.",
            value_name="ID",
            field=Optional(Whole),
          ),
          dry_run_arg(),
        ],
      )
    App =>
      @help.CommandHelp::new(
        "app",
        group=by_the_agent,
        text=(
          #|Installs or removes the app under test on a device, or reads its version there.
          #|`install` takes the package that will be released, a `.app`, `.zip` or `.dmg` on this host. It is read here first: its bundle identifier is the project's, its signature is whole, and its team is the project's where `team` names one; else it is refused `bad_package` and the device is not touched. Then the app there is closed, copied, the copy verified, and moved away, and the new one put in its place and read again. An older version may be installed, as for a test of an upgrade. On the device of an open run it is refused `other_build` when it is the run's first app and of another version, or another build of the run's version.
          #|
          #|`remove` keeps a verified copy the same way. `undo` in the answer names the command that puts the app that was there back whole. For the app under test, run it only once the run has ended. The app's data is not touched by either: `roadtest state` moves that.
          #|
          #|On an `own` device ask the person to close a running app before installing. For `remove`, ask them each time, in their language, what the refusal says. Pass `--agreed` only when they answered yes in this conversation. It covers this one call.
          #|
          #|## Answers
          #|
          #|- `version`: `{"app": {"device": "spare", "installed": true, "version": "1.4.2", "build": "310", "team": "ABCDE12345", "signature": "whole", "open": false}}`; `"installed": false` alone where there is none.
          #|- `install` and `remove`: the same after it, with `"before": "1.4.1"`, `"changed": true` and `undo`. Installed again as it is, `"changed": false`.
          #|
          #|Where macOS says `Operation not permitted`, the program that runs `roadtest` there lacks App Management: a person allows it in System Settings, Privacy & Security.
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
          agreed_arg(verbs=["remove"]),
          dry_run_arg(verbs=["install", "remove"]),
        ],
      )
    State =>
      @help.CommandHelp::new(
        "state",
        group=by_the_agent,
        text=(
          #|Moves the app's data on a device aside, so that it starts as for a new user, and puts it back.
          #|The data is what the project names in `data` and `defaults`. `aside` closes the app, copies the data, verifies the copy by checksum, and only then moves it away; `restore` closes the app, puts the data back and verifies it. What the new user's walk made is kept beside, in the last of `walks`, never mixed in; delete it by hand when nobody needs it.
          #|
          #|Put it back as soon as the walk ends. Aside already, `aside` changes nothing: for another fresh start, `restore` first. An app that was open is opened again with it.
          #|
          #|On an `own` device `aside` is refused until its person agrees, each time, since they may be using that app: ask them, in their language, what the refusal says, and pass `--agreed` only when they answered yes in this conversation. It covers this one call; `restore` needs none.
          #|
          #|## Answers
          #|
          #|`{"state": {"device": "spare", "aside": true, "since": "…", "data": ["~/…"], "defaults": ["…"], "walks": ["/…"]}}`; `aside` and `restore` with `changed` and `undo` too. `restore` has `"undo": null` and says why in `irreversible`.
          #|
          #|Where macOS says `Operation not permitted`, the program that runs `roadtest` there lacks Full Disk Access: a person allows it in System Settings, Privacy & Security.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("aside", "Moves the data to a verified copy."),
            ("restore", "Puts the data back and verifies it."),
            ("status", "Says what is aside, changing nothing."),
          ]),
          device_arg("The registered device."),
          project_arg(),
          agreed_arg(verbs=["aside"]),
          dry_run_arg(verbs=["aside", "restore"]),
        ],
      )
    Undo =>
      @help.CommandHelp::new(
        "undo",
        group=by_the_agent,
        text=(
          #|Lists the open undos, or puts back what commands changed on devices: one change alone, or all of them, last first.
          #|Every change to a device writes its way back to the store before it is made, with what the device was before. The undo stays open until the device was read again and found as it was.
          #|
          #|Run `undo one` for one change alone while others have to stay, above all the app under test while a run is open: when its case is over, or when a command is refused `undo_open` and names it. It is refused `undo_open` while a later change of the same device rests on it, such as a killed app on the install before it; the refusal names those that go first. An app that was closed for the change alone is opened again with it.
          #|
          #|Run `undo all` when the run has ended, since it takes the app under test away too, and when no run is open and a test died halfway. It does the last change first. One that cannot be done stays open and says why, and the others go on.
          #|
          #|Either is safe to run again: a device already as it was is left alone, and a kept copy is deleted only once the original is back and verified. An undo whose command is still at work is left to that command.
          #|
          #|An open undo is one of:
          #|
          #|{table:undo}
          #|
          #|## Answers
          #|
          #|- `list`: `{"undos": [{"id": "3", "device": "spare", "what": "the app's data is aside", "state": "kept", "problem": null, "at": "…"}], "cursor": "…"}`, the next to be done first.
          #|- `all`: `{"done": […], "left": […]}`. Read `left`: what is there is still not as it was, `problem` saying why the last try failed. That exits 0 too.
          #|- `one`: the same form, `left` being what else is open on that device. Done already, `done` is empty. One that cannot be put back is refused `undo_open` and stays open; a number that is no undo's, `not_there`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("list", "Lists the open undos, the next to be done first."),
            ("one", "Does one undo alone, whatever else is open."),
            ("all", "Does each open undo, last first."),
          ]),
          @help.Arg::positional(
            "id",
            help="The undo, as `undo list` numbers it.",
            required=false,
            field=Whole,
            verbs=["one"],
          ),
          @help.Arg::option(
            "device",
            help="Only this device's; every device's when not given.",
            value_name="NAME",
            field=Optional(Text),
            verbs=["list", "all"],
          ),
          dry_run_arg(verbs=["one", "all"]),
        ],
      )
    Disturb =>
      @help.CommandHelp::new(
        "disturb",
        group=by_the_agent,
        text=(
          #|Puts a device in trouble on purpose, for a time, with its way back set first.
          #|What to look for meanwhile is [a topic](help:trouble).
          #|With `--seconds` the command holds it that long, puts it back, and answers; look at the app from another shell meanwhile. Without, all but `network-off` and `sleep` stay until you run the `undo` of the answer, as soon as the case is over.
          #|
          #|- `kill`: ends the app's processes as a crash would; its way back opens it again.
          #|- `network-off`: the device itself brings its network back when the time is over, set before the cut, whether it can be reached or not. Wi-Fi alone needs no password; a wired service needs an administrator's.
          #|- `lock`: its way back types the password through the device's own Screen Sharing and Cua Driver; that both work is seen before it locks.
          #|- `sleep`: the time to wake at is set first, which needs an administrator's password; unlocked after as for `lock`.
          #|- `input-method`: takes another of the input methods the person has, one that composes (such as Pinyin) when there is one.
          #|- `permission-off`: `macpermit` on the device switches off `--permission`, or each one that is on. The app sees it once it is opened again.
          #|
          #|What cannot be done or could not be put back without a person is refused before anything is changed, and the fix says what to ask them for: record the case `untested` until it is there. The password comes from the device's `--password-command`.
          #|
          #|On an `own` device only `kill` is allowed, and only once its person agrees, each time: ask them, in their language, what the refusal says, and pass `--agreed` only when they answered yes in this conversation. It covers this one call.
          #|
          #|## Answers
          #|
          #|`{"disturbance": {"condition": "kill", "device": "spare", "seconds": null, "read": "its processes ended"}, "changed": true, "undo": ["roadtest undo one 7"]}`; `read` is what the device showed. `undo` is empty when it is back already.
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
            help="How long, before it is put back; the command waits it out. Not given, `network-off` is for 30, `sleep` for 60, and the others stay until they are undone.",
            value_name="SECONDS",
            field=Optional(Whole),
          ),
          @help.Arg::option(
            "permission",
            help="For `permission-off`, which one; every one that is on when not given.",
            values=@codes.values(@device.Permission::all()),
            field=Optional(Code("@device.Permission")),
          ),
          project_arg(),
          agreed_arg(),
          dry_run_arg(),
        ],
      )
    Flow =>
      @help.CommandHelp::new(
        "flow",
        group=by_the_agent,
        text=(
          #|Checks, plays or records a flow: a file of steps, each checked by its result.
          #|A flow is `roadtest/flows/<name>.flow` of the project. `check` reads the files and plays nothing. `play` plays one on the open run's device, reading `far` checks on its far side. `record` plays the steps it is given on stdin, and adds those that passed to the end of the flow's file. A file that is there already stays as it is and is not played: the new steps come after its own, so bring the app to where it ends first. To write a flow anew, delete its file.
          #|
          #|## The file
          #|
          #|```text
          #|{const:flow_example}
          #|```
          #|
          #|One act a line, and under it one or more lines `then CHECK`: an act with none is refused before anything is played. A `#` begins a comment. A word with a space goes in double quotes, with `\"`, `\\` and `\n` inside. `NAME` is a control's identifier or, when none has it, its label: `controls` in what `roadtest evidence take` answers lists them, each with what it is and the acts it takes. A field that has neither goes by its kind, as `"search field"`.
          #|
          #|- Acts: `press NAME`, `press-first NAME NAME…` (the first of them that is there), `pick NAME CHOICE` (of a list), `set NAME VALUE` (a field or slider, whatever it held), `type NAME TEXT` (added where the cursor is), `type-secret NAME` (the device's password, from its `--password-command`, into a password field only), `key cmd+shift+s` with `in NAME` when it is for one control, `menu TITLE TITLE…` (an item of the app's menus in the menu bar, by the titles down to it), `status-item TITLE…` (the app's icon at the right of the menu bar: an item of its menu or, with no title, the icon itself), and `wait-until CHECK`, which only waits.
          #|- Checks: `value NAME VALUE` (a switch is `on` or `off`), `see TEXT`, `gone TEXT`, `usable NAME`, `unusable NAME`, `status FIELD VALUE` (a field of the app's status, as `link.state` or `links.0.state`). `far` before one reads it on the far side.
          #|- `see` wants one whole text, since "Not connected" holds "connected"; `…` at its start or end lets the rest be anything. `gone` wants the text in no text at all, not even as a part.
          #|- `within 800ms`, `10s` or `2m` at the end of a line is its limit, {const:flow_usual} ms when not given: for an act, until its control is there and usable; for a check, from the moment the act was sent. Waiting for a person to leave the device alone is no part of it.
          #|- Some apps keep a value in the control's identifier, as `Display;value:7+`: `value Display "7+"` reads it. `see` does not, since no window shows it; the text shown may be written otherwise, as `7 +`.
          #|
          #|## Text into a field
          #|
          #|`set` writes into a field at once, whatever it held, and `type` types where its cursor is: a field that selects its text when it gets the keyboard, as many do, has it replaced. Both leave the app behind. Read it back with `value`, and what the app made of it with `see`. A search field of a toolbar often has no name, and the `Search` beside it is a button in it:
          #|
          #|```text
          #|set "search field" pear
          #|  then value "search field" pear
          #|  then see "Pear, a fruit"
          #|```
          #|
          #|An app that acts only once the text is confirmed wants a `key return in "search field"` after it. When the driver refuses both, press the app's own shortcut for the field with `key`, then one `key` for each letter.
          #|
          #|## Begin from a known place
          #|
          #|The app is where the last flow, or its person, left it. So the first steps bring it to one place from wherever it was, and check that by what is so in that place alone:
          #|
          #|```text
          #|press-first AllClear Clear
          #|  then usable AllClear
          #|press AllClear
          #|  then value Display 0
          #|```
          #|
          #|`press-first` is for a control whose name depends on where the app was; it presses once, and one that is there and disabled fails rather than let the next be tried. `key escape`, or an item of `menu`, leads back from most other places. For an app as a new user has it: `roadtest state --help`.
          #|
          #|## The answer
          #|
          #|`outcome` is `passed`, `failed` or `untested`, and `steps` has each step with its outcome and its time in ms. The first that does not pass ends the flow; those after it are `not_played`. A step that passed with a `note` wanted what was so already before its act, which may then have done nothing; `proves_little` counts these. A flow with acts of which every step is one, and whose waits found all so at once, is `untested`: give a step a check that only its act can make so.
          #|
          #|A flow that failed exits {const:flow_failed}, `flow_failed`; one that is untested {const:flow_untested}, `flow_untested`. The answer then has `error` and `faults` too, as a refusal has, beside the steps.
          #|
          #|A step's `ms` is the sum of four: `looking_ms`, reading the windows for the control before the act; `act_ms`, the driver carrying the act out; `waited_for_idle_ms`, waiting for the person to leave the device alone; and `result_ms`, from the act until the checks were so. It has `took_front` when it took the front.
          #|
          #|A failed step says `likelier` first, and `because`. It is `script` until something speaks for the app: `app` when this very flow, unchanged, passed before in this store, or when the app's status and its window, asked for the same in one step, contradict each other; `unknown` where nothing speaks for either, as when the driver failed or the result came late. Then `failure` and what was `seen`, a failed check always with the texts or controls nearest to what it wanted:
          #|
          #|- `not_found`, `found_twice`, `disabled`, `covered` (a dialog nobody answered lies over it), `not_secure` (a secret for a field that shows it), `wrong_kind` (text for a button; `seen` names what takes it) and `refused` (by the driver, whose own words are in `seen`, but for a password's): the act was not carried out.
          #|- `out_of_reach`: the driver has no way to a menu or a status item while the app shows no window, as many apps of the menu bar do. It says nothing of the app: open a window first, or let a person do that step.
          #|- `not_so`: it was sent, and what must then be true was not in its time. `no_status`: the project's status command failed. `not_running`: the app is not.
          #|
          #|`evidence` has what was taken at once of each device (`roadtest evidence --help`). `build` and `far_build` are what was on the devices; `uncounted` says why it does not count for the run, when that is another build (`roadtest run --help`).
          #|
          #|Steps are played with the app where it is, behind the person's windows. One that the driver can only send in front takes the front of a `free` device; on an `own` one it waits until keyboard and mouse have been idle, and is `untested` when that takes too long. `status-item` always needs the front. So does what is disabled, before it counts as such: some controls and menu items are disabled only while the app is behind, so a `disabled` step, `usable` and `unusable` are read again in front.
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
          #|`flow play` does it itself at a failure; use this for what you saw by hand, at the moment you saw it. A finding needs the paths it answers.
          #|
          #|For each device it answers `pictures`, their paths on this host, `texts`, every text the windows showed, `controls`, each with the `name` that `roadtest flow` calls it by, its `kind`, and the `acts` it takes, none for what is only read, and `status`, or `no_status` with the reason. `build` is the app that was there. `without` says why pictures are missing: none is taken while a window has a password field.
          #|
          #|Pictures show a real Mac. They stay in the data directory beside the store: copy none into a repository.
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
          #|Measures the app on the open run's devices, with the bare line beside it, and compares it with the last release.
          #|Read [how to read figures](help:figures) before you believe one.
          #|
          #|A repeat takes CPU from the change in CPU time of every process, and resident memory at the end. Launch is the time to the first window, measured only when the app was closed on a `free` Mac: no other tier allows opening and closing it, so quitting it there does not help. An app already running stays running.
          #|
          #|The built-in figures are `launch` (ms), `cpu` (%) and `memory` (KiB). The far side's start with `far.`. CPU across several cores can exceed 100%.
          #|
          #|A project's `figures` in `roadtest/app.json` may also name numbers in its status, for example `[{"name":"rate","path":"links.0.frames","unit":"frames/s","better":"higher","per_second":true}]`. Names and indexes from zero are joined by dots. Use `lower` or `higher`, and `on` of `device` (the default), `far` or `both`. A figure read on just one side keeps its name. For `both` the second starts with `far.`. Leave out `per_second` for a reading as it stands. Floors give a `figure` and its `at_most` or `at_least` in the same whole units.
          #|
          #|With one Mac here and the other reached over SSH, `take` measures the bare line just before the app. It gives the kind of line, `p50_us` and `p95_us` from 20 ping replies in microseconds, and `kib_s` from 8 MiB over that SSH reach, including startup. A missing line has a `line_reason`.
          #|
          #|Before and after, `take` looks on each device for observers. It names screen sharing and recording, this tool's evidence and transfers, and other processes moving at least a twentieth of the line's speed. That is a quarter of the difference allowed between like lines. Without a measured speed the threshold is 1 MiB/s. The app's own traffic is excluded. `observer_check` says what could not be seen. An observer's `kib_s` is null when its rate was not visible, and `cpu_percent` is what it took of one core.
          #|
          #|What an observer can change is decided by figure, and `observes` says which. `line_figures`: a session, busy or not, changes the bare line and the figures of the app's status, unless the project says `"line": false` of one. `every_figure`: one that moves that much, records the screen, takes at least {const:observer_cpu}% of a core, or whose rate could not be read changes launch, CPU and memory too. So a quiet session left open does not keep an app that uses no network from `ready`.
          #|
          #|The tool never ends a session. Close only what you started for this test and let your transfers finish. Ask the owner about anything else. A figure an observer can have changed is `observed`, compares as `not_comparable` and cannot give a verdict of `ready`; the answer's own `observed` says whether any is. The release keeps these marks alone. The observers are named in the answer and in the report, and their names stay on the host.
          #|
          #|`take` answers the `figures` with their samples, median, spread and margin. `windows` holds the processes. `without` says what could not be measured and why. When nothing could be measured, `reason` says so and why. When `too_short` is true, see each figure's `margin_reason`. Repeat the take with enough time for at least three readings together. `uncounted` says why the figures do not count, when `build` is not the run's: the newest that count are compared.
          #|
          #|`compare` compares the last take with the last release in `roadtest/releases/`. Each version needs at least three repeats. The margin is the greater of their spreads from least to greatest. A floor holds even without a margin. The devices must be the same. The bare line, taken in the same minute, must be of the same kind, with ping p50, p95 and SSH speed each within a fifth of the smaller reading. Each comparison says `better`, `same`, `worse` or `not_comparable` and why. A median within the margin is `same`. See `under_floor` separately.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("take", "Measures the app on the open run's devices."),
            ("compare", "Compares the open run's figures with a version's."),
          ]),
          @help.Arg::option(
            "seconds",
            help="Seconds per repeat, at least 1. Allow at most 45 seconds across all repeats.",
            value_name="N",
            default="6",
            field=Whole,
            verbs=["take"],
          ),
          @help.Arg::option(
            "repeat",
            help="How many repeats, from 1 to 20. Fewer than 3 give no margin.",
            value_name="N",
            default="5",
            field=Whole,
            verbs=["take"],
          ),
          @help.Arg::option(
            "against",
            help="The release to compare with, or `last` for the latest earlier release.",
            value_name="VERSION",
            default="last",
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
          #|roadtest changes no code: who fixes it is not its business. `show` answers a finding whole, for whatever hands out work.
          #|
          #|## The record
          #|
          #|`add` reads one JSON object, from stdin or `--from` ([an example, and how to write one](help:write-finding)), and refuses it `bad_finding` until it holds all of these, naming at once everything it lacks and every case, device and piece of evidence it names that is not there:
          #|
          #|{table:finding_field}
          #|
          #|`grave` is for what stops a release: the app cannot be used, loses data, acts on the wrong thing, or states what is not true. `evidence` takes the paths `roadtest evidence take` answered, or its `id` where no picture could be taken. Write `title`, `seen`, `expected` and `fixed_means` in the person's language: the report shows them as they are.
          #|
          #|## Where it stands
          #|
          #|{table:state}
          #|
          #|- `waiting` says which version holds the fix, newer than the one it was seen in.
          #|- `retest` is for its own case, played again on its own device in that version, in an open run. Only `--outcome passed` closes it. `failed` opens it again, and needs evidence taken in this run since. It records the case's outcome in the run too, and is refused `other_build` on another build than the run's.
          #|- `withdraw` takes back what was no problem of the app, with `--why`.
          #|
          #|A closed or withdrawn finding never moves again: what is seen later is one of its own.
          #|
          #|## Answers
          #|
          #|- `list`: `{"unsolved": [{"id", "state", "title", "grave", "case", "device", "version", "fixed_in"}], "cursor": "…"}`.
          #|- `show`: `{"finding": {"id", "run", "state", "record": {…}, "fixed_in", "why", "at"}}`.
          #|- The others: `{"finding": {…}, "changed": true, "undo": […]}`, or `"undo": null` with `irreversible` saying why. A move that is not allowed is refused `finding_stays`.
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
          dry_run_arg(verbs=["add", "waiting", "retest", "withdraw"]),
        ],
      )
    Report =>
      @help.CommandHelp::new(
        "report",
        group=by_the_agent,
        text=(
          #|Writes the one page a person reads after a run, its verdict first, and answers its path.
          #|It is of the open run, else of the last one. The page is one HTML file on this host, for a phone too, with no script and its pictures inside: the verdict and its reasons, what the person must decide, the grave findings with a picture each, the figures beside the last release's with the project's limits, what was not measured or not tested and why, then the rest folded away. It names the kind of device, its macOS and the app's build, never a device by its name. A case goes by its `title`, with what was expected and the `--why` it was recorded with, one that passed too; its `--evidence` gives it a small picture.
          #|
          #|Showing it is yours: you know where the person is. It holds pictures of a real device, so do not publish it.
          #|
          #|`--language` is `en` or `zh-Hans`; `en` when not given. The page's own words are in it; what was recorded stays as it was written.
          #|
          #|Answers `{"report": "<path>", "bytes": <n>, "changed": true, "undo": null, "irreversible": "…"}`. The same command writes the page again.
        ),
        args=[
          @help.Arg::option(
            "language",
            help="The person's language, such as `en` or `zh-Hans`.",
            value_name="TAG",
            field=Optional(Text),
          ),
          project_arg(),
          dry_run_arg(),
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
  let manual = commands()
  for guide in @guide.Guide::all() {
    manual.topic(guide.topic()) |> ignore
  }
  manual
}

///|
/// The manual before its topics are added.
fn commands() -> @help.Help[Command] {
  @help.Help::new(
    @core.binary,
    text=(
      #|Tests an installed macOS or iOS app on real devices before a release, for an agent: it installs, plays the app's flows, puts a device in trouble on purpose, reads the result where it shows, measures, puts everything back, and says whether the version is ready.
      #|
      #|It keeps its data in its own SQLite store, `$XDG_DATA_HOME/roadtest/roadtest.db` (`~/.local/share` when unset), or `--db`, or `ROADTEST_DB`; opening it migrates it. Every write is one `BEGIN IMMEDIATE` transaction. With `--dry-run` every command that takes it answers one way, `{"dry_run": true, "written": false, "needs_yes": "…" | null, "would": {…}}`: nothing was written or changed, `needs_yes` is what the person has to be asked before, `would` is what it would have answered, and a number in it is given to nothing yet. A read answers the store's cursor, which `roadtest changes --since` follows on from.
      #|
      #|Every command answers in words on stdout, to be read as they are; with `--json`, one JSON object, for a program. Each command's page gives its answer as that object, whose fields its words hold too. A refusal in words is an `error:` and a `fix:` line for each fault; with `--json` it is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`. Its exit code, the same either way, is the first fault's; each code is one of:
      #|
      #|{table:refusal}
      #|
      #|Two of them are no refusal: `flow play` and `flow record` exit {const:flow_failed} (`flow_failed`) when the flow failed and {const:flow_untested} (`flow_untested`) when it could not be tried to its end or none of its checks proves anything, with their whole answer beside `error` and `faults`.
      #|
      #|What a program reads is JSON without the flag too: the commands `--json` names below.
      #|
      #|Run `roadtest doctor` first on a new host, and read [how to begin](help:begin) for a new project. After that `roadtest next` says at any time what to do now, with the command or the topic to read.
      #|
      #|The commands do what is done the same way each time; the topics are for what needs your judgement. Read [what never to do without asking](help:ask-first) before the first test on anybody's device.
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
  )
  .table("refusal", @core.Refusal::all())
  .table("area", @project.Area::all())
  .table("side", @project.Side::all())
  .table("kind", @run.Kind::all())
  .table("outcome", @run.Outcome::all())
  .table("verdict", @run.Verdict::all())
  .table("state", @finding.State::all())
  .table("finding_field", @finding.fields)
  .constant("kept_runs", @run.KEPT_RUNS)
  .constant("observer_cpu", @measure.OBSERVER_CPU)
  .table("undo", [@journal.State::Halfway, Kept])
  .constant("app_kind", @project.kind)
  .constant("app_version", @project.VERSION)
  .constant("flow_example", @flow.example)
  .constant("flow_usual", @flow.usual)
  .constant("flow_failed", @core.Refusal::FlowFailed.exit_code().get())
  .constant("flow_untested", @core.Refusal::FlowUntested.exit_code().get())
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
