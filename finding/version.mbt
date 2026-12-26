///|
/// Whether the app's version `version` is newer than `than`, as Apple
/// numbers them: `1.10` after `1.9`, `1.4.0` the same as `1.4`, a build in
/// brackets or after `+` deciding between two alike (`1.4 (12)`), and one
/// with a word after `-` before the one without (`1.4-beta.2`, `1.4`).
/// The same version is not newer, nor is one whose text differs in nothing
/// that is ordered.
pub fn newer(version : String, than~ : String) -> Bool {
  let a = parts(version)
  let b = parts(than)
  let main = order(a.main, b.main)
  if main != 0 {
    return main > 0
  }
  let early = match (a.early, b.early) {
    (None, None) => 0
    (None, Some(_)) => 1
    (Some(_), None) => -1
    (Some(x), Some(y)) =>
      if x.0 == y.0 {
        order(x.1, y.1)
      } else {
        alphabetical(x.0, y.0)
      }
  }
  if early != 0 {
    return early > 0
  }
  order(a.build, b.build) > 0
}

///|
priv struct Parts {
  main : Array[Int64]
  /// A beta's word and its numbers.
  early : (String, Array[Int64])?
  build : Array[Int64]
}

///|
fn parts(version : String) -> Parts {
  let main = StringBuilder()
  let early = StringBuilder()
  let build = StringBuilder()
  let mut into = main
  let mut has_early = false
  for char in version.trim() {
    match char {
      '(' | '+' => into = build
      '-' if physical_equal(into, main) => {
        into = early
        has_early = true
      }
      _ => into.write_char(char)
    }
  }
  let word = StringBuilder()
  for char in early.to_string() {
    if char.is_ascii_alphabetic() {
      word.write_char(char.to_ascii_lowercase())
    }
  }
  {
    main: numbers(main.to_string()),
    early: if has_early {
      Some((word.to_string(), numbers(early.to_string())))
    } else {
      None
    },
    build: numbers(build.to_string()),
  }
}

///|
/// The runs of digits in `text`, each a number; one past 18 digits counts
/// as the largest.
fn numbers(text : String) -> Array[Int64] {
  let found = []
  let mut open = false
  for char in text {
    if char.is_ascii_digit() {
      let digit = (char.to_int() - '0'.to_int()).to_int64()
      if !open {
        found.push(0L)
        open = true
      }
      let last = found.length() - 1
      found[last] = if found[last] > 99999999999999999L {
        999999999999999999L
      } else {
        found[last] * 10L + digit
      }
    } else {
      open = false
    }
  }
  found
}

///|
/// `a` against `b`, a number missing counting as 0.
fn order(a : Array[Int64], b : Array[Int64]) -> Int32 {
  let n = if a.length() > b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    let x = a.get(i).unwrap_or(0L)
    let y = b.get(i).unwrap_or(0L)
    if x != y {
      return x.compare(y)
    }
  }
  0
}

///|
/// `a` against `b` as a dictionary has them: `compare` puts the shorter
/// text first.
fn alphabetical(a : String, b : String) -> Int32 {
  let left = a.iter()
  let right = b.iter()
  while true {
    match (left.next(), right.next()) {
      (None, None) => return 0
      (None, Some(_)) => return -1
      (Some(_), None) => return 1
      (Some(x), Some(y)) => if x != y { return x.compare(y) }
    }
  }
  0
}
