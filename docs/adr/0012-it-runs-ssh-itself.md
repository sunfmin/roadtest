# It runs ssh itself

tide-cli's rule is that a tool never runs ssh: a command that must act elsewhere is served there, or its caller connects. roadtest departs from it.

The far side is the thing under test. It is often without the app, with an old version of it, off the network for a while, or restarting; a part of roadtest installed there would change what is tested, and would have to be put back too. What a test needs there is only what every Mac has: a shell and Remote Login.

So `service/host.mbt` is the one place that builds an ssh command line. It never prompts, quotes every argument so that the remote shell cannot change it, gives each program a time limit, and sends a secret by stdin alone.
