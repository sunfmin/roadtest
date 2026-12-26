///|
/// `finding`: records and follows findings.
async fn answer_finding(
  world : World,
  verb : @core.FindingVerb,
) -> @core.Answer {
  match verb {
    Add(from~, dry_run~) => world.add_finding(from, dry_run~)
    List => {
      let (rows, cursor) = world.store.read(tx => {
        (finding_rows(tx), tx.cursor())
      })
      let unsolved = rows
        .filter(it => it.state.unsolved())
        .map(it => {
          let line : Json = {
            "id": ToJson::to_json(it.id),
            "state": ToJson::to_json(it.state),
            "title": ToJson::to_json(it.record.title),
            "grave": ToJson::to_json(it.record.grave),
            "case": ToJson::to_json(it.record.case_id),
            "device": ToJson::to_json(it.record.device),
            "version": ToJson::to_json(it.record.version),
            "fixed_in": @help.nullable(it.fixed_in),
          }
          line
        })
      Unsolved(unsolved=ToJson::to_json(unsolved).stringify(), cursor~)
    }
    Show(id~) =>
      FindingShown(finding=ToJson::to_json(world.finding(id)).stringify())
    Waiting(id~, version~, dry_run~) => {
      let version = version.trim().to_owned()
      world.move_finding(id, dry_run~, (_, row) => {
        let newer = @finding.newer(version, than=row.record.version)
        {
          ..row,
          state: stepped(row, row.state.fixed(newer~)),
          fixed_in: Some(version),
        }
      })
    }
    Retest(id~, outcome~, dry_run~) =>
      world.retest_finding(id, outcome is Passed, dry_run~)
    Withdraw(id~, why~, dry_run~) => {
      let why = why.trim().to_owned()
      world.move_finding(id, dry_run~, (_, row) => {
        ..row,
        state: stepped(row, row.state.withdrawn(reason=why != "")),
        why: Some(why),
      })
    }
  }
}

///|
/// The finding `id`, or the refusal.
fn World::finding(self : World, id : Int32) -> FindingRow raise {
  match self.store.read(tx => finding_row(tx, id)) {
    Some(row) => row
    None =>
      refuse(
        NotThere,
        "there is no finding \{id}",
        "run `\{@core.binary} finding list` for those not solved",
      )
  }
}

///|
/// The state `step` leads to, or the refusal of a move `row` may not make.
fn stepped(row : FindingRow, step : @finding.Step) -> @finding.State raise {
  match step {
    To(state) => state
    No(why) => {
      let (message, fix) = why.words()
      refuse(FindingStays, "finding \{row.id} stays as it is: \{message}", fix)
    }
  }
}

///|
/// Moves the finding `id` to what `to` makes of it, in one transaction.
fn World::move_finding(
  self : World,
  id : Int32,
  to : (@db.Tx, FindingRow) -> FindingRow raise,
  dry_run~ : Bool,
) -> @core.Answer raise {
  self.finding(id) |> ignore
  let (row, changed) = self.settle(dry_run~, tx => {
    guard finding_row(tx, id) is Some(from) else {
      fail("finding \{id} is not there")
    }
    let to = to(tx, from)
    set_finding(tx, from, to)
    to
  })
  let written : Json = { "finding": ToJson::to_json(row) }
  Written(
    written=written.stringify(),
    changed~,
    undo=[],
    irreversible=Some(
      "a finding only goes on: what was said of it stays in `\{@core.binary} changes`",
    ),
  )
}

///|
/// Refuses a record for each of its faults.
fn[T] bad(faults : Array[String]) -> T raise {
  raise Refuse(
    @core.Answer::refuse_all(
      faults.map(message => {
        code: @core.Refusal::BadFinding,
        message,
        fix: "correct the record, then `\{@core.binary} finding add` again; `\{@core.binary} finding --help` says what each field holds",
      }),
    ),
  )
}

