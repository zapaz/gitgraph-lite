import AppKit
import GitGraphCore

final class Controller: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSWindowDelegate, NSSplitViewDelegate {
    let table = CommitTableView()
    var actionUsage = ActionUsage()
    let recentRepositories = RecentRepositories()
    let fileTable = NSTableView()
    let diffViewer = DiffViewer()
    let message = NSTextView()
    let repoTitle = NSTextField(labelWithString: "GitGraph Lite")
    let repoSubtitle = NSTextField(labelWithString: "A clear view of your history")
    let footer = NSTextField(labelWithString: "Open a local Git repository to begin.")
    let detailTitle = NSTextField(labelWithString: "Select a commit to inspect its changes")
    let fileTitle = NSTextField(labelWithString: "FILES")
    let messageTitle = NSTextField(labelWithString: "DESCRIPTION")
    let search = NSSearchField()
    let branches = NSButton(title: "All branches ▾", target: nil, action: nil)
    let branchPopover = NSPopover()
    var branchPins = Set<String>()
    /// nil shows every branch; a set (empty at first) shows only those and the pins. The Pinned checkbox is remembered across launches.
    static var savedPinnedSelection: Set<String>? { UserDefaults.standard.bool(forKey: "pinnedBranches") ? [] : nil }
    var branchSelection: Set<String>? = Controller.savedPinnedSelection
    let groupingToggle = NSButton(checkboxWithTitle: "Folded", target: nil, action: nil)
    let pinnedBranchesToggle = NSButton(checkboxWithTitle: "Pinned", target: nil, action: nil)
    let diffToggle = NSButton(checkboxWithTitle: "Diff", target: nil, action: nil)
    var showDiff = UserDefaults.standard.object(forKey: "showDiff") as? Bool ?? true
    let currentBranchLabel = NSTextField(labelWithString: "")
    let currentPathLabel = NSTextField(labelWithString: "")
    var currentWorktreeViews: [NSView] = []
    var mainSplit: NSSplitView?
    var detailsPane: NSView?
    let detailsSplit = NSSplitView(), infoSplit = NSSplitView()
    var restoringDividers = false
    var expandedGroups = Set<String>()
    var collapsedGroups = Set<String>()
    var groupsFolded = UserDefaults.standard.object(forKey: "groupCommits") as? Bool ?? true
    var historyGroups: [HistoryGroup] = [] {
        didSet {
            let ids = Set(historyGroups.map(\.id))
            expandedGroups.formIntersection(ids); collapsedGroups.formIntersection(ids)
        }
    }
    var groupHeaders: [Int: HistoryGroup] = [:]
    var groupControls: [Int: HistoryGroup] = [:]
    let spinner = NSProgressIndicator()
    let more = NSButton(title: "Load more", target: nil, action: nil)
    var repository: Repository? { didSet { historyGroupsDirty = true; cachedHistoryProjection = nil; historyRowsDirty = true } }
    var commits: [Commit] = [] { didSet { historySearchIndex = nil; historySearchMatches.removeAll(keepingCapacity: true); historyGroupsDirty = true; cachedHistoryProjection = nil; historyRowsDirty = true } }
    var graph: [GraphRow] = [] { didSet { historyGroupsDirty = true; cachedHistoryProjection = nil; historyRowsDirty = true } }
    var historySearchIndex: HistorySearchIndex?
    var historySearchMatches: [(query: String, indices: [Int])] = []
    var historyGroupsDirty = true
    var historyRowsDirty = true
    var displayedSearchActive = false
    var cachedHistoryProjection: (ids: Set<String>, projection: HistoryProjection)?
    var visibleGraph: [GraphRow] = []
    var labelsByCommit: [String: [ReferenceLabel]] = [:]
    var activeHead: String?
    var visibleIndices: [Int] = []
    var files: [ChangedFile] = []
    var fileRows: [FileTreeRow] = []
    var collapsedDirectories = Set<String>()
    var fileTreeMode = UserDefaults.standard.object(forKey: "fileTreeMode") as? Bool ?? true
    let fileMode = NSSegmentedControl(labels: ["Tree", "Paths"], trackingMode: .selectOne, target: nil, action: nil)
    var limit = 500
    var target: String?
    var base: String?
    var loadID = UUID(), detailID = UUID(), patchID = UUID()
    var loading = false, checking = false, rebuilding = false
    var fetchIssue: String?
    var operationRunning = false { didSet { updateBranchButton() } }
    var detailsRepositoryPath: String?
    var worktreeManager: WorktreeManager?
    var timer: Timer?
    let dateFormatter: DateFormatter = { let f = DateFormatter(); f.locale = .autoupdatingCurrent; f.timeZone = .autoupdatingCurrent; f.dateFormat = "d MMM yyyy HH:mm"; return f }()

