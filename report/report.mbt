///|
/// What the page is written from. Every text in it is as somebody wrote it;
/// the page escapes it.
#derive(Debug)
pub(all) struct Page {
  language : Language
  /// The app's name.
  app : String
  /// The version tested.
  version : String
  kind : @run.Kind
  /// The day of the run, such as `2026-03-09`.
  day : String
  verdict : @run.Verdict
  /// What the verdict rests on, the gravest first.
  reasons : Array[@run.Reason]
  /// Every finding not closed or withdrawn, and those this run closed.
  problems : Array[Problem]
  /// The version the figures are compared with.
  previous : String?
  figures : Array[Figure]
  /// What was seen using a device or its network as they were measured.
  observers : Array[String]
  /// Each required case, and any other tried.
  cases : Array[Case]
  /// Why a case or an area does not apply to this app: what, and why.
  excused : Array[(String, String)]
  /// What else limits what the run could see, such as an app that cannot be
  /// asked for its status.
  limits : Array[String]
}

///|
/// A finding, as a person reads it.
#derive(Debug)
pub(all) struct Problem {
  id : Int32
  title : String
  grave : Bool
  stage : Stage
  /// The version it was seen in.
  version : String
  situation : String
  steps : Array[String]
  seen : String
  expected : String
  fixed_means : String
  picture : Picture?
}

///|
/// How far a finding has come.
#derive(Eq, Debug)
pub(all) enum Stage {
  Open
  /// Said to be fixed, and not tested again.
  Waiting
  /// Tested again, and gone.
  Solved
}

///|
/// A picture, small enough to be carried in the page.
#derive(Debug)
pub(all) struct Picture {
  /// Such as `image/jpeg`.
  mime : String
  base64 : String
}

///|
/// A figure beside the last release's, each value with its unit.
#derive(Debug)
pub(all) struct Figure {
  /// As the project or `measure` names it.
  name : String
  /// What the project calls it in the page's language, if it says.
  title : String?
  /// None when it was not measured.
  now : (Int32, String)?
  before : (Int32, String)?
  judged : @run.Judged
  why : Why?
}

///|
/// Why a figure was judged as it was.
#derive(Eq, Debug)
pub(all) enum Why {
  /// It moves by so much between two measurements of one version.
  Moves((Int32, String))
  /// It was measured too few times.
  TooFew
  /// The last release did not measure it.
  NotBefore
  /// The last release was measured on other devices.
  OtherDevices
  /// The network was not the same.
  OtherLine
  /// An observer could have changed the figures of either run.
  Observed
  /// It was measured on another build than the run's.
  OtherBuild
  /// It was not measured.
  NotMeasured
}

///|
/// A case and what became of it.
#derive(Debug)
pub(all) struct Case {
  title : String
  /// What should be seen; empty for an area without a case.
  expected : String
  outcome : @run.Outcome
  /// Why it is untested, or what was seen.
  why : String?
}

///|
/// The page: one HTML text that needs nothing beside it, no script, no font
/// and no other file. In this order: the verdict and its reasons, what the
/// person must decide, the grave findings, the figures, what was not
/// tested, and the rest folded away.
pub fn Page::html(self : Page) -> String {
  let out = StringBuilder()
  let t = words(self.language)
  let name = "\{escape(self.app)} \{escape(self.version)}"
  let tone = match self.verdict {
    Ready => "good"
    NotReady => "bad"
    CannotSay => "unsure"
  }
  out.write_string(
    (
      $|<!doctype html>
      $|<html lang="\{self.language.tag()}">
      $|<head>
      $|<meta charset="utf-8">
      $|<meta name="viewport" content="width=device-width, initial-scale=1">
      $|<meta name="color-scheme" content="light dark">
      $|<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
      $|<title>\{name}: \{(t.verdict)(self.verdict, self.kind)}</title>
      $|<style>\{style}</style>
      $|</head>
      $|<body>
      $|<main>
      $|<header class="\{tone}">
      $|<p class="what">\{name} · \{(t.kind)(self.kind)} · \{escape(self.day)}</p>
      $|<h1>\{(t.verdict)(self.verdict, self.kind)}</h1>
      $|
    ),
  )
  list(
    out,
    if self.reasons.is_empty() {
      [t.nothing_against]
    } else {
      self.reasons.map(reason => (t.reason)(reason))
    },
  )
  out.write_string("</header>\n")
  section(out, t.decide, () => {
    paragraph(out, (t.decision)(self.verdict, self.kind, escape(self.version)))
  })
  let unsolved = self.problems.filter(it => !(it.stage is Solved))
  let grave = unsolved.filter(it => it.grave)
  if !grave.is_empty() {
    section(out, t.grave, () => {
      for problem in grave {
        problem.write(out, t)
      }
    })
  }
  if !self.figures.is_empty() {
    section(out, t.figures, () => self.write_figures(out, t))
  }
  let untested = self.cases.filter(it => it.outcome is Untested)
  if !untested.is_empty() {
    section(out, t.untested, () => write_cases(out, untested, t.no_reason))
  }
  self.write_rest(out, t, unsolved.filter(it => !it.grave))
  out.write_string("</main>\n</body>\n</html>\n")
  out.to_string()
}

