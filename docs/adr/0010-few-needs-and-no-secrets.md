# Few needs, and no secret passes through

Only Cua Driver, with its two permissions, is needed to begin. Everything else (SSH to a second Mac, Screen Sharing, a password command, macpermit) is asked for by the test that uses it. `roadtest doctor` names what is missing, which tests that leaves out, and the fix; those tests are `untested`, never skipped in silence.

A password is never an argument, a stored value, a log line or in a picture. The host names a command that prints it; its output goes through a pipe to the one program that needs it, and no picture is taken while it is being typed. Where that program takes a password only from its environment, as Cua Driver's Screen Sharing does, it is in the environment of that one process, for that one call.

Permissions are granted by a person, all asked for at once, with what each is for. The tool writes no permission record itself. macpermit presses the switches of the app under test when a test needs one off; where it cannot, the person is asked.
