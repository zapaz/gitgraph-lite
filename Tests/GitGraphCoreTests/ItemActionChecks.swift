import Foundation
import GitGraphCore

func checkRepositoryItemActions() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphItemActions-" + UUID().uuidString)
    let repo = base.appendingPathComponent("repo"), origin = base.appendingPathComponent("origin.git"), producer = base.appendingPathComponent("producer")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    func git(_ args: [String], at location: URL? = nil) throws -> String { try Git.string(args, at: (location ?? repo).path) }
    func configure(_ location: URL) throws {
        for (key,value) in [("user.name","Item Checks"),("user.email","items@example.invalid"),("commit.gpgsign","false"),("tag.gpgsign","false"),("core.hooksPath","/dev/null")] { _ = try git(["config",key,value],at:location) }
    }
    func commit(_ name: String, at location: URL) throws -> String {
        try name.write(to: location.appendingPathComponent(name+".txt"), atomically: true, encoding: .utf8)
        _ = try git(["add","."],at:location); _ = try git(["commit","-m",name],at:location)
        return try git(["rev-parse","HEAD"],at:location)
    }
    func fails(_ text: String, _ body: () throws -> Void) {
        do { try body(); preconditionFailure("Expected " + text) }
        catch { precondition(error.localizedDescription.localizedCaseInsensitiveContains(text), "Unexpected error: \(error)") }
    }
    _ = try git(["init","-b","main"]); try configure(repo)
    let root = try commit("root",at:repo)
    _ = try git(["init","--bare",origin.path]); _ = try git(["remote","add","origin",origin.path])
    _ = try git(["branch","feature"])
    _ = try git(["tag","-a","release-one","-m","Annotated selected tag"])
    _ = try git(["tag","-a","do-not-publish","-m","Unselected tag"])
    _ = try git(["config","push.followTags","true"]); _ = try git(["config","remote.origin.mirror","true"])
    try "keep local edits".write(to: repo.appendingPathComponent("untracked.txt"),atomically:true,encoding:.utf8)
    _ = try Git.performItem(.pushBranch("feature"),at:repo.path,expectedSignature:Git.signature(at:repo.path))
    XCTAssertEqual(try git(["rev-parse","refs/heads/feature"],at:origin),root)
    fails("revision") { _ = try git(["rev-parse","--verify","refs/heads/main"],at:origin) }
    XCTAssertEqual(try git(["tag","--list"],at:origin),"")
    _ = try Git.performItem(.pushTag("release-one"),at:repo.path)
    XCTAssertEqual(try git(["rev-parse","refs/tags/release-one"],at:origin),try git(["rev-parse","refs/tags/release-one"]))
    XCTAssertEqual(try git(["tag","--list"],at:origin),"release-one")
    // Delete Tag removes it on every remote that has it, then locally, leaving other remotes untouched.
    let backup = base.appendingPathComponent("backup.git"), spare = base.appendingPathComponent("spare.git")
    _ = try git(["init","--bare",backup.path]); _ = try git(["init","--bare",spare.path])
    _ = try git(["remote","add","backup",backup.path]); _ = try git(["remote","add","spare",spare.path])
    _ = try git(["-c","push.followTags=false","push","backup","refs/tags/release-one","refs/tags/do-not-publish"])
    _ = try git(["tag","everywhere-tag"]); _ = try git(["-c","push.followTags=false","push","spare","refs/tags/everywhere-tag"])
    let gone = try Git.performItem(.deleteTagEverywhere("release-one"),at:repo.path)
    XCTAssertEqual(gone.output,"Deleted locally and on backup, origin.")
    XCTAssertEqual(try git(["tag","--list"],at:origin),""); XCTAssertEqual(try git(["tag","--list"],at:backup),"do-not-publish")
    XCTAssertEqual(try git(["tag","--list","release-one"]),""); XCTAssertEqual(try git(["tag","--list"],at:spare),"everywhere-tag")
    _ = try git(["remote","set-url","spare",base.appendingPathComponent("missing.git").path])
    fails("local tag is kept") { _ = try Git.performItem(.deleteTagEverywhere("everywhere-tag"),at:repo.path) }
    XCTAssertEqual(try git(["tag","--list","everywhere-tag"]),"everywhere-tag")
    // Push sends the tag to every remote, never forcing over a different tag of the same name.
    _ = try git(["remote","set-url","spare",spare.path]); _ = try git(["tag","pushed-everywhere"])
    XCTAssertEqual(try Git.performItem(.pushTagEverywhere("pushed-everywhere"),at:repo.path).output,"Pushed to backup, origin, spare.")
    for remote in [backup, origin, spare] { XCTAssertEqual(try git(["rev-parse","refs/tags/pushed-everywhere"],at:remote),try git(["rev-parse","refs/tags/pushed-everywhere"])) }
    _ = try git(["tag","-f","pushed-everywhere","HEAD~0^{tree}"]) 
    fails("could not push the tag to backup") { _ = try Git.performItem(.pushTagEverywhere("pushed-everywhere"),at:repo.path) }
    _ = try git(["remote","remove","backup"]); _ = try git(["remote","remove","spare"])
    XCTAssertEqual(try Git.performItem(.deleteTagEverywhere("everywhere-tag"),at:repo.path).output,"Deleted locally. No remote had this tag.")
    let stale = try Git.signature(at:repo.path); _ = try git(["tag","changed"])
    fails("repository changed") { _ = try Git.performItem(.pushTag("changed"),at:repo.path,expectedSignature:stale) }
    _ = try git(["clone",origin.path,producer.path]); try configure(producer)
    _ = try git(["switch","feature"],at:producer)
    let remote1 = try commit("remote-one",at:producer); _ = try git(["push","origin","feature"],at:producer)
    _ = try Git.performItem(.pullBranch("feature"),at:repo.path)
    let trees = try Git.worktrees(at:repo.path)
    let workspace = trees.first { $0.branch == "refs/heads/feature" }!
    XCTAssertEqual(try git(["rev-parse","HEAD"],at:URL(fileURLWithPath:workspace.path)),remote1)
    XCTAssertEqual(try git(["symbolic-ref","--short","HEAD"]),"main")
    XCTAssertEqual(try git(["rev-parse","HEAD"]),root)
    XCTAssertEqual(try String(contentsOf:repo.appendingPathComponent("untracked.txt")),"keep local edits")
    let workspaceURL = URL(fileURLWithPath:workspace.path)
    let localTip = try commit("local-only",at:workspaceURL)
    _ = try commit("remote-two",at:producer); _ = try git(["push","origin","feature"],at:producer)
    fails("fast-forward") { _ = try Git.performItem(.pullBranch("feature"),at:repo.path) }
    XCTAssertEqual(try git(["rev-parse","HEAD"],at:workspaceURL),localTip)
    let publishedTip = try git(["rev-parse","refs/heads/feature"],at:origin)
    fails("rejected") { _ = try Git.performItem(.pushBranch("feature"),at:repo.path) }
    XCTAssertEqual(try git(["rev-parse","refs/heads/feature"],at:origin),publishedTip)
    try "preserve".write(to:workspaceURL.appendingPathComponent("dirty.txt"),atomically:true,encoding:.utf8)
    fails("local changes") { _ = try Git.performItem(.pullBranch("feature"),at:repo.path) }
    _ = try Git.performItem(.renameBranch(old:"feature",new:"renamed"),at:repo.path)
    let renamed = try Git.worktrees(at:repo.path).first { $0.path == workspace.path }!
    XCTAssertEqual(renamed.branch,"refs/heads/renamed"); XCTAssertEqual(renamed.assignedBranch,"refs/heads/renamed")
    XCTAssertTrue(renamed.associationIssue == nil)
    XCTAssertEqual(try String(contentsOf:workspaceURL.appendingPathComponent("dirty.txt")),"preserve")
    XCTAssertEqual(try git(["rev-parse","HEAD"],at:workspaceURL),localTip)
    _ = try Git.performItem(.renameBranch(old:"main",new:"trunk"),at:repo.path)
    XCTAssertEqual(try git(["symbolic-ref","--short","HEAD"]),"trunk")
    XCTAssertTrue(try Git.worktrees(at:repo.path).first { $0.isMain }?.associationIssue == nil)
    // A fresh remote-only name materializes one local branch/workspace on Pull.
    _ = try git(["branch","remote-only"],at:producer); _ = try git(["push","origin","remote-only"],at:producer)
    _ = try Git.performItem(.pullBranch("remote-only"),at:repo.path)
    XCTAssertEqual(try Git.worktrees(at:repo.path).filter { $0.branch == "refs/heads/remote-only" }.count,1)
    XCTAssertEqual(try git(["symbolic-ref","--short","HEAD"]),"trunk")
    // No origin: fail without modifying refs or creating a workspace.
    _ = try git(["remote","remove","origin"])
    fails("origin") { _ = try Git.performItem(.pushBranch("trunk"),at:repo.path) }
    try checkPullWithSwitchedWorkspace()
    print("PASS: item pushes target one branch/tag only, preserve annotated tags, reject stale state; pulls fast-forward the selected workspace only, reject divergence/dirty files; rename preserves workspace binding and edits")
}

