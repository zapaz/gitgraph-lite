import Foundation
import GitGraphCore

func checkBranchBrowser() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphBrowser-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    func git(_ args: [String]) throws -> String { try Git.string(["-c", "user.name=Browser", "-c", "user.email=browser@example.invalid", "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"] + args, at: folder.path) }
    _ = try git(["init", "-b", "main"])
    _ = try git(["commit", "--allow-empty", "-m", "root"])
    let root = try git(["rev-parse", "HEAD"])
    _ = try git(["remote", "add", "origin", "/nonexistent-test-origin"])
    _ = try git(["switch", "-c", "feature/ui"])
    _ = try git(["commit", "--allow-empty", "-m", "local feature"])
    let local = try git(["rev-parse", "HEAD"])
    _ = try git(["switch", "--detach", root])
    _ = try git(["commit", "--allow-empty", "-m", "remote divergence"])
    let remote = try git(["rev-parse", "HEAD"])
    _ = try git(["update-ref", "refs/remotes/origin/feature/ui", remote])
    _ = try git(["update-ref", "refs/remotes/origin/remote-only", remote])
    _ = try git(["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/feature/ui"])
    _ = try git(["switch", "main"])
    _ = try git(["commit", "--allow-empty", "-m", "main advance"])
    let main = try git(["rev-parse", "HEAD"])
    _ = try git(["branch", "other", root]); _ = try git(["branch", "master", root])
    let before = try git(["rev-parse", "HEAD"])
    let repo = try Git.load(at: folder.path, branches: nil, limit: 500)
    let group = try XCTUnwrap(repo.branchGroups.first { $0.name == "feature/ui" })
    XCTAssertEqual(group.references, ["refs/heads/feature/ui", "refs/remotes/origin/feature/ui"])
    XCTAssertTrue(!repo.branchGroups.contains { $0.name == "HEAD" })
    let filters = BranchGroup.historyReferences(repo.branchGroups, selection: ["feature/ui", "other"], pins: [])
    let history = try Git.load(at: folder.path, branches: filters, limit: 500)
    XCTAssertEqual(Set(history.commits.map(\.id)), Set([root, local, remote, main]))
    let onlyPins = BranchGroup.historyReferences(repo.branchGroups, selection: [], pins: ["remote-only"])
    XCTAssertTrue(onlyPins!.contains("refs/heads/main")); XCTAssertTrue(onlyPins!.contains("refs/heads/master")); XCTAssertTrue(onlyPins!.contains("refs/remotes/origin/remote-only"))
    XCTAssertTrue(BranchGroup.historyReferences(repo.branchGroups, selection: nil, pins: []) == nil)
    XCTAssertTrue(try Git.load(at: folder.path, branches: [], limit: 500).commits.isEmpty)
    let created = try Git.automaticWorktree(at: folder.path, branch: "remote-only")
    XCTAssertEqual(created.branch, "remote-only"); XCTAssertTrue(created.didCreateBranch)
    XCTAssertEqual(try Git.string(["rev-parse", "--symbolic-full-name", "@{upstream}"], at: created.path), "refs/remotes/origin/remote-only")
    XCTAssertEqual(try git(["rev-parse", "HEAD"]), before)
    XCTAssertEqual(try Git.automaticWorktree(at: folder.path, branch: "remote-only").path, created.path)
    print("PASS: branch grouping, divergent local/origin history union, multiple selection, mandatory and custom pins, symbolic HEAD exclusion, automatic remote-only worktrees and tracking")
}

