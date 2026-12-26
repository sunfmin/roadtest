///|
/// How a program on a device ended.
priv struct Ran {
  /// Its exit code: 124 when its time was up, 127 when it is not there.
  code : Int32
  out : String
  err : String
}

///|
/// A password, on its way from the command that prints it to the one
/// program that needs it. It has no text form, so that no answer, error or
/// store can hold it.
priv struct Secret(Bytes)

///|
/// Runs its arguments but the first as a program, in a process group of its
/// own, and ends all of it once as many seconds as the first says are over:
/// here and on a Mac over SSH alike, where the end of `ssh` would leave the
/// program running. Exits 124 for a time that is up, 125 if the timer
/// cannot be set up, 127 for a missing program. A program's 255 becomes
/// 254 since `ssh` uses 255 for its own failures.
let limited : String =
  #|my $limit = shift; my $pid = fork; defined $pid or exit 125;
  #|if (!$pid) { setpgrp() or exit 125; exec { $ARGV[0] } @ARGV; exit 127 }
  #|$SIG{ALRM} = sub { kill KILL => -$pid; exit 124 };
  #|for my $s (qw(INT TERM HUP)) { $SIG{$s} = sub { kill KILL => -$pid; exit 143 } }
  #|alarm $limit; waitpid $pid, 0;
  #|my $code = $? & 127 ? 128 + ($? & 127) : $? >> 8;
  #|exit($code == 255 ? 254 : $code)

///|
/// How long `ssh` may take to be let in, in seconds.
let ssh_limit : Int32 = 10

///|
/// The one way a program runs on a device: this Mac, or one over SSH. Its
/// arguments reach it as they are, whatever they hold. `input` is its stdin,
/// or what the `file` of this host holds; empty when not given. A `secret`
/// goes there and nowhere else, and what the program says of it is masked. Any exit code is an answer; a device
/// that cannot be reached refuses `unreachable`.
async fn World::run(
  self : World,
  device : @device.Device,
  argv : Array[String],
  limit~ : Int32,
  input? : String,
  secret? : Secret,
  uncompressed~ : Bool = false,
  evidence~ : Bool = false,
  file? : String,
) -> Ran {
  // A concurrent take can recognise our work, on either end of SSH,
  // without asking for the arguments or input of another command.
  let tag = if evidence {
    "# \{@core.binary}-evidence\n"
  } else if uncompressed || file is Some(_) {
    "# \{@core.binary}-transfer\n"
  } else {
    ""
  }
  let wrapped = [
    "/usr/bin/perl",
    "-e",
    tag + limited,
    limit.to_string(),
    ..argv,
  ]
  let (argv, seconds) = match (device.reach, device.address) {
    (Local, _) => (wrapped, limit)
    (Ssh, Some(address)) =>
      (
        [
          "ssh",
          "-T",
          "-o",
          "BatchMode=yes",
          "-o",
          "ConnectTimeout=\{ssh_limit}",
          "-o",
          "ServerAliveInterval=5",
          "-o",
          "ClearAllForwardings=yes",
          ..if uncompressed {
            ["-o", "Compression=no"]
          } else {
            []
          },
          "--",
          address,
          wrapped.map(@device.quoted).join(" "),
        ],
        limit + ssh_limit,
      )
    _ =>
      refuse(
        NotOnIphone,
        "no program runs on the iPhone `\{device.name}` this way",
        "record the case `untested`: this `\{@core.binary}` cannot do it on an iPhone",
      )
  }
  let stdin = match (secret, input) {
    (Some(Secret(bytes)), _) => bytes
    (None, Some(text)) => @utf8.encode(text)
    (None, None) => b""
  }
  // The wrapper ends the program; this is for an `ssh` that hangs.
  let ran = @async.with_timeout_opt((seconds + 3) * 1000, () => {
    piped(argv, stdin, self.env, file?)
  })
  let ran = match ran {
    // A diagnostic can contain part of the input, or escape it differently.
    // Discard it before even an SSH failure can reach the undo's problem.
    Some(ran) if secret is Some(_) && ran.code != 0 =>
      { code: ran.code, out: "", err: "the command exited \{ran.code}", }
    Some(ran) => ran
    None => { code: 124, out: "", err: "", }
  }
  if device.reach is Ssh && ran.code == 255 {
    refuse(
      Unreachable,
      "`\{device.name}` cannot be reached over SSH: \{last_line(ran.err)}",
      "see that it is awake and that `ssh -o BatchMode=yes` to its address asks nothing, then the command again",
    )
  }
  if secret is Some(Secret(bytes)) {
    let text = @utf8.decode_lossy(bytes).trim().to_owned()
    if text != "" {
      return {
        code: ran.code,
        out: ran.out.replace_all(old=text, new="***"),
        err: ran.err.replace_all(old=text, new="***"),
      }
    }
  }
  ran
}

