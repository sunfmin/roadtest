///|
/// `doctor`: what this machine lacks, which tests that leaves out, and the
/// fix. It asks each program only what changes nothing, runs no password
/// command, and asks for no permission.
async fn answer_doctor(world : World, project~ : String?) -> @core.Answer {
  let lacks : Array[@core.Lack] = []
  world.lacks_of_cua(lacks)
  if !world.has("macpermit") {
    lacks.push({
      finding: "`macpermit` is not on `PATH`",
      leaves_out: "`disturb permission-off`, which a person can do by hand instead",
      fix: "brew install sunfmin/tap/macpermit",
    })
  }
  let devices = world.store.read(device_rows)
  if devices.is_empty() {
    lacks.push({
      finding: "no device is registered",
      leaves_out: "every test: one that is not registered is never touched",
      fix: "ask the person which devices may be used, and with which tier; then `\{@core.binary} device add`",
    })
  }
  // Each may take the whole time a device that is off takes.
  let answers = @async.all(
    devices.map(device => async fn() { lacks_of(world, device) }),
    max_concurrency=4,
  )
  for found in answers {
    lacks.append(found)
  }
  for undo in world.store.read(tx => open_undos(tx, None)) {
    if undo.state.blocks() && !world.at_work(undo.owner) {
      lacks.push({
        finding: "`\{undo.device}` is not as it was: \{undo.what}",
        leaves_out: "every command that changes `\{undo.device}`",
        fix: "\{@core.binary} undo all --device \{undo.device}",
      })
    }
  }
  (world.project(project) |> ignore) catch {
    // A directory that is no project is nothing wrong until one is named.
    Refuse(Refused(faults~, ..)) if project is Some(_) ||
      faults.iter().any(fault => fault.code is BadProject) =>
      for fault in faults {
        lacks.push({
          finding: fault.message,
          leaves_out: "every run of this project",
          fix: fault.fix,
        })
      }
    Refuse(_) => ()
    error => raise error
  }
  Doctor(findings=FixedArray::from_array(lacks))
}

///|
/// What Cua Driver lacks: it, its daemon, its two permissions.
async fn World::lacks_of_cua(self : World, lacks : Array[@core.Lack]) -> Unit {
  let leaves_out = "flows, and pictures of this Mac: `flow play`, `evidence take`"
  if !self.has("cua-driver") {
    lacks.push({
      finding: "`cua-driver` is not on `PATH`",
      leaves_out,
      fix: "install Cua Driver, then let its person grant its two permissions",
    })
    return
  }
  let ran = @async.with_timeout_opt(10000, () => {
    piped(["cua-driver", "permissions", "status", "--json"], b"", self.env)
  })
  let says = match ran {
    Some({ out, .. }) => @json.parse(out) catch { _ => Json::null() }
    None => Json::null()
  }
  let has = key => says is Object(o) && o.get(key) is Some(True)
  if !has("daemon_running") {
    lacks.push({
      finding: "Cua Driver does not run",
      leaves_out,
      fix: "open Cua Driver, then `\{@core.binary} doctor` again",
    })
    return
  }
  let missing = [
      ("accessibility", "Accessibility"),
      ("screen_recording", "Screen Recording"),
    ]
    .filter(permission => !has(permission.0))
    .map(permission => permission.1)
  if !missing.is_empty() {
    lacks.push({
      finding: "Cua Driver lacks \{missing.join(" and ")}",
      leaves_out,
      fix: "ask the person to grant Cua Driver \{missing.join(" and ")} in System Settings, all at once: Accessibility presses and reads the app, Screen Recording takes its pictures",
    })
  }
}

///|
/// What `device` lacks, for the tests its tier allows.
async fn lacks_of(world : World, device : @device.Device) -> Array[@core.Lack] {
  let lacks : Array[@core.Lack] = []
  if device.reach is Ssh {
    (world.run(device, ["/usr/bin/true"], limit=10) |> ignore) catch {
      Refuse(Refused(faults~, ..)) if faults.length() > 0 =>
        lacks.push({
          finding: faults[0].message,
          leaves_out: "every case on `\{device.name}`",
          fix: faults[0].fix,
        })
      error => raise error
    }
  }
  if device.platform is Mac &&
    device.tier.permits(Disturb(Lock), agreed=false) is Now &&
    device.password_command is None {
    lacks.push({
      finding: "`\{device.name}` has no password command",
      leaves_out: "what needs its password there, such as `disturb lock`",
      fix: "ask its person for a command that prints it, then register the device again with `--password-command`",
    })
  }
  lacks
}
