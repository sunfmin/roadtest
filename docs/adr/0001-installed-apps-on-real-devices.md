# A tool of its own, for installed apps on real devices

trot-cli replays the flows of a commit: in a browser, a simulator or a drawn window. What this tool is for shows only later, on a real device: an install that fails, a slow picture, a tick that is not true. A project's unit tests were all green on a day that found such problems by the dozen.

So roadtest is a tool beside trot-cli, not a part of it. It tests the app as installed, from the package that will be released, and needs what trot-cli has no place for: registered devices, a way back from every change, a second device to read the result on, and measurements.

- It serves any app for macOS or iOS, on one device or two. No app is named in it.
- macOS comes first, since that is where the experience is. Every command's shape already fits an iPhone; what an iPhone lacks is refused by name, never passed over.
- Simulators stay with trot-cli and simhangar.
- It drives what exists: Cua Driver for windows, macpermit for permissions, a person's own command for passwords. It builds none of these again.
