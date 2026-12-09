import Foundation

/// A merged pull request on main that has no prNNNN tag yet.
public struct PullRequestTag: Equatable {
    public let name: String
    public let commit: String
    public let subject: String
}

extension Git {
    /// The pull request number GitHub writes when merging: "Merge pull request #12 from …" or a squash title ending in "(#12)".
    public static func pullRequestNumber(in subject: String) -> Int? {
        let patterns = [#"^Merge pull request #([0-9]+) "#, #"\(#([0-9]+)\)\s*$"#]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: subject, range: NSRange(subject.startIndex..., in: subject)),
                  let range = Range(match.range(at: 1), in: subject) else { continue }
            return Int(subject[range])
        }
        return nil
    }

    /// Main's own commits (first parents of the remote main, newest first) whose pull request has no prNNNN tag yet.
    /// Only in a repository that already names tags prNNNN; a name that exists is never moved.
    public static func missingPullRequestTags(at path: String) throws -> [PullRequestTag] {
        let tags = Set(try string(["for-each-ref", "--format=%(refname:short)", "refs/tags"], at: path).split(separator: "\n").map(String.init))
        guard tags.contains(where: { $0.hasPrefix("pr") && $0.count > 2 && $0.dropFirst(2).allSatisfy(\.isNumber) }) else { return [] }
        let candidates = ["refs/remotes/origin/main", "refs/remotes/origin/master", "refs/heads/main", "refs/heads/master"]
        guard let main = candidates.first(where: { (try? run(["rev-parse", "--verify", "--quiet", $0 + "^{commit}"], at: path)) != nil }) else { return [] }
        var found: [PullRequestTag] = [], names = Set<String>()
        for line in try string(["log", "--first-parent", "--format=%H%x1f%s", main], at: path).split(separator: "\n") {
            let parts = line.split(separator: "\u{1f}", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let number = pullRequestNumber(in: String(parts[1])) else { continue }
            let name = "pr\(number)"
            guard !tags.contains(name), names.insert(name).inserted else { continue }
            found.append(PullRequestTag(name: name, commit: String(parts[0]), subject: String(parts[1])))
        }
        return found
    }

    /// Pushes every tag to origin in one atomic push, never forced, then creates them locally.
    /// If origin refuses one, none is pushed and none is created, so the next Refresh offers them again.
    public static func publishPullRequestTags(_ tags: [PullRequestTag], at path: String) throws -> String {
        guard !tags.isEmpty else { return "No tag to create." }
        guard (try? run(["remote", "get-url", "origin"], at: path)) != nil else {
            throw GitError(message: "Configure the origin remote before pushing pull request tags.")
        }
        for tag in tags {
            _ = try run(["check-ref-format", "refs/tags/" + tag.name], at: path)
            _ = try run(["rev-parse", "--verify", "--quiet", tag.commit + "^{commit}"], at: path)
        }
        _ = try run(["-c", "push.followTags=false", "-c", "remote.origin.mirror=false", "-c", "push.recurseSubmodules=no",
                     "push", "--porcelain", "--atomic", "--", "origin"] + tags.map { $0.commit + ":refs/tags/" + $0.name }, at: path)
        for tag in tags where (try? run(["rev-parse", "--verify", "--quiet", "refs/tags/" + tag.name], at: path)) == nil {
            _ = try run(["tag", tag.name, tag.commit], at: path)
        }
        return "Created and pushed to origin: " + tags.map(\.name).joined(separator: ", ") + "."
    }
}
