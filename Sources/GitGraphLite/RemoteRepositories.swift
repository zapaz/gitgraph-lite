import AppKit
import GitGraphCore

/// Remote repositories: Open URL shows one without a local clone (its actions change origin directly);
/// Clone from URL makes a real local clone in the clone folder (~/DEV at first).
extension Controller {
    func labeledRow(_ name: String, _ control: NSView) -> NSView {
        let label = NSTextField(labelWithString: name); label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: 48).isActive = true
        let line = NSStackView(views: [label, control]); line.spacing = 6; return line
    }
    /// The URL to propose: the remote repository shown, else a repository URL in the clipboard.
    func proposedURL() -> String {
        if let url = repository?.remoteURL { return url }
        let pasted = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return RemoteClone.isRemoteURL(pasted) ? pasted : ""
    }

    /// Runs long work (network) off the main thread behind `popup`, then opens the repository at the returned path.
    private func runAndOpen(_ popup: ActionPopup, running: String, ask: @escaping () -> Void, success: @escaping (String) -> String, work: @escaping () throws -> String) {
        guard !operationRunning else { popup.showFailure("Another Git action is still running. Wait for it to finish, then try again.", back: ask); return }
        operationRunning = true; spinner.startAnimation(nil); footer.stringValue = running + "…"
        popup.showRunning(running + "…")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result(catching: work)
            DispatchQueue.main.async { [weak self, weak popup] in
                guard let self else { return }
                self.operationRunning = false; self.spinner.stopAnimation(nil)
                switch result {
                case .success(let path):
                    popup?.showSuccess(success(path), facts: [.init(label: "Folder", value: path)])
                    self.open(path)
                case .failure(let error):
                    self.footer.stringValue = running + " failed."
                    popup?.showFailure(error.localizedDescription, back: ask)
                }
            }
        }
    }

    /// Open repo ▸ Open URL…: the repository's history, without a local clone.
    @objc func openURL() {
        guard !operationRunning else { return }
        let url = nameField("git@github.com:owner/repo.git or https://…", value: proposedURL())
        let popup = ActionPopup(title: "Open URL", detail: "SSH or HTTPS. Only the history is downloaded, no files. Actions change the remote repository directly.",
                                controls: [labeledRow("URL", url)], required: [url], width: 460, parent: window)
        popup.copy = { [weak self] in self?.copyText($0) }
        var ask: (() -> Void)!
        let start = { [weak self, weak popup] in
            guard let self, let popup else { return }
            let address = url.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard RemoteClone.isRemoteURL(address) else {
                popup.showFailure("Not a repository URL. Use git@host:owner/repo.git (SSH) or https://host/owner/repo.git (HTTPS).", back: ask); return
            }
            self.runAndOpen(popup, running: "Fetching history of \(RemoteClone.repositoryName(address) ?? address)", ask: ask, success: { _ in "Opened." }) {
                try RemoteView.open(address)
            }
        }
        ask = { [weak popup] in popup?.askInput(confirm: "Open", focus: url, action: start) }
        ask()
    }

    /// Open repo ▸ Clone from URL…: a real clone into the clone folder (~/DEV at first), then opened.
    @objc func cloneFromURL() {
        guard !operationRunning else { return }
        let url = nameField("git@github.com:owner/repo.git or https://…", value: proposedURL())
        let home = NSHomeDirectory(), saved = RemoteClone.folder()
        let folder = nameField("Clone folder", value: saved.hasPrefix(home + "/") ? "~" + saved.dropFirst(home.count) : saved)
        let popup = ActionPopup(title: "Clone from URL", detail: "SSH or HTTPS. The repository is cloned into the folder below, then opened.",
                                controls: [labeledRow("URL", url), labeledRow("Folder", folder)], required: [url, folder], width: 460, parent: window)
        popup.copy = { [weak self] in self?.copyText($0) }
        var ask: (() -> Void)!
        let start = { [weak self, weak popup] in
            guard let self, let popup else { return }
            let address = url.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), into = folder.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard RemoteClone.isRemoteURL(address) else {
                popup.showFailure("Not a repository URL. Use git@host:owner/repo.git (SSH) or https://host/owner/repo.git (HTTPS).", back: ask); return
            }
            UserDefaults.standard.set(into, forKey: RemoteClone.folderKey)
            var reused = false
            self.runAndOpen(popup, running: "Cloning \(RemoteClone.repositoryName(address) ?? address)", ask: ask, success: { _ in reused ? "Already cloned: opening it." : "Cloned." }) {
                switch try RemoteClone.clone(address, into: into) {
                case .cloned(let path): return path
                case .existing(let path): reused = true; return path
                }
            }
        }
        ask = { [weak popup] in popup?.askInput(confirm: "Clone", focus: url, action: start) }
        ask()
    }

    // MARK: Menus of a remote repository: every action changes origin.

    private var remoteReady: Bool { !loading && !operationRunning }
    private func remoteBranchPicker(_ repo: Repository, excluding: String? = nil) -> NSPopUpButton {
        let picker = NSPopUpButton()
        let names = ((try? RemoteView.branches(at: repo.path)) ?? []).filter { $0 != excluding }
        picker.addItems(withTitles: names)
        return picker
    }

    func remoteCommitMenu(_ commit: Commit, repo: Repository) -> NSMenu {
        let menu = ItemMenuBuilder(kind: .commit, usage: actionUsage, fixedOrder: true)
        menu.add("Add Tag…", id: .addTag, enabled: remoteReady) { [weak self] in
            guard let self else { return }
            let name = self.nameField("Tag name")
            self.actionPopup("Add Tag", facts: [.init(label: "Commit", value: String(commit.id.prefix(10))), .init(label: "On", value: "origin")], controls: [name], required: [name],
                             confirm: "Add Tag", focus: name, running: "Adding tag on origin", git: repo) {
                let tag = DispatchQueue.main.sync { name.stringValue.trimmingCharacters(in: .whitespaces) }
                try RemoteView.addTag(tag, at: commit.id, path: repo.path)
                return ("Tag added on origin.", [.init(label: "Tag", value: tag)], "")
            }
        }
        menu.add("Create Branch…", id: .createBranch, enabled: remoteReady) { [weak self] in
            guard let self else { return }
            let taken = Set(repo.branchGroups.map(\.name))
            let name = self.nameField("Branch name", value: Git.shortBranchName(subject: commit.subject, commit: commit.id, taken: taken))
            self.actionPopup("Create Branch", facts: [.init(label: "Commit", value: String(commit.id.prefix(10))), .init(label: "On", value: "origin")], controls: [name], required: [name],
                             confirm: "Create Branch", focus: name, running: "Creating branch on origin", git: repo) {
                let typed = DispatchQueue.main.sync { name.stringValue.trimmingCharacters(in: .whitespaces) }
                try RemoteView.createBranch(typed, at: commit.id, path: repo.path)
                return ("Branch created on origin.", [.init(label: "Branch", value: typed)], "")
            }
        }
        menu.addSeparator()
        menu.add("Cherry Pick…", id: .cherryPick, enabled: remoteReady && commit.parents.count == 1) { [weak self] in
            guard let self else { return }
            let onto = self.remoteBranchPicker(repo)
            self.actionPopup("Cherry Pick", detail: "The change is applied on the chosen branch of origin. Conflicts are refused.",
                             facts: [.init(label: "Commit", value: String(commit.id.prefix(10)) + "  " + commit.subject)], controls: [self.labeledRow("Onto", onto)],
                             confirm: "Cherry Pick", running: "Cherry-picking on origin", git: repo, width: 420) {
                let branch = DispatchQueue.main.sync { onto.titleOfSelectedItem ?? "" }
                let picked = try RemoteView.cherryPick(commit.id, onto: branch, path: repo.path)
                return ("Commit applied on \(branch).", [.init(label: "Commit", value: picked)], "")
            }
        }
        menu.addSeparator()
        menu.add("Copy Hash", id: .copyHash) { [weak self] in self?.copyPopup("Hash", commit.id) }
        menu.add("Copy Short Hash", id: .copyShortHash) { [weak self] in self?.copyPopup("Short hash", String(commit.id.prefix(10))) }
        menu.add("Copy Subject", id: .copySubject) { [weak self] in self?.copyPopup("Subject", commit.subject) }
        return menu.finish()
    }

    func remoteBranchMenu(reference: String, repo: Repository) -> NSMenu? {
        guard let ref = repo.references.first(where: { $0.name == reference && !$0.symbolic }),
              let group = repo.branchGroups.first(where: { $0.references.contains(reference) }) else { return nil }
        let name = group.name
        let menu = ItemMenuBuilder(kind: .branch, usage: actionUsage, fixedOrder: true)
        menu.add("Merge into…", id: .merge, enabled: remoteReady) { [weak self] in
            guard let self else { return }
            let into = self.remoteBranchPicker(repo, excluding: name)
            self.actionPopup("Merge", detail: "A merge commit is created on the chosen branch of origin. Conflicts are refused.",
                             facts: [.init(label: "Branch", value: name), .init(label: "Commit", value: ref.target)], controls: [self.labeledRow("Into", into)],
                             confirm: "Merge", running: "Merging on origin", git: repo, width: 420) {
                let target = DispatchQueue.main.sync { into.titleOfSelectedItem ?? "" }
                let merged = try RemoteView.merge(ref.target, name: name, into: target, path: repo.path)
                return ("Merged into \(target).", [.init(label: "Commit", value: merged)], "")
            }
        }
        menu.addSeparator()
        menu.add("Rename…", id: .renameBranch, enabled: remoteReady) { [weak self] in
            guard let self else { return }
            let field = self.nameField("New branch name", value: name)
            self.actionPopup("Rename Branch", facts: [.init(label: "On", value: "origin")], controls: [field], required: [field], confirm: "Rename", focus: field, running: "Renaming on origin", git: repo) {
                let new = DispatchQueue.main.sync { field.stringValue.trimmingCharacters(in: .whitespaces) }
                try RemoteView.renameBranch(name, to: new, path: repo.path)
                DispatchQueue.main.sync { [weak self] in
                    guard let self else { return }
                    if self.branchPins.remove(name) != nil { self.branchPins.insert(new); self.saveBranchPins() }
                    if self.branchSelection?.remove(name) != nil { self.branchSelection?.insert(new) }
                }
                return ("Branch renamed on origin.", [.init(label: "Branch", value: new)], "")
            }
        }
        menu.add("Delete…", id: .deleteRemoteBranch, enabled: remoteReady) { [weak self] in
            self?.actionPopup("Delete Branch", facts: [.init(label: "Branch", value: name), .init(label: "From", value: "origin")], confirm: "Delete", running: "Deleting on origin", git: repo) {
                (try Git.performItem(.deleteRemoteBranch(remote: "origin", branch: name), at: repo.path, expectedSignature: repo.signature).output, nil, "")
            }
        }
        menu.addSeparator()
        menu.add("Copy Branch Name", id: .copyBranchName) { [weak self] in self?.copyPopup("Branch", name) }
        return menu.finish()
    }

    func remoteTagMenu(reference: String, repo: Repository) -> NSMenu? {
        guard let ref = repo.references.first(where: { $0.name == reference && $0.isTag }) else { return nil }
        let menu = ItemMenuBuilder(kind: .tag, usage: actionUsage, fixedOrder: true)
        menu.add("Delete Tag", id: .deleteTag, enabled: remoteReady) { [weak self] in
            self?.actionPopup("Delete Tag", facts: [.init(label: "Tag", value: ref.shortName), .init(label: "From", value: "origin")], confirm: "Delete", running: "Deleting tag on origin", git: repo) {
                (try Git.performItem(.deleteTagEverywhere(ref.shortName), at: repo.path, expectedSignature: repo.signature).output, nil, "")
            }
        }
        menu.add("Copy Name", id: .copyTagName) { [weak self] in self?.copyPopup("Tag", ref.shortName) }
        return menu.finish()
    }
}
