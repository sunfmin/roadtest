///|
/// One word of a line: a quoted one is never a word of the format.
priv struct Word {
  text : String
  quoted : Bool
}

///|
/// Why a line cannot be read.
priv suberror Bad {
  Bad(String)
}

///|
/// The words of a line, up to a `#` that begins one: bare, or in double
/// quotes with `\"`, `\\` and `\n`.
fn words(line : String) -> Array[Word] raise Bad {
  let out : Array[Word] = []
  let chars = line.to_array()
  let mut i = 0
  while i < chars.length() {
    match chars[i] {
      ' ' | '\t' | '\r' => i += 1
      '#' => break
      '"' => {
        let text = StringBuilder()
        i += 1
        let mut closed = false
        while i < chars.length() {
          match chars[i] {
            '"' => {
              closed = true
              i += 1
              break
            }
            '\\' => {
              i += 1
              match chars.get(i) {
                Some('n') => text.write_char('\n')
                Some('"') => text.write_char('"')
                Some('\\') => text.write_char('\\')
                _ =>
                  raise Bad(
                    "after a backslash comes `\"`, `\\` or `n`, nothing else",
                  )
              }
              i += 1
            }
            c => {
              text.write_char(c)
              i += 1
            }
          }
        }
        guard closed else { raise Bad("a quote is opened and never closed") }
        if chars.get(i) is Some(next) && !(next is (' ' | '\t' | '\r')) {
          raise Bad("a space must follow the closing quote")
        }
        out.push({ text: text.to_string(), quoted: true, })
      }
      _ => {
        let text = StringBuilder()
        while chars.get(i) is Some(c) && !(c is (' ' | '\t' | '\r')) {
          guard c != '"' else {
            raise Bad("a quote begins inside a word: quote the whole of it")
          }
          text.write_char(c)
          i += 1
        }
        out.push({ text: text.to_string(), quoted: false, })
      }
    }
  }
  out
}

///|
/// The milliseconds `text` says: `800ms`, `10s` or `2m`.
fn duration(text : String) -> Limit raise Bad {
  let (digits, unit) = if text.has_suffix("ms") {
    (text[:text.length() - 2], 1)
  } else if text.has_suffix("s") {
    (text[:text.length() - 1], 1000)
  } else if text.has_suffix("m") {
    (text[:text.length() - 1], 60000)
  } else {
    raise Bad("`\{text}` is no time: write `800ms`, `10s` or `2m`")
  }
  let mut count : Int32 = 0
  guard digits.length() > 0 && digits.length() <= 6 else {
    raise Bad("`\{text}` is no time: write `800ms`, `10s` or `2m`")
  }
  for c in digits {
    guard c is ('0'..<='9') else {
      raise Bad("`\{text}` is no time: write `800ms`, `10s` or `2m`")
    }
    count = count * 10 + (c.to_int() - '0'.to_int())
  }
  guard count >= 1 && count <= longest / unit else {
    raise Bad("`\{text}` is out of bounds: a limit is 1ms to 10m")
  }
  Limit::new(count * unit)
}

///|
/// Takes `within TIME` off the end of a line's words: the limit it says, or
/// the usual one.
fn within(words : Array[Word]) -> Limit raise Bad {
  let n = words.length()
  if n >= 1 && !words[n - 1].quoted && words[n - 1].text == "within" {
    raise Bad("`within` needs a time: `within 10s`")
  }
  if n >= 2 && !words[n - 2].quoted && words[n - 2].text == "within" {
    let limit = duration(words[n - 1].text)
    words.pop() |> ignore
    words.pop() |> ignore
    limit
  } else {
    Limit::new(5000)
  }
}

///|
/// The words after the verb, which takes exactly `takes`, none empty but the
/// last where `blank` lets it.
fn takes(
  verb : String,
  rest : ArrayView[Word],
  takes : Array[String],
  blank~ : Bool = false,
) -> Array[String] raise Bad {
  guard rest.length() == takes.length() else {
    let more = if rest.length() > takes.length() {
      "; quote what holds a space"
    } else {
      ""
    }
    raise Bad("`\{verb}` takes \{takes.join(" and ")}\{more}")
  }
  for i, word in rest {
    if word.text == "" && !(blank && i == rest.length() - 1) {
      raise Bad("`\{verb}`: \{takes[i]} is empty")
    }
  }
  rest.to_owned().map(word => word.text)
}

