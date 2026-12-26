///|
/// A topic of the manual: what needs eyes and judgement, where a command
/// cannot decide.
#derive(Eq, Debug)
pub(all) enum Guide {
  Begin
  AskFirst
  NewUser
  Trouble
  TwoDevices
  Figures
  Doubt
  WriteFinding
  Fixing
  Telling
}

///|
/// Every topic, in the order an agent meets them.
pub fn Guide::all() -> Array[Guide] {
  [
    Begin,
    AskFirst,
    NewUser,
    Trouble,
    TwoDevices,
    Figures,
    Doubt,
    WriteFinding,
    Fixing,
    Telling,
  ]
}

///|
/// Its name, as `help` takes it.
pub fn Guide::name(self : Guide) -> String {
  match self {
    Begin => "begin"
    AskFirst => "ask-first"
    NewUser => "new-user"
    Trouble => "trouble"
    TwoDevices => "two-devices"
    Figures => "figures"
    Doubt => "doubt"
    WriteFinding => "write-finding"
    Fixing => "fixing"
    Telling => "telling"
  }
}

///|
/// The topic, for the manual.
pub fn Guide::topic(self : Guide) -> @help.Topic {
  @help.Topic::new(self.name(), self.text())
}

///|
/// The command of `binary` that shows it, for an answer to point at.
pub fn Guide::command(self : Guide, binary : String) -> String {
  "\{binary} help \{self.name()}"
}

