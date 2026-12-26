///|
/// Only ask ps about processes of this bundle. Recheck the executable
/// in ps: an argument is not the executable, and a pid can be reused.
/// Both the read for an undo and its way back use this same check.
let app_processes : String =
  #|use Cwd 'realpath';
  #|my $app = $verb eq 'take' || $verb eq 'read' ? directory(at($args[0])) : installed(@args);
  #|my $bundle = realpath($app);
  #|die "the installed app was not found\n" unless defined $bundle && -d $bundle && $bundle =~ /\.app$/;
  #|my $prefix = "$bundle/Contents/";
  #|sub processes {
  #|  open my $found, '-|', 'pgrep', '-u', $<, '-f', '^' . quotemeta($prefix) or die "cannot look for the app\n";
  #|  my @pid = map { /^([1-9]\d*)$/ ? $1 : () } <$found>;
  #|  close $found or $? == 256 or die "cannot look for the app\n";
  #|  return () unless @pid;
  #|  open my $ps, '-|', 'ps', '-ww', '-p', join(',', @pid), '-o', 'pid=,time=,rss=,comm=' or die "cannot read ps\n";
  #|  my @rows = grep { /^\s*\d+\s+\S+\s+\S+\s+\Q$prefix\E/ } <$ps>;
  #|  close $ps or die "the app's processes changed while reading ps\n";
  #|  @rows
  #|}
  #|my @rows = processes();
  #|if ($verb eq 'take' || $verb eq 'check') { print "$bundle\n", @rows }
  #|elsif ($verb eq 'read') { print @rows ? "open\n" : "closed\n" }
  #|elsif ($verb eq 'open') {
  #|  die "the app has already opened\n" if @rows;
  #|  exec 'open', '-g', $bundle or die "cannot open the app\n";
  #|}
  #|elsif ($verb eq 'close' && @rows) {
  #|  my @pids = map { /^\s*([1-9]\d*)\s/ ? $1 : () } @rows;
  #|  system 'kill', '-TERM', @pids if @pids;
  #|  for (1 .. 30) {
  #|    select undef, undef, undef, 0.1;
  #|    exit 0 unless processes();
  #|  }
  #|  die "the app is still running\n";
  #|}

///|
fn Sampler::reading(self : Sampler, verb : String) -> Array[String] {
  [
    "/usr/bin/perl",
    "-e",
    hand_start + "\n" + app_processes,
    "--",
    verb,
    ..self.which,
  ]
}

///|
priv struct Sampler {
  world : World
  device : @device.Device
  app : @project.App
  which : Array[String]
  far : Bool
  status : Array[@project.StatusFigure]
  series : Map[String, Series]
  windows : Array[Json]
  without : Map[String, String]
}

///|
priv struct Series {
  unit : String
  better : @measure.Direction
  values : Array[Int32]
}

///|
fn sampler(
  world : World,
  device : @device.Device,
  app : @project.App,
  which : Array[String],
  far~ : Bool,
) -> Sampler {
  let status = app.figures.filter(f => {
    match f.on {
      Device => !far
      Far => far
      Both => true
    }
  })
  {
    world,
    device,
    app,
    which,
    far,
    status,
    series: Map([]),
    windows: [],
    without: Map([]),
  }
}

///|
fn Sampler::name(self : Sampler, name : String) -> String {
  if self.far {
    "far." + name
  } else {
    name
  }
}

///|
fn Sampler::status_name(self : Sampler, f : @project.StatusFigure) -> String {
  if f.on is Both {
    self.name(f.name)
  } else {
    f.name
  }
}

///|
fn Sampler::record(
  self : Sampler,
  name : String,
  unit : String,
  better : @measure.Direction,
  value : Int32?,
  why : String,
) -> Unit {
  guard value is Some(n) && n >= 0 else {
    self.without[name] = why
    return
  }
  match self.series.get(name) {
    None => self.series[name] = { unit, better, values: [n], }
    Some(series) => series.values.push(n)
  }
}

///|
/// An empty second line means the app was closed. A failed reading
/// cannot be taken as permission to open it.
async fn Sampler::snapshot(
  self : Sampler,
  check~ : Bool = false,
) -> (String, String) {
  let ran = self.world.must(
    self.device,
    self.reading(if check { "check" } else { "take" }),
    what="reading the app's processes",
    limit=3,
  )
  guard ran.split_once("\n") is Some((bundle, rows)) && bundle != "" else {
    refuse(
      Failed,
      "no path for the installed app",
      "check the project's installed app",
    )
  }
  (bundle.to_owned(), rows.to_owned())
}

///|
/// The first ordinary window on screen, not just the process starting.
async fn Sampler::first_window(self : Sampler, start : Int64) -> Int32? {
  let cua = self.world.cua(self.device)
  defer @async.protect_from_cancel(() => {
    @async.with_timeout_opt(1000, () => cua.end()) |> ignore
  })
  @async.with_timeout_opt(5000, () => {
    let mut main = None
    for ;; {
      if main is None {
        let (bundle, rows) = self.snapshot()
        main = @measure.app_pid(bundle, rows)
      }
      if main is Some(pid) && !cua.windows(pid).is_empty() {
        return since_ms(start)
      }
      @async.sleep(80)
    }
  }) catch {
    NotSent(..) => None
    error => raise error
  }
}