///|
/// Runs `argv` here, `stdin` its input or, when given, `file`, and collects
/// what it says.
async fn piped(
  argv : Array[String],
  stdin : Bytes,
  env : Map[String, String],
  file? : String,
) -> Ran {
  // A name is looked for on the `PATH` given, not on this process's.
  let program = if argv[0].contains("/") {
    argv[0]
  } else {
    match found(argv[0], env) {
      Some(path) => path
      None => return { code: 127, out: "", err: "", }
    }
  }
  let (input, feed) = @process.write_to_process()
  let input = match file {
    None => input
    Some(file) => {
      input.close()
      @process.redirect_from_file(file)
    }
  }
  let mut ran = { code: 127, out: "", err: "", }
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      defer feed.close()
      // A program may end without reading it all.
      feed.write(stdin) catch {
        _ => ()
      }
    })
    let done = @process.run(
      program,
      argv[1:],
      stdin=Shared(input),
      stdout=Collect,
      stderr=Collect,
      extra_env=env,
      accepted_exit_code=_ => true,
    )
    ran = {
      code: done.exit_code,
      out: @utf8.decode_lossy(done.stdout_binary()),
      err: @utf8.decode_lossy(done.stderr_binary()),
    }
  })
  ran
}

///|
/// The last line of `text` that is not empty, for a message.
fn last_line(text : String) -> String {
  let mut last = "it said nothing"
  for line in text.split("\n") {
    if line.trim() != "" {
      last = line.trim().to_owned()
    }
  }
  last
}

///|
/// What `argv` prints on `device`, which must end well: any other end fails
/// the command, naming `what` it was for.
async fn World::must(
  self : World,
  device : @device.Device,
  argv : Array[String],
  what~ : String,
  limit~ : Int32,
) -> String {
  let ran = self.run(device, argv, limit~)
  if ran.code == 0 {
    return ran.out
  }
  let why = match ran.code {
    124 => "it did not end within \{limit} s"
    127 => "`\{argv[0]}` is not there"
    code => "it exited \{code}: \{last_line(ran.err)}"
  }
  refuse(
    Failed,
    "\{what} on `\{device.name}` failed: \{why}",
    "see to it on the device, then the command again",
  )
}

///|
/// The device's password, from the command its registration names, run here.
/// Refuses `no_password` where there is no such command or it prints none;
/// what the command said is never told, since that may be the password.
async fn World::password(self : World, device : @device.Device) -> Secret {
  let command = password_command(device)
  let ran = @async.with_timeout_opt(30000, () => {
    piped(["/bin/sh", "-c", command], b"", self.env)
  })
  if ran is Some({ code: 0, out, .. }) {
    let line = out.trim_end(chars="\r\n")
    if line.trim() != "" &&
      !line.contains("\n") &&
      !line.contains("\r") &&
      !line.contains("\u{0}") {
      return Secret(@utf8.encode(line.to_owned() + "\n"))
    }
  }
  refuse(
    NoPassword,
    "the password command of `\{device.name}` must print one password on one line",
    "run it by hand to see why; it may be waiting for its person to unlock where the password is kept",
  )
}

///|
/// The command that prints the password of `device`, or a refusal.
fn password_command(device : @device.Device) -> String raise {
  guard device.password_command is Some(command) else {
    refuse(
      NoPassword,
      "`\{device.name}` is registered without a password command",
      "ask its person for a command that prints it, and register the device again with `--password-command`; until then record the case `untested`",
    )
  }
  command
}

///|
/// Whether a program `name` is on this process's `PATH`.
async fn World::has(self : World, name : String) -> Bool {
  found(name, self.env) is Some(_)
}

///|
/// Where `name` is on the `PATH` of `env`.
async fn found(name : String, env : Map[String, String]) -> String? {
  for dir in env.get("PATH").unwrap_or("").split(":") {
    let path = "\{dir}/\{name}"
    if dir != "" && (@fs.can_execute(path) catch { _ => false }) {
      return Some(path)
    }
  }
  None
}
