Todo

- [x] while checking out a bigger repo, it is not yet visible in the tree. add immediatelly to tree and if selected, show status updates.
- [x] add option to select different linux containers like debian, ubuntu etc.
- [x] can i somehow pre install things like a specific version of node js or java jdk or python or pnpm . can this be extracted from package.json or nvmrc
- [x] add option to extract actions from package.json and offer as part of overview button actions. if there are more then 10 offer a button with arrow down and menu. things like npm install, npm start, npm run dev, npm run test should be on top and always available, others can be found in submenus. offer the same thing also in terminal view. also for other things like python, maven, xcode projects.
- [x] delete the container images that no project uses. each new image version and each set of tools makes one (about 1 GB), and the old ones stay.
- [ ] add maven and gradle to **Tools**, for projects without `mvnw` or `gradlew`. the buttons like `mvn install` do not work in a container without them.
