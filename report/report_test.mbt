///|
/// Made up: no real app, device or person.
fn sample(
  language : @report.Language,
  picture : @report.Picture?,
) -> @report.Page {
  let zh = language is Chinese
  let pick = (en : String, cn : String) => if zh { cn } else { en }
  {
    language,
    app: "Lantern",
    version: "2.4",
    build: Some("310"),
    device: Some({ kind: "MacBook Air (13-inch)", macos: "27.1", }),
    far: Some({ kind: "Mac mini", macos: "26.4", }),
    kind: Full,
    day: "2026-03-09",
    verdict: NotReady,
    reasons: [
      CasesFailed(1),
      GraveUnsolved(2),
      FiguresWorse(1),
      CasesUntested(1),
      FiguresNotComparable(1),
    ],
    problems: [
      {
        id: 12,
        title: pick(
          "The other Mac's screen stays black after it wakes", "另一台 Mac 唤醒后，画面一直是黑的",
        ),
        grave: true,
        stage: Open,
        version: "2.4",
        situation: pick(
          "Both Macs on the same network, connected, then the far one asleep for a minute.",
          "两台 Mac 在同一网络并已连接，然后让远端睡眠一分钟。",
        ),
        steps: [
          pick("Connect to the other Mac", "连接另一台 Mac"),
          pick("Let it sleep for a minute", "让它睡眠一分钟"),
          pick("Wake it with a key", "按任意键唤醒"),
        ],
        seen: pick(
          "The window stays black, and the app says it is connected.", "窗口一直是黑的，应用却显示已连接。",
        ),
        expected: pick(
          "The screen shows again within five seconds.", "五秒内重新显示画面。",
        ),
        fixed_means: pick(
          "The picture is back within five seconds, five times in a row.", "连续五次，都在五秒内恢复画面。",
        ),
        picture,
      },
      {
        id: 9,
        title: pick(
          "Settings are lost after an upgrade", "升级后设置丢失",
        ),
        grave: true,
        stage: Waiting,
        version: "2.3",
        situation: pick(
          "2.3 with changed settings.", "2.3 版，改过设置。",
        ),
        steps: [pick("Install the new version", "安装新版本")],
        seen: pick(
          "Every setting is as on a first start.", "所有设置都回到初始状态。",
        ),
        expected: pick("The settings are kept.", "设置保持不变。"),
        fixed_means: pick(
          "They are the same after the upgrade.", "升级前后一致。",
        ),
        picture: None,
      },
      {
        id: 14,
        title: pick(
          "The <About> window opens behind", "<关于> 窗口在后面打开",
        ),
        grave: false,
        stage: Open,
        version: "2.4",
        situation: pick("The app in front.", "应用在最前面。"),
        steps: [pick("Choose About", "选择“关于”")],
        seen: pick(
          "It opens behind the main window.", "它在主窗口后面打开。",
        ),
        expected: pick("It opens in front.", "它在最前面打开。"),
        fixed_means: pick("It is in front.", "它在最前面。"),
        picture: None,
      },
    ],
    previous: Some("2.3"),
    figures: [
      {
        name: "launch",
        title: None,
        now: Some((910, "ms")),
        before: Some((900, "ms")),
        at_least: None,
        at_most: None,
        observed: false,
        judged: Held,
        why: Some(Moves((40, "ms"))),
      },
      {
        name: "far.memory",
        title: None,
        now: Some((412 * 1024, "KiB")),
        before: Some((260 * 1024, "KiB")),
        at_least: None,
        at_most: Some((500000, "KiB")),
        observed: false,
        judged: Worse,
        why: Some(Moves((20 * 1024, "KiB"))),
      },
      {
        name: "frames",
        title: language.pick({ "en": "Frame rate", "zh-Hans": "画面帧率" }),
        now: Some((41, pick("frames/s", "帧/秒"))),
        before: Some((58, pick("frames/s", "帧/秒"))),
        at_least: Some((30, pick("frames/s", "帧/秒"))),
        at_most: None,
        observed: true,
        judged: NotComparable,
        why: Some(OtherLine),
      },
      {
        name: "cpu",
        title: None,
        now: Some((12, "%")),
        before: None,
        at_least: None,
        at_most: None,
        observed: false,
        judged: Held,
        why: None,
      },
      {
        name: "far.launch",
        title: None,
        now: None,
        before: None,
        at_least: None,
        at_most: None,
        observed: false,
        judged: NotComparable,
        why: Some(NotMeasured(Some(NoReopening))),
      },
    ],
    observers: ["Screen Sharing"],
    cases: [
      {
        title: pick("First start", "首次启动"),
        situation: pick("The app just installed.", "刚装好应用。"),
        picture,
        expected: pick("The first page shows.", "显示第一页。"),
        outcome: Passed,
        why: Some(
          pick(
            "The first page was there after half a second.", "半秒后就出现了第一页。",
          ),
        ),
      },
      {
        title: pick("Upgrade from 2.3", "从 2.3 升级"),
        situation: pick("The app just installed.", "刚装好应用。"),
        picture: None,
        expected: pick("The settings are kept.", "设置保持不变。"),
        outcome: Passed,
        why: None,
      },
      {
        title: pick("The far Mac sleeps and wakes", "远端睡眠后唤醒"),
        situation: pick("The app just installed.", "刚装好应用。"),
        picture: None,
        expected: pick("The screen shows again.", "重新显示画面。"),
        outcome: Failed,
        why: Some(
          pick("The picture did not come back.", "画面没有恢复。"),
        ),
      },
      {
        title: pick("The network drops for a minute", "断网一分钟"),
        situation: pick("The app just installed.", "刚装好应用。"),
        picture: None,
        expected: pick("It connects again by itself.", "自动重新连接。"),
        outcome: Untested,
        why: Some(
          pick(
            "Its person was working at the far Mac the whole day.", "远端 Mac 当天一直有人在使用。",
          ),
        ),
      },
    ],
    excused: [
      (
        pick("Far Mac without the app", "远端没有安装应用"),
        pick(
          "The app needs itself on both sides.", "两端都必须安装这个应用。",
        ),
      ),
    ],
    limits: [],
  }
}

