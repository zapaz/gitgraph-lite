import Foundation

/// A remote repository opened from its URL without a local clone.
/// The app keeps a history-only copy (no files, file contents fetched only when a diff needs them) in its own folder.
/// Its branches are origin's branches; every action changes origin directly, then the copy follows.
public enum RemoteView {
    public static let urlKey = "gitgraph.remoteurl"
    /// Where history-only copies live: ~/Library/Application Support/GitGraph Lite/Remote.
    public static var storeFolder: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.path ?? NSHomeDirectory() + "/Library/Application Support"
        return base + "/GitGraph Lite/Remote"
    }

    /// The URL of a remote view, nil for an ordinary repository.
    public static func url(at path: String) -> String? {
        guard let value = try? Git.string(["config", "--get", urlKey], at: path), !value.isEmpty else { return nil }
        return value
    }

    /// host/owner/repo.git under the store folder, from any SSH or HTTPS URL form.
    public static func storePath(for text: String, in store: String = storeFolder) -> String? {
        guard RemoteClone.isRemoteURL(text) else { return nil }
        var url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = url.range(of: "://") { url = String(url[scheme.upperBound...]) }
        while url.hasSuffix("/") { url.removeLast() }
        if url.hasSuffix(".git") { url.removeLast(4) }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let parts = url.split(whereSeparator: { $0 == "/" || $0 == ":" }).enumerated().compactMap { index, part -> String? in
            // Drop "user@" in front of the host.
            let piece = index == 0 ? String(part.split(separator: "@").last ?? part) : String(part)
            let clean = String(piece.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
            return clean.isEmpty || clean == "." || clean == ".." ? nil : clean
        }
        guard parts.count >= 2 else { return nil }
        return URL(fileURLWithPath: store).appendingPathComponent(parts.joined(separator: "/") + ".git").path
    }

    /// Opens `url`: creates the history-only copy the first time, otherwise fetches it. Returns its path.
    public static func open(_ text: String, store: String = storeFolder) throws -> String {
        let url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let path = storePath(for: url, in: store) else {
            throw GitError(message: "Not a repository URL. Use [user@]host:owner/repo.git (SSH) or https://host/owner/repo.git (HTTPS).")
        }
        if FileManager.default.fileExists(atPath: path) {
            if let known = self.url(at: path), RemoteClone.sameRemote(known, url) { try update(at: path); return path }
            // A copy left half-made by an interrupted first open: start again.
            try FileManager.default.removeItem(atPath: path)
        }
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        do {
            _ = try Git.run(["init", "--bare", "--quiet"], at: path)
            _ = try Git.run(["remote", "add", "origin", "--", url], at: path)
            for (key, value) in [("remote.origin.promisor", "true"), ("remote.origin.partialclonefilter", "blob:none"),
                                 ("remote.origin.tagOpt", "--tags"), ("remote.origin.pruneTags", "true"), ("fetch.prune", "true")] {
                _ = try Git.run(["config", key, value], at: path)
            }
            // No terminal to answer SSH: never prompt, and accept a host seen for the first time.
            if (try? Git.string(["config", "--global", "core.sshCommand"], at: path))?.isEmpty ?? true, ProcessInfo.processInfo.environment["GIT_SSH_COMMAND"] == nil {
                _ = try Git.run(["config", "core.sshCommand", "ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"], at: path)
            }
            _ = try Git.run(["fetch", "--quiet", "--filter=blob:none", "origin"], at: path)
            _ = try? Git.run(["remote", "set-head", "origin", "--auto"], at: path)
            // Written last: a copy without it is unfinished and is rebuilt next time.
            _ = try Git.run(["config", urlKey, url], at: path)
        } catch {
            try? FileManager.default.removeItem(atPath: path)
            throw error
        }
        return path
    }

    /// Fetches every branch and tag from origin, dropping those deleted there.
    public static func update(at path: String) throws {
        _ = try Git.run(["fetch", "--quiet", "--prune", "--prune-tags", "origin"], at: path)
    }

    /// Origin's branches, default branch first.
    public static func branches(at path: String) throws -> [String] {
        let names = try Git.string(["for-each-ref", "--format=%(refname)", "refs/remotes/origin"], at: path).split(separator: "\n")
            .map { String($0.dropFirst("refs/remotes/origin/".count)) }.filter { !$0.isEmpty && $0 != "HEAD" }
        let main = defaultBranch(at: path)
        return names.filter { $0 == main } + names.filter { $0 != main }.sorted()
    }
    public static func defaultBranch(at path: String) -> String? {
        guard let head = try? Git.string(["symbolic-ref", "--quiet", "refs/remotes/origin/HEAD"], at: path) else {
            return ["main", "master"].first { (try? Git.run(["rev-parse", "--verify", "--quiet", "refs/remotes/origin/" + $0], at: path)) != nil }
        }
        return String(head.dropFirst("refs/remotes/origin/".count))
    }

    // MARK: Actions on origin

    private static func push(_ refspecs: [String], leases: [String], at path: String) throws {
        _ = try Git.run(["-c", "push.followTags=false", "-c", "remote.origin.mirror=false", "-c", "push.recurseSubmodules=no", "push", "--porcelain", "--atomic"]
                        + leases.map { "--force-with-lease=" + $0 } + ["--", "origin"] + refspecs, at: path)
    }
    private static func tip(_ branch: String, at path: String) throws -> String {
        guard let sha = try? Git.string(["rev-parse", "--verify", "--quiet", "refs/remotes/origin/\(branch)^{commit}"], at: path) else {
            throw GitError(message: "Branch \(branch) no longer exists on origin. Refresh and try again.")
        }
        return sha
    }
    private static func requireAbsent(branch name: String, at path: String) throws {
        try Git.validateBranch(name, at: path)
        if (try? Git.run(["rev-parse", "--verify", "--quiet", "refs/remotes/origin/" + name], at: path)) != nil {
            throw GitError(message: "Branch \(name) already exists on origin.")
        }
    }

    /// A new branch on origin at `commit`. Refused if origin already has it.
    public static func createBranch(_ name: String, at commit: String, path: String) throws {
        try requireAbsent(branch: name, at: path)
        try push(["\(commit):refs/heads/\(name)"], leases: ["refs/heads/\(name):"], at: path)
    }

    /// A lightweight tag on origin at `commit`, then here.
    public static func addTag(_ name: String, at commit: String, path: String) throws {
        guard !name.isEmpty, !name.hasPrefix("-") else { throw GitError(message: "Enter a valid tag name.") }
        _ = try Git.run(["check-ref-format", "refs/tags/" + name], at: path)
        if (try? Git.run(["rev-parse", "--verify", "--quiet", "refs/tags/" + name], at: path)) != nil { throw GitError(message: "Tag \(name) already exists.") }
        try push(["\(commit):refs/tags/\(name)"], leases: ["refs/tags/\(name):"], at: path)
        _ = try Git.run(["update-ref", "refs/tags/" + name, commit, ""], at: path)
    }

    /// One atomic push: the new name is created and the old one deleted, or neither.
    public static func renameBranch(_ old: String, to new: String, path: String) throws {
        let sha = try tip(old, at: path)
        try requireAbsent(branch: new, at: path)
        try push(["\(sha):refs/heads/\(new)", ":refs/heads/\(old)"], leases: ["refs/heads/\(old):\(sha)", "refs/heads/\(new):"], at: path)
    }

    /// A merge commit on `branch` (always, like --no-ff), built here and pushed. Conflicts are refused: they need a local clone.
    public static func merge(_ commit: String, name: String, into branch: String, path: String) throws -> String {
        try update(at: path)
        let base = try tip(branch, at: path)
        if (try? Git.run(["merge-base", "--is-ancestor", commit, base], at: path)) != nil {
            throw GitError(message: "Already merged: \(branch) contains this commit.")
        }
        let tree = try mergeTree(["--write-tree", base, commit], at: path)
        let merged = try Git.string(["commit-tree", tree, "-p", base, "-p", commit, "-m", "Merge \(name) into \(branch)"], at: path)
        try push(["\(merged):refs/heads/\(branch)"], leases: ["refs/heads/\(branch):\(base)"], at: path)
        return merged
    }

    /// The commit's change replayed on `branch`, author and message kept, then pushed. Merge commits and conflicts are refused.
    public static func cherryPick(_ commit: String, onto branch: String, path: String) throws -> String {
        try update(at: path)
        let parents = try Git.string(["show", "-s", "--format=%P", commit, "--"], at: path).split(separator: " ").map(String.init)
        guard parents.count == 1 else { throw GitError(message: "Only a commit with one parent can be cherry-picked on a remote repository.") }
        let base = try tip(branch, at: path)
        let tree = try mergeTree(["--write-tree", "--merge-base=" + parents[0], base, commit], at: path)
        if tree == (try Git.string(["rev-parse", base + "^{tree}"], at: path)) {
            throw GitError(message: "Nothing to apply: \(branch) already has this change.")
        }
        let info = try Git.string(["show", "-s", "--format=%an%x00%ae%x00%ad", "--date=raw", commit, "--"], at: path).components(separatedBy: "\0")
        let message = try Git.string(["show", "-s", "--format=%B", commit, "--"], at: path)
        let author = info.count == 3 ? ["GIT_AUTHOR_NAME": info[0], "GIT_AUTHOR_EMAIL": info[1], "GIT_AUTHOR_DATE": info[2]] : [:]
        let picked = String(decoding: try Git.run(["commit-tree", tree, "-p", base, "-m", message], at: path, environment: author), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        try push(["\(picked):refs/heads/\(branch)"], leases: ["refs/heads/\(branch):\(base)"], at: path)
        return picked
    }

    private static func mergeTree(_ args: [String], at path: String) throws -> String {
        do {
            return try Git.string(["merge-tree", "--no-messages", "--name-only"] + args, at: path)
                .split(separator: "\n").first.map(String.init) ?? ""
        } catch let error as GitError where error.message.isEmpty {
            // Conflicts end merge-tree with no error text; a real failure (such as the network) keeps its own.
            throw GitError(message: "Conflicts: this change cannot be applied without editing files. Clone the repository locally to resolve them.")
        }
    }
}
