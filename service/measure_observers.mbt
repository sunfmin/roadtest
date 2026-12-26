///|
/// Only passive readings. Look for established VNC connections, not
/// a listening server. Ask pgrep for pids alone, never for arguments.
/// The app and all its helpers are excluded by their executable paths.
let look_for_observers : String =
  #|use Cwd 'realpath';
  #|my $app = at($args[0]); my $tool = quotemeta($args[1]);
  #|my $prefix = (realpath($app) // $app) . '/Contents/';
  #|my (%own, %names, %cpu, %kind, @missing);
  #|my ($net, $bytes) = said('nettop', '-P', '-n', '-x', '-t', 'external', '-L', '2', '-s', '1', '-J', 'bytes_in,bytes_out');
  #|if ($net || $bytes !~ /\S/) { push @missing, "external byte counts from nettop"; $bytes = '' }
  #|my ($bad, $list) = said('ps', '-axww', '-o', 'pid=,pcpu=,comm=');
  #|push @missing, "process executable paths" if $bad;
  #|for (split /\n/, $list) {
  #|  my ($pid, $cpu, $path) = /^\s*(\d+)\s+([\d.]+)\s+(.+)$/ or next;
  #|  $cpu{$pid} = int($cpu + 0.5);
  #|  if (index($path, $prefix) == 0 || index($path, "$app/Contents/") == 0) { $own{$pid} = 1; next }
  #|  my $name = $names{$pid} = basename($path);
  #|  $kind{$pid} = 'screen_sharing' if $name =~ /^(?:Screen Sharing|ScreenSharing|VNC[ -]?(?:Viewer|Client))$/i;
  #|  $kind{$pid} = 'server' if $name =~ /^(?:screensharingd|screensharingagent|vncserver|ARDAgent)$/i;
  #|  $kind{$pid} = 'screen_recording' if $name =~ /^screen[ -]?record(?:ing|er)?$/i;
  #|}
  #|my ($sockets, $connections, $err) = said('lsof', '-nP', '-a', '-iTCP:5900-5999', '-sTCP:ESTABLISHED', '-Fpc');
  #|push @missing, "established VNC sockets" if $sockets > 1 || length($err);
  #|for (split /\n/, $connections) {
  #|  $kind{$1} = 'screen_sharing' if /^p(\d+)$/;
  #|}
  #|my ($power, $claims) = said('pmset', '-g', 'assertions');
  #|push @missing, "active screen capture assertions" if $power;
  #|for (split /\n/, $claims) {
  #|  $kind{$1} = 'screen_recording' if /pid\s+(\d+)\(.*(?:screen[ _-]?(?:capture|record)|recording the screen)/i;
  #|}
  #|for my $job (
  #|  ['screen_recording', '(^|/)screencapture(ui)?[[:space:]].*-[a-zA-Z]*[vV]'],
  #|  ['evidence', "$tool-evidence|(^|/)$tool([[:space:]]+[^[:space:]]+)*[[:space:]]evidence([[:space:]]|\$)"],
  #|  ['transfer', "$tool-transfer"],
  #|) {
  #|  my ($code, $pids) = said('pgrep', '-f', $job->[1]);
  #|  push @missing, $job->[0] . " processes" if $code > 1;
  #|  for (split /\n/, $pids) { $kind{$1} = $job->[0] if /^(\d+)$/ }
  #|}
  #|my $unseen;
  #|for (split /\n/, $bytes) {
  #|  next unless /\.(\d+)"?,\s*\d+,\s*\d+,?\s*$/;
  #|  $kind{$1} //= 'traffic';
  #|}
  #|my @visible;
  #|for my $pid (sort { $a <=> $b } keys %kind) {
  #|  next if $own{$pid};
  #|  if (!$names{$pid}) { $unseen = 1; next }
  #|  push @visible, [int($pid), $names{$pid}, $kind{$pid}, $cpu{$pid}];
  #|}
  #|push @missing, "processes that ended or whose executable cannot be read" if $unseen;
  #|print $json->encode({ bytes => $bytes, visible => \@visible, missing => \@missing });

///|
priv struct Watch {
  device : String
  when : String
  /// Each process: its number, name, kind and CPU in percent of one core.
  visible : Array[(Int32, String, String, Int32)]
  /// The byte counts as they were read, empty when they were not.
  bytes : String
  rates : Array[@measure.Traffic]
  missing : Array[String]
}

