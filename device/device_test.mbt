///|
/// Every act there is.
fn acts() -> Array[@device.Act] {
  [
    Read,
    Connect,
    Install,
    Play,
    RemoveApp,
    MoveData,
    ..@device.Condition::all().map(c => @device.Act::Disturb(c)),
  ]
}

///|
fn made(tier : @device.Tier) -> @device.Device raise {
  let made = @device.Device::new(
    name="a-mac",
    platform=Mac,
    tier~,
    reach=Ssh,
    address=Some("me@host.local"),
    password_command=Some("fetch 'it'"),
  )
  guard made is Ok(device) else { fail("not made") }
  device
}

///|
test "on a connect device nothing is installed, changed or pressed" {
  let allowed = acts().filter(act => {
    !(made(Connect).tier.permits(act, agreed=true) is Never)
  })
  assert_eq(allowed, [Read, Connect])
}

///|
test "on its person's own Mac no disturbance is allowed, and a step waits until they are idle" {
  let device = made(Own)
  for condition in @device.Condition::all() {
    assert_eq(device.tier.permits(Disturb(condition), agreed=false), Never)
  }
  assert_eq(device.tier.permits(Play, agreed=false), WhenIdle)
  assert_eq(device.tier.permits(Install, agreed=false), Now)
}

///|
test "on its person's own Mac their yes allows putting data aside, removing the app and killing it, and nothing else" {
  let gained = acts().filter(act => {
    made(Own).tier.permits(act, agreed=false) is Never &&
    made(Own).tier.permits(act, agreed=true) is Now
  })
  assert_eq(gained, [RemoveApp, MoveData, Disturb(Kill)])
  for
    condition in [
      @device.Condition::NetworkOff,
      Lock,
      Sleep,
      InputMethod,
      PermissionOff,
    ] {
    assert_eq(made(Own).tier.permits(Disturb(condition), agreed=true), Never)
  }
}

///|
test "without the person's yes the refusal tells the agent what to ask them" {
  for
    entry in [
      (@device.Act::MoveData, "put its data aside"),
      (RemoveApp, "remove it for a test"),
      (Disturb(Kill), "kill the app on this Mac now"),
    ] {
    guard made(Own).refusal(entry.0, agreed=false) is Some((_, fix)) else {
      fail("allowed")
    }
    assert_true(fix.contains("ask the person"), msg=fix)
    assert_true(fix.contains(entry.1), msg=fix)
    assert_true(fix.contains("Only when they answer yes"), msg=fix)
    assert_eq(made(Own).refusal(entry.0, agreed=true), None)
  }
}

///|
test "a dry run asks no yes first and answers the question instead, and what a tier never allows stays refused" {
  for act in acts() {
    let own = made(Own)
    // What is asked for in earnest and what a dry run answers are one text.
    assert_eq(
      own.needs_yes(act),
      if own.tier.permits(act, agreed=true) is Never {
        None
      } else {
        own.refusal(act, agreed=false)
      },
    )
    assert_eq(made(Free).needs_yes(act), None)
    assert_eq(made(Connect).needs_yes(act), None)
  }
}

///|
test "a free device allows anything that can be put back" {
  assert_true(
    acts().iter().all(act => made(Free).tier.permits(act, agreed=false) is Now),
  )
  assert_eq(made(Free).refusal(Install, agreed=false), None)
}

///|
test "a tier is raised by a person's word only: the refusal says so and never offers the command as its fix" {
  for tier in [@device.Tier::Connect, Own] {
    for act in acts() {
      // Agreed or not: what a yes would allow has a refusal of its own.
      guard made(tier).refusal(act, agreed=true) is Some((message, fix)) else {
        continue
      }
      assert_true(message.contains("does not allow"), msg=message)
      assert_true(fix.contains("only the person"), msg=fix)
      for word in ["roadtest", "device add", "device remove", "--tier"] {
        assert_false(fix.contains(word), msg=fix)
      }
    }
  }
}

///|
test "a device names every fault of what was given" {
  let made = @device.Device::new(
    name="-x",
    platform=IPhone,
    tier=Free,
    reach=Ssh,
    address=Some("-oProxyCommand=x"),
    password_command=Some("echo hunter2"),
  )
  guard made is Err(faults) else { fail("made") }
  assert_eq(faults.map(fault => fault.0), [
    "`-x` is no name for a device", "an iPhone is reached by `usb` alone", "`-oProxyCommand=x` is no address",
    "the password command would hold the password itself",
  ])
}

///|
test "password commands that just print their argument are never stored" {
  for
    command in [
      "\t", "echo\tprivate", "  /bin/echo\tprivate", "'printf' %s private", "command printf %s private",
      "sh -c 'echo private'",
    ] {
    let made = @device.Device::new(
      name="local",
      platform=Mac,
      tier=Own,
      reach=Local,
      address=None,
      password_command=Some(command),
    )
    assert_true(made is Err(_))
  }
}

///|
test "a device reads back from its JSON, and the command that registers it again quotes what a shell would change" {
  let device = made(Own)
  let back : @device.Device = @json.from_json(ToJson::to_json(device))
  assert_eq(back, device)
  assert_eq(
    device.add_command("roadtest"),
    "roadtest device add a-mac --platform mac --tier own --reach ssh --address me@host.local --password-command 'fetch '\"'\"'it'\"'\"''",
  )
}
