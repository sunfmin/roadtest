///|
/// The figures of a run beside the last release's.
priv struct Compared {
  /// The version they are compared with.
  previous : String?
  figures : Array[@report.Figure]
  /// What was not measured either, and is no reason against the release.
  untold : Array[@report.Figure]
  /// The processes seen using a device or its line as they were taken.
  observers : Array[String]
  /// What the project keeps of them; null when none were taken.
  kept : Json
}

///|
/// The figures `run` measured last, each judged by the project's limits and
/// beside the last release's. With no earlier release that has figures there
/// is nothing they could be worse than, and only the limits hold. A limit
/// on a figure a full run did not measure cannot be judged. Figures taken on
/// another build than the run's judge nothing.
async fn World::compared(
  self : World,
  run : RunRow,
  app : @project.App,
) -> Compared {
  let (raw, other) = self.latest_take(run)
  let taken = @measure.Figures::read(raw)
  let last = release_for(run)
  let found = observers_of(raw)
  let figures : Array[@report.Figure] = []
  let lacks = (name : String, why : @report.Why, before) => @report.Figure::{
    name,
    title: None,
    now: None,
    before,
    at_least: None,
    at_most: None,
    observed: why is Observed,
    judged: NotComparable,
    why: Some(why),
  }
  let has = (name : String) => figures.iter().any(it => it.name == name)
  let missing = (name, why, before) => {
    if !has(name) {
      figures.push(lacks(name, why, before))
    }
  }
  let lost = name => {
    @report.Why::NotMeasured(
      if raw is { "lost": Object(lost), .. } &&
        lost.get(name) is Some(String(code)) {
        @measure.Lost::read(code)
      } else {
        None
      },
    )
  }
  if other is Some(row) &&
    @measure.Figures::read(row.figures) is Some(uncounted) {
    for value in uncounted.values {
      missing(value.name, OtherBuild, None)
    }
  }
  if taken is Some(taken) {
    for value in taken.values {
      figures.push(beside(value, taken.conditions, last, app))
    }
  }
  if raw is { "without": Object(without), .. } {
    if taken is Some(taken) && taken.values.length() == 0 {
      for name, _ in without {
        if observed_by(found, line=app.of_line(name)) {
          missing(name, Observed, None)
        }
      }
    }
    // A lost reading counts against a full run. A missed repeat alone does not.
    if run.kind is Full && last is Some((_, earlier)) {
      for old in earlier.values {
        if without.contains(old.name) {
          missing(
            old.name,
            lost(old.name),
            Some((old.repeats.median, old.unit)),
          )
        }
      }
    }
  }
  if run.kind is Full {
    for floor in app.floors {
      missing(floor.figure, lost(floor.figure), None)
    }
  }
  // The rest that was not measured counts for nothing, and is told.
  let untold : Array[@report.Figure] = []
  if raw is { "without": Object(without), .. } {
    for name, _ in without {
      if !has(name) {
        untold.push(lacks(name, lost(name), None))
      }
    }
  }
  let observers : Array[String] = []
  for it in found {
    if it is { "process": String(name), .. } && !observers.contains(name) {
      observers.push(name)
    }
  }
  {
    previous: last.map(it => it.0),
    figures,
    untold,
    observers,
    kept: taken.map_or(Json::null(), it => it.release()),
  }
}

///|
/// `value` beside the last release's.
fn beside(
  value : @measure.Figure,
  now : @measure.Conditions,
  last : (String, @measure.Figures)?,
  app : @project.App,
) -> @report.Figure {
  let (old, _, compared) = comparison(value, now, last, app)
  let judged : @run.Judged = if compared.under_floor {
    UnderFloor
  } else {
    match compared.change {
      Better | Same => Held
      Worse => Worse
      NotComparable =>
        if last is None && !value.observed {
          Held
        } else {
          NotComparable
        }
    }
  }
  let few = (it : @measure.Figure) => it.repeats.margin() is None
  let why : @report.Why? = match compared.margin {
    Some(margin) => Some(Moves((margin, value.unit)))
    None =>
      if value.observed || (old is Some(old) && old.observed) {
        Some(Observed)
      } else if last is None {
        None
      } else if old is None {
        Some(NotBefore)
      } else if few(value) || (old is Some(old) && few(old)) {
        Some(TooFew)
      } else if last is Some((_, prior)) &&
        now.devices != prior.conditions.devices {
        Some(OtherDevices)
      } else {
        Some(OtherLine)
      }
  }
  {
    name: value.name,
    title: None,
    now: Some((value.repeats.median, value.unit)),
    before: old.map(it => (it.repeats.median, it.unit)),
    at_least: None,
    at_most: None,
    observed: value.observed,
    judged,
    why,
  }
}