///|
async fn Sampler::watch(self : Sampler, when : String) -> Watch {
  let empty : Watch = {
    device: self.device.name,
    when,
    visible: [],
    bytes: "",
    rates: [],
    missing: ["the observer check did not answer"],
  }
  let argv = [
    "/usr/bin/perl",
    "-e",
    hand_start + "\n" + look_for_observers,
    "--",
    "observe",
    self.which[0],
    @core.binary,
  ]
  let start = @async.now()
  let result = @async.with_timeout_opt(5000, () => {
    self.world.run(self.device, argv, limit=4)
  }) catch {
    error if @async.is_being_cancelled() => raise error
    _ =>
      return {
        ..empty,
        missing: ["the device could not be reached for this observer check"],
      }
  }
  guard result is Some(ran) && ran.code == 0 else { return empty }
  let elapsed_ms = since_ms(start)
  try {
    guard @json.parse(ran.out)
      is { "bytes": String(csv), "visible": visible, "missing": missing, .. } else {
      return empty
    }
    let (rates, incomplete) = @measure.traffic(csv, elapsed_ms~)
    let missing : Array[String] = @json.from_json(missing)
    if incomplete && csv != "" {
      missing.push("two complete byte readings for every process")
    }
    { ..empty, visible: @json.from_json(visible), bytes: csv, rates, missing, }
  } catch {
    _ =>
      {
        ..empty,
        missing: ["the process and traffic readings could not be understood"],
      }
  }
}

///|
/// Take the two sides together. Neither check overlaps our own speed
/// measurement or a window of the app.
async fn watch_sides(sides : Array[Sampler], when : String) -> Array[Watch] {
  @async.all(sides.map(side => () => side.watch(when)), max_concurrency=2)
}

///|
priv struct Observers {
  found : Array[Json]
  check : Json
}

///|
/// Every session is named, and what it can have changed: a quiet one just
/// the figures of the line, one that is at work every figure.
/// A background server alone is no session.
fn observers(watches : Array[Watch], speed : Int32?) -> Observers {
  let limit = @measure.observer_limit(speed)
  let found : Array[Json] = []
  let missing : Array[Json] = []
  for watch in watches {
    let rates : Map[Int32, @measure.Traffic] = Map([])
    for rate in watch.rates {
      rates[rate.pid] = rate
    }
    for entry in watch.visible {
      let (pid, process, kind, cpu_percent) = entry
      let rate = rates.get(pid)
      let kib_s = match rate {
        Some(rate) => Some(rate.kib_s)
        // Not among the processes that were counted, it moved nothing.
        None if watch.bytes != "" && !watch.bytes.contains(".\{pid},") =>
          Some(0)
        None => None
      }
      let all = @measure.observes_all(
        records=kind is ("screen_recording" | "evidence"),
        kib_s~,
        limit~,
        cpu_percent~,
      )
      let kind = match kind {
        "server" => {
          guard (rate is Some(r) && r.moved) ||
            cpu_percent >= @measure.OBSERVER_CPU else {
            continue
          }
          "screen_sharing"
        }
        "traffic" => {
          guard rate is Some(r) && r.kib_s >= limit else { continue }
          kind
        }
        _ => kind
      }
      found.push({
        "device": Json(watch.device),
        "when": Json(watch.when),
        "pid": Json(pid),
        "process": Json(process),
        "kind": Json(kind),
        "kib_s": @help.nullable(rate.map(r => r.kib_s)),
        "cpu_percent": Json(cpu_percent),
        "observes": if all {
          "every_figure"
        } else {
          Json(line_figures)
        },
      })
    }
    if !watch.missing.is_empty() {
      missing.push({
        "device": Json(watch.device),
        "when": Json(watch.when),
        "unseen": Json(watch.missing),
      })
    }
  }
  let check : Json = {
    "limit_kib_s": Json(limit),
    "why": if speed is Some(_) {
      "One twentieth of the bare line's speed is a quarter of the variation allowed between like lines."
    } else {
      "There was no bare line speed to take a fraction of. Transfers of at least 1 MiB/s are still named."
    },
    "unseen": Json(missing),
    "limits": "One second before and after, on all external interfaces together. Other users' sockets, private recording sessions and activity between checks can be invisible. A null rate means no pair of byte readings. CPU is what ps states of the last seconds.",
  }
  { found, check, }
}

///|
/// What a quiet session can have changed, as `observes` names it.
let line_figures : String = "line_figures"

///|
/// Whether one of the observers `found` can have changed a figure, `line`
/// saying whether it is one of the line. One kept without `observes` is from
/// when each was held to change all.
fn observed_by(found : Array[Json], line~ : Bool) -> Bool {
  found
  .iter()
  .any(it => {
    line || !(it is { "observes": String(what), .. } && what == line_figures)
  })
}

///|
/// The observers kept with a take of figures.
fn observers_of(figures : Json) -> Array[Json] {
  match figures {
    { "observers": Array(found), .. } => found
    _ => []
  }
}

///|
let observer_fix : String = "Close only the viewing or recording session you started for this test. Let your own evidence or transfer finish. Leave anyone else's session or transfer alone and ask its owner when to try again. Then take the figures again."
