# Code Grail

A Mac app for people who work on many git and GitHub projects at the same time.
Each project and each worktree gets its own VS Code, and that VS Code runs in its own Linux container.

- **Secure by default:** a container can only see its own worktree and can only reach a short list of hosts.
  An agent in one container cannot see the rest of your Mac or your other projects.
- **No Docker:** the app uses Apple's free `container` tool.
  You do not need Docker Desktop or a Docker license, and you do not need to start a Docker app first.
- **No new sign-in:** the app uses the GitHub CLI `gh` that you already use.
  Clone your repositories with it, and the app uses its sign-in to list, clone, fetch and push.
  You do not sign in to the app, and you do not need a separate GitHub token.
  To limit what the containers can push, you can save your own token. See **Push from the containers**.
- **Your editor and your agent:** open the project in VS Code with your favorite extensions, for example Claude Code or Codex.
  Or open a terminal in the container: Claude Code is already installed there.
- **Git and GitHub in one window:** see the changes and the git history of the worktree, and commit them.
  The GitHub page opens in the window and goes directly to the project, the branch or the pull request that you work on. A branch that is not on GitHub yet opens the project.
- **Always up to date:** the app fetches all projects when it starts, when it becomes active and every 5 minutes.
  The sidebar shows how many commits each branch is behind or ahead. One click, or a setting, moves the branches forward.
- **Worktrees in one click:** start a new branch for a feature, or check out a remote branch or a pull request.
  Each gets its own worktree and container, so you work on many branches at the same time.
- **One window for all projects:** you do not search with ⌘Tab through many VS Code windows, terminal windows and browser tabs with pull requests.
  Select a worktree in the sidebar, and its editor, terminal, history and GitHub page are there.

The sidebar on the left shows your projects and their worktrees. The right side shows VS Code, the terminal, the git history or the GitHub page of the selected worktree.

## Requirements

- A Mac with Apple silicon and macOS 26 or later.
- Git, with `user.name` and `user.email` set in the global git config.
  Commits in the containers use the name of your GitHub profile when the GitHub CLI is signed in, and else `user.name`.
- Optional: Apple's `container` tool, to run a project in a Linux container. Install it from <https://github.com/apple/container/releases>. The app works without it, for example with projects on the Mac or in a VM. When **Container** is selected and the tool is missing, the **Sandbox** card in the **Overview** of each folder, and the page in place of VS Code, show **Download the Container Tool**, **Check Again** and **Ask Claude…**. **Check Again** starts the containers that waited for the tool.
- Optional: the GitHub CLI `gh`, to clone projects from GitHub.
- Optional: the VS Code app, to run a folder without a container.
- Optional: Tart, to run a project in a macOS VM. Install it with `brew trust openai/tools; brew install openai/tools/tart`. **Before You Start** checks it. When **macOS VM** is selected and Tart is missing, the **Sandbox** card in the **Overview** of each folder, and the page in place of VS Code, show the same help: **Install with Homebrew**, **Tart Website**, **Check Again** and **Ask Claude…**. **Check Again** starts the VMs that waited for Tart.

