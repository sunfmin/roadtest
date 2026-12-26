# A device is touched only as its tier allows

The Macs of one test day differed: a spare one, one somebody else was using, one managed by a company, and the one its owner worked at. An agent told this in words forgets it in the next session.

So a person registers each device with a tier, and every command that acts asks the tier first, in one place. A device that is not registered is refused.

- `free`: anything that has an undo.
- `connect`: the app here may connect to it, and its state may be read. Nothing is installed, changed or pressed there.
- `own`: installing and playing flows. No disturbance that interrupts the person. A step that needs the front waits until the keyboard and mouse have been idle, and is `untested` when that takes too long.

On an `own` device, putting the app's data aside, removing the app and killing it need the person's yes each time: they may be using that very app. The command takes the yes as a flag, `--agreed`, that covers this one call; without it the refusal tells the agent what to ask. A dry run changes nothing, so it needs no yes: it answers what would be done and what to ask first. Only the app under test is touched, and it is put back as soon as the walk ends. Without this, someone with one Mac could never test a new user's first use.

A tier is raised by a person's word only: the tool's refusal says so, and never offers the command as its fix.