func checkHistoryGrouping() {
    let commits = (0..<48).map { Commit(id: "c\($0)", parents: $0 == 47 ? [] : ["c\($0+1)"], author: "Author", subject: "Change \($0)") }
    let graph = GraphLayout.make(commits)
    let groups = HistoryGroup.make(commits, graph: graph, protected: ["c0", "c24", "c47"])
    XCTAssertEqual(groups.count, 2)
    let hidden = Set(groups.flatMap { Array($0.indices.dropFirst()) })
    XCTAssertTrue(!hidden.contains(0) && !hidden.contains(24) && !hidden.contains(47))
    XCTAssertEqual(groups.map { $0.indices.count }, [24, 23]) // No arbitrary 20-commit cutoff.
    let entire = HistoryGroup.make(commits, graph: graph, protected: [])
    XCTAssertEqual(entire.count, 1)
    XCTAssertEqual(entire[0].indices, Array(commits.indices)) // Includes the terminal root commit.
    XCTAssertEqual(entire[0].hiddenCount, 47)
    let projected = HistoryProjection.make(commits, groups: entire)
    XCTAssertEqual(projected.indices, [0])
    XCTAssertEqual(projected.commits[0].id, commits[0].id)
    XCTAssertEqual(projected.commits[0].subject, commits[0].subject)
    XCTAssertEqual(projected.commits[0].author, commits[0].author)
    XCTAssertTrue(projected.commits[0].parents.isEmpty)
    let branching = [Commit(id: "merge", parents: ["c0", "side"])] + commits + [Commit(id: "side", parents: ["c30"])]
    let junctionGroups = HistoryGroup.make(branching, graph: GraphLayout.make(branching), protected: [])
    for group in junctionGroups {
        let ids = group.indices.dropFirst().map { branching[$0].id }
        XCTAssertTrue(!ids.contains("merge") && !ids.contains("c30"))
    }
    XCTAssertTrue(HistoryGroup.make(Array(commits.prefix(1)), graph: GraphLayout.make(Array(commits.prefix(1))), protected: []).isEmpty)
    let pair = [Commit(id: "head", parents: ["root"]), Commit(id: "root", parents: [])]
    XCTAssertTrue(HistoryGroup.make(pair, graph: GraphLayout.make(pair), protected: ["head"]).isEmpty)
    print("PASS: newest commit retained, complete chains through root, exact hidden counts, no chunk limit, and protected refs/junctions remain visible")
}

func checkFileTree() {
    let files = [ChangedFile(status: "M", path: "Sources/Core/Git.swift"), ChangedFile(status: "A", path: "README.md"), ChangedFile(status: "D", path: "Sources/UI/Tree.swift"), ChangedFile(status: "M", path: "Sources/Core/é\tname.swift")]
    let tree = FileTreeRow.make(files, tree: true)
    XCTAssertEqual(tree.map(\.path), ["Sources", "Sources/Core", "Sources/Core/é\tname.swift", "Sources/Core/Git.swift", "Sources/UI", "Sources/UI/Tree.swift", "README.md"])
    XCTAssertEqual(tree.first?.depth, 0)
    XCTAssertEqual(tree.first { $0.path == "Sources/Core/Git.swift" }?.fileIndex, 0)
    let collapsed = FileTreeRow.make(files, tree: true, collapsed: ["Sources/Core"])
    XCTAssertTrue(!collapsed.contains { $0.path == "Sources/Core/Git.swift" }); XCTAssertTrue(collapsed.contains { $0.path == "Sources/UI/Tree.swift" })
    XCTAssertEqual(FileTreeRow.make(files, tree: false).map(\.fileIndex), [0, 1, 2, 3])
    XCTAssertTrue(FileTreeRow.make([], tree: true).isEmpty)
    XCTAssertEqual(tree.map(\.name), ["Sources", "Core", "é\tname.swift", "Git.swift", "UI", "Tree.swift", "README.md"])
    let chain = FileTreeRow.make([ChangedFile(status: "M", path: "Sources/App/UI/View.swift"), ChangedFile(status: "A", path: "Sources/App/UI/Cell.swift"), ChangedFile(status: "M", path: "Package.swift")], tree: true)
    XCTAssertEqual(chain.map(\.name), ["Sources/App/UI", "Cell.swift", "View.swift", "Package.swift"])
    XCTAssertEqual(chain.map(\.path), ["Sources/App/UI", "Sources/App/UI/Cell.swift", "Sources/App/UI/View.swift", "Package.swift"])
    XCTAssertEqual(chain.map(\.depth), [0, 1, 1, 0])
    XCTAssertEqual(FileTreeRow.make([ChangedFile(status: "M", path: "Sources/App/UI/View.swift")], tree: true, collapsed: ["Sources/App/UI"]).map(\.name), ["Sources/App/UI"])
    print("PASS: file tree ordering, nesting, single-folder chains, folder collapse, Unicode paths and original diff indices in both modes")
}

