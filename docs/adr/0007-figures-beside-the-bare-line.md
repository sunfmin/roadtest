# Figures are compared only when the line is the same

A picture was slow on one Mac because its Wi-Fi was weak and dozed when idle. Without the line's own figures that looked like a worse version, and on a better line a worse version would have looked fine.

So the bare line is measured in the same minute as the app, and a figure is compared only with one of the same devices, the same kind of line and a like bare line. Otherwise the comparison answers `not_comparable`, which is neither better nor worse.

The margin of a figure comes from repeated runs, never from a guess: with too few repeats there is no margin, and the comparison says so. A project's floor holds whatever the margin.

The figures of a release are kept in the project, small and without device names, so that the next release has something to be compared with.

What watches a test can spoil it. A Screen Sharing window left open to see the far side sent its screen over the same weak line, and every figure of that line was wrong for hours while several agents tuned the app against them. So before it measures, the tool looks on each device for observers: screen sharing and recording, its own evidence and transfers, and any other process that moves much over the line. It names what it finds and never ends another's session. A figure an observer can have changed is kept as `observed`, and compares as `not_comparable`.

That is decided by figure. Those of the line, and what the app states about its line, are observed by any session, busy or not: a still window may have moved a moment ago. Launch, CPU and memory are observed only by one that moves much, records the screen or itself takes much CPU then. Otherwise someone who keeps a quiet window open could never reach `ready` with an app that uses no network. The answer and the report name the observer either way.
