# A finding is closed by its own case on its own device

Several fixes that passed every unit test did not hold on the device that had shown the problem. Some took three rounds.

So roadtest tests and records, and changes no code. A finding is refused until it holds all of: the device and version, the situation, the steps to see it again, what was seen, what should be seen, its evidence, and what fixed means.

- Who fixes it is not the tool's business. It prints the finding whole for whatever hands out work.
- A fix makes it `waiting`, and `roadtest next` puts it first once a newer version is installed.
- Only a passed retest closes it, of the same case on the same device. A failed one opens it again with the new evidence.
- When a grave finding is closed, its case is to become a flow of the project; until then `roadtest next` names it.
