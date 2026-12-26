///|
/// How long to sleep between two pictures of a series.
let between : Int32 = 200

///|
/// What was taken of one device: its files, and what stood in the way of the
/// rest. A device that cannot be read is evidence too, and says so.
priv struct Taken {
  device : String
  pictures : Array[String]
  /// Why there is no picture, or not all of them.
  without : String?
  /// Every text the windows showed, none of a field that hides its own.
  texts : Array[String]
  /// What a flow calls each control of the windows, and what it takes.
  controls : Array[@flow.Usable]
  /// The app's status, JSON as text, or why it could not be read.
  status : Result[String, String]
}

///|
/// Takes the evidence of every side at the same time, `count` pictures of
/// each window in a quick series, into `dir`: one picture misled more than
/// once.
async fn take(
  sides : Array[(@device.Device, Cua)],
  app : @project.App,
  count : Int32,
  dir : String,
) -> Array[Taken] {
  @fs.mkdir(dir, recursive=true, permission=0o700, allow_existing=true)
  @async.all(
    sides.map(side => {
      () => {
        let (device, cua) = side
        take_one(device, cua, app, count, "\{dir}/\{device.name}")
      }
    }),
    max_concurrency=2,
  )
}

///|
/// What stands in the way of reading a device, in words; anything else is
/// raised again.
fn in_the_way(error : Error) -> String raise {
  match error {
    NotSent(why~, ..) => why
    Refuse(Refused(error~, ..)) => error
    error => raise error
  }
}

///|
async fn take_one(
  device : @device.Device,
  cua : Cua,
  app : @project.App,
  count : Int32,
  prefix : String,
) -> Taken {
  let pictures = []
  let texts = []
  let controls : Array[@flow.Usable] = []
  let mut without : String? = None
  try {
    match cua.pid(app.bundle_id) {
      None => without = Some("the app is not running on this device")
      Some(pid) =>
        for turn in 0..<count {
          // Asked before each picture: a password field may have come since.
          let screen = cua.screen(pid)
          for text in screen.texts() {
            if !texts.contains(text) {
              texts.push(text)
            }
          }
          for one in screen.usables() {
            if !controls.contains(one) {
              controls.push(one)
            }
          }
          if !screen.may_be_pictured() {
            without = Some(
              "a window has a field for a secret, and none is pictured meanwhile",
            )
          } else if !screen.whole {
            without = Some(
              "the windows could not all be read, so a field for a secret may be there",
            )
          } else if screen.windows.length() == 0 {
            without = Some("the app shows no window")
          } else {
            for window in screen.windows {
              let bytes = cua.picture(pid, window) catch {
                NotSent(why~, ..) => {
                  without = Some(why)
                  continue
                }
                error => raise error
              }
              let path = "\{prefix}-\{turn}-\{window}.jpg"
              @fs.write_binary(path, bytes, permission=0o600)
              pictures.push(path)
            }
          }
          if turn + 1 < count {
            @async.sleep(between)
          }
        }
    }
  } catch {
    error => without = Some(in_the_way(error))
  }
  let status = try cua.world.status(device, app) catch {
    error => Err(in_the_way(error))
  } noraise {
    Read(json) => Ok(json)
    Unread(why) => Err(why)
  }
  { device: device.name, pictures, without, texts, controls, status, }
}

///|
/// What was taken, as its answer shows it.
fn Taken::json(self : Taken) -> Json {
  let (status, no_status) = match self.status {
    Ok(text) => (@json.parse(text) catch { _ => Json::string(text) }, None)
    Err(why) => (Json::null(), Some(why))
  }
  {
    "device": Json(self.device),
    "pictures": Json(self.pictures.map(path => Json(path))),
    "without": @help.nullable(self.without),
    "texts": Json(self.texts.map(text => Json(text))),
    "controls": Json(
      self.controls.map(one => {
        Json({
          "name": Json(one.name),
          "kind": Json(one.kind),
          "acts": Json(one.acts.iter().map(act => Json(act)).collect()),
        })
      }),
    ),
    "status": status,
    "no_status": @help.nullable(no_status),
  }
}

///|
/// Takes the evidence of `sides` and records it, a row for each device, its
/// pictures in a directory of its own beside the store: they stay on this
/// host, and no project gets one.
async fn World::evidence(
  self : World,
  sides : Array[(@device.Device, Cua)],
  app : @project.App,
  count : Int32,
  run : Int32?,
) -> Array[Json] {
  let dir = "\{self.data_dir()}/evidence/\{@async.now()}"
  let all = take(sides, app, count, dir)
  let builds = @async.all(
    sides.map(side => () => self.seen_if_read(side.0.name, app)),
    max_concurrency=2,
  )
  all.mapi((i, taken) => {
    let row = self.store.write(dry_run=false, tx => {
        add_evidence(
          tx,
          run~,
          finding=None,
          device=taken.device,
          files=taken.pictures,
          status=match taken.status {
            Ok(text) => Some(text)
            Err(_) => None
          },
          build=builds[i],
        )
      }).0
    guard taken.json() is Object(json) else { Json::null() }
    json["id"] = Json(row.id)
    json["build"] = Json(row.build)
    Json(json)
  })
}

///|
/// The most pictures one series has of a window.
let most_pictures : Int32 = 50

///|
/// `evidence`: takes pictures and the status of the devices named, by hand.
/// They belong to the open run, when there is one.
async fn answer_evidence(
  world : World,
  verb : @core.EvidenceVerb,
  device~ : String,
  far~ : String?,
  count~ : Int32,
  project~ : String?,
) -> @core.Answer {
  match verb {
    Take => {
      guard count >= 1 && count <= most_pictures else {
        raise Refuse(
          @core.Answer::usage(
            "`--count` is 1 to \{most_pictures}, not \{count}",
            command="evidence",
          ),
        )
      }
      let (_, app) = world.project(project)
      let devices = [world.device(device, Read)]
      if far is Some(far) {
        guard far != device else {
          raise Refuse(
            @core.Answer::usage(
              "`--far` is another device than `--device`",
              command="evidence",
            ),
          )
        }
        devices.push(world.device(far, Read))
      }
      let sides = devices.map(device => (device, world.cua(device)))
      defer @async.protect_from_cancel(() => {
        for side in sides {
          side.1.end() catch {
            _ => ()
          }
        }
      })
      let run = world.store.read(open_run).map(run => run.id)
      let taken = world.evidence(sides, app, count, run)
      EvidenceTaken(evidence=Json(taken).stringify())
    }
  }
}
