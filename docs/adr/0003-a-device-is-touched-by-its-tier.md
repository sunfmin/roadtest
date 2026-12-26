# A device is touched only as its tier allows

The Macs of one test day differed: a spare one, one somebody else was using, one managed by a company, and the one its owner worked at. An agent told this in words forgets it in the next session.

So a person registers each device with a tier, and every command that acts asks the tier first, in one place. A device that is not registered is refused.

- `free`: anything that has an undo.
- `connect`: the app here may connect to it, and its state may be read. Nothing is installed, changed or pressed there.
- `own`: installing and playing flows. No disturbance that interrupts the person. A step that needs the front waits until the keyboard and mouse have been idle, and is `untested` when that takes too long.

A tier is raised by a person's word only: the tool's refusal says so, and never offers the command as its fix.