///|
/// Where each of `parts` begins, each found after the one before.
fn in_order(text : String, parts : Array[String]) -> Unit raise {
  let mut from = 0
  for part in parts {
    guard text[from:].find(part) is Some(at) else {
      fail("`\{part}` is not after the one before it")
    }
    from += at + part.length()
  }
}

///|
test "the report is in the order a person needs: verdict, decision, grave findings, figures, untested, the rest" {
  in_order(sample(English, None).html(), [
    "<h1>Not ready to release", "2 serious problems are not solved.", "<h2>Your decision",
    "<h2>Serious problems", "stays black", "<h2>Measurements", "412 MB", "260 MB",
    "<h2>Not tested", "working at the far Mac", "<h2>Everything else", "<details class=\"part\"><summary>Smaller problems",
    "Passed tests",
  ])
}

///|
test "the report is one self-contained page" {
  let html = sample(
    English,
    Some({ mime: "image/png", base64: "iVBORw0KGgo=", }),
  ).html()
  for part in ["<script", "<link", "http://", "https://", "@import", "url("] {
    assert_false(html.contains(part), msg=part)
  }
  assert_true(html.contains("src=\"data:image/png;base64,iVBORw0KGgo=\""))
}

///|
test "every text of a report is escaped" {
  let hostile = "<img src=x onerror=\"a('b')\">&"
  let page : @report.Page = {
    language: English,
    app: hostile,
    version: hostile,
    build: Some(hostile),
    device: Some({ kind: hostile, macos: hostile, }),
    far: Some({ kind: hostile, macos: hostile, }),
    kind: Full,
    day: hostile,
    verdict: NotReady,
    reasons: [],
    problems: [
      {
        id: 1,
        title: hostile,
        grave: true,
        stage: Waiting,
        version: hostile,
        situation: hostile,
        steps: [hostile],
        seen: hostile,
        expected: hostile,
        fixed_means: hostile,
        picture: Some({ mime: hostile, base64: hostile, }),
      },
    ],
    previous: Some(hostile),
    figures: [
      {
        name: hostile,
        title: Some(hostile),
        now: Some((1, hostile)),
        before: Some((1, hostile)),
        at_least: None,
        at_most: None,
        observed: false,
        judged: Worse,
        why: Some(Moves((1, hostile))),
      },
    ],
    observers: [hostile],
    cases: [
      {
        title: hostile,
        situation: hostile,
        picture: None,
        expected: hostile,
        outcome: Failed,
        why: Some(hostile),
      },
      {
        title: hostile,
        situation: hostile,
        picture: None,
        expected: hostile,
        outcome: Untested,
        why: Some(hostile),
      },
      {
        title: hostile,
        situation: hostile,
        picture: Some({ mime: hostile, base64: hostile, }),
        expected: hostile,
        outcome: Passed,
        why: Some(hostile),
      },
    ],
    excused: [(hostile, hostile)],
    limits: [hostile],
  }
  let html = page.html()
  assert_false(html.contains("<img src=x"))
  assert_false(html.contains("onerror=\""))
  assert_false(html.contains("('b')"))
  assert_true(
    html.contains("&lt;img src=x onerror=&quot;a(&#39;b&#39;)&quot;&gt;&amp;"),
  )
}

