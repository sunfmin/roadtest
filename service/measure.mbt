///|
/// `measure`: measures the app and its bare line, or compares.
async fn answer_measure(
  world : World,
  verb : @core.MeasureVerb,
  project~ : String?,
) -> @core.Answer {
  let run = world.open()
  let (dir, app) = world.project(project)
  guard dir == run.project else {
    refuse(
      BadProject,
      "the open run is for another project",
      "leave out `--project` to use the open run's project",
    )
  }
  match verb {
    Take(seconds~, repeat~) => {
      guard @measure.window_ms(seconds, repeat) is Some(ms) else {
        refuse(
          Usage,
          "a take needs 1 to 20 repeats of at least one second each, together at most 45 seconds",
          "use `\{@core.binary} measure take --seconds 6 --repeat 5`",
        )
      }
      world.measure_app(run, app, ms, repeat)
    }
    Compare(against~) => world.compare_figures(run, app, against)
  }
}

///|
let releases_path : String = "roadtest/releases"

///|
async fn read_release(path : String) -> (String, @measure.Figures)? {
  let json = @json.parse(@fs.read_text(path)) catch {
    error if @async.is_being_cancelled() => raise error
    _ => return None
  }
  guard json is { "app_version": String(version), "figures": kept, .. } else {
    return None
  }
  @measure.Figures::read(kept).map(figures => (version, figures))
}