///|
/// The keys a chord may end in, beside one letter or digit.
let keys : Array[String] = [
  "return", "tab", "escape", "up", "down", "left", "right", "space", "delete", "home",
  "end", "pageup", "pagedown", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9",
  "f10", "f11", "f12",
]

///|
/// The modifiers and the key of `cmd+shift+s`.
fn chord(text : String) -> (String, String) raise Bad {
  let parts = text.split("+").map(part => part.to_owned()).collect()
  let key = parts.pop().unwrap_or("")
  let one = key.length() == 1 &&
    key.get_char(0) is Some('a'..<='z' | '0'..<='9')
  guard one || keys.contains(key) else {
    raise Bad(
      "`\{key}` is no key: a small letter, a digit, or one of \{keys.join(", ")}",
    )
  }
  for i, part in parts {
    guard part is ("cmd" | "shift" | "option" | "ctrl") else {
      raise Bad("`\{part}` is no modifier: cmd, shift, option or ctrl")
    }
    guard !parts[:i].contains(part) else {
      raise Bad("`\{part}` is there twice")
    }
  }
  (parts.join("+"), key)
}

///|
/// Whether `path` is a field's: names or indexes joined by single dots.
fn field(path : String) -> String raise Bad {
  guard path.split(".").all(part => part != "") else {
    raise Bad("`\{path}` is no field: names joined by dots, as in `link.state`")
  }
  path
}

///|
/// What must be true, from the words after `then` or `wait-until`.
fn expect(line : Int32, text : String, all : Array[Word]) -> Expect raise Bad {
  let limit = within(all)
  let far = all.length() > 0 && !all[0].quoted && all[0].text == "far"
  let all = if far { all[1:] } else { all[:] }
  let named = "value, see, gone, usable, unusable or status"
  guard all.length() > 0 else { raise Bad("what must be true? \{named}") }
  let rest = all[1:]
  let check : Check = match all[0].text {
    _ if all[0].quoted => raise Bad("a check starts with \{named}")
    "value" => {
      let a = takes("value", rest, ["a control", "its value"], blank=true)
      Value(a[0], a[1])
    }
    "see" => {
      let a = takes("see", rest, ["a text"])
      guard a[0].trim(chars="… ") != "" else {
        raise Bad("`see`: any text fits `\{a[0]}`")
      }
      See(a[0])
    }
    "gone" => Gone(takes("gone", rest, ["a text"])[0])
    "usable" => Usable(takes("usable", rest, ["a control"])[0])
    "unusable" => Unusable(takes("unusable", rest, ["a control"])[0])
    "status" => {
      let a = takes("status", rest, ["a field", "its value"], blank=true)
      Status(field(a[0]), a[1])
    }
    other => raise Bad("`\{other}` is no check: \{named}")
  }
  { line, text, check, far, limit, }
}

///|
/// The titles down to an item, none empty and no more than the driver takes.
fn titles(
  verb : String,
  rest : ArrayView[Word],
) -> FixedArray[String] raise Bad {
  guard rest.length() <= 16 else {
    raise Bad("`\{verb}` takes 16 titles at most")
  }
  for word in rest {
    guard word.text.trim() != "" else {
      raise Bad("`\{verb}`: a title is empty")
    }
  }
  FixedArray::from_array(rest.to_owned().map(word => word.text))
}

