///|
async test "what an iPhone lacks is refused by name, never passed over" {
  @scratch.with_dir("iphone", async fn(root) {
    let db = "\{root}/store.db"
    let project = Some("\{root}/app")
    @fs.mkdir("\{root}/app/roadtest/flows", recursive=true)
    @fs.write_text(
      "\{root}/app/roadtest/app.json",
      (
        #|{"kind":"roadtest.app","version":1,"name":"Example","platform":"iphone","bundle_id":"com.example.app"}
      ),
    )
    @fs.write_text(
      "\{root}/app/roadtest/flows/open.flow",
      "press connect\n  then see Up within 100ms\n",
    )
    let done = async fn(request : @core.Request) {
      let answer = ToJson::to_json(handle(request, db~))
      assert_false(answer is { "faults": _, .. }, msg=answer.stringify())
    }
    done(
      Device(
        Add(
          name="phone",
          platform=IPhone,
          tier=Free,
          reach=Usb,
          address=Some("00000000-0000000000000000"),
          password_command=None,
          dry_run=false,
        ),
      ),
    )
    done(
      Run(
        Start(
          kind=Quick,
          version="1.0",
          device="phone",
          far=None,
          project~,
          dry_run=false,
        ),
      ),
    )
    let device = "phone"
    let requests : Array[@core.Request] = [
      Device(Check(name=device)),
      App(Version, device~, project~),
      App(Install(path="\{root}/none.app", dry_run=false), device~, project~),
      App(Remove(agreed=false, dry_run=false), device~, project~),
      State(Aside(agreed=false, dry_run=false), device~, project~),
      Measure(Take(seconds=1, repeat=1), project~),
      ..@device.Condition::all().map(condition => {
        @core.Request::Disturb(
          condition~,
          device~,
          seconds=None,
          permission=None,
          project~,
          agreed=false,
          dry_run=false,
        )
      }),
    ]
    for request in requests {
      let answer = ToJson::to_json(handle(request, db~))
      assert_true(
        answer is { "faults": [{ "code": String("not_on_iphone"), .. }], .. },
        msg="\{ToJson::to_json(request).stringify()}: \{answer.stringify()}",
      )
    }
    // A flow, and evidence, say why there is none of it.
    let without : Array[@core.Request] = [
      Flow(Play, name=Some("open"), project~),
      Evidence(Take, device~, far=None, count=1, project~),
    ]
    for request in without {
      let text = ToJson::to_json(handle(request, db~)).stringify()
      assert_true(text.contains("no program runs on the iPhone"), msg=text)
      assert_false(text.contains("\"passed\""), msg=text)
    }
  })
}