///|
/// The latest earlier release with figures, or exactly the version named.
/// Only a release file name can come from the caller.
async fn release_for(
  run : RunRow,
  version~ : String = "last",
) -> (String, @measure.Figures)? {
  let at = "\{run.project}/\{releases_path}"
  if version != "last" {
    guard @run.file_name(version) is Some(file) else {
      refuse(
        Usage,
        "the version cannot name a release file",
        "give `--against` a version or leave it out for the last release",
      )
    }
    guard read_release("\{at}/\{file}") is Some((found, figures)) &&
      found == version else {
      refuse(
        NotThere,
        "no figures for version \{version} in \{releases_path}/\{file}",
        "name a release with figures or leave out `--against` for the last one",
      )
    }
    return Some((version, figures))
  }
  if !@fs.exists(at) {
    return None
  }
  let mut last : (String, @measure.Figures)? = None
  for file in @fs.readdir(at) {
    guard file.has_suffix(".json") &&
      read_release("\{at}/\{file}") is Some((one, figures)) &&
      @finding.newer(run.version, than=one) else {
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
/// The latest take on the run's build. If none counts, keep the latest
/// other take to explain why. Never pool repeats from separate takes.
fn World::latest_take(self : World, run : RunRow) -> (Json, FiguresRow?) raise {
  let rows = self.store.read(tx => figures_rows(tx, run.id))
  for row in rows.rev_iter() {
    if run.uncounted(row.build) is None {
      return (row.figures, None)
    }
  }
  (Json::null(), rows.last())
}

///|
fn comparison(
  value : @measure.Figure,
  now : @measure.Conditions,
  last : (String, @measure.Figures)?,
  app : @project.App,
) -> (@measure.Figure?, @project.Floor?, @measure.Comparison) {
  let old = last.bind(it => {
    it.1.values.iter().find_first(f => f.name == value.name)
  })
  let floor = app.floors.iter().find_first(it => it.figure == value.name)
  let limit = floor.map(f => @measure.Floor::{
    at_least: f.at_least,
    at_most: f.at_most,
  })
  let before = last.map_or(now, it => it.1.conditions)
  (old, floor, @measure.compare(value, old, now~, before~, floor?=limit))
}

///|
async fn World::compare_figures(
  self : World,
  run : RunRow,
  app : @project.App,
  against : String,
) -> @core.Answer {
  let (raw, other) = self.latest_take(run)
  if other is Some(row) && run.uncounted(row.build) is Some(why) {
    refuse(
      OtherBuild,
      "the figures of this run do not count: \{why}",
      "install the build of the run, then `\{@core.binary} measure take`",
    )
  }
  guard @measure.Figures::read(raw) is Some(taken) else {
    refuse(
      NotThere,
      "no figures were taken in this run",
      "run `\{@core.binary} measure take` first",
    )
  }
  let last = release_for(run, version=against)
  let now = taken.conditions
  let comparisons : Map[String, Json] = Map([])
  for value in taken.values {
    let (old, floor, c) = comparison(value, now, last, app)
    comparisons[value.name] = {
      "unit": Json(value.unit),
      "better": Json(value.better),
      "now": Json(value.repeats.median),
      "before": @help.nullable(old.map(f => f.repeats.median)),
      "margin": @help.nullable(c.margin),
      "comparison": Json(c.change.code()),
      "observed": Json(value.observed),
      "reason": if last is None &&
        !value.observed &&
        value.repeats.margin() is Some(_) {
        "there is no earlier release with figures"
      } else {
        Json(c.reason)
      },
      "floor": @help.nullable(floor),
      "under_floor": Json(c.under_floor),
    }
  }
  if raw is { "without": Object(without), .. } {
    for name, why in without {
      if !comparisons.contains(name) {
        let old = last.bind(it => {
          it.1.values.iter().find_first(f => f.name == name)
        })
        comparisons[name] = {
          "comparison": "not_comparable",
          "reason": why,
          "now": Json::null(),
          "before": @help.nullable(old.map(f => f.repeats.median)),
          "margin": Json::null(),
          "floor": @help.nullable(
            app.floors.iter().find_first(f => f.figure == name),
          ),
          "under_floor": Json::null(),
        }
      }
    }
  }
  for floor in app.floors {
    if !comparisons.contains(floor.figure) {
      comparisons[floor.figure] = {
        "comparison": "not_comparable",
        "reason": "the figure with this floor was not measured",
        "floor": Json(floor),
        "under_floor": Json::null(),
      }
    }
  }
  let answer : Json = {
    "run": Json(run.id),
    "against": @help.nullable(last.map(it => it.0)),
    "line": Json(now.line),
    "previous_line": @help.nullable(last.map(it => it.1.conditions.line)),
    "observed": Json(taken.observed()),
    "observers": Json(observers_of(raw)),
    "fix": if taken.observed() {
      Json(observer_fix)
    } else if last is Some((_, old)) && old.observed() {
      "Use an earlier release measured without an observer, or measure that release again."
    } else {
      Json::null()
    },
    "previous_observed": @help.nullable(last.map(it => it.1.observed())),
    "comparisons": Json(comparisons),
  }
  Compared(compared=answer.stringify())
}

///|
/// The order is significant. The same pair with the roles exchanged
/// measures a different thing.
fn registration_keys(tx : @db.Tx, sides : Array[Sampler]) -> String raise {
  let mut keys = ""
  for side in sides {
    guard device_row(tx, side.device.name) is Some((device, key)) &&
      device == side.device else {
      return ""
    }
    keys = keys + key
  }
  keys
}

///|
fn registration_changed() -> Unit raise {
  refuse(
    UnknownDevice,
    "a device's registration changed while measuring",
    "check the devices of the open run, then take the figures again",
  )
}

///|
async fn World::measure_app(
  self : World,
  run : RunRow,
  app : @project.App,
  ms : Int32,
  repeat : Int32,
) -> @core.Answer {
  let which = target(app)
  let device = self.device(run.device, Read)
  let sides = [sampler(self, device, app, which, far=false)]
  if run.far is Some(name) {
    sides.push(sampler(self, self.device(name, Read), app, which, far=true))
  }
  for side in sides {
    if side.device.platform is IPhone {
      refuse(
        NotOnIphone,
        "this command cannot measure an iPhone",
        "record the case `untested` with that reason",
      )
    }
  }
  let devices = self.store.read(tx => registration_keys(tx, sides))
  if devices == "" {
    registration_changed()
  }
  let start = @async.now()
  let first = watch_sides(sides, "before")
  let probe = if sides.length() == 2 {
    Some(self.probe_line(device, sides[1].device))
  } else {
    None
  }
  // Let both sides finish their own undo, even when one fails.
  let results = @async.all(
    sides.map(side => {
      () => Ok(side.measure(start, ms, repeat)) catch { error => Err(error) }
    }),
    max_concurrency=2,
  )
  let after = watch_sides(sides, "after")
  for result in results {
    if result is Err(error) {
      raise error
    }
  }
  let elapsed_ms = since_ms(start)
  let (line, reason) : (@measure.BareLine, String?) = match probe {
    None => (Local, None)
    Some(Err(why)) => (Missing, Some(why))
    Some(Ok(finish)) => {
      let line = finish(elapsed_ms)
      if line is Missing {
        (
          Missing,
          Some("the bare line and the app were not measured in the same minute"),
        )
      } else {
        (line, None)
      }
    }
  }
  let watched = observers(
    [..first, ..after],
    match line {
      Measured(line) => Some(line.kib_s)
      _ => None
    },
  )
  let observes = (name : String) => {
    observed_by(watched.found, line=app.of_line(name))
  }
  let values : Array[@measure.Figure] = []
  let readings : Map[String, Array[Int32]] = Map([])
  let without : Map[String, String] = Map([])
  let lost : Map[String, String] = Map([])
  let windows : Array[Json] = []
  for side in sides {
    for name, series in side.series {
      if @measure.repeats(FixedArray::from_array(series.values))
        is Some(repeats) {
        values.push({
          name,
          unit: series.unit,
          better: series.better,
          repeats,
          observed: observes(name),
        })
        readings[name] = series.values
      }
    }
    for name, why in side.without {
      without[name] = why.1
      lost[name] = why.0.code()
    }
    windows.append(side.windows)
  }
  let figures = @measure.Figures::{
    conditions: { devices, line, },
    values: FixedArray::from_array(values),
  }
  let observed = figures.observed() || without.keys().any(observes)
  guard figures.release() is Object(record) &&
    record.get("values") is Some(Object(fields)) else {
    refuse(Failed, "no key for the devices", "check the device registrations")
  }
  // These details belong to the host. A release is always built again
  // from the figures alone.
  for f in values {
    if fields.get(f.name) is Some(Object(field)) {
      field["samples"] = Json(readings[f.name])
      field["margin"] = @help.nullable(f.repeats.margin())
      field["margin_reason"] = Json(f.repeats.margin_reason())
    }
  }
  let short = values.iter().any(f => f.repeats.margin() is None)
  record["without"] = Json(without)
  record["lost"] = Json(lost)
  record["windows"] = Json(windows)
  record["line_reason"] = @help.nullable(reason)
  record["observers"] = Json(watched.found)
  record["observer_check"] = watched.check
  let (build, far_build) = self.both_seen(
    run.device,
    run.far,
    app,
    needed=false,
  )
  let ((row, run), _) = self.settle(dry_run=false, tx => {
    guard open_run(tx) is Some(now) && now.id == run.id else {
      refuse(
        NoRun,
        "the run ended while measuring",
        "take the figures in an open run",
      )
    }
    if registration_keys(tx, sides) != devices {
      registration_changed()
    }
    let run = settle_build(tx, now, build)
    let row = add_figures(
      tx,
      run=run.id,
      figures=Json(record),
      line=if line is Measured(_) { Some(Json(line)) } else { None },
      build~,
      far_build?,
    )
    (row, run)
  })
  let answer : Json = {
    "run": Json(run.id),
    "id": Json(row.id),
    "build": Json(build),
    "far_build": @help.nullable(far_build),
    "uncounted": @help.nullable(run.uncounted(build)),
    "line": Json(line),
    "line_reason": @help.nullable(reason),
    "observed": Json(observed),
    "observers": Json(watched.found),
    "observer_check": watched.check,
    "fix": if observed {
      Json(observer_fix)
    } else {
      Json::null()
    },
    "figures": Json(fields),
    "windows": Json(windows),
    "without": Json(without),
    "elapsed_ms": Json(elapsed_ms),
    "too_short": Json(short),
    "reason": if values.is_empty() {
      let causes : Array[String] = []
      for why in without.values() {
        if !causes.contains(why) {
          causes.push(why)
        }
      }
      Json("nothing was measured: \{causes.join("; ")}")
    } else if short && repeat >= 3 {
      "some readings were lost, and fewer than the three a margin needs are left: `without` says why"
    } else if short {
      "too few repeats to judge every figure, as each margin needs at least three"
    } else {
      Json::null()
    },
  }
  Measured(measured=answer.stringify())
}