When the app starts the first time, it checks these items and shows the missing ones on the page **Before You Start**.
Later starts show the page only when a required item is missing. **Install** runs the install in a terminal on the page. **Back** (⌘[) or **Continue** closes the page.
Click **Install** to install an item in a terminal, or **Download** to open its download page.
To check again, select **Code Grail > Check Requirements…**.

## Workspace layout

Select one workspace folder. To select another folder later, open **Code Grail > Settings**. The app expects this layout:

```
workspace/
  project1/                  main checkout with the .git folder
  project2/                  main checkout with the .git folder
  worktrees/
    project1-main            worktree of project1, branch main
    project1-feature1        worktree of project1, branch feature1
    project2-feature2        worktree of project2, branch feature2
```

- Every folder in the workspace folder that has a `.git` folder is a project.
- If you select a project folder, the app uses its parent folder as the workspace folder.
- The app lists the worktrees that git knows for each project.
- New worktrees go to `worktrees/<project>-<branch>`. A `/` in the branch name becomes `-`.

## Home

The app starts with **Home**. Home also shows when nothing else is selected. To go back to it, select **Home** at the top of the sidebar.
Home looks like **Overview**: a header, and cards below it. **Refresh** is at the top right.

Home shows the lists and sizes of the last time at once, also after a restart. While it reads the new ones, **Refresh** shows **Refreshing…** with a small wheel. Then all lists change at the same time. Home reads its lists when it opens, after each fetch of all projects and every 2 minutes. **Disk Space** has its own wheel, because it takes longer. Its delete buttons work when the new sizes are there.

**Refresh** on Home fetches all projects. Then it moves each branch forward to its upstream branch when the branch has no own commits.
If changes that are not committed are in the way, the branch stays as it is.

- **Projects on GitHub** lists the 3 projects with the newest pushes that you made, committed to or opened pull requests in, and that are not in the workspace folder. Archived projects do not show. **Clone…** shows **Clone from GitHub** with only this project, with its options. **Show More** shows 10 more, from the 50 repositories that the app reads. **Search…** opens **Clone from GitHub**, where you can search all your repositories and the ones of your organizations.
- **Clone a Repository** clones a repository from its address, also from another git host than GitHub. See [Clone from an address](#clone-from-an-address).
- Below, a card for each project shows the last 3 commits of its main branch. **Open** shows the page of the project.
- Below the projects, **Recent Branches and Pull Requests** lists the 10 newest branches of `origin` and open pull requests of all projects, for example "2 hours ago". A branch shows the time of its last commit, because git does not keep the time when the branch was made. Click a pull request to open it in the browser. If there are no branches and no pull requests, the card does not show.
- **Disk Space** at the bottom shows, for each project, the space of its folders and of the data of its containers. **Clean Up…** works like on the page of the project. The row **Folders that are gone** shows the container data of folders that are not in the workspace anymore, for example of removed worktrees. **Delete Container Data…** deletes it.
- The row **Container images without a folder** shows the images of the app that no folder in the workspace uses, for example of older versions of the app or of other **Tools**. **Delete…** deletes them. The image of a container that exists stays. If a folder needs a deleted image again, its next start builds it. Images share data, so a delete can free less than the size in the row.
- The row **macOS images** shows the space of the macOS images that Tart downloaded for the VMs. Tart keeps one copy of each image, and each VM is a copy-on-write clone of it, so all VMs of an image share one download. **Delete…** deletes the images. The VMs keep their disks, and the next new VM downloads its image again.

The app gets the pull requests and the GitHub projects with the GitHub CLI. If GitHub does not answer, for example offline, the page keeps the last ones. If the GitHub CLI was never signed in, the page shows only branches and commits.

## Projects and worktrees

Each project in the sidebar has its own row, above its main checkout and its worktrees.
A project of someone else shows its owner and its git host under the name, for example "Codeberg on codeberg.org". Your own projects are the GitHub repositories of your account and its organizations. **Home** reads them with the GitHub CLI. The app cannot know your accounts on other hosts, so the projects there always show the owner.
Drag the row of a project up or down to change the order of the projects. The app keeps the order. A new project comes last.
A number on the right of a folder shows its changed files that are not committed. A small wheel shows that its editor starts, and a red dot that it did not start.
Type in **Filter** at the top of the sidebar to show only the projects, folders and branches whose name has the text. Press Escape to show all again. Press ⌘F to move the keyboard focus to **Filter**.
Select the project row to see its page: the worktrees and the last 5 commits of the main checkout.
The page looks like **Overview**. The header shows the folder, and under it **New Branch…**, **Check Out Branch…** and **Check Out Pull Request…**, which create a worktree. The arrow next to the folder shows it in the Finder. A link under the folder opens the repository of `origin` in the browser, on any git host. **Overview** of each folder has it too. For a project of someone else, the header also shows the first paragraph of its README file. Below the header, cards show the worktrees, the pull requests and the history. Click a worktree to show it.
**Show All** in the history card, a click on a commit, **Git** at the top of the window or ⌘2 show **Git** of the main checkout. **Git** is the same view as for a worktree. Click **Overview** at the top of the window to return to the page.
**Branches** on the page lists the local branches of the project, the newest commit first. Click a branch that a folder has checked out to show the folder. The other branches have a trash button that deletes the branch. Right-click one for **New Worktree**, which checks it out in a new worktree, **Reset to main…**, which moves the branch to the branch of the main checkout, and **Delete…**. Reset and delete ask first, because the commits that only this branch has get lost.
**Pull Requests** on the page lists the 3 newest open pull requests that no worktree has yet. **Load More** shows 10 more.
**Check Out** fetches a pull request to the branch `pr-<number>` and opens it in a new worktree.
A pull request has a worktree when a worktree is on its `pr-<number>` branch or on its own branch.
**Disk Space** on the page shows the space of the folders of the project and of the data of their containers, like on **Home**.
**Clean Up…** deletes the container data of the folders whose container does not run, and runs `git gc` in the project. VS Code then loses the open files, the layout and the terminal history of these folders. The files of the project stay. `git gc` packs the git objects and removes the objects that no branch uses. It runs on the Mac without the hooks of the project.
The page shows its lists and sizes of the last time at once, also after a restart, and reads the new ones when you open it. If GitHub does not answer, the last pull requests stay.
The project page starts no container.
Select the main checkout or a worktree to start VS Code and the terminal in its container.
The window title shows the selected project and, under it, the branch.

## Add worktrees and delete projects

Click the `…` button in the row of a project, or right-click the row. **New Worktree** shows in place of the content, with **Back** (⌘[) at the top:

- **New Branch**: creates a branch from **Start from** in a new worktree. When a local or remote branch already has the name, pick it under **Existing Branch**.
- **Check Out Branch**: checks out a local or remote branch in a new worktree. The app fetches first, so new remote branches show in the list.
- **Check Out Pull Request**: fetches a GitHub pull request from `origin` to the branch `pr-<number>` and checks it out in a new worktree. The branch `pr-<number>` has no upstream branch, so **Update Branch** does not work for it. Select the pull request in the list of open pull requests, or enter its number. This item shows only when the project has an open pull request.
- **Delete Project**: stops the editors of the project and moves the project folder and its worktrees to the Trash.

The same buttons are on the page of the project.

**Sandbox** in **New Worktree** selects where the new worktree runs: **Container**, **macOS VM** or **Mac**. The tag **Default** marks the default of the project, which is selected first. Change it later in the **Sandbox** card in the **Overview** of the worktree. **Check Out** on the page of the project and **New Worktree** of a branch use the default.

To remove a worktree, right-click it and select **Remove Worktree…**. Git removes the folder and the branch stays. Delete the branch in **Branches** on the page of the project. If the worktree has changed files, the dialog shows their number, and **Remove Worktree and Changes** deletes them too.

## Clone projects from GitHub

The app clones GitHub repositories with the GitHub CLI on the Mac. It uses the sign-in of the GitHub CLI.

1. Install the GitHub CLI with `brew install gh`.
2. Run `gh auth login` in Terminal.
3. Click **Add** at the top of the sidebar, then **Clone from GitHub…**.
4. Select the owner and the repository. The list does not show the repositories that are already projects in the workspace folder.
5. Set the options of the project, then click **Clone**:
   - **Sandbox**: **Container**, **macOS VM** or **Mac**, for the main checkout and as the default for new worktrees.
   - **Start the container when you select a folder**, on by default. For a VM it is off by default.
   - **Memory** of each container or VM of the project. The default is **Memory** of **Settings**.
   - **Update Automatically**: after each fetch, the main checkout moves forward to its upstream branch when no file is changed. It is on by default.

   The app sets the options before it opens the project. Change them later in the **Overview** of each folder. **Default Sandbox for New Worktrees** on the page of the project changes the default.

The app clones the repository to `<workspace>/<repository name>`. The new project shows in the sidebar at once, with the progress in percent, and the app selects it.
**Clone from GitHub** shows in place of the content, with **Back** (⌘[) at the top.
While the clone runs, its page shows the progress and the time. Click **Show Log** to see all output of git. You can select another folder, or start another clone. No container starts before the clone is complete.
When the clone is complete, the project replaces it. If the clone is still selected, the app selects the main checkout.
If the clone fails, its row gets a red dot, and its page shows the error. **Try Again** starts it again, and **Remove from Sidebar** removes the row.
If a repository uses Git LFS and `git-lfs` is not installed, the clone stops with an error.
Click **Install Git LFS**: a terminal runs `brew install git-lfs` and then checks out the files of the clone.
The owner list shows your GitHub account and its organizations. Your account shows with the name of your profile, for example "Christian Grail (cgrail)".

### Clone from an address

1. Select **Home**.
2. Paste the address of the repository into **Clone a Repository**. These forms work:
   - A web address, like `https://github.com/ggml-org/llama.cpp` or `https://gitlab.com/group/name`, also without `https://`. `http://` and `git://` work too.
   - An SSH address, like `git@gitlab.com:group/name.git` or `ssh://git@example.org/name.git`.
   - `owner/name` for a repository on GitHub, like `ggml-org/llama.cpp`.
3. Click **Clone…**, set the options, then click **Clone**.

The address of a page in the repository works too on GitHub, GitLab, Bitbucket, Codeberg and SourceHut, and on other hosts if the name in the address ends with `.git`. The clone gets the default branch.
`https://git.kernel.org` gives the Linux kernel of Linus Torvalds. The start page of another git host is not a repository. Open the repository there and copy its address.
If the workspace folder has a clone of the repository, the app selects it. If another project has the same name, for example a fork, the new clone gets the folder `<owner>-<name>`. A name like `.github` loses the point at its start, because the app does not show hidden folders.
The app clones from GitHub with the GitHub CLI. From another host, it clones with git on the Mac and the sign-in that git has for the host. For a private repository on another host, use the SSH address. With an `https://` address, the clone works, but a later fetch does not, because it uses only the sign-in of the GitHub CLI.
Before the first clone from an SSH host, run `ssh git@<host>` one time in a terminal and accept its key. The key must not need a passphrase, or it must be in the SSH agent.

### Open a repository from github.com

The app opens the links of **Open with GitHub Desktop** on github.com, like `x-github-client://openRepo/https://github.com/owner/name?branch=main`.
If the workspace folder has a clone of the repository, the app selects the folder on the branch of the link, else the page of the project.
If it has no clone, **Clone from GitHub** shows with only this repository and its options. Click **Clone** to clone it to `<workspace>/<repository name>`.
If GitHub Desktop is installed too, macOS sends the link to one of the two apps. To select the app, open **Settings** and set **Open with GitHub Desktop opens** in **Links from GitHub** to **Code Grail**. The list shows each app that can open the links, so you can select GitHub Desktop again.

## Fetch and update branches

The app fetches each project when it starts, when it becomes active, when you click **Refresh** on **Home** or **Fetch** in **Overview**, and every 5 minutes.
The fetch uses the sign-in of the GitHub CLI, so run `gh auth login` one time.

The sidebar shows the distance of each branch to its upstream branch:

- `↓3`: the branch is 3 commits behind.
- `↑1`: the branch has 1 commit that is not pushed.

To update a branch, right-click it and select **Update Branch**.
The app fetches, then moves the branch forward to its upstream branch.
If the branch has its own commits or changes that are in the way, git refuses and the app shows the error.

To update the branches without a click, turn on **Update branches after each fetch** in the settings.
After each fetch, the app then moves each branch forward that is behind and has no own commits.
If changes are in the way, the app tries again after the next fetch.

**Update Automatically** in the **Overview** of a folder is on by default. To stop the updates of one branch, clear it.
After each fetch, the app then moves the branch forward when no file of the folder is changed and the branch has no own commits.

## Start

1. Start Code Grail.
2. Select the workspace folder.
3. Select the main checkout of a project or a worktree.

The first start takes some minutes.
The app installs the default Linux kernel of the `container` tool, builds the container image, and the container downloads the VS Code server once.
If the `container` tool is not installed, the editor area shows a link to its download page.

While an editor starts, the editor area shows all steps of the start, the time since the start and the last line of output.
A small Ghostty terminal under the steps shows the output of the commands and of the container while they run.
Click **Make Log Large** to show the log in the full editor area. Click **Make Log Small** to show the steps again.
Click **Copy Log** to copy it, for example for a bug report.
If a start fails, the log stays open. If the container stopped, the log shows its output and its boot log.

## Claude

**Claude** at the bottom of the sidebar, below **Terminal** and above **Settings**, runs Claude Code on your Mac in the workspace folder. The switch at the top of the window selects how it shows:

- **Chat**: type a question and press Return. Claude Code answers in the same chat, and remembers the questions before. In the chat, Claude Code can read the files of the workspace and the logs of the app, but it cannot change files or run commands. Each chat is a tab with the first question as its name. **+** after the last tab starts a new chat. Claude does not know the questions of the other tabs.
- **Terminal**: Claude Code runs in the tab **Claude · Mac** of the workspace terminal, with all its tools. It asks before it changes something.

The app keeps the switch after a restart. Claude Code must be installed on the Mac. The page **Before You Start** can install it.

## Ask Claude for help

If something does not work, click **Ask Claude…** on the failed start, or in an error message.
**Claude** opens with the problem and the path of the log: in **Chat** in a new tab, in **Terminal** in a new tab.
To ask without an error, select **Help > Ask Claude…**.

## The terminal of the workspace

**Terminal** at the bottom of the sidebar, above **Claude** and **Settings** (⌘,), opens shells on the Mac in the workspace folder. It has tabs and splits like the terminal of a folder. **Install with Homebrew** for Tart runs in a new tab of it, and **Claude** in **Terminal** too. The tab types the command into the shell on the Mac of the **Terminal** setting, fish if it is installed, so the shell stays when the command ends, and ↑ gives the command again.

## VS Code and the terminal

At the top of the window, switch between **Overview**, **VS Code** and **Terminal**.
VS Code and the terminal run in the container of the selected project or worktree.

- The terminal is a Ghostty terminal. It uses your Ghostty settings from `~/.config/ghostty/config`, for example the font and the theme. If **Terminal colors** is **Same as the app**, the colors of the app **Theme** replace the colors of your settings.
- The terminal runs `fish` as the user `dev` in the folder of the worktree. `claude`, `git-lfs`, `vim`, `vi` and `wget` are installed.
- The prompt shows the name of the current folder and `@container`, for example `project1-main@container> `.
- `ls` runs as `ls -1hF`: one entry per line, sizes like `4.0K`, and `/` after folders. `command ls` runs the plain `ls`.
- When Claude Code in VS Code of a container or VM waits for you or is done with a task, the folder in the sidebar shows a bell, and **VS Code** at the top of the window shows a dot. They go away when you look at VS Code of the folder. Hooks in the managed settings of Claude Code tell the app: `/etc/claude-code/managed-settings.json` in the container, and `/Library/Application Support/ClaudeCode/managed-settings.json` in the VM. Your own Claude settings stay as they are. Folders on the Mac show no bell for VS Code.
- When a program in a terminal that you do not look at asks for you, its tab and its folder in the sidebar show a bell. For example, Claude Code asks a question, waits for a permission or is ready. The bell goes away when you click into the terminal. The terminal reacts to the notifications and the bell of the program. The container and the VM tell Claude Code that the terminal is Ghostty, like on the Mac, so that it sends its notifications.
- **Terminal tabs on the left** in the settings, or **Tabs on the Left** in the `…` menu of the tabs, shows the tabs in a column on the left. The buttons for new terminals are at the bottom of the column.
- The bar at the bottom of the terminal shows the commands that you ran most in this folder, like **Commands** in **Overview**. A click runs the command in the shell with the keyboard, or in a new tab. In a shell on the Mac, a click only types the command: press Return to run it. A program in the container can make up a command, so it cannot run on the Mac with one click.
- The app counts each command that succeeds in fish (in the container and on the Mac), in zsh (in a VM and on the Mac) and in bash (on the Mac). A command that you stop with Ctrl-C counts too, like `npm start`, because a server ends only so. A command in a subfolder gets its own button, like **ui: npm start** and **server: npm start**. A click goes to the subfolder first, from any folder of the shell. Commands outside the folder do not count. It skips commands like `cd`, `ls` and `git status`. For zsh and bash on the Mac, the app sets start files in `~/Library/Application Support/CodeGrail/shell`. They read the start files of the user first. Bash then starts as a shell that reads the start files of a login shell, not as a login shell. If bash does not put a command into its history, like a repeat with `HISTCONTROL=ignoredups`, the app does not count it. The counts are in `~/Library/Application Support/CodeGrail/commands.json`.
- The terminal stays open when you switch to VS Code or to another worktree.
- The terminal has tabs. Two buttons at the top right open a new tab: the box with a plus opens **fish · Container**, the laptop with a plus opens a shell on the Mac.
  The Mac button opens the default terminal if it is on the Mac, else the first shell. If fish is on the Mac, it comes first.
- **+** after the last tab opens a new tab with the default terminal, like in a browser. In a VM or on the Mac, a container terminal opens there.
- ⌘T (**File > New Container Terminal**) opens a new tab in the container. ⇧⌘T (**File > New Mac Terminal**) opens a new tab on the Mac, like the laptop button.
- **Default Terminal** in the `…` menu, or **Terminal** in the settings, selects the shell of the first tab of a worktree. The default is **fish · Container**.
- The `…` menu also opens the other shells on the Mac, like **zsh · Mac**.
- Click the split button or press ⌘D (**File > Split Terminal Right**) to open one more shell of the same kind to the right of the shell with the keyboard.
  Hold Shift on the split button, or press ⇧⌘D (**File > Split Terminal Down**), to open it below.
  **Split Right** and **Split Down** in the `…` menu split with an other shell. The shells of a split tab start with the same size. Drag a divider to change the sizes.
  In a split tab, each shell has a bar with its name and a close button.
- ⌘W in a terminal closes it: in a split tab only the shell with the keyboard, else the tab. Outside the terminal, ⌘W closes the window.
- In a Mac terminal, git ignores the hooks and the file monitor of the project, like the other git commands of the app.
  The container can write the `.git` folder, so its hooks must not run on the Mac.
- If a shell ends, it closes. A tab closes with its last shell. If no tab is open, the page shows **New Container Terminal** (or **New VM Terminal**), **New Mac Terminal** and the **Commands** of the folder. Click one to open a terminal.
- If the container stops, its shells close. The shells on the Mac stay open.
- The first time you select a project, a bar at the top asks if the app opens projects in VS Code or in the terminal. You can change this in the settings.

### Run a folder without a container

The **Sandbox** card in the **Overview** of a folder selects where VS Code and the terminal of the folder run: **Container**, **macOS VM** or **Mac**. **New Worktree** has the same options for the new worktree. Each option shows how secure it is and its system. **Show More** below the options shows the disk, memory, overhead and start time of each option, and what it protects. A container is the most secure: it sees only its folder, its firewall limits the hosts, and the tools that a project installs, like Python packages, Node runtimes or Java compilers, stay in it. On the **Mac**, agents can read, change and delete all your files.
**Start the container when you select a folder** at the top right of the card sets if the containers of the project start when you select a folder or when the app starts. It is on by default. For a VM, the switch is **Start the VM when you select a folder** and off by default, because a VM needs more memory and time. If it is off, a folder whose container or VM does not run shows **Overview**, which has **Start**. If you select **VS Code** or **Terminal**, they also show **Start**. **Terminal** with an open shell on the Mac shows the shell. While the container, the VM or VS Code on the Mac starts, and after a failed start, a folder also shows **Overview**. When the start ends, the app does not change the view that you look at. A message at the bottom says that the container is ready, and **Open VS Code** (or **Open Terminal**) there opens the view of the setting **Open projects in**. The message goes away after 8 seconds. A folder that already runs when you select it shows the view of the setting at once.
**Memory** in the **Container** or **VM** card, under the graph of the memory, sets the memory of each container and VM of the project. A project without its own value gets **Memory** of **Settings**. A container or VM gets the new value when it starts again.
Below the options, **Container Settings** or **VM Settings** shows the values, like the Linux system, the tools, the network and the ports. Click **Edit** to change them, and **Done** to show only the values again.

**Linux** in **Container Settings** selects the Linux system of the containers of the project: Debian 12 (the default), Debian 13, Ubuntu 24.04 LTS or Ubuntu 26.04 LTS. All of them have the same tools, like Node.js, git and Claude Code. The first start with a system builds its image, which takes some minutes. A change starts the containers of the project that run again. Your folders and the state of VS Code stay.

**Tools** in **Container Settings** selects the versions of Node.js, pnpm, Python, Java, Maven, Gradle and Make in the containers of the project. The app installs them in the image, so they are there when the container starts, also with the firewall. The first start with new versions builds an image, which takes about a minute. **Automatic**, the default, reads the version from the files of the folder:

- **Node.js**: `.nvmrc`, `.node-version`, or `volta` or `engines` in `package.json`. Without them, the containers have Node.js 22. The app also uses it when 22 is in the range of `engines`, like `>=18`.
- **pnpm**: `packageManager` in `package.json`. Without it, a `pnpm-lock.yaml` gives the version that fits the file, like pnpm 10.
- **Python**: `.python-version`, or `requires-python` in `pyproject.toml`. Without them, it is the Python of the Linux system.
- **Java**: `.java-version`, `.sdkmanrc`, `pom.xml` or `build.gradle`. The app installs Eclipse Temurin in the newest update of the major version. If `pom.xml` or `build.gradle` names no version, it is Java 21.
- **Maven** and **Gradle**: for a `pom.xml` without `mvnw` or a `build.gradle` without `gradlew`. It is Maven 3 and Gradle 9, or Gradle 8 with a Java before 17.
- **Make**: for a `Makefile`. It is `make` with a C and C++ compiler, `flex`, `bison`, `bc` and the files to build with OpenSSL and libelf, from the packages of the Linux system. The Linux kernel needs them. It needs about 0.3 GB.

Node.js 22 is in each container, also without a `package.json`, because the app and Claude Code need it.

The app reads the files when a container starts. To use a new version in a file, stop the container and start it again. If an image cannot install a version, the start fails, and the log shows the reason. Select another version then. A group has no version files of its own, so select its versions.

**Default Sandbox for New Worktrees** on the page of a project selects where the worktrees run that you add later. The folders that the project has now stay where they are. In the **Overview** of a folder, the tag **Default** marks the default of the project.
The **Overview** of a folder on the Mac then shows a warning in place of the graphs, and has no **Network** card.
An editor that runs or is selected starts again the other way.

- VS Code runs with `code serve-web` of the VS Code app on the Mac, in the window like before. One server serves all folders without a container.
  The app keeps its data in `~/Library/Application Support/CodeGrail/local-editor`. Its extensions and settings are not the ones of the containers.
- VS Code asks if you trust the folder, because no sandbox protects the Mac.
- When the app quits, or the last folder without a container stops, the app ends VS Code on the Mac with all its processes. When the app starts, it also ends the processes that a crash left.
- The terminal opens shells on the Mac in place of **fish · Container**. The terminal has no button and no menu item for a container terminal, and **New Container Terminal** (⌘T) is off.
- Without a container or a VM, the firewall, the network log, the forwarded ports and the usage graphs do not apply.

> **Warning:** Without a container, VS Code, its extensions, Claude Code and the scripts of the project run as your user on the Mac. They can read and change all your files and reach any host.

### Run a folder in a macOS VM

Select **macOS VM** in the **Sandbox** card in the **Overview** of a folder, in **New Worktree** or as the default on the page of a project to use macOS VMs of [Tart](https://github.com/openai/tart), for example for Xcode builds.

- Each folder gets its own VM, with the name `cg-` and the name of the folder. The first start downloads the image of the project, and each new VM is a copy of it.
- Select the image in **macOS** of **VM Settings**, after a click on **Edit**: macOS 27 Golden Gate or macOS 26 Tahoe, each with Homebrew (some 34 or 27 GB) or with Xcode (some 70 GB). The default is macOS 27 Golden Gate with Homebrew. Select the edition with Xcode for builds of apps for Apple devices. The images without Homebrew are missing, because they have no guest agent of Tart, and the app needs it.
- A new image deletes the VMs of the project after you approve it, with the tools that you installed in them. Your folders stay. The VMs that ran start again from the new image.
- The VM gets the CPUs of the container settings and the memory of the project.
- The VM sees the folder at the same path as on the Mac. A worktree also sees the `.git` folder of its project. It sees no other files of the Mac.
- VS Code runs in the VM with `code serve-web`. The first start downloads the VS Code CLI into the VM.
- The terminal opens **zsh · VM** as the user `admin` in place of **fish · Container**. ⌘T opens it.
- **Firewall** in **VM Settings** is on by default. The VM then gets the host-only network of Tart (`--net-host`): it reaches only your Mac. A proxy in the app lets it reach only the hosts of **Network Access** of the project, like a container. The VM uses the proxy for the system and in its shells. The proxy runs on the Mac, so the agent in the VM cannot turn it off, also with sudo. A tool that does not use the proxy cannot reach the internet. The log of the editor shows the hosts that the firewall blocks. Add them in **Network Access…** if the project needs them.
- Turn off the firewall to let the VM reach any host and your local network. A VM that runs starts again, because Tart sets the network at the boot.
- The VM connects to the proxy in the app, so the firewall of your Mac must let incoming connections reach Code Grail. If it blocks them, for example with **Block all incoming connections**, the VM does not start, and the app shows **Allow in the Terminal**, **Firewall Settings**, **Turn Off the VM Firewall** and **Try Again**. **Allow in the Terminal** types `sudo socketfilterfw --setblockall off --add … --unblockapp …` for the app into the terminal of the workspace and asks for your password. A new build of the app can need this again.
- The VM has no git token and no Claude Code. Install the tools that you need in the terminal of the VM. They stay in the VM.
- When the editor stops, the app stops the VM. When the app quits, it stops all its VMs.
- macOS runs at most 2 macOS VMs at the same time.
- To delete a VM and its data, run `tart delete <name>` in a Mac terminal.

## Open folders of different projects together

A group opens folders of different projects in one container, one VS Code window and one terminal. For example, Claude Code can then search an architecture project and the projects of its services together.

1. Click **Add** › **New Group…** at the top of the sidebar.
2. Type a name.
3. Select a folder or more of each project: the main checkout or a worktree.
4. Click **Create**.

The group shows under **Groups** at the end of the sidebar. Its folder is in `~/Library/Application Support/CodeGrail/groups` and has a link to each folder. A group has no **Git** and no **GitHub**: commit the changes in the folder of each project. The **Overview** of the group shows its folders. A click on a folder shows it. A group runs in a container, in a VM or on the Mac, like a folder. **Network Access…** in its **Sandbox** card sets the network rules of the group. To change the name or the folders of a group, click the pencil next to its name or **Edit** in **Folders** in its **Overview**, or right-click it and select **Edit Group…**. The group keeps its folder and its settings. If the editor of the group runs, it starts again with the new folders. To delete a group, right-click it and select **Delete Group…**. The app moves the folder of the group to the Trash. The folders of the projects stay.

## Open servers of the container on the Mac

The Mac can reach servers in the container, for example a web app on port 3000. The app finds them itself.

1. Start the server in the container, for example `npm run dev`.
2. Within some seconds, the app forwards its port to the same port on the Mac.
3. Click **Ports** in the toolbar and select the port, or click its link next to **Port Forwarding** in the **Sandbox** card in **Overview**. The browser opens `http://localhost:<port>`.

A relay in the container finds the servers of the user `dev` each second. VS Code and its extensions stay out.
The server can listen only on `localhost`: the relay makes it reachable on the address of the container.
When the server stops, the app stops the forward and the port on the Mac is free again.
**Ports** in the toolbar shows only when a server runs, and lists only ports with a server. A port that you added stays forwarded without a server. **Port Forwarding** then shows **No server** in place of the link.
If another program on the Mac uses the port, the app selects a free port. When the port is free again, the app moves the forward back to it. The **Ports** menu shows the port on the Mac.
A click on a link to a port that is not forwarded shows a bar with **Forward Port**. It adds the port to **Port Forwarding** of this container and opens the link.

The **Sandbox** card of a folder shows each port of the container and its port on the Mac, like `3000 → localhost:4000`. To change the ports, click **Edit** in the card, then **Network Access…**. **Port Forwarding** there is a table. Each row shows a port of the container and its port on the Mac. When a server runs, a click on the port on the Mac opens it in the browser. To forward a port also before a server listens on it, type the port of the container in the last row, and click **Add**. To use another port on the Mac, for example 4000 for port 3000 of the container, type it in the second field. The change applies without a restart, and only to this container. A row that you added has a trash button.

The ports in `forwardPorts` of `.devcontainer/devcontainer.json` stay forwarded too. Entries of other containers, such as `db:5432`, stay out.

A click on a link in a terminal opens it in the browser on the Mac. In a container terminal, a link to a server of the container, like `http://localhost:3000/`, opens with its port on the Mac. If no server listens on the port, a bar at the top tells you. The terminal opens only `http` and `https` links.

When a program in the container opens a page with `xdg-open`, like `vite --open`, the browser on the Mac opens it with the port on the Mac. A link in VS Code, and a page that a program in the terminal of VS Code opens, also get the port on the Mac: with the mapping 3000 to 4711, `http://localhost:3000` opens as `http://localhost:4711`.
The app opens only pages of servers in the container, like `http://localhost:3000`. It does not open other addresses, because a program in the container sends them.

## Open Quickly

Press ⌘G, or select **View > Open Quickly…**, to find a project, a folder or a file of all projects. The search shows in the middle of the window. The list starts with **Home**, **Terminal** and **Settings**: select one to go to that page.
Or type in **Search** at the right of the toolbar: the results show below the field. ↑ and ↓ select, ↩ opens. ↩ without a selection opens the first result.
Type parts of the name. Each word must match, in the name or in the folders of the file. ↑ and ↓ select, ↩ or a click opens, and Esc closes.
A project shows its page, and a folder shows its last view. A file opens in VS Code of its folder. If VS Code of the folder already runs, in a container or on the Mac, the file opens in it like `code file` in its terminal. Else VS Code loads with the file.
The list shows the projects and folders at once. When you start to type, git reads the files of all folders: the files of git and the new files that git does not ignore, up to 20,000 for each folder. Each key starts a new search and stops the one before.
Type `>` first to find an action, like **Show Home**, **Show Git**, **Refresh Projects**, **Clone from GitHub…**, **Check Out Branch…** or **Check Out Pull Request…**. The list shows only the actions that the selection can do.
⌘G stays with the app, also in VS Code and in the terminal.

## See the overview of a worktree

Switch to **Overview** at the top of the window, or press ⌘1. ⌘2 shows **VS Code**, ⌘3 the **Terminal**, ⌘4 **Git** and ⌘5 **GitHub**. The names at the top of the window show these shortcuts. **Views** in **Settings** changes the order. On the page of a project, ⌘1 shows **Overview** and ⌘2 **Git**: the number is the place of the name at the top of the window.

A folder in a macOS VM also has **VM** after **VS Code** (⌘3). The views after it move one number up. **Open Screen** in **VM** shows the desktop of the VM in Screen Sharing. The user and the password are `admin`.
The header is at the top. Below it, cards show the git history and the changed files, and then the container and the network.

The git history, the changed files and the button of the main branch show the state of the last time at once, also after a restart. The app reads the new state when you open **Overview**. The button works when the new state is there.

- The header shows the name, the branch and the folder. The arrow next to the folder shows it in the Finder.
- A row under the name has buttons in one style: an icon, a title and a line under it. **Fetch** fetches the project and counts the commits again. Its line shows the time of the last fetch, for example "Last fetched 3 min. ago", also of a fetch in the terminal. Next to it are **Push** and the button of the main branch.
- **Update Automatically** is at the top right. After each fetch, it moves the branch to the newest commits of the remote when no file is changed and the branch has no own commits. It is on by default.
- **Push** shows when the branch has commits that its upstream branch does not have, with a line like **3 commits not pushed** and a badge with the count. It pushes them with git on the Mac, without the hooks of the project. A branch without an upstream branch shows **The branch is not on the remote**: the push makes the branch of the same name on `origin`. **Git** shows the same button under the title **History**.
- **Git history** shows the last 5 commits on a time line, with their branches and tags. **Show All** switches to **Git**.
- **Commands** shows the 5 commands that you ran most in the terminal of this folder, for example `npm install` or `mvn clean install`. Click one to run it in the terminal of the folder, or press ⌥⌘1 to ⌥⌘5 for the button at that place (**File > Run …**). Each button shows its shortcut. Each button shows how often the command ran, like `npm start ×12`. The command that ran most comes first. In a shell on the Mac, a click only types it.
  After them, **Commands** shows the commands of the project files, in the folder and in its direct subfolders:
  - `package.json`: `npm install`, `npm start`, `npm run dev`, `npm run test`, then the other scripts. With `packageManager` or a lock file of pnpm, Yarn or Bun, the commands use that tool. If a folder runs on the Mac and the Mac does not have the tool, the commands start with `npx`, like `npx pnpm install`. The `npx` of Node.js asks before it downloads the tool.
  - Python: the install into `.venv`, or with uv or Poetry, the start of `main.py`, `app.py` or `manage.py`, and the tests.
  - Maven and Gradle: install or build, run and test, with `mvnw` or `gradlew` if the project has it. The containers have no uv, Poetry or Bun of their own. **Tools** reads only the files at the root of the folder, so for a Maven, Gradle or Make project in a subfolder, select its tools there.
  - `Makefile`: `make`, then `make run`, `make start`, `make dev` and `make test` if the file has these targets, then the other targets. If the project has a `Kconfig` file but no `.config` yet, like the Linux kernel, `make defconfig` shows in place of `make`: it makes `.config` with the standard options. The app does not run `make` to find them, so targets from variables, patterns and included files do not show. Files that the makefile builds show only if `.PHONY` names them.
  - Xcode: build and test of the shared schemes, for a folder in a VM or on the Mac.

  With more than 10 of these commands, only the main ones are buttons. **More** at the right then shows all: the main commands of each tool on top, and the others in **Other Commands**. The bar at the bottom of the terminal has the same buttons and **More**. The card starts a new row when the buttons do not fit. The bar keeps one row that scrolls.
- **Changed files** lists the files that are not committed, with their folder and their status, for example **Modified** or **Untracked**. It shows the first 8 files. **Review** switches to **Git**, where you can see the diffs and commit.
- **Container** shows the status of the container and its name. **Stop** stops the container and the programs in it, also while it starts. **Start** starts it again, and VS Code opens the same files. **Delete…** also deletes the data of the container: the open files, the layout and the terminal history of VS Code. Your folder stays, and the next **Start** makes a new container. Graphs show the CPU use and the memory use of the last minutes. When the programs use 90% or more of the memory, **Add 2 GB and Restart** gives each container and VM of the project 2 GB more and starts this one again. **Memory** under the graph sets the memory of each container and VM of the project, from the next start. **Today** shows the data that the container received and sent today. The app keeps this number in `~/Library/Application Support/CodeGrail/usage.json`, so it stays when the app or the container starts again. **Disk** shows the size of the container while it runs: its Linux system with the installed programs, and the data of VS Code. Your folder is not in it.
- **VM** shows the same for a macOS VM. **Delete…** deletes the VM with its disk, so the tools and files that are only in the VM are gone. The app reads the numbers in the VM through the guest agent of Tart. **Disk** shows the space that the disk of the VM uses on the Mac, and the size of the disk.
- **Network** shows the last 3 connections of the container and, in red, how many connections the firewall blocked. **Show All** switches to **Network**.

The button of the main branch in the header compares the branch with the default branch of `origin`, for example `origin/main`. Its line shows how many commits the branch is ahead and behind, for example "1 ahead, 3 behind". The arrow at its right opens a menu with all actions.
The app fetches first. Then:

- If the branch has no own commits, **Update to origin/main** moves it forward.
- If the branch has own commits, the button rebases on the main branch or merges it. The menu has both, and **Default** selects what the button does. The default is rebase.
- **Reset to origin/main…** in the menu does a hard reset. It works when the branch or its files are not the same as the main branch. It asks first and lists the first 3 changed files. Then it moves the branch to the main branch and removes the changes, also new files. Own commits leave the branch. Pushed commits stay on the remote. **Reset** keeps the files that git ignores. **Reset and Delete Ignored Files** deletes them too, like `git clean -dxf`: for example `.env`, `node_modules` and build output.

A button that cannot run is dimmed. Hold the pointer over it to see why, for example "Commit the changes first, or reset them."
If a rebase or a merge stops on a conflict, the app undoes it and shows the error. Then rebase or merge in the terminal.

## See the git history

The history is in **Overview**, next to **Changed files**.
It shows the last 5 commits of the branch on a time line, with their branches and tags.
Git runs on the Mac, so the history shows also while the editor starts.

Click **Git** at the top of the window, **Show All** above the history, or **View > Show Git** (⌘4, or ⌘2 on the page of a project), to see the last 200 commits.
When files have changes that are not committed, **Git** shows their number, for example **Git (3)**. When the branch has commits that are not pushed, **Git** also shows their number, for example **Git (3) 1↑**. The numbers are orange.
**History** shows the commits on a time line. Type in **Filter messages** to show only the commits whose message has the text, or whose commit ID starts with it. While **Git** shows, ⌘F moves the keyboard focus to **Filter messages**. If the sidebar has the keyboard focus, ⌘F goes to **Filter** in the sidebar. Select a commit. When you scroll it out of view, a copy of it stays at the top or bottom of the list. Click the copy to scroll back to it.
Use the keyboard like in a Finder column view. Click a commit or a file first, then ↑ and ↓ select the commit or file above or below, → moves from **History** to **Changed files**, and ← moves back. → in **Changed files** moves into the diff: the arrow keys then scroll the diff up, down and to the side, and Esc moves back to **Changed files**. ↑ on the newest commit selects **Uncommitted changes**. The list with the keyboard focus shows its selection in color, the other list in gray. Click the short commit ID above the diff to copy the full ID.
Drag the line between **History**, **Changed files** and the diff to change their size. The app keeps the sizes.

Above the changed files, the selected commit shows its whole message: the subject, and up to 3 lines of the rest. Scroll to read more lines, or click the arrows next to them to show up to 20 lines. Click them again to show 3 lines.
**Uncommitted changes** stays above **History** as you scroll. It shows the number of files you have not committed, and the lines they add and remove. All lines of a new text file count as added.
Select a file in **Changed files**, to the right of **History**. Hold the pointer over its status icon to see what changed.
The diff opens in the third column. In a narrow window it appears below both lists.
You can also click a commit or a changed file in **Overview** to open its diff in **Git**.
**Unified** shows the old and new lines in one column. **Split** shows the old lines on the left and the new lines on the right.
The gear menu next to them has two options:

- **Wrap Lines**: long lines wrap. Turn it off to scroll long lines to the side. In **Split**, each side has its own scroll bars, and both sides scroll together.
- **Show Whitespace Changes**: turn it off to hide lines that changed only in spaces or tabs.

The app keeps your choices.

## See what uses the disk space

Click **Folder Sizes** in the **Overview** of a folder, for example to see how large `node_modules` is.
Or click the name of a project in **Disk Space**, on the page of the project or on **Home**. If the project has worktrees, **Folder** at the top right selects the main checkout or a worktree. This starts no container.
The list at the left shows the files and folders, the largest first. In the map, each of them is a rectangle, and its area shows its space on disk. Turn on **Show Subfolders** at the top right to also see all files and folders in the folders. The app keeps this setting. The six largest items have the same color in the list and in the map. The other items are gray.
Hold the pointer over the map to see the path and the size of a file or folder. Click a folder in the list or in the map to show its content. The path above the list goes back to a folder above.
The app measures the files each time you open **Folder Sizes**. The data of the container is not in it: see **Disk Space** on the page of the project.
To return to the page before, click **Back** at the top left or press ⌘[.

## See the GitHub page

Click **GitHub** at the top of the window, after **Git**, or select **View > Show GitHub** (⌘5).
The app shows the GitHub page of the worktree in the window:

- the pull request of the branch, also when it is merged or closed,
- for a branch `pr-<number>`, that pull request,
- else the page of the branch. The main branch always shows its branch page.

Sign in to GitHub in the page once. The app keeps the sign-in.
**Open in Browser** opens the current page in the default browser of the Mac.
If `origin` is not on GitHub, the tab shows **No GitHub Page**.

## Commit changes

If the worktree has changes that are not committed, click anywhere on **Uncommitted changes** above **History** in **Git**.
The form stays when you select a commit, so you keep the message that you typed.
Select a file to see its diff.
Type a message and click **Commit 13 Files** (⌘↩). The app stages all changes and new files, and commits them.

Under the title **History**, above the last commit, **Git** has **Fetch**. When the main branch has new commits, the card that updates the branch is next to it, for example **Update** with "3 behind origin/main". In a very narrow column, it is below **Fetch**. **Push** shows under them when the branch has commits to push. **Overview** always shows the button of the main branch, with **Reset** in its menu.
To push the branch after each commit, select **Push** next to the button. The button becomes **Commit and Push 13 Files**. The app keeps this setting for all folders. A folder without a branch does not show **Push**.
To take back all changes, click the trash button in the title of **Uncommitted changes** or of **Changed files**. **Discard All Changes…** asks first, then puts all files back to the last commit and deletes the new files that git does not know. The files that git ignores stay.
Right-click a file in **Changed files** to take back its changes. **Discard Changes…** asks first, then puts the file back to the last commit. A new file that git does not know is deleted and does not go to the Trash. For a new file, **Add to .gitignore** adds a line for the file to `.gitignore` in the worktree, and **Add All Files Named …** adds a line for the files with its name in all folders.
If the new files include common files that most projects do not commit, like `.DS_Store`, `node_modules/`, `target/` or `dist/`, a bar above **Changed files** shows a button for each. A click adds the line to `.gitignore`.
For a long message, click the arrows next to **Write with Claude**. The message field becomes large. Click the arrows again to make it small.
The commit has the same name and email as the commits in the container.
Git runs on the Mac without the git hooks of the project.

Click **Write with Claude** to get a message from Claude Code on the Mac.
Claude gets the diff and the names of the new files, but no tools.
It must be signed in on the Mac.
**Write with Claude, Commit and Push** (⇧⌘↩) does all steps with one click: Claude writes the message, then the app commits all changes and pushes the branch, without a question. If **Push** is off, the button is **Write with Claude and Commit**. It works only when the message field is empty. If the commit fails, the message stays in the field.

## See the network connections of a container

Click **Show All** under the network connections in **Overview**, or select **View > Show Network** (⇧⌘N). To return to the view before, click **Back** at the top left or press ⌘[.
The list shows each address and port that the container connects to, and if the firewall allowed or blocked it.
The **Time** column shows when the container last connected, for example "5 minutes ago". The newest connections are at the top.
Each address shows the host name that the container looked up. A small DNS cache in the container logs these names.
**About** tells what a known host is, and if the container needs it.
An address shows without a name if the container connected without a DNS lookup.
For such an address, **About** shows the company that owns the network, for example Microsoft.
The app asks the public address registry at `rdap.org` for it, and sends only the address.
**Allow** adds a blocked host to **Network Access** of the project. For an address without a host name, it adds the address.
**Block** removes a host of that list. The built-in hosts have no button.
You can also right-click a connection and select **Allow** or **Block**.
Blocked connections show a red **Blocked** icon in the first column.
The firewall uses the changed hosts when the editor starts again. Click **Restart Editor** above the list.
The container looks up the addresses of the allowed hosts at its start and uses them until the next start. If an allowed host does not answer any more, click **Restart Editor**.
The list does not show the content of the connections, because HTTPS encrypts it.
The firewall writes this log, so the list is empty when the firewall is off.
The container can write the same lines, so use the list to see what happens, not as proof.

## Sign in to Claude Code with your Claude plan

You sign in one time. All containers share the sign-in.

1. Open an editor.
2. Open a terminal in the editor and run `claude`.
3. Enter `/login` and select the Claude account login.
4. Open the link. It opens in your default browser.
5. Sign in, copy the code and paste it in the terminal.

The Claude Code extension then uses the same sign-in.
If the extension asks you to sign in again, reload the editor window.

## Editor settings and extensions

All editors share the VS Code settings, keybindings, turned-off extensions and layout.
The editor keeps them in the storage of the web view. They stay when you restart an editor or the app.
Installed extensions are shared by all containers.

The app opens all editors through one address: `http://127.0.0.1:47800/<container name>/`.
If another program uses port 47800, the editors do not start. Stop that program, or quit the second copy of the app.

## Updates of VS Code and the extensions

Each editor downloads new versions of the VS Code server and updates the extensions by itself.
A running editor uses them after a reload.
The app reloads an editor that was hidden for 15 minutes, one time until you select it again.
**Warning:** The reload also starts a Claude Code session in the VS Code panel again. Sessions in the terminal of the app keep running.
To get a new Claude Code version in the containers, click **Rebuild Image** in the settings.

## Your Claude Code settings, skills and plugins

Each container gets the Claude Code setup of your Mac when it starts:

- `~/.claude/settings.json`: the container copies it. Changes in the container stay until the next start.
- `~/.claude/skills` and `~/.claude/plugins`: the container mounts them read-only.

Install and update plugins on the Mac, then restart the editor.
If a plugin needs a host that the firewall blocks, add the host in **Network Access** of the project.

## Install the Claude Code extension

The extensions folder is shared by all containers.
Install the Claude Code extension one time from the Extensions view of any editor.

## What a container can do

| Item | Setting |
| --- | --- |
| Files | The worktree, and the `.git` folder of its project. A main checkout mounts only its own folder. |
| Claude Code setup | Read-only: `~/.claude/skills` and `~/.claude/plugins`. A copy of `~/.claude/settings.json`, with its `env` values. |
| Network | With the firewall on, only the hosts in `allowed-hosts.txt`, the hosts from **Network Access** of the project, and `github.com` when you are signed in with the GitHub CLI. |
| User | The editor and Claude Code run as the user `dev`, with no Linux capabilities. |
| Root file system | Read-only when this setting is on. |
| Resources | CPUs from the settings, memory of the project. |
| Forwarded ports | Only on `127.0.0.1` of the Mac. The firewall of the container lets in connections from the Mac only, not from other containers. Ports from 1024 up. |
| Editor port | Only on `127.0.0.1`. The app connects through port 47800, with a random token for each app start. |
| Workspace trust | Off. The container is the sandbox, so the editor has no restricted mode. |
| Git push | Over HTTPS to `github.com`, with the token of the GitHub CLI sign-in. The container has no SSH keys. |

Shared between all containers: the VS Code server download, the extensions and the Claude Code settings, sign-in and history.
They are in `~/Library/Application Support/CodeGrail/shared` on the Mac, so that several containers can use them at the same time.
A container can change the Claude Code settings of the other containers.

The app runs git on the Mac only to list, add and remove worktrees, to fetch, update, rebase, merge and reset branches, and to commit or discard changes.
For these commands, the app turns off git hooks, because a container can change the hooks in the `.git` folder.

## Push from the containers

Agents and the editor push from the container to `github.com` over HTTPS.
To set this up, run `gh auth login` one time and restart the open editors. The container gets the token of this sign-in.
Pushes to other git hosts do not work from a container.

The container changes SSH remote addresses such as `git@github.com:me/project.git` to HTTPS.
The firewall allows `github.com` when you are signed in.

**Warning:** The agent can read the token. The token of the GitHub CLI sign-in can usually write to all your repositories.
It can push to all branches of all repositories that the token can write to.
Protect important branches on GitHub, for example `main`.

## Settings

Click **Settings** at the bottom of the sidebar, or select **Code Grail > Settings…** (⌘,). The settings show in the main window.

- **Read-only root file system**: turn it off when a tool must write outside the worktree and the home folder.
- **Network Access…** in **Edit** of the **Sandbox** card shows the network rules of the containers and VMs of a project in place of the page, and for a folder with a container its **Port Forwarding**. **Back** (⌘[) returns. Each change saves at once. **Limited** allows the hosts of the list, one host per line. Up to version 0.3 the settings had **Firewall** and **More allowed hosts** for all projects. They do not apply anymore: add such hosts to the list of each project. To turn the firewall off, select **Full**. A host does not include its subdomains. In a VM, `*.example.com` allows all subdomains of `example.com`. The firewall of a container skips these lines, because it allows exact host names only. **Allow package managers** adds the registries of npm, Yarn, pip, Cargo, Go, RubyGems, Maven, Gradle, Swift Package Manager, CocoaPods and Homebrew. It is on for a new project and for a project whose rules you did not change. **Full** turns the firewall off. The rules apply when a container or VM starts again.
- **Forwarded ports** is gone: each container finds its servers, and **Port Forwarding** in **Network Access** of a folder sets its ports. The ports of this setting up to version 0.3 do not apply anymore.
- **Views**: drag **VS Code**, **Terminal**, **Git** and **GitHub** to change their order at the top of the window, or select **Move Up** or **Move Down** in the context menu. The shortcuts follow the order. **Overview** is always first, and **VM** comes after **VS Code**. Turn off the views that you do not use. A view that is off has no place at the top of the window and no shortcut, and the shortcuts of the views after it move one number down. A link in a card, like **Show All** in the history, still opens it.
- **Theme**: **System** (the default, follows macOS), **Light**, **Dark** or **Retro**, for the app, VS Code and the terminal. **Retro** is blue and light blue, like the start screen of an 8-bit home computer. VS Code changes between light and dark at once. **Retro** applies to VS Code when an editor starts again.
- **Accent color**: the color of buttons, links and selected items: **Ocean**, **Grape**, **Forest** or **Graphite**. The default is **Ocean**. **Retro** has its own colors.
- **Terminal colors**: **Dark** (the default) keeps the colors of your Ghostty settings, also when the app is light. **Same as the app** gives the terminal light colors in **Light** and blue colors in **Retro**.
- **Open projects in**: VS Code or the terminal, for a folder that runs when you select it.
- **Assistant in VS Code**: **Claude Code** turns off the chat and the AI features that VS Code has built in, like Copilot. The Claude Code extension stays. **Copilot** keeps them. The default is **Claude Code**. The app writes `chat.disableAIFeatures` to the machine settings of the VS Code server, so it wins over your own VS Code settings.
- **Update branches after each fetch**: moves the branches forward to their upstream branches. Off by default.
- **Start when the app starts**: the app starts the editors of the last used worktrees in the background, so they are ready when you select them. The default is 3. The app remembers the last 4.
- **Stop editors not in use after**: the app stops an editor that you did not select for this time. The default is 30 minutes. If you select the editor again, it starts again with its open files.
- **Rebuild Image**: builds the images that your projects use again, for example for a new Claude Code version.

The container settings apply when an editor starts again.

## Development

You need these items only to build the app. The App Store version does not need them.

- Xcode 16 or later, with the Metal Toolchain: `xcodebuild -downloadComponent MetalToolchain`.
- Zig 0.17, to build the terminal library: `brew install zig`.

To build and run the app:

1. Run `scripts/build-ghostty.sh` one time. It builds libghostty, the terminal of Ghostty, to `Vendor/GhosttyKit`. The first build takes some minutes.
2. Open `CodeGrail.xcodeproj` in Xcode.
3. Select the scheme `CodeGrail` and run it.

The logic is in the Swift package `WorkspaceCore`. The app target only connects it to the views.

Run the tests with coverage:

```
cd WorkspaceCore
swift test --enable-code-coverage
```

After each push to `main`, GitHub runs the tests and builds the app without a signature (`.github/workflows/build.yml`). It keeps the terminal library in a cache until `scripts/build-ghostty.sh` changes.

Up to version 0.3, the app was named Worktree Workspace.
The first start of Code Grail moves its data: `~/Library/Application Support/WorktreeWorkspace` to `CodeGrail`, and the web view storage with the VS Code settings.
The app keeps the container names that start with `ww-`, so that it also stops the containers of the old app.

The app icon is drawn by `scripts/draw-icon.swift`. To change it, edit the script and run `scripts/make-icon.sh`. It writes all sizes to `CodeGrail/Assets.xcassets`.

The container image files are in `WorkspaceCore/Sources/WorkspaceCore/ImageFiles.swift`.
If you change them, increase `ImageFiles.version`. The app then builds a new image.
