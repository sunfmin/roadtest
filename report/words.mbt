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
/// What an area tests, the title of one that has no case.
pub fn Language::area(self : Language, area : @project.Area) -> String {
  (words(self).area)(area)
}

///|
/// Why an area without a case is untested.
pub fn Language::no_case(self : Language) -> String {
  words(self).no_case
}

///|
/// Why a case that was tried on another build is untested.
pub fn Language::uncounted(self : Language) -> String {
  words(self).uncounted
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
  /// A kind of device and its macOS, both escaped.
  system : (String, String) -> String
  no_system : String
  other_device : String
  not_measured : String
  /// The limits, escaped, at least and at most; empty when there is none.
  limit : (String?, String?) -> String
  /// Whether what was watching changed the measurements, after `beside`.
  changed_none : String
  changed_some : String
  changed_all : String
  why_untested : String
  noted : String
  situation : String
  area : (@project.Area) -> String
  no_case : String
  uncounted : String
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
      Observed => "Something else that was running may have changed this."
      OtherBuild => "It was measured on another build of the app."
      NotMeasured(lost) =>
        match lost {
          Some(NoReopening) =>
            "On this device the app may not be closed and opened for a test, which this takes."
          Some(Running) =>
            "The app was already open, and this is measured from closed."
          Some(Closed) =>
            "The app was closed, and may not be opened for a test on this device."
          Some(NoWindow) => "The app showed no window within five seconds."
          Some(NoTime) => "The time ran out before its turn."
          Some(Unread) => "It could not be read."
          None => ""
        }
    }
  },
  beside: names => {
    "While this was measured, something else was using a device or its network: \{names}. "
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
  system: (kind, macos) => "\{kind}, macOS \{macos}",
  no_system: "The kind of device was not recorded",
  other_device: "Other device: ",
  not_measured: "Not measured",
  limit: (least, most) => {
    match (least, most) {
      (Some(least), Some(most)) =>
        "Must be at least \{least} and at most \{most}."
      (Some(least), None) => "Must be at least \{least}."
      (None, Some(most)) => "Must be at most \{most}."
      (None, None) => ""
    }
  },
  changed_none: "It was too quiet to change any of these measurements.",
  changed_some: "It may have changed some of these measurements, which are marked.",
  changed_all: "It may have changed all of these measurements.",
  why_untested: "Why it was not tested",
  noted: "What was seen",
  situation: "Where it started from",
  area: area => {
    match area {
      FirstUse => "A new user's first use"
      Upgrade => "An upgrade from the version people have"
      Main => "The main functions"
      Trouble =>
        "The network lost, the app killed, the device asleep, or a permission missing"
      Figures => "Speed and memory beside the last release"
      MixedVersions => "Different versions on the two devices"
      FarWithoutApp => "The other device without the app"
    }
  },
  no_case: "Nobody has written a test for this yet.",
  uncounted: "It was tried, but on another build of the app than the one tested here, or on one that could not be read, so it does not count.",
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
        "测量时有其他程序在运行，可能影响了这个结果。"
      OtherBuild =>
        "测量时，设备上的应用不是被测试的那一个。"
      NotMeasured(lost) =>
        match lost {
          Some(NoReopening) =>
            "这台设备不允许关闭再打开应用，而这一项必须这样测量。"
          Some(Running) =>
            "应用已经打开，而这一项要从关闭状态开始测量。"
          Some(Closed) =>
            "应用没有打开，而这台设备不允许为测试打开它。"
          Some(NoWindow) => "五秒内没有出现窗口。"
          Some(NoTime) => "时间不够，没有轮到这一项。"
          Some(Unread) => "读不到这一项的数值。"
          None => ""
        }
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
  system: (kind, macos) => "\{kind}，macOS \{macos}",
  no_system: "没有记录是哪种设备",
  other_device: "另一台设备：",
  not_measured: "没有测量",
  limit: (least, most) => {
    match (least, most) {
      (Some(least), Some(most)) =>
        "要求：不低于 \{least}，不超过 \{most}。"
      (Some(least), None) => "要求：不低于 \{least}。"
      (None, Some(most)) => "要求：不超过 \{most}。"
      (None, None) => ""
    }
  },
  changed_none: "它们的活动很少，没有影响这些测量结果。",
  changed_some: "它们可能影响了其中一部分测量结果，已在上面标出。",
  changed_all: "它们可能影响了所有测量结果。",
  why_untested: "为什么没有测试",
  noted: "看到的情况",
  situation: "测试前的状态",
  area: area => {
    match area {
      FirstUse => "新用户第一次使用"
      Upgrade => "从用户现有的版本升级"
      Main => "主要功能"
      Trouble => "断网、应用被强行结束、设备睡眠或缺少权限"
      Figures => "速度和内存，与上一版相比"
      MixedVersions => "两台设备上的版本不同"
      FarWithoutApp => "另一台设备上没有这个应用"
    }
  },
  no_case: "还没有人为这一项写测试。",
  uncounted: "测试过，但当时设备上的应用不是这次要测的那一个，或者无法确认，所以不算数。",
}
