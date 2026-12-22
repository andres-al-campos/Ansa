<div align="center">

<img src="desktop/icon/Ansa.iconset/icon_256x256.png" width="128" alt="">

# Ansa

**Turn a big task into a next step you can do.**

<a href="https://github.com/andres-al-campos/Ansa/releases/latest"><img src="docs/download.svg" height="52" alt="Download for Mac"></a>

Free and open source · Apple silicon · [Build from source, or for iPhone](#option-2-build-from-source)

<p><img src="docs/demo.webp" alt="Ansa breaking a task down, with the same tree updating live on the iPhone"></p>

</div>

A to-do list where every task is a tree. Zoom in to focus on the steps you can do now, then zoom out to see the big picture. Each branch shows the progress of everything under it. It runs on Mac and iPhone, and AI agents can use it too.

## Why Ansa

[Workflowy](https://workflowy.com) has the same endless outline and zoom, and can be used by Claude too. It's made for notes of every kind. Ansa is only for tasks:

- **Done means done.** A task with subtasks is finished exactly when all of them are. Add one to a finished task and it's unfinished again.
- **Every tick shows.** Progress counts only the smallest tasks, so each one you finish moves it, and a branch with more work in it counts for more.
- **The rest is out of sight.** Zoomed in, you see that part and a trail back out.

## Features

### Outline

- **Tasks inside tasks**, as deep as you need. The top level is projects.
- **Keyboard on the Mac.** Enter adds a task, Tab and Shift+Tab move it in and out, the arrows move between rows, ⌥↑ and ⌥↓ reorder, ⌘D ticks, ⌘Backspace deletes, and ⌘Z undoes.
- **Drag.** Drop a task before, after or inside another. On the iPhone, hold its bullet and drag.
- **Swipe on the iPhone.** Right zooms in, left deletes.
- **Limits.** 200 characters a task and 5,000 tasks an account.

### Focus

- **Zoom.** Any task can fill the screen, with a trail back out.
- **Fold** a branch to hide what's in it.
- **Pins.** Projects and tasks at any depth, on one shelf you arrange by hand.
- **Picks up where you were.** Ansa opens on the project you last worked in, on any device.

### Progress

- **Check off.** Ticking a task ticks everything inside it.
- **Counts.** Home shows how much of each project is done.

### Sync and safety

- **Live.** An edit on one device shows on the others as you make it.
- **Offline.** Edits are kept, even if the app is closed, and sent when you're back.
- **Trash.** Deleted tasks wait 30 days and can be put back where they were.
- **Backup.** The web version exports the whole account as JSON, or replaces it from a file.

### Search

- **iPhone only so far.** Matches in the project you're in come first, finished ones last. It also says how many are in the trash.

### Claude

- **Works in the same outline.** Through an MCP server, Claude can read the outline, add a whole plan at once, rename, move, tick, fold and delete tasks, and read progress, while you watch.

## Compatibility

- **Mac:** Apple silicon.
- **iPhone:** no download, since an iPhone build is tied to one Apple account. Build it with Xcode, below.
- **Accounts:** the released apps use a server I run, signed in through [Clerk](https://clerk.com) in its test mode, which allows 100 accounts. To run your own, see [development](docs/development.md).

## Getting Started

### Option 1: download

1. Download the DMG from the [latest release](https://github.com/andres-al-campos/Ansa/releases/latest) and drag Ansa into Applications.
2. Open it. macOS will block it the first time, because Ansa isn't notarized: that takes a paid Apple developer account. To open it anyway, click **Done**, go to System Settings → Privacy & Security, scroll down to Security, and click **Open Anyway**. The button stays there for about an hour after you try to open the app. You only do this once per download. If you'd rather not, build it from source (Option 2).
3. Sign in and make a project.

### Option 2: build from source

Needs [Node](https://nodejs.org).

```bash
git clone https://github.com/andres-al-campos/Ansa.git
cd Ansa
./build.sh web   # the whole app on your own computer, with no sign-in
```

`./build.sh` packages the Mac app, installs it to `/Applications/_vibe_coded` and opens it.

**iPhone:** needs Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and a connected iPhone. A free Apple account works, and its builds expire after 7 days.

```bash
cp ios/Config.example.xcconfig ios/Config.xcconfig   # then set your Team ID in it
ios/build.sh
```

## Optional Setup

- **Claude:** works with the local server or one you host, since it needs a token stored on the server. See [connecting Claude](docs/mcp.md).

## Project Structure

```
Ansa/
├── src/             # the React app
├── desktop/         # the Mac app around it, in Electron
├── ios/             # the iPhone app, in SwiftUI
├── worker/          # the server, on Cloudflare
├── mcp/             # the MCP server for Claude
├── shared/          # the outline's rules, used by every TypeScript part
├── tests/           # lints and checks
├── dev/features/    # what each feature does
└── build.sh         # build, run, check, deploy
```

## License

[AGPL-3.0](LICENSE). Architecture, hosting and releasing are in [development](docs/development.md).
