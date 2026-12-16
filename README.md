# Front Log

A native iPhone, iPad and Mac app for [Backlog.md](https://github.com/MrLesk/Backlog.md) projects that
live in Git repos on GitHub, GitLab or any other Git host.

Backlog.md keeps tasks as markdown files in your repo, which makes it a good fit for working with AI
coding agents. It is driven from a terminal or a local browser, so when you are away from your desk, for
example steering an agent through Claude Code's `/remote-control`, you cannot see or change the backlog.
Front Log fixes that: browse the board, read and edit tasks, and push the changes back to your repo.

> **Status: early development.** You can sign in to GitHub or GitLab, open a repo on any branch, browse
> and search tasks, read task details, edit tasks and push the result, run Clean Up, and see Needs me,
> Blocked and Action items views, and create tasks and drafts and promote drafts. Adding other Git hosts by URL is next. See the
> [roadmap](#roadmap) and the [PRD](docs/prds/front-log-PRD.md).

## What it does

- Sign in to GitHub and GitLab (including self-hosted), or add any Git location by URL.
- List the repos your account can reach and open one, on the branch you choose.
- Show tasks grouped by your project's own statuses, and every field of a task.
- Edit tasks, check off acceptance criteria, comment, create tasks, and push the result as commits.
- Act on many tasks at once, including Clean Up, which archives finished tasks like `backlog cleanup`.
- Combined views across a repo: tasks that need a person, blockers, and open checklist items.
- Adapt to iPhone, iPad, Mac and both screens of iPhone Duo.

Front Log talks to your Git host directly. There is no Front Log server or account.

## Works best when agents push

Front Log reads what is on your Git host. If an agent updates tasks on your computer, they only appear
in the app after they are committed and pushed. Tell your agents to commit and push backlog changes as
they go, for example in your agent instructions file:

> After changing anything under `backlog/`, commit and push the change.

## Requirements

- Xcode 27 or later, for iOS 27, iPadOS 27 and macOS 27
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Optional: the [`backlog` CLI](https://github.com/MrLesk/Backlog.md), used by the conformance tests

## Build and test

```sh
xcodegen generate                                  # creates FrontLog.xcodeproj from project.yml
open FrontLog.xcodeproj                            # or build from the command line:
xcodebuild test -scheme FrontLog -destination 'platform=macOS'

cd Packages/FrontLogCore && swift test             # the core library on its own
```

See [docs/development.md](docs/development.md) for more.

## Project layout

| Path | What it holds |
|---|---|
| `App/` | The SwiftUI app and its tests |
| `Packages/FrontLogCore/` | Reads and writes Backlog.md files; task queries; Clean Up planning |
| `docs/prds/`, `docs/rfcs/` | Product requirements and the RFC |
| `docs/backlog-format.md` | The file format as the CLI writes it |
| `backlog/` | This project's own Backlog.md tasks |

## Roadmap

The v1.0 milestone is tracked in `backlog/` (view it with `backlog task list`). In short: sign-in and
repo browsing, task browsing and editing, bulk actions and Clean Up, combined views, creating tasks, and
support for any Git host. Opening a local working copy on the Mac comes next.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
