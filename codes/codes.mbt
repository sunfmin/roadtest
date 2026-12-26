///|
/// The one of `all` whose code is `code`, `None` when none has it.
pub fn[T : @help.Table] find(all : Array[T], code : String) -> T? {
  for value in all {
    if @help.Table::code(value) == code {
      return Some(value)
    }
  }
  None
}

///|
/// The one of `all` whose code `json` is; `what` names the list in the
/// refusal, such as `tier`.
pub fn[T : @help.Table] read(
  all : Array[T],
  json : Json,
  path : @json.JsonPath,
  what : String,
) -> T raise @json.JsonDecodeError {
  guard json is String(code) else { raise path.error("a \{what} is a string") }
  match find(all, code) {
    Some(value) => value
    None => raise path.error("no \{what} `\{code}`")
  }
}

///|
/// The values an argument takes, each code with its help: what
/// `@help.Arg`'s `values` wants.
pub fn[T : @help.Table] values(all : Array[T]) -> Array[(String, String)] {
  all.map(value => (@help.Table::code(value), @help.Table::help(value)))
}
