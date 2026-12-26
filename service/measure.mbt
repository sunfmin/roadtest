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
/// Only a named file under the project's releases. No file named by
/// the caller can lead out of it.
async fn release_for(
  dir : String,
  version : String,
) -> (String, @measure.Figures) {
  guard @run.file_name(version) is Some(file) else {
    refuse(
      Usage,
      "the version cannot name a release file",
      "give `--against` a version or leave it out for the last release",
    )
  }
  let json = @json.parse(@fs.read_text("\{dir}/\{releases_path}/\{file}")) catch {
    error if @async.is_being_cancelled() => raise error
    _ => Json::null()
  }
  guard json is { "app_version": String(found), "figures": kept, .. } &&
    found == version &&
    @measure.Figures::read(kept) is Some(figures) else {
    refuse(
      NotThere,
      "no figures for version \{version} in \{releases_path}/\{file}",
      "name a release with figures or leave out `--against` for the last one",
    )
  }
  (version, figures)
}

///|
/// As in the report, compare what was measured last. Never pool
/// repeats from separate takes whose bare lines may have changed.
async fn World::compare_figures(
  self : World,
  run : RunRow,
  app : @project.App,
  against : String,
) -> @core.Answer {
  let rows = self.store.read(tx => figures_rows(tx, run.id))
  let counted = run.counted(rows)
  if counted is None &&
    rows.last() is Some(row) &&
    run.uncounted(row.build) is Some(why) {
    refuse(
      OtherBuild,
      "the figures of this run do not count: \{why}",
      "install the build of the run, then `\{@core.binary} measure take`",
    )
  }
  guard counted is Some(row) &&
    @measure.Figures::read(row.figures) is Some(taken) else {
    refuse(
      NotThere,
      "no figures were taken in this run",
      "run `\{@core.binary} measure take` first",
    )
  }
  let last = if against == "last" {
    last_release(run.project, run.version)
  } else {
    Some(release_for(run.project, against))
  }
  let now = taken.conditions
  let before = last.map_or(now, it => it.1.conditions)
  let comparisons : Map[String, Json] = Map([])
  for value in taken.values {
    let old = last.bind(it => {
      it.1.values.iter().find_first(f => f.name == value.name)
    })
    let floor = app.floors.iter().find_first(it => it.figure == value.name)
    let limit = floor.map(f => @measure.Floor::{
      at_least: f.at_least,
      at_most: f.at_most,
    })
    let c = @measure.compare(value, old, now~, before~, floor?=limit)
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
  if row.figures is { "without": Object(without), .. } {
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
    "observers": Json(observers_of(row.figures)),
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
    guard device_row(tx, side.device.name) == Some(side.device) &&
      tx.query("SELECT figure_key FROM devices WHERE name = ?", [
        Text(side.device.name),
      ])
      is [row] else {
      return ""
    }
    keys = keys + row.text(0)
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
    Some(Ok(p)) => {
      let line = @measure.bare_line(
        kind=p.kind,
        p50_us=p.p50_us,
        p95_us=p.p95_us,
        kib_s=p.kib_s,
        elapsed_ms~,
      )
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
      without[name] = why
    }
    windows.append(side.windows)
  }
  let observed = values.iter().any(f => f.observed) ||
    without.keys().any(observes)
  let figures = @measure.Figures::{
    conditions: { devices, line, },
    values: FixedArray::from_array(values),
  }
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
  let short = values.is_empty() ||
    values.iter().any(f => f.repeats.margin() is None)
  record["without"] = Json(without)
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
    "reason": if short {
      "too few repeats to judge every figure, as each margin needs at least three"
    } else {
      Json::null()
    },
  }
  Measured(measured=answer.stringify())
}
