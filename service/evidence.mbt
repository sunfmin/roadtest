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
  { device: device.name, pictures, without, texts, status, }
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
    "status": status,
    "no_status": @help.nullable(no_status),
  }
}

///|
/// `evidence`: takes pictures and the status.
fn answer_evidence(
  world : World,
  verb : @core.EvidenceVerb,
  device~ : String,
  far~ : String?,
  count~ : Int32,
  project~ : String?,
) -> @core.Answer {
  ignore(world)
  ignore(verb)
  ignore(device)
  ignore(far)
  ignore(count)
  ignore(project)
  not_built("evidence")
}
