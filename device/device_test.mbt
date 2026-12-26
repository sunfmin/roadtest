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
  let allowed = acts().filter(act => !(made(Connect).tier.permits(act) is Never))
  assert_eq(allowed, [Read, Connect])
}

///|
test "on its person's own Mac no disturbance is allowed, and a step waits until they are idle" {
  let device = made(Own)
  for condition in @device.Condition::all() {
    assert_eq(device.tier.permits(Disturb(condition)), Never)
  }
  assert_eq(device.tier.permits(Play), WhenIdle)
  assert_eq(device.tier.permits(Install), Now)
}

///|
test "a free device allows anything that can be put back" {
  assert_true(acts().iter().all(act => made(Free).tier.permits(act) is Now))
  assert_eq(made(Free).refusal(Install), None)
}

///|
test "a tier is raised by a person's word only: the refusal says so and never offers the command as its fix" {
  for tier in [@device.Tier::Connect, Own] {
    for act in acts() {
      guard made(tier).refusal(act) is Some((message, fix)) else { continue }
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
test "a device reads back from its JSON, and the command that registers it again quotes what a shell would change" {
  let device = made(Own)
  let back : @device.Device = @json.from_json(ToJson::to_json(device))
  assert_eq(back, device)
  assert_eq(
    device.add_command("roadtest"),
    "roadtest device add a-mac --platform mac --tier own --reach ssh --address me@host.local --password-command 'fetch '\"'\"'it'\"'\"''",
  )
}
