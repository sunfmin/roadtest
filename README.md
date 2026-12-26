# roadtest

`roadtest` is a command-line tool whose first reader is an AI agent. It tests an installed macOS or iOS app on real devices before a release: it installs, plays the app's flows, puts the device in trouble on purpose, checks the result where it shows, measures, puts everything back, and says whether the version is ready.

It is being built: macOS first, then iPhone, whose apps it cannot test yet.

On a real Mac, installing and removing an app, moving its data aside and back, killing it, another input method and a network cut have been run and undone. `disturb lock`, `sleep` and `permission-off` have passed only against stand-ins of macOS: try them first on a spare Mac with somebody beside it.

## Install

`brew install sunfmin/tap/roadtest`

## Use

`roadtest --help` is the manual, and its only copy; `roadtest doctor` says whether this machine can run it, and `roadtest next` what to do now. An agent is sent there by [the skill](skills/roadtest/SKILL.md).

## Develop

The project's words are in [the glossary](GLOSSARY.md), its decisions in [docs/adr](docs/adr). `./gate.sh` is the definition of "may land". How the tool is built is `tide-cli help all`.

## License

[MIT](LICENSE).