///|
test "the report is written in the person's language" {
  let html = sample(Chinese, None).html()
  assert_true(html.contains("<html lang=\"zh-Hans\">"))
  in_order(html, [
    "还不能发布", "需要你决定", "严重问题", "测量结果", "没有测试的部分",
    "其他内容",
  ])
  for word in ["Serious", "Measure", "release", "tested", "Problem"] {
    assert_false(html.contains(word), msg=word)
  }
  assert_eq(@report.Language::from_tag("zh-CN"), Some(Chinese))
  assert_eq(@report.Language::from_tag("en-GB"), Some(English))
  assert_eq(@report.Language::from_tag("zh-Hant-TW"), None)
  assert_eq(@report.Language::from_tag("fr"), None)
}

///|
/// Writes the sample where `ROADTEST_DRAW` names, for a person's eyes: the
/// picture is the one at `picture.b64` there.
async test "the sample is drawn when asked" {
  guard @env.get_env_var("ROADTEST_DRAW") is Some(dir) else { return }
  let base64 = @fs.read_text("\{dir}/picture.b64").trim().to_owned()
  let picture : @report.Picture = { mime: "image/jpeg", base64, }
  for pair in [(@report.Language::English, "en"), (Chinese, "zh")] {
    @fs.write_text(
      "\{dir}/\{pair.1}.html",
      sample(pair.0, Some(picture)).html(),
      create_mode=CreateOrTruncate,
    )
  }
}

///|
test "a text by language is the one of the page's language, never another's" {
  let texts = {
    "zh-TW": "幀",
    "en-GB": "Rate",
    "zh": "帧",
    "zh-Hans": "帧率",
  }
  assert_eq(@report.Language::Chinese.pick(texts), Some("帧率"))
  assert_eq(@report.Language::English.pick(texts), Some("Rate"))
  assert_eq(
    @report.Language::Chinese.pick({ "en": "Rate", "zh-TW": "幀" }),
    None,
  )
}

///|
/// The sample with other figures and cases.
fn page_of(
  language : @report.Language,
  figures~ : Array[@report.Figure] = [],
  observers~ : Array[String] = [],
  cases~ : Array[@report.Case] = [],
) -> String {
  { ..sample(language, None), figures, observers, cases, }.html()
}

///|
/// Memory, as `measure` gives it, with the project's limit.
let memory : @report.Figure = {
  name: "memory",
  title: None,
  now: Some((188416, "KiB")),
  before: None,
  at_least: None,
  at_most: Some((500000, "KiB")),
  observed: false,
  judged: Held,
  why: None,
}