func checkInterleavedHistoryGroups() {
    var commits = [Commit(id: "merge", parents: ["a0", "b0"])]
    for i in 0..<12 {
        commits.append(Commit(id: "a\(i)", parents: [i == 11 ? "root" : "a\(i+1)"]))
        commits.append(Commit(id: "b\(i)", parents: [i == 11 ? "root" : "b\(i+1)"]))
    }
    commits.append(Commit(id: "root", parents: []))
    let protected: Set<String> = ["merge", "a0", "b0", "a5", "root"]
    let groups = HistoryGroup.make(commits, graph: GraphLayout.make(commits), protected: protected)
    XCTAssertEqual(groups.count, 3)
    XCTAssertTrue(groups.allSatisfy { zip($0.indices, $0.indices.dropFirst()).allSatisfy { $1-$0 == 2 } })
    let folded = HistoryProjection.make(commits, groups: groups)
    XCTAssertTrue(folded.commits.count < commits.count/2)
    let foldedIDs = Set(folded.commits.map(\.id))
    XCTAssertTrue(protected.isSubset(of: foldedIDs))
    let hidden = Set(groups.flatMap { $0.indices.dropFirst().map { commits[$0].id } })
    XCTAssertTrue(folded.commits.allSatisfy { !hidden.contains($0.id) && $0.parents.allSatisfy { foldedIDs.contains($0) } })
    let positions = Dictionary(uniqueKeysWithValues: folded.commits.enumerated().map { ($0.element.id, $0.offset) })
    for (i, commit) in folded.commits.enumerated() { XCTAssertTrue(commit.parents.allSatisfy { positions[$0]! > i }) }
    XCTAssertEqual(folded.graph.count, folded.indices.count)
    let unfolded = HistoryProjection.make(commits, groups: [])
    XCTAssertEqual(unfolded.commits, commits)
    XCTAssertEqual(unfolded.indices, Array(commits.indices))
    XCTAssertTrue(unfolded.headers.isEmpty)
    print("PASS: interleaved branch histories fold independently, refs/merges stay visible, projected graph has no hidden parents or broken topology, unfolded history has exactly the original commits without synthetic rows")
}

