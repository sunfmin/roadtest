///|
/// The figures of a run beside the last release's.
priv struct Compared {
  /// The version they are compared with.
  previous : String?
  figures : Array[@report.Figure]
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
  let rows = self.store.read(tx => figures_rows(tx, run.id))
  let row = run.counted(rows)
  let taken = row.bind(row => @measure.Figures::read(row.figures))
  let last = last_release(run.project, run.version)
  let figures : Array[@report.Figure] = []
  if row is None &&
    rows.last() is Some(other) &&
    @measure.Figures::read(other.figures) is Some(uncounted) {
    for value in uncounted.values {
      figures.push({
        name: value.name,
        title: None,
        now: None,
        before: None,
        judged: NotComparable,
        why: Some(OtherBuild),
      })
    }
  }
  if taken is Some(taken) {
    for value in taken.values {
      figures.push(beside(value, taken.conditions, last, app))
    }
    if taken.values.length() == 0 &&
      row is Some(row) &&
      row.figures is { "without": Object(without), .. } {
      let found = observers_of(row.figures)
      for name, _ in without {
        if !observed_by(found, line=app.of_line(name)) {
          continue
        }
        figures.push({
          name,
          title: None,
          now: None,
          before: None,
          judged: NotComparable,
          why: Some(Observed),
        })
      }
    }
  }
  // A reading lost this time must not disappear from the verdict.
  // One missed repeat alone does not mean the figure was lost.
  if run.kind is Full &&
    row is Some(row) &&
    row.figures is { "without": Object(without), .. } &&
    last is Some((_, earlier)) {
    for old in earlier.values {
      if without.contains(old.name) &&
        !figures.iter().any(it => it.name == old.name) {
        figures.push({
          name: old.name,
          title: None,
          now: None,
          before: Some((old.repeats.median, old.unit)),
          judged: NotComparable,
          why: Some(NotMeasured),
        })
      }
    }
  }
  for floor in app.floors {
    if run.kind is Full && !figures.iter().any(it => it.name == floor.figure) {
      figures.push({
        name: floor.figure,
        title: None,
        now: None,
        before: None,
        judged: NotComparable,
        why: Some(NotMeasured),
      })
    }
  }
  let observers : Array[String] = []
  for it in row.map_or([], row => observers_of(row.figures)) {
    if it is { "process": String(name), .. } && !observers.contains(name) {
      observers.push(name)
    }
  }
  {
    previous: last.map(it => it.0),
    figures,
    observers,
    kept: taken.map_or(Json::null(), it => it.release()),
  }
}

///|
/// The newest of `rows` taken on the build of the run.
fn RunRow::counted(self : RunRow, rows : Array[FiguresRow]) -> FiguresRow? {
  rows.filter(row => self.uncounted(row.build) is None).last()
}

///|
/// `value` beside the last release's.
fn beside(
  value : @measure.Figure,
  now : @measure.Conditions,
  last : (String, @measure.Figures)?,
  app : @project.App,
) -> @report.Figure {
  let floor = app.floors
    .iter()
    .find_first(it => it.figure == value.name)
    .map(it => @measure.Floor::{ at_least: it.at_least, at_most: it.at_most, })
  let before = last.map_or(now, it => it.1.conditions)
  let old = last.bind(it => {
    it.1.values.iter().find_first(old => old.name == value.name)
  })
  let compared = @measure.compare(value, old, now~, before~, floor?)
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
      } else if now.devices != before.devices {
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
    judged,
    why,
  }
}

///|
/// Where a project keeps what its releases measured, under its repository.
let releases_path : String = "roadtest/releases"

///|
/// The newest release of the project `dir` before `version` that has
/// figures, and these. A file that is no release is passed over.
async fn last_release(
  dir : String,
  version : String,
) -> (String, @measure.Figures)? {
  let at = "\{dir}/\{releases_path}"
  if !@fs.exists(at) {
    return None
  }
  let mut last : (String, @measure.Figures)? = None
  for file in @fs.readdir(at) {
    guard file.has_suffix(".json") else { continue }
    let json = @json.parse(@fs.read_text("\{at}/\{file}")) catch {
      error if @async.is_being_cancelled() => raise error
      _ => continue
    }
    guard json is { "app_version": String(one), "figures": kept, .. } &&
      @finding.newer(version, than=one) &&
      @measure.Figures::read(kept) is Some(figures) else {
      continue
    }
    if last is None ||
      (last is Some((best, _)) && @finding.newer(one, than=best)) {
      last = Some((one, figures))
    }
  }
  last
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
  let { run, app, needs, findings, compared, .. } = standing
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
        self.picture(it.record.evidence)
      } else {
        None
      },
    })
  }
  let day = match run.ended_at {
    Some(at) => at[:10].to_owned()
    None => self.store.read(now)[:10].to_owned()
  }
  {
    language,
    app: app.name,
    version: run.version,
    kind: run.kind,
    day,
    verdict: standing.verdict,
    reasons: standing.reasons,
    problems,
    previous: compared.previous,
    figures: compared.figures.map(it => in_words(it, app, language)),
    observers: compared.observers,
    cases: needs.map(it => {
      title: it.situation,
      expected: it.expected,
      outcome: it.outcome,
      why: it.why,
    }),
    excused: app.cases.filter_map(it => {
      match it.does_not_apply {
        Some(why) =>
          Some((if it.situation == "" { it.id } else { it.situation }, why))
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
/// The first picture of `evidence` that is still there, made small enough
/// for the page; none when there is none or it cannot be read. `sips` is
/// macOS's own.
async fn World::picture(
  self : World,
  evidence : FixedArray[String],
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
          picture_side.to_string(),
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
