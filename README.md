# roadtest

`roadtest` is a command-line tool whose first reader is an AI agent. Say here, in a sentence or two, what it does and for whom.

## Use

`roadtest --help` is the manual, and its only copy: it lists every command, and `roadtest <command> --help` says what one reads, writes and answers. Every command answers in words on stdout, and with `--json` in one JSON object, for a program; `roadtest doctor` says whether this machine can run it.

An agent that works with the tool is sent to its help by [the skill](skills/roadtest/SKILL.md).

## Develop

`./gate.sh` is the definition of "may land": the same for a person and for factorium. How the tool is built is `tide-cli help all`.