///|
fn Guide::text(self : Guide) -> String {
  match self {
    Begin =>
      (
        #|Takes a new project from nothing to its first run.
        #|
        #|1. Ask the person, all at once: which devices may be used and what may be done to each (its tier: `roadtest device --help`), which versions their users have, and where the package to be released is. The Mac they sit at is `own`. Register nothing they did not name.
        #|2. `roadtest doctor`, and its fixes. Permissions are asked for together, once.
        #|3. `roadtest device add` for each device, then `roadtest device check`.
        #|4. Write `roadtest/app.json` in the app's repository; its keys are in `roadtest project --help`. Take each fact from the installed app and not from its source: `plutil -p <App>.app/Contents/Info.plist` has the bundle identifier and the version, `codesign -dv <App>.app` the team. Its data is what appears under `~/Library` once it has run. A command of the app that prints its state as JSON is worth a lot in `status`; without one, only the windows are read.
        #|5. Write one case for each area, then one for each main function. `title` says what it tests, for the person who reads the report. `situation` is where things stand before. `expected` is something that can be read, with a time: "the far side lists this device within 10 s", never "it works". An area that means nothing for this app has one case that says why in `does_not_apply`.
        #|6. `roadtest project check` until it is not refused, then commit the directory.
        #|7. Start with a `quick` run, once the person agrees: `roadtest run start`. Its `--version` is what `roadtest app version` answers on the device, which must be the very package to be released; with no app there yet, the first one you install is held to it. Then do what `roadtest next` says, until its `command` is `null`. Start with `full` instead when the person asks whether this version can be released: only a full run covers every area and can answer `ready`.
        #|
        #|No command opens the app for you: open it as its user would, or with `open -g -a <App>`, which leaves the front to the person.
        #|
        #|Make a flow of each main case once you have done it by hand: `controls` in what `roadtest evidence take` answers has the names and the acts each takes, and `roadtest flow record` keeps only steps that passed. The first full run has no release to compare its figures with; it is held to the floors alone.
        #|
        #|Read [what never to do without asking](help:ask-first) before you touch a device.
      )
    AskFirst =>
      (
        #|Never do without asking what no command here can put back, and what is another person's to allow.
        #|
        #|Ask each time, and for that one time:
        #|
        #|- What has no way back: starting a trial, paying, signing in or out of an account, unpairing for good, deleting data, updating the system, publishing.
        #|- What reaches a real person: a message, an invitation, a call, a ring on somebody's device.
        #|- What `--agreed` stands for, on the Mac they work at. Pass it only after their yes, never to see what happens: `--dry-run` and the help are for that.
        #|- A device that is not registered, or more than its tier allows.
        #|
        #|Leave to the person:
        #|
        #|- Permission dialogs and System Settings: say which switch, and what it is for. Do not work around a permission that was refused.
        #|- A password. It comes from the device's `--password-command` or not at all: never ask for it in the conversation, and never type it where a picture could be taken.
        #|- Windows, sessions and processes you did not start. End only a process whose number you noted when you started it. Matching a name has ended other people's work.
        #|
        #|Ask in one message for all you can foresee: what, why, how long, and what stays untested without it. Then go on with what does not depend on the answer. On a no, or on silence, record the case `untested` with that reason.
      )
    NewUser =>
      (
        #|Walks the app as somebody who has never seen it, from the package to the first thing it is for.
        #|
        #|Set it up with `roadtest state aside`, after installing the version under test. That clears the app's own data alone: permissions, a pairing the far side remembers and an account on a server are still there. Say so in the result, and do not use up a trial.
        #|
        #|Then use only what the window says. Before you press anything, answer three questions from the screen alone: what is this, what do I do next, what happens if I am wrong. Write down each doubt at once: at the second look you already know, and cannot see it again.
        #|
        #|Note for each step the seconds it took, and run `roadtest evidence take` where you hesitated. Look for:
        #|
        #|- A step nobody could guess, or two different ways to go mixed on one page.
        #|- Words only an engineer knows, a text in another language, one thing under two names.
        #|- A control that takes the press and does nothing, or is grey and does not say why.
        #|- A warning about something this user never chose.
        #|- Help or a guide that names a button that is no longer there.
        #|
        #|Go to the end: each permission, the first real result, then every page once. Answer a question wrongly on purpose, such as a wrong password, and close the app halfway through its set-up.
        #|
        #|An upgrade is the same walk for somebody who has used the app: install the released package of an older version, use it until it has settings and data, then install the new one over it, and record the result only then: it counts by the build that is installed at that moment. Look whether everything is still there, whether a permission is asked for again, and whether the old program still runs.
        #|
        #|A place where a new user would give up is a failed case, though nothing broke. As soon as the walk ends, run `roadtest state restore`. Once the run has ended, run `roadtest undo all`: it takes away the app you installed.
      )
    Trouble =>
      (
        #|Makes trouble for the app on purpose and judges what it then says and does.
        #|
        #|Each trouble has two cases: it is there before the app needs the device, and it comes while the app is at work. They often fail differently.
        #|
        #|- The network goes, for half a minute: `roadtest disturb network-off`.
        #|- The app is killed, and opened again: `kill`. Ending it by its own Quit is another case.
        #|- The device is locked, or asleep: `lock`, `sleep`.
        #|- A permission is missing, or taken away while the app runs: `permission-off`.
        #|- An input method that composes is on while the app or a flow types: `input-method`.
        #|- The app is gone from the far side, or old there: [two devices](help:two-devices).
        #|- A question of the app is left unanswered while something else is asked of it.
        #|
        #|Hold it with `--seconds`, and from another shell run `roadtest evidence take` at once, after about 5 s, after about 30 s, and when the trouble is over. You know the true cause, since you made it: hold every word of the app against it. From the worst down:
        #|
        #|1. It acts on the wrong thing: the page moved by itself, and the button now means another device.
        #|2. It says what is not so: connected, installed, ready, when it is not. That is worse than an error, since nobody looks further.
        #|3. It names the wrong cause: "the network is unstable" when the app over there was closed.
        #|4. Its advice does not help. Follow it to the letter, to the end: is the button there, does it work, is the trouble then over?
        #|5. It waits without end, or is silent. Time how long until it says anything true.
        #|6. Two places disagree, such as the window and the status, or a message stays when the trouble is over.
        #|
        #|Then see that it recovers by itself, and in how many seconds. What fails only sometimes is played ten times or more and told as "1 of 18", never as "once". Put each trouble back before the next, or you will not know which one you see.
      )
    TwoDevices =>
      (
        #|Tests an app between two devices, with another version on the far side or no app there at all.
        #|
        #|A result is read on the far side, by a `far` check or by `roadtest evidence take --far`. That a button was pressed here proves nothing.
        #|
        #|## Mixed versions
        #|
        #|Users update one device and forget the other. For each version they have, put the released package of it, signed as users got it, on one side with `roadtest app install`; then the other way round. The build of the far side is kept with each result. With the older one on the run's own device a result does not count for the run, but a finding of it does.
        #|
        #|Read `roadtest app version` on both sides before the test and again after it. An app may update its far side while it connects, and what you took for a mixed pair was then none. A program of the old version may also run on after an update: end it by the app's own Quit, open it, and compare.
        #|
        #|Look whether it says which side is old, whether that matters, and what to do; whether its update works from the window; and what still works if the person does not update.
        #|
        #|## A far side without the app
        #|
        #|`roadtest app remove` on the far side, before connecting and again while connected. The app here should notice in seconds, say that it is missing rather than closed, and offer the way to install it. Take each way it offers to its end. The `undo` in its answer puts the app back, and leaves your other changes as they are.
        #|
        #|## What differs over there
        #|
        #|Before you blame the app, look at the far side: whether it is locked or asleep, its input method, the shape and refresh rate of its screen, a firewall that stays silent where another Mac refuses at once. A result expected of one far side may be wrong for another: write cases so that they hold on any.
        #|
        #|On a `connect` device only connect and read. What would have to be pressed there is `untested`.
      )
    Figures =>
      (
        #|Reads figures without being fooled by what else uses the devices and their line.
        #|
        #|Go in this order, and let nobody tune the app before its end. Changing an app against wrong figures costs whole builds, and makes it worse for real lines.
        #|
        #|1. Who else is on the line? Above all, you: a Screen Sharing window you opened to watch the far side sends its whole screen over the very line you measure, the more the more moves there. Close it. `roadtest measure take` names the observers it sees, says in `observes` which figures each can have changed, and in `observer_check` what it cannot see.
        #|2. What does the bare line give? `take` measures it in the same minute. On a weak line, a low figure is the line's; on a strong one, a good figure hides a slow app. Wi-Fi dozes when little is sent, so little traffic can be slower than much.
        #|3. Are both sides the version you think, awake, and idle but for this? A build or another agent's test on the same Mac is no quiet device.
        #|4. Is the same thing happening in the app each time? A still screen has few frames and is not slow, and a screen that refreshes 50 times a second shows no 60.
        #|
        #|A figure that is still odd has a cause to be found. Take one suspect away at a time: measure, take it away, measure, put it back, measure. Only what moves the figure each time, both ways, is a cause. Say which suspects were ruled out, and by which figures.
        #|
        #|Do not trust one take, nor an average alone: read the samples and the worst of them, and repeat after some minutes, since some faults come only once the app has run a while.
        #|
        #|When you find an observer late, every figure it can have changed is void, also those of versions before. Say so at once to everybody who uses them, and take them again.
      )
    Doubt =>
      (
        #|Doubts your own script before the app, since most first failures are the script's.
        #|
        #|Read `likelier` and `because` of the failed step, and `seen`, which has what is nearest to what was wanted; then look at every picture of the series. `likelier` is `script` until something speaks for the app, so a flow that never passed is doubted first. The usual mistakes:
        #|
        #|- The name is another control's: `Search` is often the button in the search field, and takes no text. `controls` of `roadtest evidence take` says what each is.
        #|- The press was never taken: a dialog lay over the control, it was disabled, or two controls have that name.
        #|- The app was on another page, left there by the test before. A flow begins by going to its own place.
        #|- The clock was started before the thing was done, or the state read while it was still changing.
        #|- What was expected was so already, so the step proved nothing.
        #|- The expected value belongs to another device, screen or language.
        #|- The device had locked itself or slept, or the trouble of the test before was not put back.
        #|- Your own tool did it: an installer that ends by opening the app, a clean-up that matched too much.
        #|- The version on the device is not the one you think.
        #|
        #|Then do it once by hand, from a clean start, and read the result from a second place: the window against the status, this side against the far side. Seen again, it is the app's: [write the finding](help:write-finding). Not seen again, play it ten times or more and count.
        #|
        #|Doubt a success the same way. A step whose check was so before its act proves little, and a flow of only such steps is `untested`. A flow that has never failed may be unable to: break what it checks once, and see it fail.
        #|
        #|When it was the script, mend the flow and play it again. Never loosen what is expected to make it pass. When you had called it a finding already, take it back with `roadtest finding withdraw`, and correct what you told anybody.
      )
    WriteFinding =>
      (
        #|Writes a finding so that somebody who was not there can see it again, mend it and know when it is mended.
        #|
        #|```json
        #|{
        #|  "title": "Says connected while the far side shows only its lock screen",
        #|  "grave": true,
        #|  "case": "locked-far",
        #|  "device": "spare",
        #|  "version": "1.4.2",
        #|  "situation": "app open on both sides, connected once before; the far side locked for a minute; same Wi-Fi",
        #|  "steps": ["lock the far side", "press Connect here", "wait 10 s"],
        #|  "seen": "after 2 s the window says \"Connected\"; the far side shows its lock screen; the same 3 times of 3",
        #|  "expected": "the window says that the far side is locked, and goes on by itself once it is unlocked",
        #|  "evidence": ["<a path that roadtest evidence take answered>"],
        #|  "fixed_means": "with the far side locked before and during a connection, the window says so within 5 s, and the message is gone within 5 s of unlocking"
        #|}
        #|```
        #|
        #|`roadtest finding add --from <file>` records it; then name its number on the case with `roadtest result <case> --outcome failed --finding <id>`.
        #|
        #|- One problem in each. Two that may have one cause name each other in `situation`.
        #|- `title` is what a user would say, not where you think the fault is.
        #|- `seen` has the exact words of the screen, the seconds, and how many times of how many.
        #|- What you measured and what you suppose are kept apart: "probably" in front of a guess. A cause that was only guessed has sent people to mend the wrong thing. Add what you ruled out.
        #|- `fixed_means` can be read on the device, in the same situation, with a number where there is one. "It works" is none.
        #|- `grave` is not for what is ugly: only when the app cannot be used, loses data, acts on the wrong thing, or states what is not true.
        #|
        #|Take the evidence while it is on the screen. Look at the pictures before you hand them on: they show a real device.
      )
    Fixing =>
      (
        #|Gets a finding fixed by whoever changes the app, and closes it by its own case.
        #|
        #|1. Hand `roadtest finding show <id>` on whole, by whatever way the project gives out work. Hand on several at once, the grave first, and go on testing: do not wait for one fix.
        #|2. When a version is said to hold the fix: `roadtest finding waiting <id> --version <version>`. Green unit tests and a good simulation are reasons to retest, and no more.
        #|3. Install the package of that version with `roadtest app install`, on both sides when the fix is on both, and start a run of it: a new run for every new build, one of the same version too, since what was passed was passed by other code. `roadtest next` puts the retests first.
        #|4. Play the finding's own case on its own device, from the same situation, and hold it against `fixed_means`: `roadtest finding retest <id> --outcome passed`, or `failed` after `roadtest evidence take`.
        #|5. Look around the fix as well: what the same change could have broken is a case of this run.
        #|
        #|When a retest failed, hand back what is new: the figures, the pictures, and what is now ruled out. "Still broken" helps nobody. After a second failure the cause was guessed: ask for something in the app's status that shows the cause as it happens, and measure that before the next fix.
        #|
        #|A grave finding that is closed becomes a flow, so that no later version brings it back unseen: `roadtest flow record`.
      )
    Telling =>
      (
        #|Says what to tell the person, and when, so that they need not ask.
        #|
        #|Before a run: which devices you will use, for about how long, what they will notice there, and everything you need from them, in one message.
        #|
        #|At once, in the middle of a run:
        #|
        #|- A grave finding, in one sentence and with a picture.
        #|- Anything of theirs that is not as it was: what `roadtest undo list` still names after you put it back.
        #|- A correction, as soon as you know that something you told them was wrong.
        #|- A decision only they can make, with what you do meanwhile.
        #|
        #|Otherwise a line at the end of each area is enough: what passed, what failed, what comes next. Say when something will take long, and why.
        #|
        #|At the end put everything back, see that `left` is empty, then write the page with `roadtest report` and show it. Beside it say the verdict in one sentence, what they must decide, and what was not tested and why. The decision to release is theirs.
        #|
        #|Write in their language, in words of what a user sees, without numbers of findings or names of commands. Say passed, failed or untested, and never "should work". The page has pictures of their devices: publish it nowhere.
      )
  }
}