// Reproduce a main-bound folder switched externally to prod. Pull must update
// origin/main and unused local main while preserving every byte of prod's edits.
private func checkPullWithSwitchedWorkspace() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphSwitchedPull-" + UUID().uuidString)
    let repo = base.appendingPathComponent("repo"), origin = base.appendingPathComponent("origin.git"), producer = base.appendingPathComponent("producer")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    func git(_ args: [String], at url: URL? = nil) throws -> String { try Git.string(args, at: (url ?? repo).path) }
    func configure(_ url: URL) throws {
        for (key, value) in [("user.name", "Pull Checks"), ("user.email", "pull@example.invalid"), ("commit.gpgsign", "false"), ("core.hooksPath", "/dev/null")] {
            _ = try git(["config", key, value], at: url)
        }
    }
    _ = try git(["init", "-b", "main"]); try configure(repo)
    try "root\n".write(to: repo.appendingPathComponent("tracked.txt"), atomically: true, encoding: .utf8)
    _ = try git(["add", "."]); _ = try git(["commit", "-m", "Root"])
    let root = try git(["rev-parse", "HEAD"])
    _ = try git(["init", "--bare", origin.path]); _ = try git(["remote", "add", "origin", origin.path]); _ = try git(["push", "origin", "main"])
    _ = try Git.worktrees(at: repo.path) // Persist original main association.
    let association = repo.appendingPathComponent(".git/gitgraph-lite-workspaces.json")
    let bindingBefore = try Data(contentsOf: association)
    _ = try git(["switch", "-c", "prod"])
    try "local prod edits\n".write(to: repo.appendingPathComponent("tracked.txt"), atomically: true, encoding: .utf8)
    try "keep me".write(to: repo.appendingPathComponent("untracked.txt"), atomically: true, encoding: .utf8)
    let indexBefore = try Data(contentsOf: repo.appendingPathComponent(".git/index"))
    _ = try git(["clone", "-b", "main", origin.path, producer.path]); try configure(producer)
    try "remote main edits\n".write(to: producer.appendingPathComponent("tracked.txt"), atomically: true, encoding: .utf8)
    _ = try git(["commit", "-am", "Remote main"], at: producer)
    let remote = try git(["rev-parse", "HEAD"], at: producer)
    _ = try git(["push", "origin", "main"], at: producer)
    _ = try git(["branch", "unrelated"], at: producer); _ = try git(["push", "origin", "unrelated"], at: producer)
    _ = try git(["tag", "keep-local-tag"])
    _ = try git(["tag", "remote-unrelated"], at: producer); _ = try git(["push", "origin", "refs/tags/remote-unrelated"], at: producer)
    _ = try git(["config", "fetch.prune", "true"]); _ = try git(["config", "fetch.pruneTags", "true"])
    let trees = try Git.worktrees(at: repo.path)
    XCTAssertTrue(Git.canPullWithoutEditingWorkspace("main", worktrees: trees))
    _ = try Git.performItem(.pullBranch("main"), at: repo.path, expectedSignature: Git.signature(at: repo.path))
    XCTAssertEqual(try git(["rev-parse", "refs/heads/main"]), remote)
    XCTAssertEqual(try git(["rev-parse", "refs/remotes/origin/main"]), remote)
    XCTAssertEqual(try git(["symbolic-ref", "--short", "HEAD"]), "prod")
    XCTAssertEqual(try git(["tag", "--list"]), "keep-local-tag")
    XCTAssertEqual(try git(["rev-parse", "HEAD"]), root)
    XCTAssertEqual(try String(contentsOf: repo.appendingPathComponent("tracked.txt")), "local prod edits\n")
    XCTAssertEqual(try String(contentsOf: repo.appendingPathComponent("untracked.txt")), "keep me")
    XCTAssertEqual(try Data(contentsOf: repo.appendingPathComponent(".git/index")), indexBefore)
    XCTAssertEqual(try Data(contentsOf: association), bindingBefore)
    XCTAssertEqual(try Git.worktrees(at: repo.path).count, 1)
    XCTAssertTrue((try? git(["show-ref", "--verify", "refs/remotes/origin/unrelated"])) == nil)
    let divergent = try git(["commit-tree", "HEAD^{tree}", "-p", root, "-m", "Local main divergence"])
    _ = try git(["update-ref", "refs/heads/main", divergent])
    do { _ = try Git.performItem(.pullBranch("main"), at: repo.path); preconditionFailure("Divergence must be refused") }
    catch { XCTAssertTrue(error.localizedDescription.contains("fast-forward")) }
    XCTAssertEqual(try git(["rev-parse", "refs/heads/main"]), divergent)
    // A second real worktree on main must prevent the metadata-only bypass.
    _ = try git(["worktree", "add", base.appendingPathComponent("main-worktree").path, "main"])
    XCTAssertTrue(!Git.canPullWithoutEditingWorkspace("main", worktrees: try Git.worktrees(at: repo.path)))
    do { _ = try Git.performItem(.pullBranch("main"), at: repo.path); preconditionFailure("Occupied association must be refused") }
    catch { XCTAssertTrue(error.localizedDescription.contains("worktree")) }
    XCTAssertEqual(try git(["rev-parse", "refs/heads/main"]), divergent)
    print("PASS: Pull updates remote and unused local main despite a folder switched to prod; preserves dirty files, index, HEAD, worktree list and bindings; rejects divergence and an occupied main")
}

