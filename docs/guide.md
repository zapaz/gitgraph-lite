# GitGraph Lite — User & developer guide

[← Product overview & download](../README.md) · [Release history](../HISTORY.md)

## Parallel development with AI and worktrees

Worktrees let several AI tasks use separate working folders and branches within one repository. GitGraph Lite manages those workspaces and shows their histories together; your editor or AI tool runs each task in its own folder.

1. Create or choose a branch for each task in the branch browser.
2. Use **Open** on a branch. The app automatically creates its dedicated worktree on first use, then reuses that folder on later opens.
3. Open the worktree's folder in the editor or AI session for that task. **Copy Worktree Path** is in the branch menu.
4. Repeat for another branch to work in parallel. Existing worktrees keep their branches and local changes.
5. Select the relevant branches in the graph, inspect their diffs and compare commits before merging finished work into the intended current branch.

A local branch can exist without a worktree until you open it. Worktree associations belong to this local repository, while remote branches remain independent. See [Branches and dedicated workspaces](#branches-and-dedicated-workspaces) for the full model.

## Run

Open the prebuilt **GitGraph Lite.app**, or build it from source with the commands below. Then choose **Open Repository…** (⌘O).

- Coloured commit graph with branch and tag labels.
- Compact 24px history rows with a stronger blue/magenta/green/orange graph palette. Every branch uses the same branch icon. After the name, an outline computer icon appears when the branch exists locally, and last a cloud icon for each remote at that commit. A branch's worktree has no icon of its own. Right-clicking any part of a branch badge (name, computer or cloud) opens the same branch menu. When the branch has a worktree, the computer shows a small “w” and its hover text adds the worktree path; the repository root (main worktree) gets a bold black “w”, other worktrees a thin grey one. Hovering the computer shows “Branch <name> available locally”; hovering a cloud shows “Branch <name> available on <remote>”. Tags sit at the right of the description. The folder path stays in the row tooltip.
- The **Diff** checkbox in the header shows or hides the selected commit's details and diff; the choice is remembered. The header also shows the window's current branch, its worktree folder and origin's URL, each with a copy button, next to a compact search field. A remote repository opened without a clone shows only its URL.
- The **File** menu opens repositories: **Open Folder…** (⌘O), **Open URL…** (⇧⌘O) and **Open Recent**, which lists recently opened repositories (☁︎ marks a remote one). **Open URL…** takes an SSH (`git@host:owner/repo.git`) or HTTPS URL and uses your own SSH keys or HTTPS credentials.
  - By default the remote repository opens without a clone: only its history is downloaded, into the app's own folder, and file contents are fetched when a diff needs them. Its branches are the remote's branches, and every action changes the remote directly: Add Tag, Create Branch, Cherry Pick onto a chosen branch, Merge into a chosen branch (always a merge commit), Rename, Delete. A merge or cherry-pick with conflicts is refused; clone the repository to resolve it. Refresh fetches the remote's latest state.
  - With **Clone locally** checked, it makes a real clone in the folder shown (`~/DEV` by default), then opens it. An existing clone of the same URL is simply opened. The choice and the folder are remembered.
- **About GitGraph Lite** (the **ⓘ** button at the far right, the File menu or the app menu) shows the version, the app's principles, and the source, guide and releases addresses, each copyable.
- Current worktree HEAD has a ring in the graph and a stronger description. A detached worktree appears as a stack icon; hovering it shows its full path.
- History uses Git's date order so recent commits on parallel branches stay near each other while children remain above their parents. Dates show the committer timestamp in local time, including hours/minutes.
- Commit message, author, date, and file changes.
- Select a file for a side-by-side diff with aligned lines, old/new line numbers, line backgrounds and highlighted changed text.
- Scroll each side horizontally; vertical scrolling stays synchronized. Use the arrow buttons to jump between changes, or switch to **Unified** to copy a patch.
- Unified view has fixed OLD/NEW line-number gutters and change markers, full-width addition/deletion backgrounds, word highlights, hunk separators and optional line wrapping. Next/previous change stays in the selected mode and shows a change counter. Text remains selectable; **Copy patch** copies Git's original patch, including its metadata and prefixes (disabled for truncated previews).
- ⌘-click exactly two commits to compare the older selected commit to the newer one in the displayed history.
- Branch filtering and search across loaded commit messages, authors, hashes and labels.
- Loads 500 commits initially; **Load more** adds another 500.
- Checks refs and HEAD every four seconds and refreshes after external commits, branch changes and tags.
- Remembers the last repository/worktree.
- ⌘R (or the refresh button) fetches every remote, pruning branches deleted upstream, then reloads everything; if a remote cannot be reached, the footer says so and the local reload still happens. In a repository that already names tags `prNNNN`, a successful fetch then looks for merged pull requests on main (first parents of origin/main) whose title GitHub wrote as "Merge pull request #N" or "… (#N)" and that have no `prN` tag yet. One popup lists them; confirming pushes them all to origin in one atomic push, never forced, then creates the same lightweight tags locally. An existing tag is never moved. ⌘F searches, ⇧⌘C copies selected commit hashes.
- Terminal: `open -a "/path/to/GitGraph Lite.app" --args --repo "/path/to/repository"`.

## Branch browser and compact history 

The **Pinned** checkbox beside **Folded** is the inverse of **All branches** in the branch browser. Checking **Pinned** shows pinned branches; you can add selected branches in the browser. Unchecking it shows every local and remote branch. Selecting individual branches also checks **Pinned**. Both controls stay synchronized with opposite states. The **Pinned** checkbox persists across launches and repositories; the branches picked by hand do not.

The header uses a single compact row for the repository, active branch/state, branch browser, fold checkbox, search, refresh and open controls. The full repository path is available in the repository tooltip.

- The HISTORY picker supports multiple branches. A branch name includes its local and origin references, even when their tips diverge. Filtering never checks out a branch.
- `main` and `master`, when present, are always pinned and included in filtered history. Star other branches to keep them visible too. Pins persist per repository and are shared between its worktrees. Pinning controls history visibility, not Git write permissions.
- Each branch shows its local/remote versions and workspace state. The list only filters and pins; right-click a branch for its menu (**Open Branch** reuses its dedicated worktree or creates it on demand).
- Folding follows each complete loaded linear chain through its oldest commit, including the root when it has no protected ref or junction. There is no arbitrary 20-commit cutoff. Group boundaries stay stable when selecting commits, and hidden selections are cleared when collapsing. One global checkbox controls folding: checked **Folded** keeps the newest real commit and appends **(N commits folded)** after its description, counting only the older commits hidden. Its hash, author, date, refs, selection and context actions remain available. The count is reserved display space so long descriptions cannot hide it. The graph node is a permanent **+** button when folded and a **−** button when expanded, centered on the existing lane without adding a column or row. The current worktree HEAD keeps its surrounding ring. A chain that would hide only one commit is never folded. Click **+** or the trailing count to unfold one chain, then **−** to fold it again; neighbouring chains keep their state. Local folding also works when the global checkbox is unchecked. These temporary overrides reset when the global checkbox is changed or another workspace/repository is opened. Unchecked **Folded** initially displays every commit directly and removes the count entirely, with no intermediate headers. The global checkbox remains available alongside the individual + / − controls; there is no persistent per-branch setting. The global setting persists across launches. Branch/tag tips, worktree HEADs, merge commits and junctions remain visible. Groups follow Git parent links even when other branches are interleaved in date order. The visible graph is rebuilt around the folded nodes so connections remain correct. The footer reports the folded group and commit counts. Searching temporarily shows individual commits.
- Right-click a commit, branch, tag or named worktree badge for that object's short menu. Every action remains visible; the only submenu is **Delete** in the branch menu. The commit menu keeps a fixed order with separators. Other menus are ordered by usage, stored separately per item type, locally on this Mac, with stable identifiers and no cloud sync or telemetry. Equal counts keep the default menu order. Existing local counts are retained where applicable, and a fresh computer/profile starts at zero. Invoking an enabled action counts once, even if a subsequent dialog is cancelled; merely opening a menu does not count.
- Changed files default to a collapsible **Tree** view; **Paths** restores the full-path list. File mode persists across launches.
- Commit hashes use ten characters and stronger monospace text; date and author use smaller secondary text.

## Branches and dedicated workspaces 

The model is scoped to one local repository/clone. Each window displays one repository's graph. Independent clones have independent branch/workspace associations, even when their branch names match.

- A local branch has **zero or one worktree**. **Create Local Branch** creates only the ref, with an automatic unique name. It does not create a folder or change HEAD.
- **Open Branch…** creates the branch's worktree on first use or opens the existing one. The worktree remains dedicated to that branch. The app never switches an existing worktree to another branch.
- **Create Branch…** on a commit asks for a name, prefilled with a short one taken from the commit subject (at most three words, without a `type(scope):` prefix), and creates only the local ref. **Open** on the branch then creates/reuses the dedicated workspace. The manager also offers **Create and Open Branch**, with automatic names and folders.
- Remote branches remain independent of worktrees. Viewing, filtering or comparing them creates nothing. **Open Branch** in a remote branch's menu creates the local branch and its dedicated workspace.
- Existing local commits are preserved. Existing upstreams are checked and never replaced silently. If `main` tracks another remote, opening `origin/main` reports the mismatch instead of changing tracking or resetting commits.
- Dirty files in the current workspace stay untouched when opening another branch. Its existing workspace is reused even if it has local changes or a pending operation.
- Folders are placed beside the main checkout in `<repository>-worktrees/`, with collision-safe names. Existing folders and branches are never overwritten.
- **Archive…** removes a clean, inactive linked worktree while keeping its branch. Opening that branch later recreates a workspace. Main, dirty, missing, locked and active worktrees remain protected.
- Existing worktrees are adopted in their current state. Association records live in `gitgraph-lite-workspaces.json` inside the repository's common Git directory, guarded by a process lock. They are local metadata, never tracked or pushed. Worktree identity follows Git's administration directory, so moving the folder does not change its assigned branch.
- External branch switches or forced duplicate worktrees are flagged; editing/navigation to the inconsistent association is blocked rather than silently reassigning it. Restore the expected association with your external Git tool, or archive the inactive workspace. Temporary detached HEADs during a rebase of the assigned branch remain supported. External detached worktrees can be inspected, but new workspaces created by the app always use a local branch.
- The branch checkboxes filter history only; they never create a local branch, worktree or folder. Right-clicking a branch badge targets that ref. Clicking the rest of the history row opens only the commit menu; it never guesses a branch or tag from that commit.

## Item context menus 

The clicked item determines the entire menu, including when several refs point to the same commit. Every part of a branch badge opens the same branch menu; clicking a cloud only picks the remote used by **Delete ▸ On …**. The branch picker and worktree manager use the same menus; the manager's branch column targets the branch, while other columns target the worktree.

| Item | Actions |
| --- | --- |
| Commit | Add Tag…, Create Branch… · Cherry Pick… · Copy Hash, Copy Short Hash, Copy Subject |
| Branch (name, computer or cloud) | Open Branch, Merge into Current · Push, Pull · Rename…, Delete ▸ (Local + Origin, Local Branch, On origin, Worktree) · Copy Branch Name, Copy Worktree Path |
| Tag | Delete Tag, Push, Copy Name |
| Detached worktree | Open Worktree · Delete Worktree · Copy Worktree Path |

### Action popups

Every commit action, and Merge, runs in one popup attached to the window. It asks for input when needed, then shows the action in progress, then the result or the error. A success closes itself after one second; an error stays until closed. The cross at the top right, or Escape, is the only close control. Every important value shown (hash, subject, tag or branch name, Git output, error text) has a copy button, including in the copy popups, which show the copied value. A required name keeps the confirm button greyed out while empty, and the confirm button ignores the Return key for a moment after opening so the key that chose the menu item cannot also confirm. After an input error, **Back** returns to the fields with the typed values kept.

**Add Tag…** has a single name field and creates a lightweight tag on the clicked commit. **Cherry Pick…** shows only the branch it lands on, plus the mainline parent for a merge commit.

The short hash is ten characters, matching the history column. Worktree paths are copied exactly as absolute paths, preserving spaces and Unicode. Disabled actions cannot be invoked or counted. Copy actions always target the clicked item, even when other rows are selected.

Every local branch in use lives in its own worktree. **Open Branch** switches the window to the branch's worktree; when it has none yet, its popup first creates the dedicated folder (on a remote-only branch, also the same-named local tracking branch), then opens it. **Delete Local Branch** asks for confirmation; Git refuses an unmerged branch and the popup then offers **Delete Anyway**. A branch with a worktree cannot be deleted. **Delete ▸ Local + Origin** asks for confirmation, then deletes the local branch and the same branch on origin; an unmerged branch is kept on both until **Delete Anyway**. **Delete ▸ On origin** asks for confirmation in its popup, then deletes only that remote branch. Pull works with origin.

**Push** publishes exactly the selected local branch or tag to origin, without force, mirror pushes, unrelated tags or submodule pushes. Annotated tag objects are preserved. **Pull** fetches only origin's same-named branch and fast-forwards the selected branch in its own workspace. When a workspace has been externally switched to a different branch, Pull can still fast-forward the original local branch if it is not checked out anywhere. It updates the branch ref without touching any workspace or changing the saved association. Git still refuses a checked-out branch or divergence. For normal workspace pulls, dirty workspaces, pending operations and divergence are rejected; no merge commit or rebase is initiated. The current workspace and its changes remain untouched when another branch is targeted. Authentication uses the existing Git/SSH credential setup; terminal prompting is disabled.

**Rename** changes a local branch and its repository-private workspace association together, including when the branch occupies the current or another workspace. The folder, commits and local edits are preserved. The metadata update is locked; a failed metadata write attempts to roll back the rename. Conflicting/external associations or pending operations are rejected. Pins and branch selection follow an app-initiated rename.

**Delete Tag** asks for confirmation in its popup, then deletes the tag on every configured remote that has it, then locally, and its popup lists where it was deleted. If a remote cannot be reached, the local tag is kept so the deletion can be retried. **Push** publishes the tag on every configured remote, without force; a remote holding a different tag of the same name rejects it and the popup says which remotes already received it. **Copy Name** shows the copied name. **Delete ▸ Worktree** asks for confirmation, keeps the local branch and refuses main, dirty, locked or inconsistent worktrees. Deleting the worktree shown in the window runs from the main worktree, then switches the window there. Network actions require origin; no other remote is selected implicitly.

Merge and cherry-pick require a clean current workspace. **Merge** always creates a merge commit (`--no-ff`), with no mode to choose. A merge commit's mainline parent is selected explicitly for cherry-pick. When a cherry-pick or merge stops on conflicts, its popup says so in one line and offers **Abort** and **Continue**; the copy button copies Git's full message. **File → Continue Git Operation / Abort Git Operation** remains available. Comparing exactly two commits remains available with ⌘-click. Legacy reset/revert/rebase/drop implementations remain covered by core regression checks but are no longer exposed in the compact item menus.

## Worktree management

- Use the branch browser’s **Open** button to navigate between dedicated workspaces. The redundant standalone worktree selector has been removed. Active worktree state appears beside the repository path.
- **File → Manage Worktrees…** lists every worktree's path, branch or detached HEAD, changed-file count, main/locked/missing/prunable state.
- Create and open a worktree on an automatically named new branch, or reuse an existing local branch, without supplying a name or location. Existing detached worktrees remain supported for browsing and management.
- Use **Create Branch** on a commit, then **Open** on its branch to create the dedicated workspace at that commit.
- Move a clean linked worktree, lock/unlock it, or remove it while preserving its branch. Removing a detached worktree first saves its HEAD to a `gitgraph-backup/worktree-...` branch.
- Removal refuses main, active, locked, missing or dirty worktrees, pending operations, and any case rejected by Git. No force removal is offered.
- Branch renaming updates the workspace association without changing its folder or commits. Branch deletion is not offered by the item menus. External duplicate assignments are reported; the app never forces a branch into two worktrees.
- The graph shows a checked-out branch with a workspace compartment on its HEAD commit, and includes commits reachable only from detached worktree HEADs when showing all branches.
- The main window refreshes worktree state automatically; the manager also has a Refresh button. Stale/missing registrations are shown, but pruning and repair remain CLI operations.

## Scope

Version 0.15 adds an About popup (ⓘ button) with the version and the app's principles, and shows every label in English. Version 0.14 adds a Diff checkbox to hide the commit details, shows the window's branch and worktree folder in the header, and marks a branch checked out in a worktree with a small “w” on its computer icon. Version 0.13 gathers every branch action in one menu, opened from any part of a branch badge, with a Delete submenu; Open Branch creates the branch's worktree when needed, and every delete asks for confirmation. Version 0.12 runs every commit action in a single popup with copy buttons and slims the commit menu. Version 0.11 adds short per-item menus and targeted origin Push/Pull/tag publication to local branches with lazy dedicated workspaces and repository-scoped association checks, alongside multi-branch filtering, persistent pins, collapsible history, adaptive action menus and a changed-file tree to the compact history view, enhanced unified viewer and local history operations. General remote management, stash management, staging/committing and a conflict editor remain outside this version; it does not reproduce every feature of the VS Code extension. Use Fork or your editor for those workflows. Worktree change counts are displayed, but uncommitted diffs are not. Merge diffs use the first parent. Renames appear as deletion/addition. Diff previews are capped at 2 MB. Search covers loaded commits; graph connections are hidden during search. Wide graphs may require widening the GRAPH column. Bare repositories are not supported as the active repository.

For repositories in macOS protected folders, use **Open Repository…** and grant access when macOS requests it.

Requires macOS 13+ and `/usr/bin/git` (Apple Command Line Tools). This build targets Apple Silicon. Locally ad-hoc signed; not notarized for public distribution.

## Build and test

Requires Swift 5.9+ and the macOS SDK. No external package dependencies.

```sh
zsh build-app.sh
zsh check.sh
open "dist/GitGraph Lite.app"
```

The build script writes `dist/GitGraph Lite.app`. Intermediate files and caches go in `.build-local/`; both folders are ignored by Git. To use another location, set `GITGRAPH_BUILD_ROOT` for intermediate files or `GITGRAPH_APP_PATH` for the app bundle.

The application icon is in `Assets/` and is bundled for Finder and the Dock. Its generation prompt is recorded in `Assets/icon-prompt.md`; regenerate its macOS sizes with `zsh make-icon.sh`.

## Loading and filtering performance (0.10.7)

On a fixed runbot snapshot with six worktrees, median full loading is **3.77× faster**, branch filtering **21.33× faster**, and repeated nine-query search sequences **2.18× faster** on 500 commits / **3.09× faster** on 2,529 commits than 0.10.6. See the [benchmark protocol and raw samples](performance-0.10.7.md), including first-sequence timings and measurement limits.

The app reuses metadata after fresh signature and worktree-registration checks for history-only filters, scans worktree statuses concurrently, prepares history off the main thread, caches search/group data and preserves surviving result rows. External ref/worktree changes invalidate the fast path; manual and automatic refresh continue updating worktree state. The UI and dedicated branch/worktree rules stay the same.

## Verified on the development Mac

- Release build and local signature verification pass.
- Automated checks cover graph lane convergence, an empty repository, a root commit, merge diffs against the first parent, arbitrary commit comparison, branch filtering, detached HEAD, and filenames containing Unicode, brackets and a tab.
- New checks cover aligned replacements, unequal line counts, multiple hunks, Unicode highlight ranges, CRLF and binary-file detection.
- Unified-diff checks verify removal-before-addition ordering, line numbers, change-navigation anchors, blank context lines and newline notes. The unified layout, word highlights, wrap toggle and navigation remaining in Unified mode were checked in the running app.
- Local-action checks use disposable repositories and verify branch/tag operations, cherry-pick, merge/revert, rebase/drop, reset modes and backup refs, rejection of dirty/stale state, and conflict abort/continue.
- Worktree checks cover real linked worktrees with a `.git` file, new/existing branches, detached-only history, Unicode/newline paths, dirty/locked/main/active protections, move/remove, branch retention and branch-occupation guards. The worktree selector, graph badges and two-worktree manager with clean/dirty counts were checked in the running app.
- Regression checks verify that creating worktrees on new/existing branches preserves the active worktree's branch, HEAD, tracked edits and untracked files; history filtering also leaves the active branch unchanged.
- History checks verify local/remote label grouping, diverged refs, symbolic-ref filtering, comma-containing tag names, chronological interleaving across branches and child-before-parent ordering.
- Navigation checks use disposable repositories and remotes to verify branch creation without folders, lazy worktrees, tracking, local/dirty-file preservation, archive/reactivation, stable moves, external switch/duplicate detection, real rebase conflict recovery, per-clone isolation and unborn-branch protection.
- Live app checks confirm commit/file/diff display, two-commit comparison, search filtering, and automatic appearance of an externally created tag.
- The window layout was checked visually. Large-repository performance and public distribution have not been validated.

AppKit grouping and adaptive-menu regression checks (after building, with a macOS desktop session): `zsh Tests/check-grouping-ui.sh`. These exercise global folding after selecting interior commits, exact unfolded commit rows without synthetic headers, retained representative commits, terminal-root folding, exact hidden counts, removal of fold annotations, permanent + / − and counter click targets, folding and expansion under either global setting, independent interleaved chains, the single-hidden-commit threshold, hidden selections and search restoration, per-item local click persistence, frequency ordering, full/short hash and exact path clipboard contents, and actual commit/local/remote/tag/worktree hit targets.

## License

Copyright (c) 2026 zapaz. The source code, documentation and original assets are distributed under the [MIT License](../LICENSE). The license is also included in the macOS app bundle and distribution archive.
