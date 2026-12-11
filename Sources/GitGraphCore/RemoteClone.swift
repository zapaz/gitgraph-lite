import Foundation

/// Cloning a remote repository: File ▸ Open URL… with Clone locally clones it into the clone folder, then opens the copy.
public enum RemoteClone {
    public static let folderKey = "cloneFolder"
    /// Where clones go unless the user picked another folder: ~/DEV.
    public static var defaultFolder: String { NSHomeDirectory() + "/DEV" }

    /// The remembered clone folder, ~/DEV at first.
    public static func folder(_ defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: folderKey).flatMap { $0.isEmpty ? nil : $0 } ?? defaultFolder
    }

    /// True for the URL forms Git clones over the network: https://, http://, ssh://, git://, and [user@]host:owner/repo.
    /// The SSH user is optional: ~/.ssh/config can set it, and the host can be an alias defined there.
    public static func isRemoteURL(_ text: String) -> Bool {
        let url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !url.contains(where: \.isWhitespace) else { return false }
        if let scheme = ["https://", "http://", "ssh://", "git://", "file://"].first(where: { url.lowercased().hasPrefix($0) }) {
            // A host, then a path: https://host/owner/repo.
            let rest = url.dropFirst(scheme.count).split(separator: "/")
            return rest.count >= 2 && repositoryName(url) != nil
        }
        // scp-like SSH form: [user@]host:path, with no slash before the colon and a host after any "@".
        guard let colon = url.firstIndex(of: ":") else { return false }
        let login = url[..<colon], host = login.split(separator: "@", omittingEmptySubsequences: false).last ?? ""
        return !login.contains("/") && !login.hasPrefix("@") && !host.isEmpty && login.filter({ $0 == "@" }).count <= 1 && url.index(after: colon) < url.endIndex && repositoryName(url) != nil
    }

    /// The folder name Git gives a clone: the URL's last path part without ".git".
    public static func repositoryName(_ text: String) -> String? {
        var url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while url.hasSuffix("/") { url.removeLast() }
        if url.hasSuffix(".git") { url.removeLast(4) }
        let last = url.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? ""
        return last.isEmpty || last == "." || last == ".." || last.contains("@") ? nil : last
    }

    /// The folder a clone of `url` lands in, inside `folder`.
    public static func destination(_ url: String, in folder: String) -> String? {
        repositoryName(url).map { URL(fileURLWithPath: expand(folder)).appendingPathComponent($0).standardizedFileURL.path }
    }

    static func expand(_ folder: String) -> String {
        let trimmed = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == "~" ? NSHomeDirectory() : trimmed.hasPrefix("~/") ? NSHomeDirectory() + trimmed.dropFirst() : trimmed
    }

    public enum Outcome: Equatable { case cloned(String), existing(String) }

    /// Clones `url` into `folder` (created if needed) and returns the new repository's path.
    /// A folder already there that is a clone of the same URL is reused as is; any other folder there is an error.
    /// Credentials come from the user's own Git setup: SSH keys and agent, or the HTTPS credential helper.
    public static func clone(_ url: String, into folder: String) throws -> Outcome {
        let url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isRemoteURL(url), let target = destination(url, in: folder) else {
            throw GitError(message: "Not a repository URL. Use an SSH URL such as [user@]host:owner/repo.git, or an HTTPS URL such as https://github.com/owner/repo.git.")
        }
        let parent = (target as NSString).deletingLastPathComponent
        if FileManager.default.fileExists(atPath: target) {
            let origin = try? Git.string(["remote", "get-url", "origin"], at: target)
            if let origin, sameRemote(origin, url) { return .existing(target) }
            throw GitError(message: "\(target) already exists and is not a clone of this URL. Choose another folder.")
        }
        try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        // No terminal to answer SSH: never prompt, and accept a host seen for the first time.
        var environment: [String: String] = [:]
        if ProcessInfo.processInfo.environment["GIT_SSH_COMMAND"] == nil, (try? Git.string(["config", "--global", "core.sshCommand"], at: parent))?.isEmpty ?? true {
            environment["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
        }
        _ = try Git.run(["clone", "--no-recurse-submodules", "--", url, target], at: parent, environment: environment)
        return .cloned(target)
    }

    /// Ignore scheme/host case and a trailing ".git" or slash, but preserve paths and users.
    static func sameRemote(_ a: String, _ b: String) -> Bool {
        func key(_ s: String) -> String {
            var s = s.trimmingCharacters(in: .whitespacesAndNewlines)
            while s.hasSuffix("/") { s.removeLast() }
            if s.hasSuffix(".git") { s.removeLast(4) }
            if s.contains("://"), var url = URLComponents(string: s) {
                url.scheme = url.scheme?.lowercased()
                url.host = url.host?.lowercased()
                return url.string ?? s
            }
            // scp-like SSH: only the host after the optional user is case-insensitive.
            if let colon = s.firstIndex(of: ":") {
                let hostStart = s[..<colon].lastIndex(of: "@").map { s.index(after: $0) } ?? s.startIndex
                return String(s[..<hostStart]) + s[hostStart..<colon].lowercased() + s[colon...]
            }
            return s
        }
        return key(a) == key(b)
    }
}
