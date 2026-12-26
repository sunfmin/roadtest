///|
/// A row read twice for a process. Absent CPU means the process did
/// not last the whole window. Absent memory means it had already ended.
#derive(Eq, Debug)
pub struct Process {
  pid : Int32
  executable : String
  cpu_percent : Int32?
  memory_kib : Int32?
}

///|
/// The totals and the processes they came from. A missing or overflowing
/// part must never make a total look smaller than it was.
#derive(Eq, Debug)
pub struct Window {
  processes : FixedArray[Process]
  cpu_percent : Int32?
  memory_kib : Int32?
}

///|
priv struct Snapshot {
  executable : String
  cpu_cs : Int32
  memory : Int32
}

///|
/// macOS ps prints minutes:seconds.hundredths. Also accept the forms
/// with hours and days. The bound is on total centiseconds.
fn cpu_time(text : StringView) -> Int32? {
  let (clock, fraction) = match text.split_once(".") {
    Some((clock, fraction)) => (clock, fraction)
    None => (text, "00"[:])
  }
  guard fraction.length() <= 2 && natural(fraction) is Some(cs) else {
    return None
  }
  let cs = if fraction.length() == 1 { cs * 10 } else { cs }
  let (days, time) = match clock.split_once("-") {
    None => (0, clock)
    Some((days, time)) => {
      guard natural(days) is Some(d) && d <= 248 else { return None }
      (d, time)
    }
  }
  let (h, m, s) = match time.split(":").collect() {
    [m, s] if days == 0 => (0, m, s)
    [hours, m, s] => {
      guard natural(hours) is Some(h) && h <= 5965 && (days == 0 || h < 24) else {
        return None
      }
      (h, m, s)
    }
    _ => return None
  }
  guard natural(m) is Some(m) &&
    m <= 357913 &&
    (h + days == 0 || m < 60) &&
    natural(s) is Some(s) &&
    s < 60 else {
    return None
  }
  let seconds = ((days * 24 + h) * 60 + m) * 60 + s
  guard seconds <= 21474836 else { return None }
  add(seconds * 100, cs)
}

///|
/// Read exactly the installed bundle, including its helpers. Never
/// match a similarly named app or throw away spaces in its path.
fn snapshots(text : String, bundle : String) -> Map[Int32, Snapshot]? {
  let rows : Map[Int32, Snapshot] = Map([])
  let prefix = bundle + "/Contents/"
  for line in text.split("\n") {
    let line = line.trim().to_owned().replace_all(old="\t", new=" ")
    if line == "" {
      continue
    }
    guard line.split_once(" ") is Some((pid, rest)) &&
      rest.trim_start().split_once(" ") is Some((time, rest)) &&
      rest.trim_start().split_once(" ") is Some((rss, comm)) else {
      return None
    }
    guard comm.trim_start().strip_prefix(prefix) is Some(path) else { continue }
    guard natural(pid) is Some(pid) &&
      pid > 0 &&
      !rows.contains(pid) &&
      !path.is_empty() &&
      cpu_time(time) is Some(cpu_cs) &&
      natural(rss) is Some(memory) else {
      return None
    }
    rows[pid] = { executable: path.to_owned(), cpu_cs, memory, }
  }
  Some(rows)
}

///|
/// Look for the first window on the app's own process. A helper
/// whose path goes through another bundle is not the app.
pub fn app_pid(bundle : String, text : String) -> Int32? {
  guard bundle != "" && snapshots(text, bundle) is Some(rows) else {
    return None
  }
  for pid, row in rows {
    if row.executable.has_prefix("MacOS/") {
      return Some(pid)
    }
  }
  None
}

///|
/// Two `ps -o pid=,time=,rss=,comm=` readings, in either order of PIDs.
pub fn window(
  bundle : String,
  first : String,
  last : String,
  elapsed_ms~ : Int32,
) -> Window? {
  guard bundle != "" &&
    elapsed_ms > 0 &&
    snapshots(first, bundle) is Some(start) &&
    snapshots(last, bundle) is Some(end) else {
    return None
  }
  let rows = []
  let mut cpu = Some(0)
  let mut memory = if end.is_empty() { None } else { Some(0) }
  for pid, e in end {
    let delta = match start.get(pid) {
      Some(s) if s.executable == e.executable && s.cpu_cs <= e.cpu_cs =>
        Some(e.cpu_cs - s.cpu_cs)
      _ => None
    }
    let cpu_percent = delta.bind(cs => per_second(cs, elapsed_ms))
    cpu = match (cpu, delta) {
      (Some(total), Some(value)) => add(total, value)
      _ => None
    }
    memory = memory.bind(total => add(total, e.memory))
    rows.push({
      pid,
      executable: e.executable,
      cpu_percent,
      memory_kib: Some(e.memory),
    })
  }
  for pid, s in start {
    if !end.contains(pid) {
      cpu = None
      rows.push({
        pid,
        executable: s.executable,
        cpu_percent: None,
        memory_kib: None,
      })
    }
  }
  guard !rows.is_empty() else { return None }
  Some({
    processes: FixedArray::from_array(rows),
    cpu_percent: cpu.bind(cs => per_second(cs, elapsed_ms)),
    memory_kib: memory,
  })
}
