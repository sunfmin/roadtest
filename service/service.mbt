///|
/// What a command reads besides its request: the store, open for this one
/// request, and the environment.
priv struct World {
  store : @db.Store
  env : Map[String, String]
}

///|
/// Answers every command: the one function the binary carries a `Request` to.
/// It opens the store at `db` on this machine, migrating it, answers the
/// request from it, and holds nothing after. A read answers in one
/// transaction (`store.read`), a write in one `BEGIN IMMEDIATE` transaction
/// that records each change (`store.write`).
pub async fn handle(request : @core.Request, db~ : String) -> @core.Answer {
  handle_in(@env.get_env_vars(), request, db~)
}

///|
/// As [handle], in the environment `env`: its `HOME` is where the app of
/// this Mac is looked for. This is the one place that says of a dry run that
/// nothing was written, whatever the command.
async fn handle_in(
  env : Map[String, String],
  request : @core.Request,
  db~ : String,
) -> @core.Answer {
  let asks : Ref[String?] = { val: None, }
  match (ToJson::to_json(request), answer_in(env, request, db~, asks~)) {
    (_, Refused(..) as refused) => refused
    ({ "dry_run": True, .. }, answer) =>
      DryRun(would=ToJson::to_json(answer).stringify(), needs_yes=asks.val)
    (_, answer) => answer
  }
}

///|
/// What `request` is answered, a dry run as the write would be; `asks` is
/// then what its person is to be asked before the write.
async fn answer_in(
  env : Map[String, String],
  request : @core.Request,
  db~ : String,
  asks~ : Ref[String?],
) -> @core.Answer {
  try {
    let store = @db.open(db, migrations=@core.migrations)
    defer store.close()
    let world = { store, env, }
    match request {
      Doctor(project~) => answer_doctor(world, project~)
      Run(verb) => answer_run(world, verb)
      Next(project~) => answer_next(world, project~)
      Result(case~, outcome~, why~, finding~, evidence~, dry_run~) =>
        answer_result(
          world,
          case~,
          outcome~,
          why~,
          finding~,
          evidence~,
          dry_run~,
        )
      App(verb, device~, project~) =>
        answer_app(world, verb, device~, project~, asks~)
      State(verb, device~, project~) =>
        answer_state(world, verb, device~, project~, asks~)
      Disturb(
        condition~,
        device~,
        seconds~,
        permission~,
        project~,
        agreed~,
        dry_run~,
      ) =>
        answer_disturb(
          world,
          condition~,
          device~,
          seconds~,
          permission~,
          project~,
          agreed~,
          dry_run~,
          asks~,
        )
      Flow(verb, name~, project~) => answer_flow(world, verb, name~, project~)
      Evidence(verb, device~, far~, count~, project~) =>
        answer_evidence(world, verb, device~, far~, count~, project~)
      Measure(verb, project~) => answer_measure(world, verb, project~)
      Finding(verb) => answer_finding(world, verb)
      Report(language~, project~, dry_run~) =>
        answer_report(world, language~, project~, dry_run~)
      Device(verb) => answer_device(world, verb)
      Project(verb, project~) => answer_project(world, verb, project~)
      Undo(verb) => answer_undo(world, verb)
      Changes(since~) => {
        let (changes, cursor) = store.changes(since)
        Changes(
          changes=FixedArray::from_array(
            changes.map(change => change.stringify()),
          ),
          cursor~,
        )
      }
      Db(Export) => Exported(store=store.dump().stringify())
    }
  } catch {
    error => refused(error, db)
  }
}

///|
/// Raised where a command finds it must be refused, however deep:
/// `handle` answers it.
priv suberror Refuse {
  Refuse(@core.Answer)
}

///|
/// Refuses the command: for `code`, `message` what happened, `fix` what to
/// do.
fn[T] refuse(
  code : @core.Refusal,
  message : String,
  fix : String,
) -> T raise Refuse {
  raise Refuse(@core.Answer::refuse(code, message, fix))
}

///|
/// One write of the store in which a command may still be refused: nothing
/// of it is kept then, and the refusal is answered as it is, where
/// `store.write` alone would call it the store's failure.
fn[T] World::settle(
  self : World,
  body : (@db.Tx) -> T raise,
  dry_run~ : Bool,
) -> (T, Bool) raise {
  let mut refusal : @core.Answer? = None
  self.store.write(dry_run~, tx => {
    body(tx) catch {
      Refuse(answer) => {
        refusal = Some(answer)
        raise Refuse(answer)
      }
      error => raise error
    }
  }) catch {
    error =>
      match refusal {
        Some(answer) => raise Refuse(answer)
        None => raise error
      }
  }
}

///|
/// The answer refusing for `error`, the store at `db`.
fn refused(error : Error, db : String) -> @core.Answer {
  match error {
    Refuse(answer) => answer
    @db.Newer(version~, known~) =>
      @core.Answer::refuse(
        StoreNewer,
        "the store `\{db}` is at version \{version}; this `\{@core.binary}` knows up to \{known}",
        "upgrade `\{@core.binary}`: an older one never writes it",
      )
    @db.Expired(since~) =>
      @core.Answer::refuse(
        CursorExpired,
        "the changes after the cursor `\{since}` are no longer kept",
        "read the store whole again, then follow on from the cursor it answers",
      )
    @db.NotACursor(since) =>
      @core.Answer::usage(
        "`\{since}` is not a cursor `\{@core.binary}` handed out",
      )
    @db.Failed(why) =>
      @core.Answer::refuse(
        BadStore,
        "the store `\{db}` cannot be opened, read or written: \{why}",
        "check its directory is writable, or point `--db` at another file",
      )
    error =>
      @core.Answer::refuse(
        Failed,
        "a step failed: \{error}",
        "run `\{@core.binary} undo list` for what it left to put back, then the command again",
      )
  }
}