func checkRecentRepositories() throws {
    let suite = "GitGraphLiteRecent-" + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let recent = RecentRepositories(defaults: defaults)
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    let a = base.appendingPathComponent("a").path, b = base.appendingPathComponent("b").path
    try FileManager.default.createDirectory(atPath: a, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    recent.record(a); recent.record(b); recent.record(a + "/")
    XCTAssertEqual(recent.paths, [a, b])
    XCTAssertEqual(recent.existing, [a])
    for i in 0..<20 { recent.record(base.appendingPathComponent("r\(i)").path) }
    XCTAssertEqual(recent.paths.count, RecentRepositories.limit)
    XCTAssertEqual(recent.paths.first, base.appendingPathComponent("r19").path)
    print("PASS: recent repositories keep order, drop duplicates and missing folders, stay capped")
}

func checkRemoteClone() throws {
    for url in ["git@github.com:owner/repo.git", "https://github.com/owner/repo.git", "https://github.com/owner/repo", "ssh://git@host:22/owner/repo.git/", "git://host/repo", "github.com:owner/repo.git", "work-github:owner/repo"] {
        XCTAssertTrue(RemoteClone.isRemoteURL(url))
    }
    for text in ["", "repo", "/Users/me/repo", "~/DEV/repo", "https://", "git@github.com:", "@host:repo", "a@b@host:repo", "https://host/a b"] {
        XCTAssertTrue(!RemoteClone.isRemoteURL(text))
    }
    XCTAssertEqual(RemoteClone.repositoryName("git@github.com:owner/repo.git"), "repo")
    XCTAssertEqual(RemoteClone.repositoryName("work-github:owner/repo.git"), "repo")
    XCTAssertEqual(RemoteClone.repositoryName("https://github.com/owner/my-app/"), "my-app")
    XCTAssertEqual(RemoteClone.destination("git@host:o/r.git", in: "~/DEV"), NSHomeDirectory() + "/DEV/r")
    XCTAssertEqual(RemoteClone.folder(UserDefaults(suiteName: "GitGraphLiteClone-" + UUID().uuidString)!), NSHomeDirectory() + "/DEV")
    // A folder already holding a clone of the same URL is reused; any other folder there is refused. No network.
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphLiteClone-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let existing = base.appendingPathComponent("repo")
    try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
    _ = try Git.string(["init", "-b", "main"], at: existing.path)
    _ = try Git.string(["remote", "add", "origin", "git@github.com:owner/repo.git"], at: existing.path)
    XCTAssertEqual(try RemoteClone.clone("git@github.com:owner/repo", into: base.path), .existing(existing.standardizedFileURL.path))
    XCTAssertTrue((try? RemoteClone.clone("https://example.invalid/other/repo.git", into: base.path)) == nil)
    func checkExisting(origin: String, requested: String, reuse: Bool) throws {
        _ = try Git.run(["remote", "set-url", "origin", origin], at: existing.path)
        if reuse {
            XCTAssertEqual(try RemoteClone.clone(requested, into: base.path), .existing(existing.standardizedFileURL.path))
        } else {
            do {
                _ = try RemoteClone.clone(requested, into: base.path)
                preconditionFailure("A different remote must not reuse the existing clone")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("already exists and is not a clone of this URL"))
            }
        }
        XCTAssertEqual(try Git.string(["remote", "get-url", "origin"], at: existing.path), origin)
    }
    // Paths and SSH users are case-sensitive; only schemes and hosts ignore case.
    // Every requested URL lands in the existing folder, so these checks never use the network.
    for (origin, requested) in [
        ("https://example.invalid/Team/repo.git", "https://example.invalid/team/repo.git"),
        ("https://example.invalid/owner/Repo.git", "https://example.invalid/owner/repo.git"),
        ("git@work-github:Team/repo.git", "git@work-github:team/repo.git"),
        ("Git@work-github:owner/repo.git", "git@work-github:owner/repo.git"),
        ("ssh://git@example.invalid:2222/Team/repo.git", "ssh://git@example.invalid:2222/team/repo.git"),
        ("ssh://Git@example.invalid/owner/repo.git", "ssh://git@example.invalid/owner/repo.git"),
        ("file:///tmp/Team/repo.git", "file:///tmp/team/repo.git")
    ] {
        try checkExisting(origin: origin, requested: requested, reuse: false)
    }
    for (origin, requested) in [
        ("HTTPS://EXAMPLE.INVALID/Team/repo.git/", "https://example.invalid/Team/repo"),
        ("Git@WORK-GITHUB:Team/repo.git", "Git@work-github:Team/repo/"),
        ("SSH://Git@EXAMPLE.INVALID:2222/Team/repo.git", "ssh://Git@example.invalid:2222/Team/repo"),
        ("file:///tmp/Team/repo.git/", "file:///tmp/Team/repo")
    ] {
        try checkExisting(origin: origin, requested: requested, reuse: true)
    }
    print("PASS: clone URLs are recognised, land in the clone folder, and reuse only the same remote, preserving path and SSH-user case")
}

