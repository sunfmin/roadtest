///|
pub impl ToJson for Lack with fn to_json(self) {
  {
    "finding": ToJson::to_json(self.finding),
    "leaves_out": ToJson::to_json(self.leaves_out),
    "fix": ToJson::to_json(self.fix),
  }
}

///|
pub impl @json.FromJson for Lack with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("finding") is Some(String(finding)) &&
    object.get("leaves_out") is Some(String(leaves_out)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error(
      "what is lacking is `{\"finding\", \"leaves_out\", \"fix\"}`",
    )
  }
  { finding, leaves_out, fix, }
}

///|
pub impl ToJson for Refusal with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Refusal with fn from_json(json, path) {
  guard json is String(code) else { raise path.error("a code is a string") }
  match
    Refusal::all().search_by(refusal => @help.Table::code(refusal) == code) {
    Some(i) => Refusal::all()[i]
    None => raise path.error("no refusal `\{code}`")
  }
}

///|
pub impl ToJson for Fault with fn to_json(self) {
  {
    "code": ToJson::to_json(self.code),
    "message": ToJson::to_json(self.message),
    "fix": ToJson::to_json(self.fix),
  }
}

///|
pub impl @json.FromJson for Fault with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("code") is Some(code) &&
    object.get("message") is Some(String(message)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a fault is `{\"code\", \"message\", \"fix\"}`")
  }
  { code: @json.from_json(code, path~), message, fix, }
}

///|
/// An answer prints its fields alone, with no tag naming it.
pub impl ToJson for Answer with fn to_json(self) {
  match self {
    Doctor(findings~) => { "findings": ToJson::to_json(findings) }
    Changes(changes~, cursor~) =>
      {
        "changes": ToJson::to_json(changes.map(parsed)),
        "cursor": ToJson::to_json(cursor),
      }
    Exported(store~) => parsed(store)
    DeviceSet(device~, changed~, undo~) => {
      let object : Map[String, Json] = {
        "device": ToJson::to_json(device),
        "changed": ToJson::to_json(changed),
      }
      if changed {
        object["undo"] = ToJson::to_json(undo)
      }
      Json::object(object)
    }
    Devices(devices~, cursor~) =>
      { "devices": ToJson::to_json(devices), "cursor": ToJson::to_json(cursor) }
    DeviceChecked(name~, answers~, system~, why~) =>
      {
        "name": ToJson::to_json(name),
        "answers": ToJson::to_json(answers),
        "system": @help.nullable(system),
        "why": @help.nullable(why),
      }
    Project(dir~, app~) =>
      { "project": ToJson::to_json(dir), "app": parsed(app) }
    FlowsChecked(flows~) => { "flows": parsed(flows) }
    FlowPlayed(played~) => parsed(played)
    EvidenceTaken(evidence~) => { "evidence": parsed(evidence) }
    Measured(measured~) => parsed(measured)
    Compared(compared~) => parsed(compared)
    Undos(undos~, cursor~) =>
      { "undos": ToJson::to_json(undos), "cursor": ToJson::to_json(cursor) }
    Undone(done~, left~) =>
      { "done": ToJson::to_json(done), "left": ToJson::to_json(left) }
    Refused(error~, faults~) =>
      { "error": ToJson::to_json(error), "faults": ToJson::to_json(faults) }
  }
}

///|
/// Reads the first variant whose fields fit.
pub impl @json.FromJson for Answer with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("an answer is an object")
  }
  if object.get("findings") is Some(findings) {
    Doctor(findings=@json.from_json(findings, path~))
  } else if object.get("changes") is Some(Array(changes)) &&
    object.get("cursor") is Some(String(cursor)) {
    Changes(
      changes=FixedArray::from_array(changes.map(change => change.stringify())),
      cursor~,
    )
  } else if object.get("version") is Some(_) && object.get("tables") is Some(_) {
    Exported(store=json.stringify())
  } else if object.get("error") is Some(String(error)) &&
    object.get("faults") is Some(faults) {
    Refused(error~, faults=@json.from_json(faults, path~))
  } else if object.get("device") is Some(device) &&
    object.get("changed") is Some(changed) {
    DeviceSet(
      device=@json.from_json(device, path~),
      changed=@json.from_json(changed, path~),
      undo=match object.get("undo") {
        Some(undo) => @json.from_json(undo, path~)
        None => []
      },
    )
  } else if object.get("devices") is Some(devices) &&
    object.get("cursor") is Some(String(cursor)) {
    Devices(devices=@json.from_json(devices, path~), cursor~)
  } else if object.get("name") is Some(String(name)) &&
    object.get("answers") is Some(answers) {
    DeviceChecked(
      name~,
      answers=@json.from_json(answers, path~),
      system=optional_from(object.get("system"), path),
      why=optional_from(object.get("why"), path),
    )
  } else if object.get("project") is Some(String(dir)) &&
    object.get("app") is Some(app) {
    Project(dir~, app=app.stringify())
  } else if object.get("flows") is Some(flows) {
    FlowsChecked(flows=flows.stringify())
  } else if object.get("flow") is Some(_) && object.get("steps") is Some(_) {
    FlowPlayed(played=json.stringify())
  } else if object.get("evidence") is Some(evidence) {
    EvidenceTaken(evidence=evidence.stringify())
  } else if object.contains("comparisons") && object.contains("against") {
    Compared(compared=json.stringify())
  } else if object.contains("figures") &&
    object.contains("line") &&
    object.contains("run") {
    Measured(measured=json.stringify())
  } else if object.get("undos") is Some(undos) &&
    object.get("cursor") is Some(String(cursor)) {
    Undos(undos=@json.from_json(undos, path~), cursor~)
  } else if object.get("done") is Some(done) && object.get("left") is Some(left) {
    Undone(done=@json.from_json(done, path~), left=@json.from_json(left, path~))
  } else {
    raise path.error("no answer has these fields")
  }
}

///|
/// An optional field read back from `@help.nullable`: its value, or `None`
/// for `null` or no field at all. `json` is the object's field, as `get`
/// answers it.
pub fn[T : @json.FromJson] optional_from(
  json : Json?,
  path : @json.JsonPath,
) -> T? raise @json.JsonDecodeError {
  match json {
    None | Some(Null) => None
    Some(json) => Some(@json.from_json(json, path~))
  }
}

///|
/// A JSON text an answer holds, as JSON again; a text that is not JSON
/// stays a string.
fn parsed(text : String) -> Json {
  @json.parse(text) catch {
    _ => Json::string(text)
  }
}