func checkBranchDeletion() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphBranchDelete-" + UUID().uuidString)
    let repo = base.appendingPathComponent("repo"), origin = base.appendingPathComponent("origin.git")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    func git(_ args: [String], at location: URL? = nil) throws -> String { try Git.string(args, at: (location ?? repo).path) }
    _ = try git(["init","-b","main"])
    for (k,v) in [("user.name","Delete Checks"),("user.email","delete@example.invalid"),("commit.gpgsign","false"),("core.hooksPath","/dev/null")] { _ = try git(["config",k,v]) }
    _ = try git(["commit","--allow-empty","-m","root"])
    _ = try git(["init","--bare",origin.path]); _ = try git(["remote","add","origin",origin.path])
    _ = try git(["branch","merged"]); _ = try git(["switch","-c","unmerged"]); _ = try git(["commit","--allow-empty","-m","only here"]); _ = try git(["switch","main"])
    _ = try git(["push","origin","merged","unmerged"])
    _ = try Git.performItem(.deleteLocalBranch("merged", force: false), at: repo.path)
    XCTAssertEqual(try git(["branch","--list","merged"]), "")
    XCTAssertEqual(try git(["ls-remote","--heads","origin","merged"]).isEmpty, false)
    var refused = false
    do { _ = try Git.performItem(.deleteLocalBranch("unmerged", force: false), at: repo.path) } catch { refused = error.localizedDescription.contains("not fully merged") }
    XCTAssertTrue(refused)
    _ = try Git.performItem(.deleteLocalBranch("unmerged", force: true), at: repo.path)
    XCTAssertEqual(try git(["branch","--list","unmerged"]), "")
    var occupied = false
    do { _ = try Git.performItem(.deleteLocalBranch("main", force: true), at: repo.path) } catch { occupied = error.localizedDescription.contains("has a worktree") }
    XCTAssertTrue(occupied)
    _ = try Git.performItem(.deleteRemoteBranch(remote: "origin", branch: "merged"), at: repo.path)
    XCTAssertEqual(try git(["ls-remote","--heads","origin","merged"]), "")
    XCTAssertEqual(try git(["ls-remote","--heads","origin","unmerged"]).isEmpty, false)
    // Delete Branch on the name: local then origin; unmerged stays refused unless forced.
    _ = try git(["branch","both"]); _ = try git(["push","origin","both"])
    XCTAssertEqual(try Git.performItem(.deleteBranchEverywhere("both", force: false), at: repo.path).output, "Deleted locally and on origin.")
    XCTAssertEqual(try git(["branch","--list","both"]), ""); XCTAssertEqual(try git(["ls-remote","--heads","origin","both"]), "")
    _ = try git(["switch","-c","risky"]); _ = try git(["commit","--allow-empty","-m","risky"]); _ = try git(["switch","main"]); _ = try git(["push","origin","risky"])
    var kept = false
    do { _ = try Git.performItem(.deleteBranchEverywhere("risky", force: false), at: repo.path) } catch { kept = error.localizedDescription.contains("not fully merged") }
    XCTAssertTrue(kept); XCTAssertEqual(try git(["ls-remote","--heads","origin","risky"]).isEmpty, false)
    XCTAssertEqual(try Git.performItem(.deleteBranchEverywhere("risky", force: true), at: repo.path).output, "Deleted locally and on origin.")
    _ = try git(["push","origin","main:only-remote"])
    XCTAssertEqual(try Git.performItem(.deleteBranchEverywhere("only-remote", force: false), at: repo.path).output, "Deleted on origin.")
    print("PASS: Delete Branch removes local then origin, keeps both when unmerged unless forced; Delete Local Branch refuses unmerged unless forced and never a branch with a worktree; Delete on Remote removes only that remote branch")
}

