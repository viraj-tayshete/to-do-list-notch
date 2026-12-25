# To Do List

A free to-do list for macOS that lives in the notch. Hover the notch, or press **⌃⌥N** from any app.

## Download

<p><a href="https://github.com/viraj-tayshete/to-do-list-notch/releases/latest/download/ToDoList.dmg"><img src="https://img.shields.io/badge/Download_for_Mac-000000?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a></p>

Works on macOS 14 or later, on Apple silicon and Intel Macs.

1. Open the downloaded `ToDoList.dmg`. Read the message that appears and click **Got It**.
2. Drag **To Do List** onto **Applications**.
3. Open it from Applications and follow the first-time step below.

### ⚠️ First time only: macOS will block the app

This app is free and has not been checked (notarized) by Apple, so macOS stops it the first time and says Apple could not verify it. To allow it:

1. Open **To Do List**. When the warning appears, click **Done** (not "Move to Trash").
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the message about To Do List and click **Open Anyway**.
4. Confirm with your password or Touch ID.

You only do this once. Allow it only if you downloaded the app from this page.

## What it does

- **Today**, **Week** and **Insights** tabs under the notch.
- Add a task in one row: what it is, how long it takes, and when to finish by.
- Late tasks drop down from the notch and stay until you deal with them.
- Mark any task as a priority to keep it at the top.
- **⌥⌘N** starts a new task from anywhere.

To Do List adds itself to your login items the first time it runs.

## Privacy

No account, no tracking and no network requests. Your tasks stay on your Mac, in `~/Library/Application Support/JobDone/`.

## Updating and uninstalling

The app does not update itself. To update, download the latest version and drag it onto Applications again; your tasks are kept. To uninstall, quit the app and delete it from Applications.

## Build from source

Requires macOS 14+ and Swift 6.2 (Command Line Tools are enough).

```bash
scripts/test.sh      # run tests
scripts/install.sh   # build and install into /Applications
scripts/bundle.sh && scripts/make-dmg.sh   # build the installer
```

## Credits and license

Built on [Nook](https://github.com/octavio1199/nook) by Octavio Rocha. MIT, see [LICENSE](LICENSE). The notch shell is adapted from **Pullo** by Gabriel Jordan (MIT); see [NOTICE](NOTICE).
