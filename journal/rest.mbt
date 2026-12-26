///|
/// A part of a device that a change alters, and its way back needs as the
/// change left it. An app is named by the path it is installed at.
#derive(Eq, Debug)
pub(all) enum Touch {
  /// A file or directory moved or replaced, or `defaults:` and a domain.
  Place(String)
  /// The app itself, installed or removed.
  Installed(String)
  /// The app is closed as its data is moved back.
  Closes(String)
  /// Whether the app is open.
  Running(String)
  /// The app's permission.
  Permission(String, String)
  /// A network service.
  Network(String)
  /// Whether the screen is locked, or asleep.
  Screen
  /// The input method.
  Input
  /// Nothing is known of it, so it may be anything.
  Anything
}

///|
/// Whether one place is the other or inside it. macOS tells no capitals
/// apart, and `~` may be the home a full path names.
fn meet(a : String, b : String) -> Bool {
  let (a, b) = (a.to_lower(), b.to_lower())
  let inside = (one : String, of : String) => {
    one == of || one.has_prefix("\{of}/")
  }
  inside(a, b) ||
  inside(b, a) ||
  (a.has_prefix("~") && b.has_prefix("/users/")) ||
  (b.has_prefix("~") && a.has_prefix("/users/"))
}

///|
/// Whether `later` has to be put back before `earlier` can be: it was made
/// on top of it, or its own way back would alter what `earlier` puts back.
fn Touch::rests_on(later : Touch, earlier : Touch) -> Bool {
  match (later, earlier) {
    (Anything, _) | (_, Anything) => true
    (Place(a), Place(b)) => meet(a, b)
    (Installed(a) | Running(a) | Permission(a, _), Installed(b)) => a == b
    (Installed(a) | Closes(a) | Running(a), Running(b)) => a == b
    (Installed(a), Permission(b, _)) => a == b
    (Permission(a, one), Permission(b, other)) => a == b && one == other
    (Network(a), Network(b)) => a == b
    (Input, Input) => true
    // Nobody can work behind a locked screen.
    (Screen, Screen | Running(_) | Permission(_, _) | Input) => true
    _ => false
  }
}

///|
/// Which of the open undos of a device must be done before the one that
/// `touches`, the next to be done first. `later` holds those recorded after
/// it, the oldest first, each with what it touches; one may rest on it by
/// way of another.
pub fn goes_first(
  touches : Array[Touch],
  later : Array[(Undo, Array[Touch])],
) -> Array[Undo] {
  let under = touches.copy()
  let first = []
  for one in later {
    let (undo, touches) = one
    if touches.iter().any(it => under.iter().any(on => it.rests_on(on))) {
      first.push(undo)
      under.append(touches)
    }
  }
  order(first)
}
