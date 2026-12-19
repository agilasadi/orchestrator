# Ref templates

Every file in the references folder starts from one of these. Its name says the kind:
`YYYY-MM-DD-<kind>-<topic>.md`, the kind one lowercase word, and it sits in its kind's folder, the kind's plural
(`findings/`, `decisions/`, `topics/`). goals.sh refuses a ref named or placed otherwise.

```text
refs/topics.md, topics-archive.md, releases.md   the three lists topics.sh writes, and nothing else at the top
refs/topics/         each topic's page, the user's: topics.sh writes it whole, nobody edits it
refs/projects/       each project's file
refs/releases/       each GitHub release's file (topics.sh), nothing else
refs/release-plans/  each release plan, the `release` kind
refs/<kind>s/        every other kind: decisions/, findings/, questions/, prs/, specs/, walkthroughs/
refs/older/          files from before kinds, moved there once by refs-folders.sh
```

1. `draft`: text the user pastes to someone: a chat message, a DM, an email, a ticket comment. It goes on the topic's
   page, under Drafts to send (`topics.sh draft add`), never a file of its own: goals.sh refuses it as a ref.
2. `steps`: actions or commands the user runs, each copyable value in its own block. Its shape, too, is written in the
   TODO of the topic's notes, never a file of its own.
3. `prs`: pull requests to open, review or merge.
4. `decision`: calls the user approves in one word, each under the verdict recommended.
5. `spec`: a feature to build: requirements, acceptance, open questions, out of scope.
6. `findings`: a result to read: the measured difference, what it means, the next step.
7. `walkthrough`: trying a feature by hand: per persona the URL, email and password, then the steps.
8. `questions`: questions to answer in the file, each with its owner and an empty answer line.
9. `release`: shipping a release: what ships, the steps in order, what users see after, the checks. It sits in
   `release-plans/`: `releases/` holds only the file topics.sh writes for each GitHub release, GitHub's "What's
   Changed" (a line per PR, its title, author and number linked) and the Full Changelog link on top, the topics it
   shipped below.
10. `topic`: the coordinator's notes on one piece of work over days, in the notes folder beside the logs, never
    here: TODO with who moves next and the steps, each command fenced under its step, then state, traps and done
    notes. topics.sh starts them from this template on `add`, without the placeholders. The topic's page, the one
    file a goal opens unless it has a ref, has no template: topics.sh writes it whole, as what the user does next,
    the last reply, drafts to send, files, product changes, resources and open questions.
11. `project`: the topics of one project, linked. topics.sh writes it whole, on `project add` and every change.

For every kind:

- The title says the call. Items are numbered, one or two lines each. No tables.
- Nothing between the title and the first heading: no summary or description of the list below it. A link the
  reader needs goes on the item it belongs to.
- No promise about effort ("one click each"): say who acts and what they see.
- goals.sh `--ref` refuses a file with text between the title and the first heading, or a numbered item over two
  lines, saying which line to fix; fenced blocks are not counted.
- One fenced block per copyable value (a URL, an email, a password, a command), never two values in one block.
- A link to another file here starts from this file's folder: `../findings/<file>`, never a bare name. goals.sh
  refuses a relative link that leads to no file.
- About 40 lines. Working copies, versions, reviews and evidence go in the work folder and are linked.
- A placeholder or section with nothing to fill is left out.

## A new kind

When no kind fits, improvise the file and name it with a new kind word. goals.sh writes its first use to
`new-kinds.md` in this folder. A second file of that kind is refused until `<kind>.md` is written here, from the
first file. These files are copied from the plugin once and never overwritten: edit them here.
