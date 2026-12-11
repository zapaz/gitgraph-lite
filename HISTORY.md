# Release history

[← GitGraph Lite](README.md) · [Download latest](https://github.com/zapaz/gitgraph-lite/releases/latest) · [User & developer guide](docs/guide.md)

All published application versions are available from the linked GitHub releases. Downloads target Apple Silicon and macOS 13 or later. Each release provides an app ZIP and SHA-256 checksums; the MIT license is bundled in the application.

## Recent milestones

- **0.18** — **Open URL** (SSH or HTTPS): a remote repository opens without a local clone, its actions (tag, branch, rename, delete, merge, cherry-pick) changing the remote directly, or with **Clone locally** into `~/DEV`. Minimal **File** menu, origin URL in the header, folder or URL in the window title.
- **0.16** — Unified diff by default with description, files and diff on one row; side by side puts the diff below. Redesigned file tree with guides, icons and status letters.
- **0.15** — **About** popup (ⓘ button and app menu) with the version and the app's principles; every label and tooltip in English.
- **0.14** — **Diff** checkbox to hide or show the commit details and diff; the window's branch and worktree folder (each copyable) move into the header beside a compact search field and **Open repo…**; a small “w” on the computer icon marks a branch with a worktree, whose path appears on hover.
- **0.13** — One branch menu on every part of a branch badge, with a **Delete** submenu (local + origin, local, remote, worktree); **Open Branch** creates the worktree when needed; every delete asks for confirmation; Lite tag menu (Delete Tag, Push, Copy Name) across all remotes.
- **0.12** — Every commit action runs in one popup (input, progress, result or error) with copy buttons; Lite commit menu; merge always creates a merge commit; Abort/Continue on conflicts; light matching badge icons.
- **0.11** — Short menus for commits, branches, tags and worktrees; full/short hash and path copying; targeted origin Push/Pull and tag publication.
- **0.10.7** — Faster loading and filtering, with [reproducible measurements](docs/performance-0.10.7.md).
- **0.10.6** — Always-visible + / − controls to expand and collapse a commit chain.
- **0.10** — Local branches with lazy, dedicated workspaces and repository-scoped associations.
- **0.9** — Locally stored action-frequency ranking.
- **0.8** — Multi-branch browsing, pins and compact history refinements.
- **0.1** — First runnable native macOS history browser with graph, diffs, comparison, search and automatic refresh.

## Every release

| Version & download | Release |
| --- | --- |
| [v0.18.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.18.1) | GitGraph Lite 0.18.1: preserve repository-path and user-name case when comparing remote URLs, preventing reuse of a different clone |
| [v0.18.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.18.0) | GitGraph Lite 0.18.0: Open URL opens a remote repository without a clone (actions change the remote directly) or clones it locally; File menu; folder and URL in the header and window title |
| [v0.17.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.17.0) | GitGraph Lite 0.17.0: Refresh offers to create and push prNNNN tags for merged pull requests; Diff and Pinned keep their state at launch; successful popups close after one second |
| [v0.16.3](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.16.3) | GitGraph Lite 0.16.3: Open repo lists recently opened repositories; Refresh (button and ⌘R) fetches every remote, pruning branches deleted upstream, then reloads everything |
| [v0.16.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.16.1) | GitGraph Lite 0.16.1: draggable dividers between description, files and diff, window size kept on mode switch, scrollers only when needed |
| [v0.16.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.16.0) | GitGraph Lite 0.16.0: details laid out by diff mode, unified by default, redesigned file tree |
| [v0.15.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.15.1) | GitGraph Lite 0.15.1: bold “w” for the root worktree, branch list that only filters and pins |
| [v0.15.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.15.0) | GitGraph Lite 0.15.0: About popup with an info button, all text in English |
| [v0.14.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.14.0) | GitGraph Lite 0.14.0: Diff checkbox, branch and worktree folder in the header, “w” mark on worktree branches |
| [v0.13.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.13.0) | GitGraph Lite 0.13.0: one branch menu with a Delete submenu, Open Branch creates its worktree, confirmed deletes |
| [v0.12.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.12.0) | GitGraph Lite 0.12.0: one popup per commit action, Lite commit menu and light badge icons |
| [v0.11.3](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.11.3) | GitGraph Lite 0.11.3: Pinned checkbox replaces All with inverted behavior |
| [v0.11.2](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.11.2) | GitGraph Lite 0.11.2: pull an unused local branch despite an externally switched workspace |
| [v0.11.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.11.1) | GitGraph Lite 0.11.1: synchronized All branches checkbox and English folding control |
| [v0.11.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.11.0) | GitGraph Lite 0.11.0: essential per-item actions and targeted origin sync |
| [v0.10.7](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.7) | GitGraph Lite 0.10.7: measured loading and filtering performance improvements |
| [v0.10.6](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.6) | GitGraph Lite 0.10.6: permanent plus and minus folding controls |
| [v0.10.5](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.5) | GitGraph Lite 0.10.5: round point behind fold marks |
| [v0.10.4](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.4) | GitGraph Lite 0.10.4: three-line markers and click-to-unfold |
| [v0.10.3](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.3) | GitGraph Lite 0.10.3: continuous zigzag for folded branch lines |
| [v0.10.2](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.2) | GitGraph Lite 0.10.2: complete-chain folding with a trailing count |
| [v0.10.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.1) | GitGraph Lite 0.10.1: global-only history folding |
| [v0.10.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.10.0) | GitGraph Lite 0.10.0: lazy dedicated branch workspaces |
| [v0.9.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.9.0) | GitGraph Lite 0.9.0: adaptive local commit action ranking |
| [v0.8.6](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.6) | GitGraph Lite 0.8.6 |
| [v0.8.5](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.5) | GitGraph Lite 0.8.5 |
| [v0.8.4](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.4) | GitGraph Lite 0.8.4 |
| [v0.8.3](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.3) | GitGraph Lite 0.8.3 |
| [v0.8.2](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.2) | GitGraph Lite 0.8.2 |
| [v0.8.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.1) | GitGraph Lite 0.8.1 |
| [v0.8.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.8.0) | GitGraph Lite 0.8.0 |
| [v0.7.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.7.0) | GitGraph Lite 0.7.0 |
| [v0.6.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.6.1) | GitGraph Lite 0.6.1 |
| [v0.6.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.6.0) | GitGraph Lite 0.6.0 |
| [v0.5.1](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.5.1) | GitGraph Lite 0.5.1 |
| [v0.5.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.5.0) | GitGraph Lite 0.5.0 |
| [v0.4.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.4.0) | GitGraph Lite 0.4.0 |
| [v0.3.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.3.0) | GitGraph Lite 0.3.0 |
| [v0.2.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.2.0) | GitGraph Lite 0.2.0 |
| [v0.1.0](https://github.com/zapaz/gitgraph-lite/releases/tag/v0.1.0) | First runnable version: native macOS history browser with commit graph, diffs, comparison, search and automatic refresh |

Version **0.2.0** is a preserved binary-only release. Its tag contains archival metadata because the exact intermediate source snapshot was not retained. Later changes sometimes replace earlier UI experiments; use the latest release for the current interface.