///|
/// Read the status once for every figure wanted at that instant.
/// The text of the status never goes into a figure or a refusal.
async fn Sampler::numbers(self : Sampler) -> Json {
  match
    @async.with_timeout_opt(2500, () => self.world.status(self.device, self.app)) {
    Some(Read(text)) => @json.parse(text)
    _ => Json::null()
  }
}

///|
/// Keep the process readings on the host. The release holds only the
/// two totals, like any other figure.
fn Sampler::process_window(
  self : Sampler,
  window : @measure.Window?,
  ms : Int32,
) -> Unit {
  self.record(
    self.name("cpu"),
    "%",
    Lower,
    window.bind(w => w.cpu_percent),
    "the CPU time of every process was not available at both ends of the window",
  )
  self.record(
    self.name("memory"),
    "KiB",
    Lower,
    window.bind(w => w.memory_kib),
    "the memory of every process was not available at the end of the window",
  )
  if window is Some(w) {
    let processes : Array[Json] = []
    for process in w.processes {
      processes.push({
        "pid": Json(process.pid),
        "executable": Json(process.executable),
        "cpu_percent": @help.nullable(process.cpu_percent),
        "memory_kib": @help.nullable(process.memory_kib),
      })
    }
    self.windows.push({
      "side": if self.far {
        "far"
      } else {
        "device"
      },
      "elapsed_ms": Json(ms),
      "processes": Json(processes),
    })
  }
}

///|
/// Counters need two readings. A gauge needs just the last one.
/// Time each pair from its own start so neither gets a guessed rate.
async fn Sampler::sample(self : Sampler, ms : Int32) -> Unit {
  let counters = self.status.iter().any(f => f.per_second)
  let first = if counters { self.numbers() } else { Json::null() }
  let counters_start = @async.now()
  let (bundle, a) = self.snapshot()
  let start = @async.now()
  @async.sleep(ms)
  let (path, b) = self.snapshot()
  let elapsed_ms = since_ms(start)
  let window = if bundle == path {
    @measure.window(bundle, a, b, elapsed_ms~)
  } else {
    None
  }
  self.process_window(window, elapsed_ms)
  if self.status.is_empty() {
    return
  }
  let last = self.numbers()
  let elapsed_ms = since_ms(counters_start)
  for f in self.status {
    let end = @measure.status_number(last, f.path)
    let value = if f.per_second {
      @measure.counter_rate(
        @measure.status_number(first, f.path),
        end,
        elapsed_ms,
      )
    } else {
      end
    }
    self.record(
      self.status_name(f),
      f.unit,
      if f.better == "higher" {
        Higher
      } else {
        Lower
      },
      value,
      if f.per_second {
        "no pair of increasing counter readings at " +
        f.path +
        " in the app's status"
      } else {
        "no whole number at " + f.path + " in the app's status"
      },
    )
  }
}

///|
fn Sampler::miss(self : Sampler, why : String) -> Unit {
  for name in ["launch", "cpu", "memory"] {
    self.without[self.name(name)] = why
  }
  for f in self.status {
    self.without[self.status_name(f)] = why
  }
}

///|
/// Keep the last seconds for putting the launch back. Only the reads
/// are timed out here, never the change or its undo.
async fn Sampler::sample_in_time(
  self : Sampler,
  start : Int64,
  ms : Int32,
) -> Unit {
  let elapsed = since_ms(start)
  if elapsed < 0 ||
    elapsed > 57000 - ms ||
    @async.with_timeout_opt(57000 - elapsed, () => self.sample(ms)) is None {
    self.miss("there was too little time left in the minute for this window")
  }
}

///|
/// Only a device on which closing the app is allowed can lend us a
/// fresh launch. An app already open is measured as it stands.
async fn Sampler::measure(
  self : Sampler,
  start : Int64,
  ms : Int32,
  repeat : Int32,
) -> Unit {
  let (_, rows) = self.snapshot(check=true)
  let launch = rows == ""
  if launch && self.device.tier.permits(Disturb(Kill), agreed=false) is Never {
    self.miss(
      "the app is closed and this tier does not allow opening it and closing it again",
    )
    return
  }
  if !launch {
    self.without[self.name("launch")] = "the app was already open"
  }
  for _ in 0..<repeat {
    let elapsed = since_ms(start)
    if elapsed < 0 || elapsed > 53000 - ms {
      self.miss(
        "there was too little time left in the minute for another repeat",
      )
      break
    }
    if launch {
      let change : Change = {
        what: "the app was closed, and is open for measurement",
        read: self.reading("read"),
        back: self.reading("close"),
        clean: [],
        password: false,
        left: false,
      }
      self.world.change(self.device, Disturb(Kill), change, () => {
        let opened = @async.now()
        self.world.must(
          self.device,
          self.reading("open"),
          what="opening the app in the background",
          limit=4,
        )
        |> ignore
        self.record(
          self.name("launch"),
          "ms",
          Lower,
          self.first_window(opened),
          "the first window could not be seen within five seconds",
        )
        self.sample_in_time(start, ms)
      })
    } else {
      self.sample_in_time(start, ms)
    }
  }
}
