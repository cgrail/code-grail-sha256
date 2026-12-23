# Code Grail: rules for agents

Code Grail is a macOS app. It shows git projects and worktrees, and runs VS Code or a terminal for each worktree in its own Linux container. Read `README.md` for what the app does.

## Where code goes

- `WorkspaceCore/` is a Swift package. It holds all logic: git, containers, settings, parsers. Its tests are in `WorkspaceCore/Tests/WorkspaceCoreTests/`.
- `CodeGrail/` is the app target: SwiftUI views and `AppModel`. Views stay thin and call `WorkspaceCore`. If a view needs a decision, put the decision in `WorkspaceCore` and test it there.
- The Xcode project uses synchronized folders. A new file in `CodeGrail/` is part of the build without a project file edit. If the first build cannot find the new file, build again.
- Each source file stays under 300 lines. If a change makes a file longer, split it along a feature seam in the same change, like `AppModel+BranchSync.swift`.

## Checks

Run both before each commit. Both must be green.

1. Tests with coverage: `cd WorkspaceCore && swift test --enable-code-coverage`. Each logic file keeps 90% or more line coverage. To see it per file:
   `xcrun llvm-cov report "$(swift build --show-bin-path)/WorkspaceCoreTests.xctest/Contents/MacOS/WorkspaceCoreTests" -instr-profile "$(swift build --show-bin-path)/codecov/default.profdata"`
2. App build: build the scheme `CodeGrail` with the Xcode tools. The build needs `Vendor/GhosttyKit/GhosttyKit.xcframework`. If it is missing, run `scripts/build-ghostty.sh`.
3. No errors and no warnings in the app build and in `swift build` of `WorkspaceCore`. Read the warnings in the build log, also in files that the change did not touch, and fix them in the same change without a question. An incremental build shows only the warnings of the files it compiles.

A new or changed behavior gets one test that fails without the change. Git and container calls go through `FakeRunner` in the tests.

The developer runs the app and judges how it looks and feels. End each change with the list of checks for them to do by hand.

## Rules a change can break

- **Container image:** the image files are in `WorkspaceCore/Sources/WorkspaceCore/ImageFiles.swift`. If you change them, increase `ImageFiles.version`, and name the new version in the changelog. Put a new image file in its own `ImageFiles+<topic>.swift`, because `ImageFiles.swift` is near 300 lines. The image must build and start on each `LinuxSystem`, so use only packages that all of them have. The versions of **Tools** come from files that a container can write, so `ToolVersion` accepts only digits and dots. Scripts of the app run `/usr/local/bin/node`, not the version of the project.
- **Saved data:** `AppSettings` keys keep their names and meaning. A new key decodes with a default, so old settings files keep loading. The keys `firewallEnabled` and `extraAllowedHosts` of version 0.3 and older stay unread: **Network Access** of each project replaces them. The key `gitHost` stays unread too: the containers push only to `GitHubProjects.host` with the token of the GitHub CLI sign-in.
- **Old app name:** up to version 0.3 the app was Worktree Workspace. Keep the data move from `WorktreeWorkspace` and the container prefix `ww-`.
- **VS Code icon:** use the icon only with the words "Open in VS Code". It is a trademark of Microsoft.
- **Git on the Mac:** the containers can write the `.git` folder. Run git through `HostGit.arguments`, so the hooks of the project do not run on the Mac. Diffs use the options in `GitDiff.swift` without external programs.
- **Claude on the Mac:** text from a worktree can hold instructions. Give Claude no tools for it, like `WorkingChanges.claudeScript`. The chat of **Claude** (`ClaudeChat.script`) gets only the read tools and no MCP servers, and shows no images of an answer.
- **Folders without a container:** `LocalEditor` runs one `code serve-web` of the VS Code app on the Mac for all of them, behind the proxy at `/local`. Keep the folder trust of VS Code on there, and keep the token in a file with mode 0600, not in the arguments. A SIGINT to the CLI leaves its VS Code server running, so a stop ends all processes with the `local-editor` folder in their command line (`LocalEditor.stopAll`).
- **Command buttons:** the shells of the app report each command that succeeds or that the user stops with Ctrl-C (status 130) as a terminal title with `TerminalCommand.mark`, or `markIn` with the subfolder relative to the folder where the shell started (`FolderCommand`) (`fishInit`, `zshCommandReport` in `/etc/zshrc` of a VM, and the start files of `writeShellFiles` for zsh and bash on the Mac). The `.zshenv` of the app gives zsh back the `ZDOTDIR` of the user, so zsh still reads the start files of the user. Each program in the terminal can send such a title, so a button runs the command with Return only in a container or VM shell (`TerminalProfile.runsCommandButtons`). In a shell on the Mac, it only types the command. Return goes as a key press (`pressReturn`): in the typed text, it would be part of the paste.
- **Project commands:** the names of scripts, makefile targets and schemes come from files that a container can write (`ProjectActions`). Put them into a command only with `TerminalCommand.quoted`, and leave out names with a line break. Read the files only with `ProjectFile.read`, and never run a tool like `make` to list the names.
- **VS Code settings:** the machine settings of VS Code come from `EditorSettings`, the same for a container, a VM and a folder on the Mac. A value `NSNull` (`null` in `machine-settings.js`) removes a setting that the app set before.
- **Forwarded ports:** a program in the container writes the files that the relay and `xdg-open` give the app (`ContainerPortReport`). The Mac listens only on `127.0.0.1` and on ports from 1024 up, and opens only pages of forwarded servers in the container. The firewall of the container lets in TCP only from the gateway, the Mac. The setting `forwardedPorts` of version 0.3 and older stays unread: `portMappings` of each folder replaces it.
- **Links from web pages:** each web page can send an `x-github-client` link. `RepositoryLink` accepts only plain names of a github.com repository, and a clone starts only with **Clone** in **Clone from GitHub**. Only an address that the user types on **Home** can name another git host (`RepositoryLink(address:)`): only the schemes in `RepositoryLink.schemes`, no password, and git gets it after `--`.
- **Groups:** a `FolderGroup` is a folder in `~/Library/Application Support/CodeGrail/groups` with a link to each of its folders (`FolderGroup.writeLinks`, before each start). The links only work where the folders have the same path, so a container mounts all folders of the group (`EditorTarget.mounts`), and a VM links each shared folder to its path on the Mac (`TartVM.setupScript`). A group has no git data: it has no **Git** and no **GitHub** tab, and git calls must not run on its folder. A rename keeps the folder of the group in `FolderGroup.folder`, because the settings and the editor of the group use its path.
- **Privacy:** a call to a public service sends only the data it needs, like the address for `rdap.org`.