func checkPullRequestTags() throws {
    XCTAssertEqual(Git.pullRequestNumber(in: "feat(x): thing (Refs #1355) (#1363)"), 1363)
    XCTAssertEqual(Git.pullRequestNumber(in: "Merge pull request #42 from someone/branch"), 42)
    XCTAssertTrue(Git.pullRequestNumber(in: "fix: mention #12 in passing") == nil)
    XCTAssertTrue(Git.pullRequestNumber(in: "Merge branch 'main' into prod") == nil)
    let base = FileManager.default.temporaryDirectory.appendingPathComponent("GitGraphPullRequestTags-" + UUID().uuidString)
    let repo = base.appendingPathComponent("repo"), origin = base.appendingPathComponent("origin.git")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    func git(_ args: [String], at location: URL? = nil) throws -> String { try Git.string(args, at: (location ?? repo).path) }
    func commit(_ subject: String) throws -> String {
        try subject.write(to: repo.appendingPathComponent(UUID().uuidString + ".txt"), atomically: true, encoding: .utf8)
        _ = try git(["add", "."]); _ = try git(["commit", "-m", subject]); return try git(["rev-parse", "HEAD"])
    }
    _ = try git(["init", "-b", "main"])
    for (key, value) in [("user.name", "PR Checks"), ("user.email", "pr@example.invalid"), ("commit.gpgsign", "false"), ("tag.gpgsign", "false"), ("core.hooksPath", "/dev/null")] { _ = try git(["config", key, value]) }
    let root = try commit("root")
    let one = try commit("feat: one (#1)")
    let two = try commit("feat: two (#2)")
    _ = try git(["checkout", "-b", "side"]); _ = try commit("inside a merged branch (#9)")
    _ = try git(["checkout", "main"]); _ = try git(["merge", "--no-ff", "-m", "Merge pull request #3 from someone/side", "side"])
    let three = try git(["rev-parse", "HEAD"])
    _ = try commit("chore: no pull request")
    _ = try git(["init", "--bare", origin.path]); _ = try git(["remote", "add", "origin", origin.path])
    _ = try git(["push", "origin", "main"]); try Git.fetchAll(at: repo.path)
    XCTAssertEqual(try Git.missingPullRequestTags(at: repo.path), []) // no prNNNN tag yet: not the convention
    _ = try git(["tag", "pr1", one]); _ = try git(["tag", "release-1", root])
    let missing = try Git.missingPullRequestTags(at: repo.path)
    XCTAssertEqual(missing.map(\.name), ["pr3", "pr2"])
    XCTAssertEqual(missing.map(\.commit), [three, two])
    _ = try Git.publishPullRequestTags(missing, at: repo.path)
    for (name, sha) in [("pr2", two), ("pr3", three)] {
        XCTAssertEqual(try git(["rev-parse", "refs/tags/" + name]), sha)
        XCTAssertEqual(try git(["cat-file", "-t", "refs/tags/" + name]), "commit")
        XCTAssertEqual(try git(["rev-parse", "refs/tags/" + name], at: origin), sha)
    }
    XCTAssertTrue(try git(["tag", "-l", "pr1"], at: origin).isEmpty)
    XCTAssertEqual(try Git.missingPullRequestTags(at: repo.path), [])
    // Origin already holds pr4 elsewhere: the atomic push refuses, nothing is pushed or created, nothing is forced.
    let four = try commit("feat: four (#4)"), five = try commit("feat: five (#5)")
    _ = try git(["push", "origin", "main", root + ":refs/tags/pr4"])
    let pending = try Git.missingPullRequestTags(at: repo.path)
    XCTAssertEqual(pending.map(\.name), ["pr5", "pr4"]); XCTAssertEqual(pending.map(\.commit), [five, four])
    do { _ = try Git.publishPullRequestTags(pending, at: repo.path); preconditionFailure("Expected a refused push") } catch {}
    XCTAssertEqual(try git(["rev-parse", "refs/tags/pr4"], at: origin), root)
    XCTAssertTrue(try git(["tag", "-l", "pr5"], at: origin).isEmpty && git(["tag", "-l", "pr4", "pr5"]).isEmpty)
    print("PASS: prNNNN tags for merged pull requests on main: GitHub merge and squash subjects, first parents only, existing names kept, atomic push to origin then local lightweight tags, refusal changes nothing")
}