///|
/// What is folded away: the failed cases, the lesser findings, what is
/// solved, what passed, what does not apply, and the limits of the run.
fn Page::write_rest(
  self : Page,
  out : StringBuilder,
  t : Words,
  lesser : Array[Problem],
) -> Unit {
  let failed = self.cases.filter(it => it.outcome is Failed)
  let passed = self.cases.filter(it => it.outcome is Passed)
  let solved = self.problems.filter(it => it.stage is Solved)
  out.write_string("<section class=\"rest\">\n<h2>\{t.rest}</h2>\n")
  fold(out, t.failed, failed.length(), () => {
    write_cases(out, failed, t.no_reason)
  })
  fold(out, t.lesser, lesser.length(), () => {
    for problem in lesser {
      problem.write(out, t)
    }
  })
  fold(out, t.solved, solved.length(), () => {
    list(out, solved.map(it => escape(it.title)))
  })
  fold(out, t.passed, passed.length(), () => {
    pairs(out, passed.map(it => (escape(it.title), escape(it.expected))))
  })
  fold(out, t.excused, self.excused.length(), () => {
    pairs(out, self.excused.map(it => (escape(it.0), escape(it.1))))
  })
  fold(out, t.limits, self.limits.length(), () => {
    list(out, self.limits.map(escape))
  })
  out.write_string("</section>\n")
}

///|
fn Problem::write(self : Problem, out : StringBuilder, t : Words) -> Unit {
  let title = escape(self.title)
  out.write_string("<article>\n<h3>\{title}</h3>\n")
  if self.stage is Waiting {
    out.write_string("<p class=\"tag\">\{t.waiting}</p>\n")
  }
  if self.picture is Some(picture) {
    out.write_string(
      "<img alt=\"\{title}\" src=\"data:\{escape(picture.mime)};base64,\{escape(picture.base64)}\">\n",
    )
  }
  pairs(out, [
    (t.seen, escape(self.seen)),
    (t.expected, escape(self.expected)),
    (t.fixed_means, escape(self.fixed_means)),
  ])
  out.write_string("<details><summary>\{t.again}</summary>\n")
  paragraph(out, escape(self.situation))
  out.write_string("<ol>\n")
  for step in self.steps {
    out.write_string("<li>\{escape(step)}</li>\n")
  }
  out.write_string(
    "</ol>\n<p class=\"why\">\{(t.number)(self.id, escape(self.version))}</p>\n</details>\n</article>\n",
  )
}

///|
fn Page::write_figures(self : Page, out : StringBuilder, t : Words) -> Unit {
  let before = match self.previous {
    Some(version) => escape(version)
    None => t.before
  }
  out.write_string(
    "<table>\n<thead><tr><th scope=\"col\">\{t.figure}</th><th scope=\"col\">\{escape(self.version)}</th><th scope=\"col\">\{before}</th></tr></thead>\n<tbody>\n",
  )
  for figure in self.figures {
    let (mark, says) = match figure.judged {
      Held =>
        if figure.before is None {
          ("", t.first)
        } else {
          ("good", t.not_worse)
        }
      Worse => ("bad", t.worse)
      UnderFloor => ("bad", t.under_floor)
      NotComparable => ("unsure", t.not_comparable)
    }
    let why = match figure.why {
      Some(why) => "<span class=\"why\">\{(t.why)(why)}</span>"
      None => ""
    }
    out.write_string(
      "<tr><th scope=\"row\">\{escape((t.name)(figure.name, figure.title))}<span class=\"mark \{mark}\">\{says}</span>\{why}</th><td>\{shown(figure.now)}</td><td>\{shown(figure.before)}</td></tr>\n",
    )
  }
  out.write_string("</tbody>\n</table>\n")
  if !self.observers.is_empty() {
    paragraph(out, (t.beside)(self.observers.map(escape).join(", ")))
  }
}

///|
/// A value with its unit, as HTML.
fn shown(value : (Int32, String)?) -> String {
  match value {
    Some(value) => escape(amount(value))
    None => "–"
  }
}

///|
fn write_cases(
  out : StringBuilder,
  cases : Array[Case],
  no_reason : String,
) -> Unit {
  pairs(
    out,
    cases.map(it => {
      let why = match it.why {
        Some(why) => escape(why)
        None => no_reason
      }
      (escape(it.title), why)
    }),
  )
}

///|
/// A section under its heading. `body` writes HTML.
fn section(out : StringBuilder, title : String, body : () -> Unit) -> Unit {
  out.write_string("<section>\n<h2>\{title}</h2>\n")
  body()
  out.write_string("</section>\n")
}

///|
/// A folded part with its count, nothing when it is empty.
fn fold(
  out : StringBuilder,
  title : String,
  count : Int32,
  body : () -> Unit,
) -> Unit {
  if count > 0 {
    out.write_string(
      "<details class=\"part\"><summary>\{title} <span class=\"count\">\{count}</span></summary>\n",
    )
    body()
    out.write_string("</details>\n")
  }
}

///|
/// `items` are HTML.
fn list(out : StringBuilder, items : Array[String]) -> Unit {
  out.write_string("<ul>\n")
  for item in items {
    out.write_string("<li>\{item}</li>\n")
  }
  out.write_string("</ul>\n")
}

///|
/// `items` are HTML: what it is, then what is said of it.
fn pairs(out : StringBuilder, items : Array[(String, String)]) -> Unit {
  out.write_string("<dl>\n")
  for item in items {
    out.write_string("<dt>\{item.0}</dt><dd>\{item.1}</dd>\n")
  }
  out.write_string("</dl>\n")
}

///|
/// `text` is HTML.
fn paragraph(out : StringBuilder, text : String) -> Unit {
  out.write_string("<p>\{text}</p>\n")
}

///|
/// `text` as HTML shows it, in an element or in a quoted attribute.
fn escape(text : String) -> String {
  let out = StringBuilder()
  for char in text {
    match char {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      '\'' => out.write_string("&#39;")
      _ => out.write_char(char)
    }
  }
  out.to_string()
}