///|
test "a case says what it tests, what was expected and what was noted, whatever became of it" {
  let picture : @report.Picture = { mime: "image/png", base64: "iVBORw0KGgo=", }
  for outcome in [@run.Outcome::Passed, Untested, Failed] {
    let html = page_of(English, cases=[
      {
        title: "Looking up a word",
        situation: "a definition shown",
        expected: "The meaning shows within a second.",
        outcome,
        why: Some("The note of the one who tried it"),
        picture: if outcome is Passed {
          Some(picture)
        } else {
          None
        },
      },
    ])
    in_order(html, ["<h3>Looking up a word</h3>", "</article>"])
    for
      part in [
        "a definition shown", "The meaning shows within a second.", "The note of the one who tried it",
      ] {
      assert_true(html.contains(part), msg=part)
    }
    assert_eq(html.contains("class=\"small\""), outcome is Passed)
  }
}

///|
test "a figure that was not measured is told, with the cause, and is not called incomparable" {
  let causes : Array[(@measure.Lost?, String, String)] = [
    (Some(NoReopening), "may not be closed and opened", "不允许关闭"),
    (Some(Running), "already open", "已经打开"),
    (Some(Closed), "was closed", "没有打开"),
    (Some(NoWindow), "no window", "没有出现窗口"),
    (Some(NoTime), "time ran out", "时间不够"),
    (Some(Unread), "could not be read", "读不到"),
    (None, "", ""),
  ]
  for cause in causes {
    let launch : @report.Figure = {
      ..memory,
      name: "launch",
      now: None,
      at_most: None,
      judged: NotComparable,
      why: Some(NotMeasured(cause.0)),
    }
    let html = page_of(English, figures=[launch])
    in_order(html, ["Time to start", "Not measured", cause.1])
    assert_false(html.contains("Cannot be compared"))
    in_order(page_of(Chinese, figures=[launch]), [
      "启动时间",
      "没有测量",
      cause.2,
    ])
  }
}

///|
test "a project's limit stands beside its figure, in the figure's unit" {
  let html = page_of(English, figures=[
    memory,
    {
      ..memory,
      name: "cpu",
      now: Some((3, "%")),
      at_least: Some((1, "%")),
      at_most: Some((9, "%")),
    },
  ])
  in_order(html, [
    "Memory", "Must be at most 488 MB", "184 MB", "Must be at least 1% and at most 9%",
  ])
  assert_false(html.contains("KiB"))
  assert_true(
    page_of(Chinese, figures=[memory]).contains("要求：不超过 488 MB"),
  )
}

///|
test "the line on what was watching says whether it changed the measurements" {
  let watched = { ..memory, observed: true, }
  let says = (figures, language) => {
    page_of(language, figures~, observers=["Screen Sharing"])
  }
  assert_true(
    says([memory], English).contains(
      "Screen Sharing. It was too quiet to change any of these measurements.",
    ),
  )
  assert_true(
    says([memory, watched], English).contains(
      "Screen Sharing. It may have changed some of these measurements, which are marked.",
    ),
  )
  assert_true(
    says([watched], English).contains(
      "Screen Sharing. It may have changed all of these measurements.",
    ),
  )
  // One that was not measured was not changed either.
  let none = {
    ..memory,
    name: "launch",
    now: None,
    why: Some(NotMeasured(None)),
  }
  assert_true(says([watched, none], English).contains("changed all of these"))
  // Each is marked in its own row, whatever else is told there, and once.
  for why in [None, Some(@report.Why::OtherLine), Some(Observed)] {
    let html = says([{ ..watched, why, }, { ..memory, name: "cpu", }], English)
    assert_eq(
      html
      .split("Something else that was running may have changed this.")
      .count(),
      2,
    )
  }
  assert_true(
    says([memory], Chinese).contains("没有影响这些测量结果"),
  )
  assert_true(
    says([watched], Chinese).contains("可能影响了所有测量结果"),
  )
}

///|
test "the report says what kind of device it was, its macOS and the build of the app" {
  let html = sample(English, None).html()
  in_order(html, [
    "Lantern 2.4 (310)", "MacBook Air (13-inch), macOS 27.1", "Other device: Mac mini, macOS 26.4",
    "<h1>",
  ])
  assert_true(
    sample(Chinese, None)
    .html()
    .contains("另一台设备：Mac mini，macOS 26.4"),
  )
  let unread = {
    ..sample(English, None),
    build: None,
    device: None,
    far: None,
  }
  assert_true(unread.html().contains("kind of device was not recorded"))
}