///|
/// The directory of the store, where everything else this tool keeps on the
/// host is too. The store knows its own file.
fn World::data_dir(self : World) -> String raise {
  let file = self.store.read(tx => {
    let rows = tx.query(
      "SELECT file FROM pragma_database_list WHERE name = 'main'",
      [],
    )
    rows[0].text_by("file")
  })
  match file.rev_find("/") {
    Some(at) => file[:at].to_owned()
    None => "."
  }
}

///|
/// Where the page of `run` is.
fn World::report_path(self : World, run : RunRow) -> String raise {
  "\{self.data_dir()}/reports/run-\{run.id}.html"
}

///|
/// `report`: writes the report.
async fn answer_report(
  world : World,
  language~ : String?,
  project~ : String?,
  dry_run~ : Bool,
) -> @core.Answer {
  let tag = language.unwrap_or("en")
  guard @report.Language::from_tag(tag) is Some(language) else {
    raise Refuse(
      @core.Answer::usage(
        "the page is not written in `\{tag}`: `--language` is `en` or `zh-Hans`",
        command="report",
      ),
    )
  }
  guard world.current(project) is Some(run) else {
    refuse(
      NotThere,
      "there is no run to report on",
      "a run is started by a person's word: `\{@core.binary} run start --help`",
    )
  }
  let html = world.page(world.standing(run), language).html()
  let path = world.report_path(run)
  if !dry_run {
    let dir = "\{world.data_dir()}/reports"
    @fs.mkdir(dir, recursive=true, permission=0o700, allow_existing=true)
    let draft = "\{path}.new"
    @fs.write_text(draft, html, create_mode=CreateOrTruncate, permission=0o600)
    @fs.rename(draft, path, replace=true)
  }
  let written : Json = {
    "report": ToJson::to_json(path),
    "bytes": ToJson::to_json(@utf8.encode(html).length()),
  }
  Written(
    written=written.stringify(),
    changed=true,
    undo=[],
    irreversible=Some(
      "an earlier page of the run is replaced; the same command writes it again from the store",
    ),
  )
}

///|
/// What the page of a run is written from.
async fn World::page(
  self : World,
  standing : Standing,
  language : @report.Language,
) -> @report.Page {
  let { run, app, needs, findings, compared, results, .. } = standing
  let system = (side : String) => {
    if run.systems is Object(sides) &&
      sides.get(side)
      is Some({ "kind": String(kind), "macos": String(macos), .. }) {
      Some(@report.System::{ kind, macos, })
    } else {
      None
    }
  }
  let evidence = self.store.read(tx => evidence_rows(tx))
  let problems : Array[@report.Problem] = []
  for it in findings {
    let stage : @report.Stage = match it.state {
      Open => Open
      Waiting => Waiting
      Closed => Solved
      Withdrawn => continue
    }
    problems.push({
      id: it.id,
      title: it.record.title,
      grave: it.record.grave,
      stage,
      version: it.record.version,
      situation: it.record.situation,
      steps: it.record.steps.iter().to_array(),
      seen: it.record.seen,
      expected: it.record.expected,
      fixed_means: it.record.fixed_means,
      picture: if it.record.grave && it.state.unsolved() {
        self.picture(it.record.evidence, side=picture_side)
      } else {
        None
      },
    })
  }
  let cases : Array[@report.Case] = []
  for need in needs {
    let case_ = app.cases.iter().find_first(it => need.case_id == Some(it.id))
    let row = results.iter().find_first(it => need.case_id == Some(it.case_id))
    let shows = if need.outcome is Passed {
      row.bind(it => it.evidence)
    } else {
      None
    }
    cases.push({
      title: match case_ {
        Some(case_) => case_title(case_, language)
        None => language.area(need.area)
      },
      situation: if case_ is None {
        ""
      } else {
        need.situation
      },
      expected: need.expected,
      outcome: need.outcome,
      why: if case_ is None {
        Some(language.no_case())
      } else if !need.recorded && need.why is Some(_) {
        Some(language.uncounted())
      } else {
        need.why
      },
      picture: match
        shows.bind(id => evidence.iter().find_first(it => it.id == id)) {
        Some(shown) =>
          self.picture(FixedArray::from_array(shown.files), side=small_side)
        None => None
      },
    })
  }
  let day = match run.ended_at {
    Some(at) => at[:10].to_owned()
    None => self.store.read(today)
  }
  {
    language,
    app: app.name,
    version: run.version,
    build: run.build.bind(it => it.number),
    device: system("device"),
    far: system("far"),
    kind: run.kind,
    day,
    verdict: standing.verdict,
    reasons: standing.reasons,
    problems,
    previous: compared.previous,
    figures: [..compared.figures, ..compared.untold].map(it => {
      in_words(with_limits(it, app), app, language)
    }),
    observers: compared.observers,
    cases,
    excused: app.cases.filter_map(it => {
      match it.does_not_apply {
        Some(why) => Some((case_title(it, language), why))
        None => None
      }
    }),
    limits: if app.status.is_empty() {
      [language.no_status()]
    } else {
      []
    },
  }
}

