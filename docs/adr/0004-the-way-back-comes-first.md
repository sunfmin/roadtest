# The way back is recorded before the change

Tests delete apps, move data aside, cut networks and lock screens. A test that dies halfway leaves someone's Mac broken, and the next agent does not know.

So each change writes its undo to the store, with what the device was before, and commits it before it acts. The undo closes only when the device was read again and matches.

- While a device has an open undo of an earlier, ended command, commands that change it are refused; the fix names the command that puts it back.
- Undos are done last first. One that cannot be done stays open and is told; the others go on.
- What is replaced or deleted is copied first, and the copy is verified. A copy is deleted only after the original is back and verified.
- A change that cuts the way to the device, such as its network, carries its own return on the device, set before the cut.
- What has no undo is not a command here: starting a trial, paying, unpairing for good, writing to a real person. The manual tells the agent to ask the person each time.
