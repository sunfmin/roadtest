///|
async fn without_supervision(fault : String) -> Unit {
  on_a_device(async fn(world, spare, dir) {
    @fs.write_text(
      "\{dir}/Limit.pm",
      "package Limit;\nBEGIN { \{fault} }\n1;\n",
      create_mode=CreateNew,
    )
    world.env["PERL5LIB"] = dir
    world.env["PERL5OPT"] = "-MLimit"
    let file = "\{dir}/ran"
    let ran = world.run(spare, ["/usr/bin/touch", file], limit=1)
    assert_false(@fs.exists(file))
    assert_true(ran.code != 0)
  })
}

///|
async test "a failed fork never runs the device command without its timeout" {
  without_supervision("*CORE::GLOBAL::fork = sub () { undef };")
}

///|
async test "a device command needs a process group that the timer can end" {
  without_supervision("*CORE::GLOBAL::setpgrp = sub { 0 };")
}
