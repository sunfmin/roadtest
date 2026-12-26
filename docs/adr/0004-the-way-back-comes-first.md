# The way back is recorded before the change

Tests delete apps, move data aside, cut networks and lock screens. A test that dies halfway leaves someone's Mac broken, and the next agent does not know.

So each change writes its undo to the store, with what the device was before, and commits it before it acts. The undo closes only when the device was read again and matches.

- An undo is halfway when its command ended before the change was finished, and kept when it was finished and left on purpose, as data put aside for a new user's walk. While a device has a halfway one, commands that change it are refused; the fix names the command that puts it back. A kept one refuses nothing, and `roadtest next` names it until it is undone.
- Undos are done last first. One that cannot be done stays open and is told; the others go on.
- What is replaced or deleted is copied first, and the copy is verified. A copy is deleted only after the original is back and verified.
- A change that cuts the way to the device, such as its network, carries its own return on the device, set before the cut.
- What has no undo is not a command here: starting a trial, paying, unpairing for good, writing to a real person. The manual tells the agent to ask the person each time.

One change can be put back alone, by `roadtest undo one`, since a run needs its app installed while other changes come and go. It is refused while a later open change of the same device rests on it: made on top of it, or altered by its way back. The refusal names those, which go first. A change nothing is known of is taken to rest on every earlier one.