    init() {
        // First launch: a large window, 90% of the screen up to 1600 × 1100. Later launches restore the saved frame.
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let size = NSSize(width: max(900, min(1600, screen.width * 0.9)), height: max(600, min(1100, screen.height * 0.9)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "GitGraph Lite"; window.minSize = NSSize(width: 900, height: 600)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        buildUI(); window.center(); window.setFrameAutosaveName("GitGraphLite.main")
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in self?.checkForChanges() }
    }
    required init?(coder: NSCoder) { fatalError() }

    func buildUI() {
        guard let root = window?.contentView else { return }
        let outer = NSStackView(); outer.orientation = .vertical; outer.spacing = 0; outer.alignment = .leading; outer.distribution = .fill
        outer.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(outer)
        NSLayoutConstraint.activate([outer.leadingAnchor.constraint(equalTo: root.leadingAnchor), outer.trailingAnchor.constraint(equalTo: root.trailingAnchor), outer.topAnchor.constraint(equalTo: root.topAnchor), outer.bottomAnchor.constraint(equalTo: root.bottomAnchor)])

        let appIcon = Bundle.main.path(forResource: "AppIcon", ofType: "icns").flatMap { NSImage(contentsOfFile: $0) }
        let logo = NSImageView(image: appIcon ?? NSImage(systemSymbolName: "point.3.connected.trianglepath.dotted", accessibilityDescription: "GitGraph Lite")!)
        logo.contentTintColor = .systemTeal; logo.imageScaling = .scaleProportionallyUpOrDown
        logo.widthAnchor.constraint(equalToConstant: 24).isActive = true
        logo.heightAnchor.constraint(equalToConstant: 24).isActive = true
        repoTitle.font = .systemFont(ofSize: 15, weight: .semibold); repoTitle.lineBreakMode = .byTruncatingMiddle
        repoTitle.widthAnchor.constraint(lessThanOrEqualToConstant: 160).isActive = true
        repoTitle.setContentCompressionResistancePriority(.init(500), for: .horizontal)
        repoSubtitle.font = .systemFont(ofSize: 11); repoSubtitle.textColor = .secondaryLabelColor
        repoSubtitle.lineBreakMode = .byTruncatingMiddle
        repoSubtitle.widthAnchor.constraint(lessThanOrEqualToConstant: 190).isActive = true
        repoSubtitle.setContentCompressionResistancePriority(.init(250), for: .horizontal)
        let open = NSButton(title: "Open repo ▾", target: self, action: #selector(showOpenMenu(_:))); open.bezelStyle = .rounded; open.toolTip = "Reopen a recent repository, choose a folder (⌘O), or clone one from an SSH or HTTPS URL"
        let about = NSButton(image: NSImage(systemSymbolName: "info.circle", accessibilityDescription: "About GitGraph Lite")!, target: self, action: #selector(showAbout))
        about.bezelStyle = .rounded; about.toolTip = "About GitGraph Lite"
        let refresh = NSButton(image: NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh")!, target: self, action: #selector(refreshAll)); refresh.bezelStyle = .rounded; refresh.toolTip = "Refresh (⌘R): fetch every remote, then reload"
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        spinner.widthAnchor.constraint(equalToConstant: 16).isActive = true
        spinner.heightAnchor.constraint(equalToConstant: 16).isActive = true
        branches.bezelStyle = .rounded; branches.target = self; branches.action = #selector(showBranchPicker)
        branches.toolTip = "Filter the commit history by branch, and pin branches."
        branches.widthAnchor.constraint(equalToConstant: 210).isActive = true
        search.placeholderString = "Search"; search.toolTip = "Search commits, authors or hashes"; search.delegate = self
        search.widthAnchor.constraint(equalToConstant: 130).isActive = true
        groupingToggle.target = self; groupingToggle.action = #selector(groupingChanged(_:))
        updateGroupingToggle()
        groupingToggle.toolTip = "Fold commit chains. Uncheck to show every commit; use + / − to expand or fold one chain."
        pinnedBranchesToggle.target = self; pinnedBranchesToggle.action = #selector(pinnedBranchesChanged(_:))
        pinnedBranchesToggle.toolTip = "Show selected and pinned branches. Uncheck to show all local and remote branch histories."
        diffToggle.target = self; diffToggle.action = #selector(diffToggleChanged(_:)); diffToggle.state = showDiff ? .on : .off
        diffToggle.toolTip = "Show the selected commit's details and diff below the graph."
        updateBranchButton()
        // The window's branch and its worktree folder, each copyable.
        let branchIcon = NSImageView(image: NSImage(systemSymbolName: "arrow.triangle.branch", accessibilityDescription: "Branch")!)
        branchIcon.contentTintColor = .secondaryLabelColor
        currentBranchLabel.font = .systemFont(ofSize: 11, weight: .semibold); currentBranchLabel.lineBreakMode = .byTruncatingTail
        currentBranchLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 180).isActive = true
        currentBranchLabel.setContentCompressionResistancePriority(.init(300), for: .horizontal)
        currentPathLabel.font = .systemFont(ofSize: 11); currentPathLabel.textColor = .secondaryLabelColor; currentPathLabel.lineBreakMode = .byTruncatingMiddle
        currentPathLabel.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        currentPathLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        func copyIcon(_ name: String, _ value: @escaping () -> String) -> NSButton {
            let button = CallbackButton("") { [weak self] in let text = value(); if !text.isEmpty { self?.copyPopup(name, text) } }
            button.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copy " + name); button.isBordered = false
            button.toolTip = "Copy " + name; button.contentTintColor = .secondaryLabelColor
            return button
        }
        let folderIcon = NSImageView(image: NSImage(systemSymbolName: "folder", accessibilityDescription: "Worktree")!)
        folderIcon.contentTintColor = .secondaryLabelColor
        let spacer = NSView(); spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let copyBranch = copyIcon("Branch") { [weak self] in self?.currentBranchLabel.stringValue ?? "" }
        let copyPath = copyIcon("Worktree path") { [weak self] in self?.currentPathLabel.stringValue ?? "" }
        // Hidden until a repository is open.
        currentWorktreeViews = [branchIcon, currentBranchLabel, copyBranch, folderIcon, currentPathLabel, copyPath]
        for view in currentWorktreeViews { view.isHidden = true }
        let header = NSStackView(views: [logo, repoTitle, repoSubtitle, branchIcon, currentBranchLabel, copyBranch, folderIcon, currentPathLabel, copyPath, spacer,
                                         branches, groupingToggle, pinnedBranchesToggle, diffToggle, search, spinner, refresh, open, about])
        header.orientation = .horizontal; header.alignment = .centerY; header.distribution = .fill; header.spacing = 8
        for view in [repoSubtitle, copyBranch] { header.setCustomSpacing(14, after: view) }
        for view in [branchIcon, folderIcon, currentBranchLabel, currentPathLabel] { header.setCustomSpacing(3, after: view) }
        header.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        header.heightAnchor.constraint(equalToConstant: 44).isActive = true
        outer.addArrangedSubview(header)
        outer.addArrangedSubview(separator())

        table.delegate = self; table.dataSource = self
        table.menuProvider = { [weak self] row, target in self?.itemMenu(at: row, target: target) }
        table.toolTip = "⌘-click two commits to compare"
        table.style = .plain
        table.rowHeight = 24; table.intercellSpacing = NSSize(width: 0, height: 0)
        table.allowsMultipleSelection = true; table.usesAlternatingRowBackgroundColors = true
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        for (id, title, width) in [("graph", "Graph", 96.0), ("subject", "Description", 600.0), ("date", "Date", 142.0), ("author", "Author", 90.0), ("hash", "Commit", 100.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); column.title = title; column.width = width
            column.minWidth = id == "subject" ? 180 : 55
            column.resizingMask = id == "subject" ? [.autoresizingMask, .userResizingMask] : [.userResizingMask]
            table.addTableColumn(column)
        }
        let graphScroll = NSScrollView(); graphScroll.hasVerticalScroller = true; graphScroll.hasHorizontalScroller = true; graphScroll.autohidesScrollers = true; graphScroll.documentView = table

        let details = NSStackView(); details.orientation = .vertical; details.spacing = 0; details.alignment = .leading; details.distribution = .fill
        detailTitle.font = .systemFont(ofSize: 12, weight: .semibold); detailTitle.lineBreakMode = .byTruncatingTail
        let detailHeader = NSStackView(views: [detailTitle]); detailHeader.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 7, right: 20)
        detailHeader.heightAnchor.constraint(equalToConstant: 32).isActive = true
        details.addArrangedSubview(detailHeader)
        details.addArrangedSubview(separator())
        func paneHeader(_ views: [NSView]) -> NSStackView {
            let header = NSStackView(views: views); header.spacing = 12; header.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
            header.heightAnchor.constraint(equalToConstant: 28).isActive = true
            return header
        }
        // Description and files share one row, half the width each; the diff fills the space below.
        let messagePane = NSStackView(); messagePane.orientation = .vertical; messagePane.alignment = .leading; messagePane.spacing = 0; messagePane.distribution = .fill
        messageTitle.font = .systemFont(ofSize: 10, weight: .semibold); messageTitle.textColor = .secondaryLabelColor
        messagePane.addArrangedSubview(paneHeader([messageTitle]))
        message.isEditable = false; message.isSelectable = true; message.drawsBackground = false; message.font = .systemFont(ofSize: 12)
        message.frame = NSRect(x: 0, y: 0, width: 600, height: 20)
        message.minSize = .zero; message.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        message.isVerticallyResizable = true; message.autoresizingMask = [.width]
        message.textContainer?.widthTracksTextView = true
        message.textContainerInset = NSSize(width: 7, height: 2)
        let messageScroll = NSScrollView(); messageScroll.hasVerticalScroller = true; messageScroll.autohidesScrollers = true; messageScroll.drawsBackground = false; messageScroll.documentView = message
        messagePane.addArrangedSubview(messageScroll)

        let filePane = NSStackView(); filePane.orientation = .vertical; filePane.alignment = .leading; filePane.spacing = 0; filePane.distribution = .fill
        fileTitle.font = .systemFont(ofSize: 10, weight: .semibold); fileTitle.textColor = .secondaryLabelColor
        fileMode.selectedSegment = fileTreeMode ? 0 : 1; fileMode.target = self; fileMode.action = #selector(fileModeChanged); fileMode.controlSize = .mini
        filePane.addArrangedSubview(paneHeader([fileTitle, fileMode]))
        fileTable.delegate = self; fileTable.dataSource = self; fileTable.rowHeight = 22; fileTable.headerView = nil
        fileTable.intercellSpacing = NSSize(width: 0, height: 0); fileTable.style = .plain
        fileTable.target = self; fileTable.action = #selector(fileRowClicked)
        let fileCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file")); fileCol.width = 260; fileCol.resizingMask = .autoresizingMask; fileTable.addTableColumn(fileCol)
        fileTable.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        let fileScroll = NSScrollView(); fileScroll.hasVerticalScroller = true; fileScroll.autohidesScrollers = true; fileScroll.documentView = fileTable
        filePane.addArrangedSubview(fileScroll)

        for pane in [messagePane, filePane] { for child in pane.arrangedSubviews { child.widthAnchor.constraint(equalTo: pane.widthAnchor).isActive = true } }
        // Two draggable dividers: description | files, then that block | diff.
        // Unified: one row (¼ ¼ ½ by default). Side by side: the diff goes below.
        // Frame-based panes: the split views resize them proportionally with the window.
        infoSplit.isVertical = true; infoSplit.dividerStyle = .thin; infoSplit.delegate = self
        detailsSplit.dividerStyle = .thin; detailsSplit.delegate = self
        for view in [messagePane, filePane] { infoSplit.addSubview(view) }
        for view in [infoSplit, diffViewer] { detailsSplit.addSubview(view) }
        for view in [messagePane, filePane, infoSplit, diffViewer] { view.translatesAutoresizingMaskIntoConstraints = true }
        diffViewer.onModeChange = { [weak self] in self?.applyDetailsLayout() }
        details.addArrangedSubview(detailsSplit)
        detailsSplit.setContentHuggingPriority(.init(1), for: .vertical)

        let split = NSSplitView(); split.isVertical = false; split.dividerStyle = .thin
        split.addArrangedSubview(graphScroll); split.addArrangedSubview(details)
        // No separator box in this pane: inside the split it pinned the window to a fixed width.
        mainSplit = split; detailsPane = details; details.isHidden = !showDiff
        graphScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        let detailsMinimum = details.heightAnchor.constraint(greaterThanOrEqualToConstant: 330); detailsMinimum.priority = .init(999); detailsMinimum.isActive = true
        outer.addArrangedSubview(split)
        outer.addArrangedSubview(separator())
        footer.font = .systemFont(ofSize: 11); footer.textColor = .secondaryLabelColor
        footer.lineBreakMode = .byTruncatingMiddle
        let readOnly = NSTextField(labelWithString: "LOCAL GIT"); readOnly.font = .systemFont(ofSize: 9, weight: .semibold); readOnly.textColor = .systemTeal
        more.target = self; more.action = #selector(loadMore); more.bezelStyle = .rounded; more.isHidden = true
        let foot = NSStackView(views: [footer, more, readOnly]); foot.edgeInsets = NSEdgeInsets(top: 7, left: 20, bottom: 7, right: 20); foot.spacing = 16
        foot.heightAnchor.constraint(equalToConstant: 36).isActive = true
        footer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        outer.addArrangedSubview(foot)
        for child in outer.arrangedSubviews { child.widthAnchor.constraint(equalTo: outer.widthAnchor).isActive = true }
        for child in details.arrangedSubviews { child.widthAnchor.constraint(equalTo: details.widthAnchor).isActive = true }
        split.setContentHuggingPriority(.init(1), for: .vertical)
        // Moving the divider unhides a hidden pane: only position it when Diff is on.
        root.layoutSubtreeIfNeeded(); if showDiff { split.setPosition(350, ofDividerAt: 0) }
        DispatchQueue.main.async {
            root.layoutSubtreeIfNeeded()
            if self.showDiff { split.setPosition(split.bounds.height * 0.48, ofDividerAt: 0) }
            details.isHidden = !self.showDiff
            root.layoutSubtreeIfNeeded(); self.applyDetailsLayout()
        }
        setDiff("Open a repository, then select a commit and a file.\nRight-click a commit for Git actions.")
    }

    static let aboutText = """
    Are you an AI dev expert? GitGraph Lite is the tool you need! Manage your Git repository and its worktrees in a visual graph.

    Each local branch you open has its own worktree. The branch and its folder stay linked: a worktree never switches branch, so each task keeps its own files.

    Inspired by the Git Graph extension for VS Code, augmented with worktree management and built for AI development.
    """
    /// "Version 0.14.0 (32)" from the app bundle; a build run outside the bundle has none.
    static var versionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let version = info["CFBundleShortVersionString"] as? String else { return "Development build" }
        return "Version \(version)" + ((info["CFBundleVersion"] as? String).map { " (\($0))" } ?? "")
    }
    /// About: name and version first, then the app's principles in a frame.
    @discardableResult @objc func showAbout() -> ActionPopup {
        let popup = ActionPopup(title: "GitGraph Lite", detail: Self.versionText, width: 500, parent: window)
        let appIcon = Bundle.main.path(forResource: "AppIcon", ofType: "icns").flatMap { NSImage(contentsOfFile: $0) }
        popup.showInfo(Self.aboutText, image: appIcon)
        return popup
    }
    @objc func diffToggleChanged(_ sender: NSButton) {
        showDiff = sender.state == .on
        UserDefaults.standard.set(showDiff, forKey: "showDiff")
        guard let split = mainSplit, let details = detailsPane else { return }
        details.isHidden = !showDiff
        split.adjustSubviews()
        if showDiff { split.layoutSubtreeIfNeeded(); split.setPosition(split.bounds.height * 0.48, ofDividerAt: 0); applyDetailsLayout() }
    }
    /// Swaps the details layout to match the diff mode (see buildUI).
    func applyDetailsLayout() {
        detailsSplit.isVertical = diffViewer.isUnified
        detailsSplit.adjustSubviews(); detailsSplit.layoutSubtreeIfNeeded()
        restoreDetailsDividers()
    }
    /// Divider positions as fractions of the split, saved per diff mode.
    var detailsModeKey: String { diffViewer.isUnified ? "unified" : "sideBySide" }
    func restoreDetailsDividers() {
        let unified = diffViewer.isUnified, defaults = UserDefaults.standard
        let outer = defaults.object(forKey: "detailsSplit." + detailsModeKey) as? Double ?? (unified ? 0.5 : 0.3)
        let inner = defaults.object(forKey: "infoSplit." + detailsModeKey) as? Double ?? 0.5
        restoringDividers = true; defer { restoringDividers = false }
        let length = unified ? detailsSplit.bounds.width : detailsSplit.bounds.height
        detailsSplit.setPosition(length * outer, ofDividerAt: 0); detailsSplit.layoutSubtreeIfNeeded()
        infoSplit.setPosition(infoSplit.bounds.width * inner, ofDividerAt: 0)
    }
    func splitViewDidResizeSubviews(_ notification: Notification) {
        // Save only while the user drags a divider; window resizes keep the saved fractions.
        guard !restoringDividers, NSApp.currentEvent?.type == .leftMouseDragged, let split = notification.object as? NSSplitView,
              let first = split.subviews.first else { return }
        let length = split.isVertical ? split.bounds.width : split.bounds.height
        guard length > 0 else { return }
        let position = split.isVertical ? first.frame.width : first.frame.height
        UserDefaults.standard.set(Double(position / length), forKey: (split === infoSplit ? "infoSplit." : "detailsSplit.") + detailsModeKey)
    }
    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        max(proposedMinimumPosition, splitView.isVertical ? 160 : 70)
    }
    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        min(proposedMaximumPosition, (splitView.isVertical ? splitView.bounds.width - 160 : splitView.bounds.height - 120))
    }
    func separator() -> NSView {
        let line = NSBox(); line.boxType = .separator; line.heightAnchor.constraint(equalToConstant: 1).isActive = true; return line
    }

    @objc func openRepository() {
        guard !operationRunning else { return }
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.prompt = "Open Repository"
        panel.beginSheetModal(for: window!) { [weak self] response in
            if response == .OK, let path = panel.url?.path { self?.open(path) }
        }
    }

    /// Open repo button: repositories opened before, most recent first, then the folder chooser.
    @objc func showOpenMenu(_ sender: NSButton) {
        guard !operationRunning else { return }
        let recent = recentRepositories.existing
        let menu = NSMenu(), home = NSHomeDirectory()
        for path in recent {
            let item = CallbackMenuItem(URL(fileURLWithPath: path).lastPathComponent) { [weak self] in self?.open(path) }
            let shown = path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
            let title = NSMutableAttributedString(string: item.title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
            title.append(NSAttributedString(string: "   " + shown, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
            item.attributedTitle = title; item.toolTip = path
            if let current = repository?.path, Git.samePath(current, path) { item.state = .on }
            menu.addItem(item)
        }
        if !recent.isEmpty { menu.addItem(.separator()) }
        menu.addItem(CallbackMenuItem("Choose Folder…") { [weak self] in self?.openRepository() })
        menu.addItem(CallbackMenuItem("Clone from URL…") { [weak self] in self?.cloneFromURL() })
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.isFlipped ? sender.bounds.height + 4 : -4), in: sender)
    }

    /// Open repo ▸ Clone from URL…: an SSH or HTTPS URL is cloned into the clone folder (~/DEV at first), then opened.
    @objc func cloneFromURL() {
        guard !operationRunning else { return }
        let url = nameField("git@github.com:owner/repo.git or https://…")
        if let pasted = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), RemoteClone.isRemoteURL(pasted) { url.stringValue = pasted }
        let home = NSHomeDirectory(), saved = RemoteClone.folder()
        let folder = nameField("Clone folder", value: saved.hasPrefix(home + "/") ? "~" + saved.dropFirst(home.count) : saved)
        func row(_ name: String, _ field: NSTextField) -> NSView {
            let label = NSTextField(labelWithString: name); label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabelColor
            label.widthAnchor.constraint(equalToConstant: 48).isActive = true
            let line = NSStackView(views: [label, field]); line.spacing = 6; return line
        }
        let popup = ActionPopup(title: "Clone from URL", detail: "SSH or HTTPS. The repository is cloned into the folder below, then opened.",
                                controls: [row("URL", url), row("Folder", folder)], required: [url, folder], width: 460, parent: window)
        popup.copy = { [weak self] in self?.copyText($0) }
        var ask: (() -> Void)!
        let start = { [weak self, weak popup] in
            guard let self, let popup else { return }
            let address = url.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), into = folder.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard RemoteClone.isRemoteURL(address) else {
                popup.showFailure("Not a repository URL. Use git@host:owner/repo.git (SSH) or https://host/owner/repo.git (HTTPS).", back: ask); return
            }
            guard !self.operationRunning else { popup.showFailure("Another Git action is still running. Wait for it to finish, then try again.", back: ask); return }
            UserDefaults.standard.set(into, forKey: RemoteClone.folderKey)
            self.operationRunning = true; self.spinner.startAnimation(nil); self.footer.stringValue = "Cloning…"
            popup.showRunning("Cloning \(RemoteClone.repositoryName(address) ?? address)…")
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try RemoteClone.clone(address, into: into) }
                DispatchQueue.main.async { [weak self, weak popup] in
                    guard let self else { return }
                    self.operationRunning = false; self.spinner.stopAnimation(nil)
                    switch result {
                    case .success(.cloned(let path)), .success(.existing(let path)):
                        let again: Bool = { if case .success(.existing) = result { return true }; return false }()
                        popup?.showSuccess(again ? "Already cloned: opening it." : "Cloned.", facts: [.init(label: "Folder", value: path)])
                        self.open(path)
                    case .failure(let error):
                        self.footer.stringValue = "Clone failed."
                        popup?.showFailure(error.localizedDescription, back: ask)
                    }
                }
            }
        }
        ask = { [weak popup] in popup?.askInput(confirm: "Clone", focus: url, action: start) }
        ask()
    }

    func open(_ path: String, focusHead: Bool = false) {
        guard !operationRunning else { return }
        worktreeManager?.close(); fetchIssue = nil
        limit = 500; expandedGroups.removeAll(); collapsedGroups.removeAll(); branchSelection = Self.savedPinnedSelection; branchPopover.close(); search.stringValue = ""
        refresh(path: path, switching: true, focusHead: focusHead)
    }
    @objc func refreshNow() { guard !operationRunning else { return }; if let path = repository?.path { refresh(path: path) } else { openRepository() } }
    /// Refresh button and ⌘R: fetch every remote first, then reload everything, like reopening the window.
    @objc func refreshAll() {
        guard !operationRunning else { return }
        guard let path = repository?.path else { openRepository(); return }
        operationRunning = true; spinner.startAnimation(nil); footer.stringValue = "Fetching all remotes…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let issue: String? = { do { try Git.fetchAll(at: path); return nil } catch { return error.localizedDescription } }()
            // Only from fresh remote data: merged pull requests on main that still lack their prNNNN tag.
            let missingTags = issue == nil ? (try? Git.missingPullRequestTags(at: path)) ?? [] : []
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.operationRunning = false; self.spinner.stopAnimation(nil)
                self.fetchIssue = issue.map { "Fetch failed: " + ($0.split(separator: "\n").first.map(String.init) ?? $0) }
                guard self.repository?.path == path else { return }
                self.refresh(path: path)
                if !missingTags.isEmpty { self.offerPullRequestTags(missingTags) }
            }
        }
    }
    @objc func loadMore() {
        guard !operationRunning, let repo = repository else { return }
        limit += 500; refresh(path: repo.path, historyOnly: true)
    }
    func refresh(path: String, switching: Bool = false, focusHead: Bool = false, historyOnly: Bool = false) {
        let request = UUID(); loadID = request; loading = true; spinner.startAnimation(nil)
        let selection = branchSelection, pins = branchPins, count = limit
        let snapshot = historyOnly ? repository : nil
        footer.stringValue = "Loading history…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { () -> (Repository, [GraphRow], HistorySearchIndex, [HistoryGroup], [String: [ReferenceLabel]]) in
                let repo = try snapshot.map { try Git.loadHistory(in: $0, branchNames: selection, pins: pins, limit: count) }
                    ?? Git.load(at: path, branchNames: selection, pins: pins, limit: count)
                let graph = GraphLayout.make(repo.commits)
                let searchIndex = HistorySearchIndex(repo.commits)
                let protected = Set(repo.references.map(\.target) + repo.worktrees.map(\.head))
                let groups = HistoryGroup.make(repo.commits, graph: graph, protected: protected)
                let labels = Dictionary(grouping: repo.references, by: \.target).mapValues { ReferenceLabel.make($0, currentBranch: repo.branch) }
                return (repo, graph, searchIndex, groups, labels)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.loadID == request else { return }
                self.loading = false; self.spinner.stopAnimation(nil)
                switch result {
                case .success(let (repo, graph, searchIndex, groups, labels)):
                    let selected = switching ? [] : self.table.selectedRowIndexes.compactMap { self.commit(at: $0)?.id }
                    self.repository = repo; self.commits = repo.commits; self.graph = graph
                    self.historySearchIndex = searchIndex; self.historyGroups = groups; self.historyGroupsDirty = false
                    self.labelsByCommit = labels
                    self.activeHead = repo.worktrees.first { Git.samePath($0.path, repo.path) }?.head
                    if let column = self.table.tableColumns.first(where: { $0.identifier.rawValue == "graph" }) {
                        column.width = max(column.width, min(240, CGFloat(self.graph.map(\.width).max() ?? 1)*15+24))
                    }
                    if self.worktreeManager?.window?.isVisible == true { self.worktreeManager?.reload() }
                    self.repoTitle.stringValue = repo.worktrees.first(where: \.isMain)?.name ?? URL(fileURLWithPath: repo.path).lastPathComponent
                    self.repoSubtitle.stringValue = repo.worktrees.first { Git.samePath($0.path, repo.path) }?.stateLabel ?? ""
                    self.repoTitle.toolTip = repo.path
                    self.currentBranchLabel.stringValue = repo.branch; self.currentPathLabel.stringValue = repo.path
                    self.currentPathLabel.toolTip = repo.path
                    for view in self.currentWorktreeViews { view.isHidden = false }
                    self.repoSubtitle.toolTip = repo.path + "  ·  " + self.repoSubtitle.stringValue
                    self.window?.title = self.repoTitle.stringValue + " — GitGraph Lite"
                    self.branchPins = Set(UserDefaults.standard.stringArray(forKey: self.branchPreferenceKey) ?? [])
                    self.updateBranchButton()
                    (self.branchPopover.contentViewController as? BranchPicker)?.rebuild()
                    UserDefaults.standard.set(repo.path, forKey: "lastRepository"); self.recentRepositories.record(repo.path)
                    self.applySearch(selected: selected)
                    if switching || self.table.selectedRowIndexes.isEmpty {
                        if !self.visibleIndices.isEmpty {
                            let row = focusHead ? (self.visibleIndices.firstIndex { self.commits[$0].id == self.activeHead } ?? 0) : 0
                            self.table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                            self.table.scrollRowToVisible(row)
                        }
                        else { self.clearDetails() }
                    }
                case .failure(let error):
                    self.footer.stringValue = "Could not load repository."
                    let alert = NSAlert(); alert.messageText = "Unable to open Git history"; alert.informativeText = error.localizedDescription
                    alert.beginSheetModal(for: self.window!)
                }
            }
        }
    }

    func checkForChanges() {
        guard !loading, !checking, !operationRunning, window?.attachedSheet == nil, let repo = repository else { return }
        checking = true
        DispatchQueue.global(qos: .utility).async {
            let signature = try? Git.signature(at: repo.path)
            let treeSignature = (try? Git.worktrees(at: repo.path)).map(Git.worktreeSummary)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }; self.checking = false
                guard self.repository?.path == repo.path, !self.loading, !self.operationRunning, self.window?.attachedSheet == nil else { return }
                if let signature, signature != repo.signature || (treeSignature != nil && treeSignature != repo.worktreeSignature) { self.refresh(path: repo.path) }
            }
        }
    }

    func controlTextDidChange(_ obj: Notification) { applySearch(selected: table.selectedRowIndexes.compactMap { commit(at: $0)?.id }) }

    func applySearch(selected: [String]) {
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matching: [Int]
        if query.isEmpty { matching = Array(commits.indices) }
        else if let cached = historySearchMatches.last(where: { $0.query == query }) { matching = cached.indices }
        else {
            if historySearchIndex == nil { historySearchIndex = HistorySearchIndex(commits) }
            matching = historySearchIndex!.matching(query)
            historySearchMatches.append((query, matching))
            if historySearchMatches.count > 16 { historySearchMatches.removeFirst() }
        }
        let previousIndices = visibleIndices
        rebuildHistoryRows(matching: matching)
        rebuilding = true
        reloadHistoryTable(previous: previousIndices, searching: !query.isEmpty)
        let selectedIDs = Set(selected)
        let rows = IndexSet(visibleIndices.indices.filter { selectedIDs.contains(commits[visibleIndices[$0]].id) })
        table.selectRowIndexes(rows, byExtendingSelection: false)
        rebuilding = false
        footer.stringValue = query.isEmpty ? "\(commits.count) commits loaded · Updates automatically" : "\(visibleIndices.count) matches in \(commits.count) loaded commits · Graph connections hidden while searching"
        if query.isEmpty {
            let folded = groupHeaders.values
            if !folded.isEmpty {
                let hidden = folded.reduce(0) { $0 + $1.hiddenCount }
                footer.stringValue += " · \(folded.count) folded \(folded.count == 1 ? "group" : "groups") (\(hidden) commit\(hidden == 1 ? "" : "s"))"
            }
        }
        more.isHidden = commits.count < limit
        if let repo = repository, let issue = repo.worktrees.first(where: { Git.samePath($0.path, repo.path) })?.associationIssue { footer.stringValue += " · " + issue }
        if let operation = repository?.pendingOperation { footer.stringValue += " · \(operation) in progress — File menu: Continue / Abort" }
        if let fetchIssue { footer.stringValue += " · " + fetchIssue }
        if rows.isEmpty { clearDetails() } else { loadDetails() }
    }

    func commit(at row: Int) -> Commit? {
        guard visibleIndices.indices.contains(row) else { return nil }
        return commits[visibleIndices[row]]
    }
    func numberOfRows(in tableView: NSTableView) -> Int { tableView === table ? visibleIndices.count : fileRows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let column = tableColumn else { return nil }
        let id = column.identifier
        if tableView === fileTable {
            return fileRowView(row)
        }
        guard let c = commit(at: row) else { return nil }
        switch id.rawValue {
        case "graph":
            let cell = (tableView.makeView(withIdentifier: id, owner: self) as? GraphCell) ?? GraphCell(frame: NSRect(x: 0, y: 0, width: column.width, height: tableView.rowHeight))
            cell.identifier = id; cell.row = visibleGraph[row]; cell.filtered = !search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            cell.isFolded = groupHeaders[row] != nil
            let folded = cell.isFolded
            cell.foldAction = groupControls[row].map { group in
                { [weak self] in
                    if folded { self?.unfoldGroup(group.id) } else { self?.foldGroup(group.id) }
                }
            }
            cell.isHead = c.id == activeHead
            let actionLabel = groupControls[row].map { "\(folded ? "Unfold" : "Fold") \($0.hiddenCount) commits" }
            cell.toolTip = c.id + (cell.isHead ? " · Current worktree HEAD" : "") + (actionLabel.map { "\n\(folded ? "+" : "−") : " + $0 } ?? "")
            cell.setAccessibilityLabel(actionLabel.map { $0 + " · " + c.subject })
            cell.needsDisplay = true; return cell
        case "subject":
            let cell = (tableView.makeView(withIdentifier: id, owner: self) as? CommitCell) ?? CommitCell()
            cell.identifier = id
            let groupID = groupHeaders[row]?.id
            cell.unfoldAction = groupID.map { id in { [weak self] in self?.unfoldGroup(id) } }
            cell.configure(c, labels: labelsByCommit[c.id] ?? [], worktrees: (repository?.worktrees ?? []).filter { $0.head == c.id }, color: visibleGraph[row].color, isHead: c.id == activeHead, activePath: repository?.path, foldedCount: groupHeaders[row]?.hiddenCount ?? 0)
            return cell
        default:
            let label = (tableView.makeView(withIdentifier: id, owner: self) as? NSTextField) ?? NSTextField(labelWithString: "")
            label.identifier = id; label.font = id.rawValue == "hash" ? .monospacedSystemFont(ofSize: 12, weight: .semibold) : .systemFont(ofSize: 10)
            label.textColor = id.rawValue == "hash" ? .labelColor : .secondaryLabelColor; label.lineBreakMode = .byTruncatingTail
            label.stringValue = id.rawValue == "author" ? c.author : id.rawValue == "date" ? dateFormatter.string(from: c.date) : String(c.id.prefix(10))
            label.toolTip = label.stringValue + (id.rawValue == "date" ? " · Commit date, local time" : ""); return label
        }
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if tableView === fileTable { return fileRows.indices.contains(row) && !fileRows[row].isDirectory }
        return visibleIndices.indices.contains(row)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !rebuilding, let source = notification.object as? NSTableView else { return }
        if source === table { loadDetails() } else { loadPatch() }
    }

    func clearDetails() {
        let title = commits.isEmpty ? "No commits yet" : "Select a commit to inspect its changes"
        // Typing after the selection is already empty must not rebuild all four
        // file/diff tables again on every keystroke.
        guard target != nil || base != nil || !files.isEmpty || !fileRows.isEmpty || !message.string.isEmpty || detailTitle.stringValue != title else { return }
        detailID = UUID(); patchID = UUID(); target = nil; base = nil; files = []; detailsRepositoryPath = nil
        fileRows = []; fileTable.reloadData(); fileTitle.stringValue = "FILES"
        detailTitle.stringValue = title
        message.string = ""; setDiff("")
    }

    func loadDetails() {
        let selected = table.selectedRowIndexes.compactMap { commit(at: $0) }
        guard let first = selected.first, repository != nil else { clearDetails(); return }
        guard selected.count <= 2 else {
            clearDetails(); detailTitle.stringValue = "Select one commit, or exactly two to compare"; return
        }
        showDetails(for: first, base: selected.count == 2 ? selected[1].id : nil)
    }

    func showDetails(for first: Commit, base comparisonBase: String?) {
        guard let repo = repository else { return }
        // Commit contents are immutable. Filtering/folding around a still-selected
        // commit can keep its loaded details (or its in-flight request).
        guard detailsRepositoryPath != repo.path || target != first.id || base != comparisonBase else { return }
        detailsRepositoryPath = repo.path
        target = first.id; base = comparisonBase
        let base = self.base, request = UUID(); detailID = request; patchID = UUID()
        files = []; fileRows = []; fileTable.reloadData(); fileTitle.stringValue = "FILES"
        detailTitle.stringValue = base == nil ? "\(first.id.prefix(10))  ·  \(first.author)  ·  \(dateFormatter.string(from: first.date))" : "Compare \(base!.prefix(8)) → \(first.id.prefix(8))"
        message.string = "Loading…"; setDiff("")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { () -> ([ChangedFile], String) in
                let files = try Git.files(at: repo.path, target: first.id, base: base)
                let text = base == nil ? try Git.message(at: repo.path, commit: first.id) : "Changes from \(base!) to \(first.id)\n\(first.subject)"
                return (files, text)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.detailID == request else { return }
                switch result {
                case .success(let (files, text)):
                    self.files = files; self.message.string = text; self.fileTitle.stringValue = "FILES · \(files.count)"
                    self.rebuildFileRows()
                    if files.isEmpty { self.setDiff("No file changes for this selection.") }
                case .failure(let error): self.detailsRepositoryPath = nil; self.message.string = error.localizedDescription
                }
            }
        }
    }

    func loadPatch() {
        let row = fileTable.selectedRow
        guard fileRows.indices.contains(row), let index = fileRows[row].fileIndex, let target, let repo = repository else { return }
        let file = files[index], base = self.base, request = UUID(); patchID = request
        setDiff("Loading \(file.path)…")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Git.patch(at: repo.path, target: target, base: base, file: file.path) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.patchID == request else { return }
                switch result {
                case .success(let patch):
                    self.diffViewer.show(patch: patch, file: file.path, before: base.map { String($0.prefix(8)) } ?? "Parent", after: String(target.prefix(8)))
                case .failure(let error): self.setDiff(error.localizedDescription)
                }
            }
        }
    }

    func setDiff(_ text: String) {
        diffViewer.showMessage(text)
    }

    @objc func focusSearch() { window?.makeFirstResponder(search) }
    @objc func copyCommitHash() {
        let ids = table.selectedRowIndexes.compactMap { commit(at: $0)?.id }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(ids.joined(separator: "\n"), forType: .string)
    }
    @objc func revealRepository() { if let path = repository?.path { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path) } }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: Controller!
    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = Controller(); buildMenu()
        controller.showWindow(nil); NSApp.activate(ignoringOtherApps: true)
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--repo"), args.indices.contains(i+1) { controller.open(args[i+1]) }
        else if let path = UserDefaults.standard.string(forKey: "lastRepository") { controller.open(path) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        if controller == nil { controller = Controller(); buildMenu(); controller.showWindow(nil) }
        if let path = filenames.first { controller.open(path) }
        sender.reply(toOpenOrPrint: .success)
    }
    func buildMenu() {
        let menu = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(); item.title = title; let sub = NSMenu(title: title); item.submenu = sub; menu.addItem(item); return sub
        }
        let app = submenu("GitGraph Lite")
        app.addItem(withTitle: "About GitGraph Lite", action: #selector(Controller.showAbout), keyEquivalent: "").target = controller
        app.addItem(.separator()); app.addItem(withTitle: "Quit GitGraph Lite", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = submenu("File")
        let open = file.addItem(withTitle: "Open Repository…", action: #selector(Controller.openRepository), keyEquivalent: "o"); open.target = controller
        let reveal = file.addItem(withTitle: "Reveal in Finder", action: #selector(Controller.revealRepository), keyEquivalent: ""); reveal.target = controller
        let manage = file.addItem(withTitle: "Manage Worktrees…", action: #selector(Controller.showWorktreeManager), keyEquivalent: ""); manage.target = controller
        file.addItem(.separator()); file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.addItem(.separator())
        file.addItem(withTitle: "Continue Git Operation…", action: #selector(Controller.continueCurrentOperation), keyEquivalent: "").target = controller
        file.addItem(withTitle: "Abort Git Operation…", action: #selector(Controller.abortCurrentOperation), keyEquivalent: "").target = controller
        let edit = submenu("Edit")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let copy = edit.addItem(withTitle: "Copy Commit Hash", action: #selector(Controller.copyCommitHash), keyEquivalent: "C"); copy.target = controller
        let view = submenu("View")
        let refresh = view.addItem(withTitle: "Refresh", action: #selector(Controller.refreshAll), keyEquivalent: "r"); refresh.target = controller
        let find = view.addItem(withTitle: "Find Commit", action: #selector(Controller.focusSearch), keyEquivalent: "f"); find.target = controller
        NSApp.mainMenu = menu
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