## Views

- Show information and settings as a view in the main window. A main view gets a place in the sidebar, like **Terminal** and **Settings** at its bottom. A sub view replaces the content of its parent view and has **Back** at the top (toolbar, ⌘[), like **Network Access**, **Before You Start**, **Clone from GitHub** (also with only the repository of a link or of **Home**), **New Worktree** and the network log. `AppModel.closeSubView` is **Back**.
- The header of a page has the icon and the name. Its actions are a row of `ActionCardButton` under the name: an icon, a title and a line under it, like **Fetch** and **Push** in **Overview**. A setting of the page, like **Update Automatically**, is at the top right. On **Home**, **Refresh** is at the top right too. Do not use other buttons in a header. Exception: a pencil after the name of a group opens **Edit Group**, like **Edit** in its **Folders** card.
- Settings in a card are rows of `SettingRow`: the labels are in one column and the values in the next. A label is at the first line of its value. The title of a group of rows is above them. A group with many settings first shows only their values, and **Edit** shows the controls, like `SandboxSettings`.
- A click on a row of a card shows what the row is about, without an **Open** button. A delete of a row is a trash button. Other actions of a row are in its context menu.
- Use a dialog (alert, confirmation, sheet) only to approve an action, like a delete. An error or a question shows as a bar at the top of the content (`NoticeBars`). Do not change the view because a background task ended: a toast at the bottom says so and offers the view (`ReadyToast`). **Open Quickly** is a command palette and stays a sheet (⌘G), or the suggestions of the search field **Search** in the toolbar (`ToolbarSearch`).
- A view fills the main window, so its scroll bar is at the window edge. To keep rows narrow, give the scroll content margins, not the view a frame, like **Settings**.
- A terminal that runs a command, like an install or **Ask Claude…**, types the command into the shell on the Mac of the **Terminal** setting, fish by default (`TerminalSurfaceView(typing:in:)`). The shell stays when the command ends, and ↑ gives the command again. So a command line must work in zsh, bash and fish.

## Words

UI text, docs and comments use Simplified Technical English: short sentences, active voice, simple words, one name for one thing. Write UI names in bold in docs, like **Overview**.

## Finishing a change

- **Changelog:** a change a user can see gets a line at the top of the newest section in `CHANGELOG.md`. Say what the app does now.
- **README:** a new or changed feature, control or setting updates `README.md`.
- **Backlog:** `todo.md` lists open items as `[ ]` and done items as `[x]`. Done items stay.
- **Commit:** one item per commit, with an imperative subject of about 60 characters and no scope prefix. Push only when the developer asks.
