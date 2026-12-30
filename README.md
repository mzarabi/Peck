<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Peck icon">
</p>

<h1 align="center">Peck</h1>

<p align="center">
  <strong>Peck away at your list.</strong><br>
  A quick todo list that lives in your menu bar.
</p>

<p align="center">For macOS 26 and later · Free and open source</p>

---

## What you get

- **A list one keystroke away.** Press **⌃⌥⌘P** anywhere (even in a full-screen app), type, hit **↩**. **Esc** closes it.
- **Tick, edit, reorder, delete.** Click the circle to tick a task, click its text to edit it, drag it to reorder, hover for the trash. **⌘Z** brings a deleted task back.
- **Or stay on the keyboard.** **↓** selects a task, then **Space** ticks, **↩** edits, **⌫** deletes, **⌘↑ ⌘↓** reorder and **⌘↩** opens its link.
- **Vim keys,** if you turn them on in Settings. **⌃J ⌃K** move through the list and **⇧J ⇧K** reorder a selected task.
- **Paste a list** and each line becomes a task.
- **Not today?** Hover a task and click the sunrise, or right-click it and choose **Tomorrow**. It waits below the **Tomorrow** line, out of your reminders and the menu bar count, and comes back at the next fresh start, or drag it back up sooner.
- **Repeating tasks.** Right-click a task to have it return daily, on weekdays or on one day of the week.
- **Links open** with a click, and tasks waiting three days or more show their age.
- **A progress ring in the menu bar** with one piece per task, the number left inside (or not, your choice), and a tick once all are done.
- **A fresh start each day.** Finished tasks move to history at 4 AM, behind the clock button. Unfinished ones stay.
- **Gentle reminders.** Once you've left the list alone for half an hour, a card in the corner names the task at the top of your list, with buttons to tick it off or dismiss it. It can show just the number of tasks instead. Click the card to open the list. Change how often, set quiet hours, or turn it off.

No account, no network, no permissions. Your tasks stay in `~/Library/Application Support/Peck/tasks.json`.

Right-click the menu bar icon for Settings, or press **⌘,** in the list. If you hide the icon, open Peck again from Finder to get them back.

## Getting started

```sh
brew install --cask mzarabi/tap/peck
open -a Peck
```

Needs macOS 26+ and [Homebrew](https://brew.sh). Update with `brew upgrade --cask`. If you built Peck from source before, delete `/Applications/Peck.app` first.

Peck is signed with a self-signed certificate and is **not notarized by Apple**, so Apple has not checked it for malware. Installing clears the macOS quarantine flag so it can open. Install it only if you trust the source.

## Build from source

Needs Xcode 26 and XcodeGen.

```sh
make install # build into /Applications
make run     # build and open
make test    # run the tests
make lint    # check code style (brew install swiftlint)
make release # publish a GitHub release and update the Homebrew cask
```

The project file is created from `project.yml`, so make your changes there. The icons come from `swift scripts/make-icon.swift`.

## License

[MIT](LICENSE) © 2026 Marcus Zarabi