func checkRemoteView() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphLiteRemote-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: base) }
    let work = base.appendingPathComponent("work").path, server = base.appendingPathComponent("server.git").path, store = base.appendingPathComponent("store").path
    try FileManager.default.createDirectory(atPath: work, withIntermediateDirectories: true)
    func git(_ args: [String], _ at: String = work) throws -> String { try Git.string(["-c", "user.name=Test", "-c", "user.email=t@example.invalid"] + args, at: at) }
    func write(_ name: String, _ text: String) throws { try text.write(toFile: work + "/" + name, atomically: true, encoding: .utf8) }
    _ = try git(["init", "-b", "main"])
    try write("a", "1\n2\n3\n"); _ = try git(["add", "."]); _ = try git(["commit", "-m", "root"])
    _ = try git(["checkout", "-b", "feat"]); try write("b", "b\n"); _ = try git(["add", "."]); _ = try git(["commit", "-m", "feat"])
    _ = try git(["checkout", "-b", "clash", "main"]); try write("a", "1\nX\n3\n"); _ = try git(["commit", "-am", "clash"])
    _ = try git(["checkout", "main"]); try write("a", "1\nY\n3\n"); _ = try git(["commit", "-am", "main2"])
    _ = try git(["clone", "--bare", "--quiet", work, server], base.path)
    _ = try git(["config", "uploadpack.allowFilter", "true"], server); _ = try git(["config", "uploadpack.allowAnySHA1InWant", "true"], server)
    let url = "file://" + server

    // History only: no working folder, no local branches, origin's branches and the default branch.
    let path = try RemoteView.open(url, store: store)
    XCTAssertEqual(path, RemoteView.storePath(for: url, in: store))
    XCTAssertEqual(RemoteView.url(at: path), url)
    let repo = try Git.load(at: path, branch: nil, limit: 100)
    XCTAssertTrue(repo.isRemote)
    XCTAssertEqual(repo.commits.count, 4)
    XCTAssertTrue(repo.references.filter(\.isBranch).isEmpty)
    XCTAssertEqual(try RemoteView.branches(at: path), ["main", "clash", "feat"])
    XCTAssertTrue(try Git.patch(at: path, target: try git(["rev-parse", "feat"]), base: nil, file: "b").contains("+b"))
    XCTAssertEqual(RemoteView.storePath(for: "git@github.com:runbot-io/runbot.git", in: "/s"), "/s/github.com/runbot-io/runbot.git")
    XCTAssertEqual(RemoteView.storePath(for: "work-github:runbot-io/runbot.git", in: "/s"), "/s/work-github/runbot-io/runbot.git")

    // Every action lands on origin.
    let main = try git(["rev-parse", "main"], server)
    try RemoteView.createBranch("topic", at: main, path: path)
    XCTAssertEqual(try git(["rev-parse", "topic"], server), main)
    XCTAssertTrue((try? RemoteView.createBranch("topic", at: main, path: path)) == nil)
    try RemoteView.addTag("v1", at: main, path: path)
    XCTAssertEqual(try git(["rev-parse", "v1"], server), main)
    try RemoteView.renameBranch("topic", to: "topic2", path: path)
    XCTAssertTrue((try? git(["rev-parse", "--verify", "--quiet", "refs/heads/topic"], server)) == nil)
    XCTAssertEqual(try git(["rev-parse", "topic2"], server), main)
    let merged = try RemoteView.merge(try git(["rev-parse", "feat"], server), name: "feat", into: "main", path: path)
    XCTAssertEqual(try git(["rev-parse", "main"], server), merged)
    XCTAssertEqual(try git(["show", "-s", "--format=%P", "main"], server).split(separator: " ").count, 2)
    XCTAssertTrue((try? RemoteView.merge(try git(["rev-parse", "feat"], server), name: "feat", into: "main", path: path)) == nil)
    let picked = try RemoteView.cherryPick(try git(["rev-parse", "feat"], server), onto: "topic2", path: path)
    XCTAssertEqual(try git(["rev-parse", "topic2"], server), picked)
    XCTAssertEqual(try git(["show", "-s", "--format=%s %P", "topic2"], server), "feat " + main)
    do { _ = try RemoteView.merge(try git(["rev-parse", "clash"], server), name: "clash", into: "main", path: path); XCTAssertTrue(false) }
    catch { XCTAssertTrue(error.localizedDescription.hasPrefix("Conflicts")) }
    XCTAssertEqual(try git(["rev-parse", "main"], server), merged)
    _ = try Git.performItem(.deleteRemoteBranch(remote: "origin", branch: "topic2"), at: path)
    _ = try Git.performItem(.deleteTagEverywhere("v1"), at: path)
    XCTAssertTrue((try? git(["rev-parse", "--verify", "--quiet", "refs/heads/topic2"], server)) == nil)

    // Opening again fetches what changed on origin, including deletions.
    _ = try git(["branch", "late", "main"], server); _ = try git(["branch", "-D", "clash"], server)
    XCTAssertEqual(try RemoteView.open(url, store: store), path)
    XCTAssertEqual(try RemoteView.branches(at: path), ["main", "feat", "late"])
    print("PASS: remote repositories open without a clone, and branch, tag, rename, merge and cherry-pick act on origin; conflicts change nothing")
}
