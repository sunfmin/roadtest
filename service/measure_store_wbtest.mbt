///|
/// Read what the host itself knows, through the store's export.
async fn registered_key(db : String) -> String {
  guard handle(Db(Export), db~) is Exported(store~) &&
    @json.parse(store) is Object(root) &&
    root.get("tables") is Some(Object(tables)) &&
    tables.get("devices") is Some(Array([Object(row)])) &&
    row.get("figure_key") is Some(String(id)) else {
    fail("no registration key for comparisons")
  }
  id
}

///|
async test "evidence and transfers name their work on both ends of the SSH reach" {
  over_ssh(shell="/bin/sh", async fn(world, far, dir) {
    let bin = "\{dir}/bin"
    @fs.mkdir(bin)
    @fs.symlink(target=@fs.realpath("tests/standins/ssh"), "\{bin}/ssh")
    let driver =
      #|#!/bin/sh
      #|test "$2" = get_window_state || exit 1
      #|cat >/dev/null
      #|echo '{"screenshot_png_b64":"cGljdHVyZQ=="}'
    @fs.write_text("\{bin}/cua-driver", driver + "\n", permission=0o755)
    assert_true(@fs.can_execute("\{bin}/ssh"))
    assert_true(@fs.can_execute("\{bin}/cua-driver"))
    world.env["PATH"] = "\{bin}:/usr/bin:/bin"
    assert_eq(world.cua(far).picture(9999991, 9999992), b"picture")
    @fs.write_text("\{dir}/shipment", "private-contents")
    let sent = world.run(far, ["wc", "-c"], limit=4, file="\{dir}/shipment")
    assert_eq(sent.out.trim().to_owned(), "16")
    let log = @fs.read_text("\{dir}/ssh")
    guard @json.parse(log) is { "log": [first, second], .. } else {
      fail("two calls over SSH")
    }
    assert_true(first.stringify().contains("roadtest-evidence"))
    assert_true(second.stringify().contains("roadtest-transfer"))
    assert_false(log.contains("private-contents"))
    assert_false(log.contains("screenshot_format"))
  })
}

///|
async test "even with every case passed the verdict cannot be ready on observed figures" {
  with_host(async fn(host) {
    host.start("1.0")
    host.pass()
    let figures = started(900)
    guard figures is Object(fields) else { fail("no figures") }
    fields["observed"] = true
    host.write(tx => {
      guard open_run(tx) is Some(run) else { fail("no run") }
      add_figures(tx, run=run.id, figures~, line=None)
    })
    |> ignore
    assert_eq(host.verdict(), "cannot_say")
    guard host.done(Report(language=Some("en"), project=None, dry_run=false))
      is { "report": String(path), .. } else {
      fail("no report")
    }
    let page = @fs.read_text(path)
    assert_true(
      page.contains("An observer may have affected the measurements."),
    )
    host.done(Run(End(dry_run=false))) |> ignore
    host.start("2.0")
    host.pass()
    host.write(tx => {
      guard open_run(tx) is Some(run) else { fail("no run") }
      add_figures(tx, run=run.id, figures=started(900), line=None)
    })
    |> ignore
    assert_eq(host.verdict(), "cannot_say")
  })
}

///|
async test "figures follow one device registration, never a name used again" {
  @scratch.with_dir("registrations", async fn(root) {
    let db = "\{root}/store.db"
    let name = "private-name"
    let add = @core.Request::Device(
      Add(
        name~,
        platform=Mac,
        tier=Connect,
        reach=Local,
        address=None,
        password_command=None,
        dry_run=false,
      ),
    )
    guard handle(add, db~) is DeviceSet(changed=true, ..) else { fail("add") }
    let first = registered_key(db)
    assert_eq(first.length(), 32)
    assert_false(first.contains(name))
    guard handle(add, db~) is DeviceSet(changed=false, ..) else {
      fail("again")
    }
    assert_eq(registered_key(db), first)
    ignore(handle(Device(Remove(name~, dry_run=false)), db~))
    ignore(handle(add, db~))
    assert_true(registered_key(db) != first)
  })
}

///|
async test "the migration also gives an earlier registration a stable key" {
  @scratch.with_dir("earlier", async fn(root) {
    let db = "\{root}/store.db"
    let earlier = @core.migrations
      .iter()
      .take_while(step => !step.contains("figure_key"))
      .collect()
    let store = @db.open(db, migrations=earlier)
    store.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO devices (name,platform,tier,reach) VALUES ('earlier','mac','free','local')",
        [],
      )
    })
    |> ignore
    store.close()
    let key = registered_key(db)
    assert_eq(key.length(), 32)
    assert_eq(registered_key(db), key)
  })
}