///|
/// What a line does, from its verb and the words after it.
fn act(verb : Word, rest : ArrayView[Word]) -> Act raise Bad {
  let named = "press, press-first, pick, set, type, type-secret, key, menu, status-item or wait-until"
  match verb.text {
    _ if verb.quoted => raise Bad("a line starts with \{named}, or `then`")
    "press" => Press(takes("press", rest, ["a control"])[0])
    "press-first" => {
      guard rest.length() >= 2 else {
        raise Bad("`press-first` takes two controls or more: `press` takes one")
      }
      for word in rest {
        guard word.text != "" else {
          raise Bad("`press-first`: a control is empty")
        }
      }
      PressFirst(FixedArray::from_array(rest.to_owned().map(word => word.text)))
    }
    "pick" => {
      let a = takes("pick", rest, ["a control", "a choice"])
      Pick(a[0], a[1])
    }
    "set" => {
      let a = takes("set", rest, ["a control", "a value"], blank=true)
      Set(a[0], a[1])
    }
    "type" => {
      let a = takes("type", rest, ["a control", "a text"])
      Type(a[0], a[1])
    }
    "type-secret" => TypeSecret(takes("type-secret", rest, ["a control"])[0])
    "key" =>
      if rest.length() == 3 && !rest[1].quoted && rest[1].text == "in" {
        let (held, key) = chord(rest[0].text)
        guard rest[2].text != "" else { raise Bad("`key`: a control is empty") }
        Key(held, key, Some(rest[2].text))
      } else {
        guard rest.length() == 1 else {
          raise Bad("`key` takes a key, and `in` a control when it is for one")
        }
        let (held, key) = chord(rest[0].text)
        Key(held, key, None)
      }
    "menu" => {
      guard rest.length() >= 2 else {
        raise Bad("`menu` takes a menu's title and then its item's")
      }
      Menu(titles("menu", rest))
    }
    "status-item" => StatusItem(titles("status-item", rest))
    other => raise Bad("`\{other}` is no act: \{named}")
  }
}

///|
/// A step while its lines are still being read.
priv struct Draft {
  line : Int32
  text : String
  source : Array[String]
  act : Act?
  limit : Limit
  expects : Array[Expect]
  /// A line under it could not be read: it is not also told to lack a result.
  mut bad : Bool
}

///|
/// Reads a flow file. Every fault is answered at once, each with its line;
/// an act with nothing that must then be true is one.
pub fn parse(text : String) -> Parsed {
  let faults : Array[Fault] = []
  let drafts : Array[Draft] = []
  let mut above : Array[String] = []
  let mut line : Int32 = 0
  for raw in text.split("\n") {
    line += 1
    let source = raw.trim_end().to_owned()
    let text = source.trim().to_owned()
    if text == "" {
      above = []
      continue
    }
    if text.has_prefix("#") {
      above.push(source)
      continue
    }
    try {
      let all = words(text)
      let first = all[0]
      let rest = all[1:].to_owned()
      if !first.quoted && first.text == "then" {
        match drafts.last() {
          None => raise Bad("`then` comes after an act, and there is none yet")
          Some(draft) => {
            draft.source.append(above)
            draft.source.push(source)
            errdefer {
              draft.bad = true
            }
            draft.expects.push(expect(line, text, rest))
          }
        }
      } else {
        let draft : Draft = {
          line,
          text,
          source: [..above, source],
          act: None,
          limit: Limit::new(5000),
          expects: [],
          bad: true,
        }
        // The next lines belong to it, whether or not it can be read.
        drafts.push(draft)
        let read : Draft = if !first.quoted && first.text == "wait-until" {
          let expect = expect(line, text, rest)
          {
            ..draft,
            act: Some(Wait),
            limit: expect.limit,
            expects: [expect],
            bad: false,
          }
        } else {
          let limit = within(rest)
          { ..draft, act: Some(act(first, rest)), limit, bad: false, }
        }
        drafts[drafts.length() - 1] = read
      }
    } catch {
      Bad(message) => faults.push({ line, message, })
    }
    above = []
  }
  for draft in drafts {
    if draft.expects.length() == 0 && !draft.bad {
      faults.push({
        line: draft.line,
        message: "`\{draft.text}` names nothing that must then be true: add a line `then …`",
      })
    }
  }
  if drafts.length() == 0 && faults.length() == 0 {
    faults.push({ line: 1, message: "the flow has no step", })
  }
  if faults.length() > 0 {
    faults.sort_by((a, b) => a.line.compare(b.line))
    return Faults(FixedArray::from_array(faults))
  }
  let steps : Array[Step] = []
  for draft in drafts {
    if draft.act is Some(act) {
      steps.push({
        line: draft.line,
        text: draft.text,
        source: draft.source.join("\n"),
        act,
        limit: draft.limit,
        expects: FixedArray::from_array(draft.expects),
      })
    }
  }
  Steps(FixedArray::from_array(steps))
}
