Todo

- [x] cmd+f should go to filter in git log view or if left tree is selected
- [x] from repo overview you should be able to go to the git view which shall reuse the view from the branch git view.
- [x] clone from github should not offer you the repos which are already cloned and available locally
- [x] project overview should display how much space the repo and the container takes. offer option to cleanup.
- [ ] decide if a cleanup of the project page also runs `git gc` on its folders. Now it deletes only the container data.
- [x] home view should display space required of repos and container in repos. offer option for cleanup/destroy container
- [x] add option in worktree/branch/project to enable containerization. if disabled everything should run locally without container also vscode.
- [ ] decide if a project needs a switch for all its folders, so that new worktrees start without a container too. Now each folder has its own switch in **Overview**.
- [ ] show files of changed files in git view in label like git (3 files) or something like that
- [ ] show number of changed files in left view of branch view instead of whatever the green dot is.
- [ ] add auto update checkbox in workspace/worktree overview. if checked it will automatically update the branch to the latest version if no files are changed
