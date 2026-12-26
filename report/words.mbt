///|
/// The languages the page is written in.
#derive(Eq, Debug)
pub(all) enum Language {
  English
  Chinese
}

///|
/// The language a tag names, such as `en-GB` or `zh-Hans`; `None` for one
/// the page is not written in, traditional Chinese among them.
pub fn Language::from_tag(tag : String) -> Language? {
  let parts = tag.to_lower().split("-").map(part => part.to_owned()).to_array()
  let traditional = parts
    .iter()
    .any(part => part is ("hant" | "tw" | "hk" | "mo"))
  match parts {
    ["en", ..] => Some(English)
    ["zh", ..] if !traditional || parts.contains("hans") => Some(Chinese)
    _ => None
  }
}

///|
/// The tag the page declares.
pub fn Language::tag(self : Language) -> String {
  match self {
    English => "en"
    Chinese => "zh-Hans"
  }
}

///|
/// The text for this language among `texts`, by language tag: the one of the
/// page's own tag first, else of another tag that names the language.
pub fn Language::pick(self : Language, texts : Map[String, String]) -> String? {
  match texts.get(self.tag()) {
    None =>
      texts
      .iter()
      .find_first(it => Language::from_tag(it.0) == Some(self))
      .map(it => it.1)
    found => found
  }
}

///|
/// The limit of a run whose app has no command that answers its status.
pub fn Language::no_status(self : Language) -> String {
  words(self).no_status
}

///|
/// The page's own words in one language.
priv struct Words {
  verdict : (@run.Verdict, @run.Kind) -> String
  kind : (@run.Kind) -> String
  reason : (@run.Reason) -> String
  nothing_against : String
  decide : String
  /// The version, escaped, is in it.
  decision : (@run.Verdict, @run.Kind, String) -> String
  grave : String
  seen : String
  expected : String
  fixed_means : String
  again : String
  waiting : String
  number : (Int32, String) -> String
  figures : String
  figure : String
  name : (String, String?) -> String
  why : (Why) -> String
  /// The names, escaped, of what else used the devices.
  beside : (String) -> String
  before : String
  not_worse : String
  first : String
  worse : String
  under_floor : String
  not_comparable : String
  untested : String
  no_reason : String
  rest : String
  failed : String
  lesser : String
  solved : String
  passed : String
  excused : String
  limits : String
  no_status : String
}

///|
fn words(language : Language) -> Words {
  match language {
    English => english
    Chinese => chinese
  }
}

///|
/// `n` of a thing, in English.
fn count(n : Int32, one : String, many : String) -> String {
  if n == 1 {
    "1 \{one}"
  } else {
    "\{n} \{many}"
  }
}

///|
/// A figure's name in a language: those `measure` gives, on the far side
/// too, and any other by its `title`, or as the project wrote it.
fn named(
  name : String,
  title : String?,
  launch~ : String,
  cpu~ : String,
  memory~ : String,
  far~ : (String) -> String,
) -> String {
  let own = name => {
    match name {
      "launch" => launch
      "cpu" => cpu
      "memory" => memory
      other => title.unwrap_or(other)
    }
  }
  match name {
    [.. "far.", .. rest] => far(own(rest.to_owned()))
    _ => own(name)
  }
}

///|
/// A value with its unit, one a person reads: memory in MB.
fn amount(value : (Int32, String)) -> String {
  match value {
    (kib, "KiB") if kib >= 1024 => "\{(kib + 512) / 1024} MB"
    (n, "%") => "\{n}%"
    (n, unit) => "\{n} \{unit}"
  }
}

///|
let english : Words = {
  verdict: (verdict, kind) => {
    match (verdict, kind) {
      (Ready, _) => "Ready to release"
      (NotReady, _) => "Not ready to release"
      (CannotSay, Full) => "Cannot say yet"
      (CannotSay, Quick) => "No serious problem found so far"
    }
  },
  kind: kind => {
    match kind {
      Full => "full test"
      Quick => "quick test"
    }
  },
  reason: reason => {
    match reason {
      CasesFailed(n) => "\{count(n, "test", "tests")} failed."
      GraveUnsolved(n) =>
        "\{count(n, "serious problem is", "serious problems are")} not solved."
      FiguresWorse(n) =>
        "\{count(n, "measurement is", "measurements are")} worse than in the last release."
      FiguresUnderFloor(n) =>
        "\{count(n, "measurement misses its", "measurements miss their")} required value."
      CasesUntested(n) =>
        "\{count(n, "required test was", "required tests were")} not done."
      FiguresNotComparable(n) =>
        "\{count(n, "measurement", "measurements")} could not be compared with the last release."
      StillOpen => "The test has not ended yet."
      AnotherBuild =>
        "When the test ended, the app on the device was not the one that was tested."
      BuildUnread =>
        "When the test ended, the device could not be read, so nothing shows that the app on it was the one tested."
      OnlyQuick => "This was a quick test. It covers only a part of the app."
    }
  },
  nothing_against: "Every required test passed, and no serious problem is left.",
  decide: "Your decision",
  decision: (verdict, kind, version) => {
    match (verdict, kind) {
      (Ready, _) =>
        "Release \{version} or not. This test found nothing serious against it; what it did find is below."
      (NotReady, Full) =>
        "Hold \{version} back until the problems are solved and tested again, which is the advice here, or release it knowing that people will meet them."
      (NotReady, Quick) =>
        "Whether to go on with \{version} before the problems are solved. A release needs a full test in any case."
      (CannotSay, Full) =>
        "Have the missing tests done first, which is the advice here, or release \{version} without knowing how they would end."
      (CannotSay, Quick) =>
        "Nothing now. Before \{version} is released, it needs a full test."
    }
  },
  grave: "Serious problems",
  seen: "What happens",
  expected: "What should happen",
  fixed_means: "It is solved when",
  again: "How to see it again",
  waiting: "Said to be fixed, not tested again yet",
  number: (id, version) => "Problem \{id}, seen in \{version}",
  figures: "Measurements",
  figure: "Measured",
  name: (name, title) => {
    named(
      name,
      title,
      launch="Time to start",
      cpu="Processor use",
      memory="Memory",
      far=name => "\{name}, other device",
    )
  },
  why: why => {
    match why {
      Moves(margin) =>
        "It differs by up to \{escape(amount(margin))} from one measurement to the next."
      TooFew => "It was measured too few times."
      NotBefore => "The last release did not measure it."
      OtherDevices => "The last release was measured on other devices."
      OtherLine => "The network was not the same as for the last release."
      Observed => "An observer may have affected the measurements."
      OtherBuild => "It was measured on another build of the app."
      NotMeasured => "It was not measured."
    }
  },
  beside: names => {
    "While this was measured, something else was using a device or its network: \{names}."
  },
  before: "Last release",
  not_worse: "Not worse",
  first: "Nothing to compare with yet",
  worse: "Worse",
  under_floor: "Misses the required value",
  not_comparable: "Cannot be compared",
  untested: "Not tested",
  no_reason: "No reason was recorded.",
  rest: "Everything else",
  failed: "Failed tests",
  lesser: "Smaller problems",
  solved: "Solved, and tested again",
  passed: "Passed tests",
  excused: "Does not apply to this app",
  limits: "What this test could not see",
  no_status: "The app cannot be asked how it is, so it was judged only by what its windows show.",
}