///|
/// What a case tests, as the project says it in `language`; else its id, in
/// words.
fn case_title(case_ : @project.Case, language : @report.Language) -> String {
  language
  .pick(case_.title)
  .unwrap_or_else(() => {
    case_.id.replace_all(old="-", new=" ").replace_all(old="_", new=" ")
  })
}

///|
/// `figure` with the limits the project sets it, in the unit it is
/// measured in.
fn with_limits(figure : @report.Figure, app : @project.App) -> @report.Figure {
  guard app.floors.iter().find_first(it => it.figure == figure.name)
    is Some(floor) else {
    return figure
  }
  let unit = unit_of(app, figure.name)
  {
    ..figure,
    at_least: floor.at_least.map(it => (it, unit)),
    at_most: floor.at_most.map(it => (it, unit)),
  }
}

///|
/// `figure` with the project's own words for it in `language`; as it is
/// where the project has none. A value in another unit, from before the
/// project changed it, keeps that.
fn in_words(
  figure : @report.Figure,
  app : @project.App,
  language : @report.Language,
) -> @report.Figure {
  let name = match figure.name {
    [.. "far.", .. rest] => rest.to_owned()
    name => name
  }
  guard app.figures.iter().find_first(it => it.name == name) is Some(own) else {
    return figure
  }
  let unit = language.pick(own.unit_words)
  let say = (value : (Int32, String)) => {
    match unit {
      Some(words) if value.1 == own.unit => (value.0, words)
      _ => value
    }
  }
  {
    ..figure,
    title: language.pick(own.title),
    now: figure.now.map(say),
    before: figure.before.map(say),
    at_least: figure.at_least.map(say),
    at_most: figure.at_most.map(say),
    why: match figure.why {
      Some(Moves(margin)) => Some(Moves(say(margin)))
      why => why
    },
  }
}

///|
/// The longest side of a picture in the page, in pixels.
let picture_side : Int32 = 900

///|
/// That of a passed case, which only shows that it was seen.
let small_side : Int32 = 360

///|
/// The first picture of `evidence` that is still there, made small enough
/// for the page; none when there is none or it cannot be read. `sips` is
/// macOS's own.
async fn World::picture(
  self : World,
  evidence : FixedArray[String],
  side~ : Int32,
) -> @report.Picture? {
  for file in evidence {
    if !(file.has_suffix(".jpg") || file.has_suffix(".png")) ||
      !@fs.exists(file) {
      continue
    }
    let dir = @fs.tmpdir(prefix="roadtest-picture-")
    defer @async.protect_from_cancel(() => {
      @fs.remove(dir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
    })
    let small = "\{dir}/small.jpg"
    let ran = @async.with_timeout_opt(20000, () => {
      piped(
        [
          "/usr/bin/sips",
          "-Z",
          side.to_string(),
          "-s",
          "format",
          "jpeg",
          "-s",
          "formatOptions",
          "60",
          file,
          "--out",
          small,
        ],
        b"",
        self.env,
      )
    })
    if ran is Some({ code: 0, .. }) && @fs.exists(small) {
      return Some({
        mime: "image/jpeg",
        base64: @base64.encode(@fs.read_binary(small)),
      })
    }
  }
  None
}