///|
async fn World::add_finding(
  self : World,
  from : String,
  dry_run~ : Bool,
) -> @core.Answer {
  let run = self.open()
  let text = if from == "-" {
    @utf8.decode_lossy(@stdio.stdin.read_all())
  } else {
    @fs.read_text(from) catch {
      error if @async.is_being_cancelled() => raise error
      _ => bad(["`\{from}` cannot be read"])
    }
  }
  let json = @json.parse(text) catch {
    error => bad(["the record is not JSON: \{error}"])
  }
  let read = @finding.Record::read(json)
  let faults = match read {
    Ok(_) => []
    Err(faults) => faults
  }
  let (_, app) = self.project(Some(run.project))
  let evidence = self.store.read(evidence_rows)
  // What it names is looked for in a record that lacks a part too, so that
  // every fault is told at once.
  let named = @finding.named(json)
  if named.case_id is Some(id) && !app.cases.iter().any(it => it.id == id) {
    faults.push("the project has no case `\{id}`")
  }
  if named.device is Some(name) &&
    self.store.read(tx => device_row(tx, name)) is None {
    faults.push("no device `\{name}` is registered")
  }
  for it in named.evidence {
    if !evidence
      .iter()
      .any(row => row.files.contains(it) || row.id.to_string() == it) {
      faults.push(
        "no evidence `\{it}` was taken: `evidence` holds what `\{@core.binary} evidence take` answered",
      )
    }
  }
  guard read is Ok(record) && faults.is_empty() else { bad(faults) }
  let (row, changed) = self.store.write(dry_run~, tx => {
    let row = add_finding(tx, record, run=Some(run.id))
    for piece in evidence {
      if shows(piece, record) {
        tie_evidence(tx, piece, row.id)
      }
    }
    row
  })
  let written : Json = { "finding": ToJson::to_json(row) }
  Written(
    written=written.stringify(),
    changed~,
    undo=[
      "\{@core.binary} finding withdraw \{row.id} --why 'recorded by mistake'",
    ],
    irreversible=None,
  )
}

///|
/// Says that `piece` shows the finding `id`, unless it shows one already.
fn tie_evidence(tx : @db.Tx, piece : EvidenceRow, id : Int32) -> Unit raise {
  if piece.finding is None {
    tx.execute("UPDATE evidence SET finding = ? WHERE id = ?", [
      Int(id),
      Int(piece.id),
    ])
    tx.change(
      kind="evidence",
      id=piece.id.to_string(),
      from=Some(ToJson::to_json(piece)),
      to=Some(ToJson::to_json({ ..piece, finding: Some(id), })),
    )
  }
}

///|
/// The finding's own case was played again in the open run: the finding
/// moves, and the case's outcome is recorded, both or neither.
async fn World::retest_finding(
  self : World,
  id : Int32,
  passed : Bool,
  dry_run~ : Bool,
) -> @core.Answer {
  let run = self.open()
  let (_, app) = self.project(Some(run.project))
  self.finding(id) |> ignore
  let (build, far_build) = self.both_seen(run.device, run.far, app, needed=true)
  self.move_finding(id, dry_run~, (tx, row) => {
    let state = stepped(
      row,
      row.state.retested(
        // The command names a finding, and so its case and no other.
        same_case=true,
        same_device=on_its_device(run, row),
        newer=has_fix(run, row),
        passed~,
      ),
    )
    let run = settle_build(tx, run_row(tx, run.id).unwrap_or(run), build)
    if run.uncounted(build) is Some(why) {
      refuse(
        OtherBuild,
        "finding \{id} stays as it is: \{why}",
        "test it again on the build of the run, then the command again; another build is tested in a run of its own",
      )
    }
    let record = if passed {
      row.record
    } else {
      // What was taken in this run and shows no finding yet.
      let pieces = evidence_rows(tx).filter(it => {
        it.run == Some(run.id) && it.finding is None
      })
      if !pieces.iter().any(it => it.device == row.record.device) {
        refuse(
          BadFinding,
          "a failed retest opens finding \{id} again with new evidence, and this run has none of `\{row.record.device}` that shows no other finding",
          "take it as it fails, `\{@core.binary} evidence take --device \{row.record.device}`, then the command again",
        )
      }
      for piece in pieces {
        tie_evidence(tx, piece, id)
      }
      row.record.with_evidence(
        pieces
        .map(it => {
          if it.files.is_empty() {
            [it.id.to_string()]
          } else {
            it.files
          }
        })
        .flatten(),
      )
    }
    set_result(
      tx,
      run=run.id,
      case_id=row.record.case_id,
      outcome=if passed { Passed } else { Failed },
      why=Some("The retest of finding \{id}."),
      finding=if passed { None } else { Some(id) },
      build~,
      far_build?,
    )
    |> ignore
    { ..row, state, record, }
  })
}