///|
let chinese : Words = {
  verdict: (verdict, kind) => {
    match (verdict, kind) {
      (Ready, _) => "可以发布"
      (NotReady, _) => "还不能发布"
      (CannotSay, Full) => "还不能下结论"
      (CannotSay, Quick) => "目前没有发现严重问题"
    }
  },
  kind: kind => {
    match kind {
      Full => "完整测试"
      Quick => "快速测试"
    }
  },
  reason: reason => {
    match reason {
      CasesFailed(n) => "有 \{n} 项测试没有通过。"
      GraveUnsolved(n) => "有 \{n} 个严重问题还没有解决。"
      FiguresWorse(n) => "有 \{n} 项测量结果比上一版差。"
      FiguresUnderFloor(n) => "有 \{n} 项测量结果没有达到要求。"
      CasesUntested(n) => "有 \{n} 项必须做的测试还没有做。"
      FiguresNotComparable(n) =>
        "有 \{n} 项测量结果无法和上一版比较。"
      StillOpen => "测试还没有结束。"
      AnotherBuild =>
        "测试结束时，设备上的应用已经不是被测试的那一个。"
      BuildUnread =>
        "测试结束时无法读取设备，不能确认上面的应用就是被测试的那一个。"
      OnlyQuick => "这次是快速测试，只覆盖了应用的一部分。"
    }
  },
  nothing_against: "必须做的测试全部通过，没有遗留的严重问题。",
  decide: "需要你决定",
  decision: (verdict, kind, version) => {
    match (verdict, kind) {
      (Ready, _) =>
        "是否发布 \{version}。这次测试没有发现严重问题；发现的其他情况见下文。"
      (NotReady, Full) =>
        "建议先不发布 \{version}，等问题解决并重新测试；也可以照常发布，但用户会遇到这些问题。"
      (NotReady, Quick) =>
        "问题解决之前，是否继续推进 \{version}。无论如何，发布前都要做一次完整测试。"
      (CannotSay, Full) =>
        "建议先补完没做的测试；也可以直接发布 \{version}，但这些测试的结果就无从知道。"
      (CannotSay, Quick) =>
        "现在不需要决定。发布 \{version} 之前，还要做一次完整测试。"
    }
  },
  grave: "严重问题",
  seen: "实际情况",
  expected: "应该怎样",
  fixed_means: "怎样算解决",
  again: "怎样重现",
  waiting: "称已修复，还没有重新测试",
  number: (id, version) => "问题 \{id}，在 \{version} 中发现",
  figures: "测量结果",
  figure: "项目",
  name: (name, title) => {
    named(
      name,
      title,
      launch="启动时间",
      cpu="处理器占用",
      memory="内存占用",
      far=name => "\{name}（另一台设备）",
    )
  },
  why: why => {
    match why {
      Moves(margin) =>
        "多次测量之间本来就会相差 \{escape(amount(margin))} 以内。"
      TooFew => "测量次数太少。"
      NotBefore => "上一版没有测量这一项。"
      OtherDevices => "上一版是在别的设备上测量的。"
      OtherLine => "网络情况和上一版测量时不同。"
      Observed =>
        "测量时有其他程序在旁观看或占用网络，结果可能受到了影响。"
      OtherBuild =>
        "测量时，设备上的应用不是被测试的那一个。"
      NotMeasured => "这一项没有测量。"
    }
  },
  beside: names => {
    "测量时，还有其他程序在使用设备或网络：\{names}。"
  },
  before: "上一版",
  not_worse: "没有变差",
  first: "还没有可比较的数据",
  worse: "变差了",
  under_floor: "没有达到要求",
  not_comparable: "无法比较",
  untested: "没有测试的部分",
  no_reason: "没有记录原因。",
  rest: "其他内容",
  failed: "没有通过的测试",
  lesser: "较小的问题",
  solved: "已解决并重新测试过",
  passed: "通过的测试",
  excused: "不适用于这个应用",
  limits: "这次测试看不到的地方",
  no_status: "这个应用不能直接查询状态，只能根据窗口显示的内容判断。",
}
