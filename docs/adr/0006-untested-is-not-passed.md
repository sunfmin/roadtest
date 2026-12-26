# What was not tested has not passed

A release is judged by a full run, on real devices, of the very package to be released. The verdict is computed from recorded outcomes; no command sets it.

- `not_ready`: a case failed, a grave finding is open, or a figure is worse beyond its margin or under its floor.
- `cannot_say`: nothing of that, but a required case is untested, or figures were not comparable.
- `ready`: neither.

The first release measured has none before it: its figures are held to the floors alone, and the report says there was nothing to compare them with.

The areas of a full run are a new user's first use, an upgrade from the version users have, each main function, trouble (network lost, app killed, sleep, a permission missing), and figures against the last release. An app between two devices adds mixed versions and a far side without the app. A project may add cases, or say why one does not apply; that reason is in the report.

A quick run covers what changed, the findings waiting for a retest, and one main flow. It never answers `ready`.

The person decides to release. The verdict is advice, and the report shows what it rests on.

A run is of one build: its version, build number and the hash in its code's signature. It starts only on that version, or before any app is installed. A result, flow, evidence or figure keeps the build that was on the device; on another than the run's it does not count, and the case is untested. The far side's is kept and never held to the run's. As the run ends the device is read again: with another build there, or unread, there is no `ready`. New code of the same version is a new run.
