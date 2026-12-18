import AppKit
import SwiftUI
import Carbon
import CoreGraphics

final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class PanelBackgroundView: NSView {
    private let effectView = NSVisualEffectView()
    private let scrimView = PanelScrimView()
    private let borderView = PanelBorderView()

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true

        effectView.translatesAutoresizingMaskIntoConstraints = false
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 16
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true
        addSubview(effectView)

        scrimView.translatesAutoresizingMaskIntoConstraints = false
        scrimView.wantsLayer = true
        scrimView.layer?.cornerRadius = 16
        scrimView.layer?.cornerCurve = .continuous
        scrimView.layer?.masksToBounds = true
        addSubview(scrimView)

        borderView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(borderView)

        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            effectView.topAnchor.constraint(equalTo: topAnchor),
            effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrimView.topAnchor.constraint(equalTo: topAnchor),
            scrimView.bottomAnchor.constraint(equalTo: bottomAnchor),
            borderView.leadingAnchor.constraint(equalTo: leadingAnchor),
            borderView.trailingAnchor.constraint(equalTo: trailingAnchor),
            borderView.topAnchor.constraint(equalTo: topAnchor),
            borderView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}

final class PanelScrimView: NSView {
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.withAlphaComponent(0.34).setFill()
        bounds.fill()
    }
}

final class PanelBorderView: NSView {
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16)
        NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

final class QuickLookPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private enum FocusMode {
    case search
    case results
}

final class ClipboardPanelController: NSObject, NSSearchFieldDelegate, NSWindowDelegate {
    let panel: KeyablePanel

    private let backgroundView = PanelBackgroundView()
    private let searchField = NSSearchField()
    private let listPopUpButton: NSPopUpButton = {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .regular
        button.font = .systemFont(ofSize: 12)
        return button
    }()
    private let filterControl: NSSegmentedControl = {
        let control = NSSegmentedControl(
            labels: ItemFilter.allCases.map(\.title),
            trackingMode: .selectOne,
            target: nil,
            action: nil
        )
        control.segmentStyle = .rounded
        control.selectedSegment = 0
        return control
    }()
    private let sourceAppPopUpButton: NSPopUpButton = {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .regular
        button.font = .systemFont(ofSize: 12)
        return button
    }()
    private let dateFilterPopUpButton: NSPopUpButton = {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .regular
        button.font = .systemFont(ofSize: 12)
        return button
    }()
    private let pinnedOnlyButton: NSButton = {
        let button = NSButton(checkboxWithTitle: "仅置顶", target: nil, action: nil)
        button.controlSize = .small
        button.font = .systemFont(ofSize: 12)
        return button
    }()
    private let stackButton: NSButton = {
        let button = NSButton(title: "粘贴栈", target: nil, action: nil)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        return button
    }()
    private let addSnippetButton = NSButton(title: "＋ 片段", target: nil, action: nil)
    private let settingsButton: NSButton = {
        let image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "设置") ?? NSImage()
        let button = NSButton(image: image, target: nil, action: nil)
        button.bezelStyle = .rounded
        button.imagePosition = .imageOnly
        return button
    }()
    private let pasteToPopUpButton: NSPopUpButton = {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .small
        button.bezelStyle = .rounded
        button.font = .systemFont(ofSize: 11)
        return button
    }()
    private let railModel = ClipboardRailModel()
    private var railHost: NSView!
    private let previewHost = NSHostingView(rootView: ItemPreviewView(item: nil))
    private var quickLookPanel: QuickLookPanel?
    private var quickLookHost: NSHostingView<ItemPreviewView>?
    private static let defaultHint = "单击/双击粘贴 · 悬停预览 · ⌘/Shift 多选 · ⌘1–9 快速粘贴 · esc 关闭"
    private let hintLabel = NSTextField(labelWithString: ClipboardPanelController.defaultHint)
    private let permissionButton: NSButton = {
        let button = NSButton(title: "开启自动粘贴…", target: nil, action: nil)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.contentTintColor = .systemOrange
        button.isHidden = true
        return button
    }()
    private var permissionButtonWidth: NSLayoutConstraint!
    private var railTrailingToPreview: NSLayoutConstraint!
    private var railTrailingToEdge: NSLayoutConstraint!
    private var previewWidthConstraint: NSLayoutConstraint!
    private let countLabel = NSTextField(labelWithString: "")

    private var items: [ClipboardItem] = []
    private var filter: ItemFilter = .all
    private var currentScope: ListScope = .all
    private var query = ""
    private var currentSourceAppBundle: String?
    private var currentDateFilter: DateFilter = .any
    private var pinnedOnly = false
    private var appliedCompactMode: Bool?
    private var focusMode: FocusMode = .search
    private var targetApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var pendingClickGuardMonitor: Any?
    private var dropOverlayMouseUpMonitor: Any?
    private var listDropOverlay: NSView?
    private var dropOverlayHideWorkItem: DispatchWorkItem?
    private var isHiding = false
    private var hoveredID: String?
    private var lastPreviewSignature: String?
    private var pendingClickPasteItemID: String?
    private var pendingClickPasteWorkItem: DispatchWorkItem?
    private var pendingClickPasteToken: UUID?
    private var trustTimer: Timer?
    private var lastKnownTrustState: Bool?

    var onOpenSettings: (() -> Void)?
    var onNewSnippet: (() -> Void)?
    var onEditSnippet: ((ClipboardItem) -> Void)?
    var onEditItem: ((ClipboardItem) -> Void)?
    var onNewText: (() -> Void)?
    var onShowPasteStack: (() -> Void)?
    var onManageLists: (() -> Void)?

    override init() {
        panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 420),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()

        setupPanel()
        setupContent()
        applyCompactLayoutIfNeeded(force: true)
        setupKeyMonitor()
        setupTrustMonitoring()

        NotificationCenter.default.addObserver(
            forName: .settingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.applyCompactLayoutIfNeeded()
            self.updateChrome()
            self.updatePreview()
        }
        NotificationCenter.default.addObserver(
            forName: .pasteStackDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateStackButton()
        }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let pendingClickGuardMonitor { NSEvent.removeMonitor(pendingClickGuardMonitor) }
        if let dropOverlayMouseUpMonitor { NSEvent.removeMonitor(dropOverlayMouseUpMonitor) }
        trustTimer?.invalidate()
    }

    var isVisible: Bool { panel.isVisible }

    // MARK: - Public actions

    func show(
        targetApp: NSRunningApplication?,
        filter: ItemFilter = .all,
        preferredID: String? = nil,
        scope: ListScope? = nil
    ) {
        self.targetApp = targetApp
        if let scope { currentScope = scope }
        searchField.stringValue = ""
        query = ""
        focusMode = .search
        hoveredID = nil
        cancelPendingClickPaste()
        self.filter = filter
        filterControl.selectedSegment = ItemFilter.allCases.firstIndex(of: filter) ?? 0
        currentSourceAppBundle = nil
        currentDateFilter = .any
        pinnedOnly = false
        pinnedOnlyButton.state = .off
        dateFilterPopUpButton.selectItem(at: 0)
        rebuildSourceAppMenu()
        reloadListSelector()
        rebuildPasteToMenu()
        updateStackButton()
        reload(preferredID: preferredID, preserveSelection: false)
        updateChrome()
        applyCompactLayoutIfNeeded()
        positionAtBottom()
        NSApp.activate()
        // `NSApp.activate()` is cooperative on macOS 14+ and can be refused
        // while another app is frontmost (for example when summoned by a
        // global hotkey). Force activation for the shelf so its first click
        // is never spent merely waking the window.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeKey()
        panel.makeFirstResponder(searchField)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.panel.makeFirstResponder(self.searchField)
        }
    }

    func hide(restoreFocus: Bool) {
        guard panel.isVisible else { return }
        cancelPendingClickPaste()
        hoveredID = nil
        closeQuickLook()
        isHiding = true
        panel.orderOut(nil)
        if restoreFocus, let targetApp, !targetApp.isTerminated {
            activateApplication(targetApp)
        }
        isHiding = false
    }

    func databaseDidChange() {
        guard panel.isVisible else { return }
        reload(preferredID: nil, preserveSelection: true)
    }

    func listsDidChange() {
        guard panel.isVisible else { return }
        reloadListSelector()
        reload(preferredID: nil, preserveSelection: true)
    }

    func selectRowForDebug(_ index: Int) {
        guard index >= 0, index < items.count else { return }
        selectOnly(items[index].id)
        focusSearchField()
    }

    func selectListForDebug(named name: String) {
        guard let item = listPopUpButton.menu?.items.first(where: {
            $0.title == name && $0.representedObject != nil
        }) else { return }
        listPopUpButton.select(item)
        listSelectionChanged()
    }

    // MARK: - Setup

    private func setupPanel() {
        panel.title = "PasteClone"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.contentView = backgroundView
    }

    private func setupContent() {
        searchField.placeholderString = "搜索剪贴板历史…"
        searchField.delegate = self
        searchField.font = .systemFont(ofSize: 14)
        searchField.controlSize = .large
        searchField.sendsSearchStringImmediately = true

        listPopUpButton.target = self
        listPopUpButton.action = #selector(listSelectionChanged)
        listPopUpButton.setContentHuggingPriority(.required, for: .horizontal)
        listPopUpButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        reloadListSelector()

        filterControl.target = self
        filterControl.action = #selector(filterChanged)

        sourceAppPopUpButton.target = self
        sourceAppPopUpButton.action = #selector(sourceAppChanged)
        sourceAppPopUpButton.controlSize = .regular
        sourceAppPopUpButton.font = .systemFont(ofSize: 12)

        dateFilterPopUpButton.target = self
        dateFilterPopUpButton.action = #selector(dateFilterChanged)
        rebuildDateFilterMenu()

        pinnedOnlyButton.target = self
        pinnedOnlyButton.action = #selector(pinnedOnlyChanged)

        stackButton.target = self
        stackButton.action = #selector(stackButtonClicked)

        addSnippetButton.target = self
        addSnippetButton.action = #selector(addSnippetClicked)
        addSnippetButton.bezelStyle = .rounded
        addSnippetButton.controlSize = .small

        settingsButton.target = self
        settingsButton.action = #selector(settingsClicked)
        settingsButton.controlSize = .small

        pasteToPopUpButton.target = self
        pasteToPopUpButton.action = #selector(pasteToDestinationSelected)
        rebuildPasteToMenu()

        let railView = ClipboardRailView(model: railModel) { [weak self] command in
            self?.handleRailCommand(command)
        }
        railHost = NSHostingView(rootView: railView)

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.maximumNumberOfLines = 1
        hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        permissionButton.target = self
        permissionButton.action = #selector(permissionButtonClicked)
        permissionButton.setContentHuggingPriority(.required, for: .horizontal)
        permissionButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        countLabel.font = .systemFont(ofSize: 11)
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        countLabel.lineBreakMode = .byTruncatingTail
        countLabel.maximumNumberOfLines = 1

        let subviews: [NSView] = [
            searchField, listPopUpButton, filterControl, sourceAppPopUpButton, dateFilterPopUpButton,
            pinnedOnlyButton, stackButton, addSnippetButton, settingsButton, pasteToPopUpButton,
            railHost, previewHost, hintLabel, permissionButton, countLabel
        ]
        for view in subviews {
            view.translatesAutoresizingMaskIntoConstraints = false
            backgroundView.addSubview(view)
        }

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: backgroundView.topAnchor, constant: 14),
            searchField.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 14),
            searchField.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -14),
            searchField.heightAnchor.constraint(equalToConstant: 32),

            listPopUpButton.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            listPopUpButton.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 14),
            listPopUpButton.widthAnchor.constraint(equalToConstant: 160),
            listPopUpButton.heightAnchor.constraint(equalToConstant: 24),

            filterControl.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            filterControl.leadingAnchor.constraint(equalTo: listPopUpButton.trailingAnchor, constant: 8),
            filterControl.heightAnchor.constraint(equalToConstant: 24),

            sourceAppPopUpButton.leadingAnchor.constraint(equalTo: filterControl.trailingAnchor, constant: 8),
            sourceAppPopUpButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
            sourceAppPopUpButton.widthAnchor.constraint(equalToConstant: 132),
            sourceAppPopUpButton.heightAnchor.constraint(equalToConstant: 24),

            dateFilterPopUpButton.leadingAnchor.constraint(equalTo: sourceAppPopUpButton.trailingAnchor, constant: 6),
            dateFilterPopUpButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
            dateFilterPopUpButton.widthAnchor.constraint(equalToConstant: 108),
            dateFilterPopUpButton.heightAnchor.constraint(equalToConstant: 24),

            pinnedOnlyButton.leadingAnchor.constraint(equalTo: dateFilterPopUpButton.trailingAnchor, constant: 6),
            pinnedOnlyButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),

            settingsButton.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -14),
            settingsButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 28),
            settingsButton.heightAnchor.constraint(equalToConstant: 24),

            addSnippetButton.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -6),
            addSnippetButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
            addSnippetButton.heightAnchor.constraint(equalToConstant: 24),

            stackButton.trailingAnchor.constraint(equalTo: addSnippetButton.leadingAnchor, constant: -8),
            stackButton.centerYAnchor.constraint(equalTo: filterControl.centerYAnchor),
            stackButton.heightAnchor.constraint(equalToConstant: 24),
            pinnedOnlyButton.trailingAnchor.constraint(lessThanOrEqualTo: stackButton.leadingAnchor, constant: -8),

            railHost.topAnchor.constraint(equalTo: filterControl.bottomAnchor, constant: 10),
            railHost.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 14),
            railHost.bottomAnchor.constraint(equalTo: pasteToPopUpButton.topAnchor, constant: -10),

            previewHost.topAnchor.constraint(equalTo: railHost.topAnchor),
            previewHost.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -14),
            previewHost.bottomAnchor.constraint(equalTo: railHost.bottomAnchor),

            pasteToPopUpButton.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 14),
            pasteToPopUpButton.bottomAnchor.constraint(equalTo: backgroundView.bottomAnchor, constant: -10),
            pasteToPopUpButton.widthAnchor.constraint(equalToConstant: 112),
            pasteToPopUpButton.heightAnchor.constraint(equalToConstant: 20),

            hintLabel.leadingAnchor.constraint(equalTo: pasteToPopUpButton.trailingAnchor, constant: 10),
            hintLabel.centerYAnchor.constraint(equalTo: pasteToPopUpButton.centerYAnchor),
            hintLabel.heightAnchor.constraint(equalToConstant: 14),
            hintLabel.trailingAnchor.constraint(equalTo: permissionButton.leadingAnchor, constant: -8),

            permissionButton.centerYAnchor.constraint(equalTo: pasteToPopUpButton.centerYAnchor),
            permissionButton.heightAnchor.constraint(equalToConstant: 20),

            countLabel.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -14),
            countLabel.centerYAnchor.constraint(equalTo: pasteToPopUpButton.centerYAnchor),
            countLabel.heightAnchor.constraint(equalToConstant: 14),
            permissionButton.trailingAnchor.constraint(equalTo: countLabel.leadingAnchor, constant: -8)
        ])

        permissionButtonWidth = permissionButton.widthAnchor.constraint(equalToConstant: 0)
        permissionButtonWidth.isActive = true
        previewWidthConstraint = previewHost.widthAnchor.constraint(equalToConstant: 360)
        previewWidthConstraint.isActive = true
        railTrailingToPreview = railHost.trailingAnchor.constraint(equalTo: previewHost.leadingAnchor, constant: -12)
        railTrailingToEdge = railHost.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -14)
        railTrailingToPreview.isActive = true
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible, NSApp.keyWindow === self.panel else { return event }
            return self.handleKeyDown(event)
        }

        pendingClickGuardMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged]
        ) { [weak self] event in
            guard let self,
                  self.panel.isVisible,
                  self.pendingClickPasteItemID != nil,
                  event.window === self.panel else { return event }

            switch event.type {
            case .rightMouseDown, .otherMouseDown, .leftMouseDragged:
                self.cancelPendingClickPaste()
            case .leftMouseDown:
                // A click outside the card rail means the user moved on to
                // the search field, filters or preview instead of pasting.
                // The second click of a double-click stays inside the rail.
                let point = self.backgroundView.convert(event.locationInWindow, from: nil)
                if !self.railHost.frame.contains(point) {
                    self.cancelPendingClickPaste()
                }
            default:
                break
            }
            return event
        }

        dropOverlayMouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] event in
            if let self, self.listDropOverlay != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.hideListDropOverlay()
                }
            }
            return event
        }
    }

    private func setupTrustMonitoring() {
        lastKnownTrustState = Permissions.isAccessibilityTrusted
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let trusted = Permissions.isAccessibilityTrusted
            guard trusted != self.lastKnownTrustState else { return }
            self.lastKnownTrustState = trusted
            self.updateChrome()
            if AppSettings.shared.pasteActionMode == .autoPaste {
                HUDController.shared.show(trusted ? "自动粘贴已就绪" : "辅助功能权限已关闭")
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        trustTimer = timer
    }

    private func positionAtBottom() {
        let size = panel.frame.size
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }
        let visible = screen.visibleFrame
        var x = visible.midX - size.width / 2
        x = min(max(x, visible.minX + 12), visible.maxX - size.width - 12)
        let y = visible.minY + 12
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Ad-hoc filters, layout and paste stack

    private func rebuildDateFilterMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for filter in DateFilter.allCases {
            let item = NSMenuItem(title: filter.title, action: nil, keyEquivalent: "")
            item.representedObject = filter.rawValue
            item.isEnabled = true
            menu.addItem(item)
        }
        dateFilterPopUpButton.menu = menu
        let index = DateFilter.allCases.firstIndex(of: currentDateFilter) ?? 0
        dateFilterPopUpButton.selectItem(at: index)
    }

    private func rebuildSourceAppMenu() {
        let apps = Database.shared.knownApps()
        let menu = NSMenu()
        menu.autoenablesItems = false
        let allItem = NSMenuItem(title: "所有来源", action: nil, keyEquivalent: "")
        allItem.representedObject = ""
        allItem.isEnabled = true
        menu.addItem(allItem)
        for app in apps {
            let item = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
            item.representedObject = app.bundleID
            item.isEnabled = true
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                item.image = NSWorkspace.shared.icon(forFile: url.path)
                item.image?.size = NSSize(width: 16, height: 16)
            }
            menu.addItem(item)
        }
        sourceAppPopUpButton.menu = menu
        if let current = currentSourceAppBundle,
           let selected = menu.items.first(where: { ($0.representedObject as? String) == current }) {
            sourceAppPopUpButton.select(selected)
        } else {
            currentSourceAppBundle = nil
            sourceAppPopUpButton.selectItem(at: 0)
        }
    }

    @objc private func sourceAppChanged() {
        cancelPendingClickPaste()
        let bundle = sourceAppPopUpButton.selectedItem?.representedObject as? String ?? ""
        currentSourceAppBundle = bundle.isEmpty ? nil : bundle
        reload(preferredID: nil, preserveSelection: true)
        focusSearchField()
    }

    @objc private func dateFilterChanged() {
        cancelPendingClickPaste()
        let raw = dateFilterPopUpButton.selectedItem?.representedObject as? String ?? ""
        currentDateFilter = DateFilter(rawValue: raw) ?? .any
        reload(preferredID: nil, preserveSelection: true)
        focusSearchField()
    }

    @objc private func pinnedOnlyChanged() {
        cancelPendingClickPaste()
        pinnedOnly = pinnedOnlyButton.state == .on
        reload(preferredID: nil, preserveSelection: true)
        focusSearchField()
    }

    private var hasAdHocFilters: Bool {
        currentSourceAppBundle != nil || currentDateFilter != .any || pinnedOnly
    }

    private func applyCompactLayoutIfNeeded(force: Bool = false) {
        let compact = AppSettings.shared.compactMode
        if !force, appliedCompactMode == compact { return }
        appliedCompactMode = compact
        railModel.isCompact = compact
        previewHost.isHidden = compact
        railTrailingToPreview.isActive = !compact
        railTrailingToEdge.isActive = compact
        panel.minSize = compact ? NSSize(width: 1000, height: 330) : NSSize(width: 1040, height: 400)
        panel.maxSize = NSSize(width: 1800, height: 900)
        let target = compact ? NSSize(width: 1000, height: 330) : NSSize(width: 1220, height: 420)
        if panel.frame.size != target {
            panel.setFrame(NSRect(origin: panel.frame.origin, size: target), display: true)
            positionAtBottom()
        }
    }

    private func updateStackButton() {
        let manager = PasteStackManager.shared
        let pending = manager.totalCount - manager.completedCount
        stackButton.title = pending > 0 ? "粘贴栈 \(pending)" : "粘贴栈"
        stackButton.contentTintColor = pending > 0 ? .controlAccentColor : nil
    }

    @objc private func stackButtonClicked() {
        let manager = PasteStackManager.shared
        let menu = NSMenu()
        menu.autoenablesItems = false

        let add = NSMenuItem(title: "将选中项加入粘贴栈", action: #selector(stackAddSelectedAction), keyEquivalent: "")
        add.target = self
        add.isEnabled = !selectedItems.isEmpty
        menu.addItem(add)

        let next = NSMenuItem(
            title: "粘贴下一项（\(AppSettings.shared.stackNextShortcut.display)）",
            action: #selector(stackNextAction),
            keyEquivalent: ""
        )
        next.target = self
        next.isEnabled = manager.hasNext
        menu.addItem(next)

        let all = NSMenuItem(title: "粘贴全部剩余项", action: #selector(stackPasteAllAction), keyEquivalent: "")
        all.target = self
        all.isEnabled = manager.hasNext
        menu.addItem(all)

        let reverse = NSMenuItem(title: "倒序剩余项", action: #selector(stackReverseAction), keyEquivalent: "")
        reverse.target = self
        reverse.isEnabled = manager.pendingIDs.count > 1
        menu.addItem(reverse)

        menu.addItem(.separator())
        let open = NSMenuItem(title: "打开粘贴栈…", action: #selector(stackOpenAction), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        let clear = NSMenuItem(title: "清空粘贴栈", action: #selector(stackClearAction), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = manager.totalCount > 0
        menu.addItem(clear)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: stackButton.bounds.height + 4), in: stackButton)
    }

    @objc private func stackAddSelectedAction() {
        addSelectionToPasteStack()
    }

    private func addIDsToPasteStack(_ ids: [String]) {
        guard !ids.isEmpty else {
            NSSound.beep()
            return
        }
        PasteStackManager.shared.add(ids: ids)
        updateStackButton()
        let pending = PasteStackManager.shared.totalCount - PasteStackManager.shared.completedCount
        HUDController.shared.show("已加入粘贴栈 · 剩余 \(pending) 项")
}

    private func addSelectionToPasteStack() {
        addIDsToPasteStack(selectedItems.map(\.id))
    }

    @objc private func stackNextAction() {
        pasteNextStackItem(to: nil)
    }

    @objc private func stackPasteAllAction() {
        pasteAllStackItems(to: nil)
    }

    @objc private func stackReverseAction() {
        PasteStackManager.shared.reversePending()
        updateStackButton()
    }

    @objc private func stackClearAction() {
        PasteStackManager.shared.clear()
        updateStackButton()
    }

    @objc private func stackOpenAction() {
        hide(restoreFocus: false)
        onShowPasteStack?()
    }

    @discardableResult
    func pasteNextStackItem(to target: NSRunningApplication?) -> Bool {
        let manager = PasteStackManager.shared
        guard let item = manager.nextItem() else {
            NSSound.beep()
            HUDController.shared.show("粘贴栈为空")
            return false
        }
        let started = performPaste(items: [item], to: target)
        if started {
            manager.advance()
            updateStackButton()
            HUDController.shared.show("粘贴栈 \(manager.completedCount)/\(manager.totalCount)")
        }
        return started
    }

    @discardableResult
    func pasteAllStackItems(to target: NSRunningApplication?) -> Bool {
        let manager = PasteStackManager.shared
        let items = manager.remainingItems()
        guard !items.isEmpty else {
            NSSound.beep()
            HUDController.shared.show("粘贴栈没有剩余条目")
            return false
        }
        let started = performPaste(items: items, to: target)
        if started {
            manager.markAllDone()
            updateStackButton()
            HUDController.shared.show("已粘贴粘贴栈中的 \(items.count) 项")
        }
        return started
    }

    // MARK: - Item editing / opening / saving filters

    private func runPanelModal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        let previous = isHiding
        isHiding = true
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        isHiding = previous
        panel.makeKeyAndOrderFront(nil)
        return response
    }

    private func renameSelectedItem() {
        guard let item = selectedItem else {
            NSSound.beep()
            return
        }
        cancelPendingClickPaste()
        let alert = NSAlert()
        alert.messageText = "重命名条目"
        alert.informativeText = "设置一个容易辨认的标题（留空可移除）。"
        alert.addButton(withTitle: "重命名")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = item.title ?? ""
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if runPanelModal(alert) == .alertFirstButtonReturn {
            if Database.shared.updateTitle(id: item.id, title: field.stringValue) {
                reload(preferredID: item.id, preserveSelection: true)
                HUDController.shared.show("已重命名")
            } else {
                NSSound.beep()
            }
        }
        focusSearchField()
    }

    private func editSelectedItem() {
        guard let item = selectedItem else {
            NSSound.beep()
            return
        }
        if item.isSnippet {
            editSnippet(item: item)
        } else if item.isImage || (!item.isFile && item.plainText != nil) {
            hide(restoreFocus: false)
            onEditItem?(item)
        } else {
            NSSound.beep()
        }
    }

    private func openSelectedItem() {
        guard let item = selectedItem else {
            NSSound.beep()
            return
        }
        open(item: item)
    }

    private func open(item: ClipboardItem) {
        var targetURL: URL?
        if item.isFile, let first = item.filePaths.first {
            targetURL = URL(fileURLWithPath: first)
        } else if item.isImage, let path = item.imagePath {
            targetURL = URL(fileURLWithPath: path)
        } else if item.isLink, let text = item.plainText?.trimmingCharacters(in: .whitespacesAndNewlines) {
            targetURL = URL(string: text)
        }
        guard let targetURL else {
            NSSound.beep()
            return
        }
        hide(restoreFocus: false)
        NSWorkspace.shared.open(targetURL)
    }

    private func saveCurrentFiltersAsSmartList() {
        var rules: [SmartListRule] = []
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            rules.append(SmartListRule(field: .text, op: .contains, value: trimmedQuery))
        }
        switch filter {
        case .text, .link, .image, .file:
            rules.append(SmartListRule(field: .type, op: .equals, value: filter.rawValue))
        case .snippet:
            rules.append(SmartListRule(field: .type, op: .equals, value: "snippet"))
        case .all:
            break
        }
        if let bundle = currentSourceAppBundle {
            rules.append(SmartListRule(field: .app, op: .equals, value: bundle))
        }
        switch currentDateFilter {
        case .any:
            break
        case .today:
            rules.append(SmartListRule(field: .date, op: .today, value: ""))
        case .last7Days:
            rules.append(SmartListRule(field: .date, op: .withinDays, value: "7"))
        case .last30Days:
            rules.append(SmartListRule(field: .date, op: .withinDays, value: "30"))
        }
        if pinnedOnly {
            rules.append(SmartListRule(field: .pinned, op: .equals, value: "1"))
        }
        guard !rules.isEmpty else {
            NSSound.beep()
            HUDController.shared.show("当前没有可保存的筛选条件")
            return
        }

        let alert = NSAlert()
        alert.messageText = "保存为智能列表"
        alert.informativeText = "将当前的搜索文字、类型、来源、时间和置顶筛选保存为智能列表。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = Database.shared.uniqueListName(
            base: trimmedQuery.isEmpty ? "保存的筛选" : "搜索：\(trimmedQuery.prefix(18))"
        )
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if runPanelModal(alert) == .alertFirstButtonReturn {
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let list = Database.shared.createSmartList(name: name, matchAll: true, rules: rules) {
                reloadListSelector()
                HUDController.shared.show("已保存智能列表“\(list.name)”")
            } else {
                NSSound.beep()
                HUDController.shared.show("名称无效或与现有列表重名")
            }
        }
        focusSearchField()
    }

    // MARK: - Drag card to list

    private func beginListDrop(for item: ClipboardItem) {
        cancelPendingClickPaste()
        hideListDropOverlay()
        let lists = Array(Database.shared.fetchLists().prefix(6))
        guard !lists.isEmpty else {
            HUDController.shared.show("还没有普通列表；可在“管理列表”中新建")
            return
        }

        let overlay = NSView()
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.wantsLayer = true
        overlay.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.97).cgColor
        overlay.layer?.cornerRadius = 10
        overlay.layer?.borderWidth = 1
        overlay.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
        overlay.layer?.shadowColor = NSColor.black.cgColor
        overlay.layer?.shadowOpacity = 0.18
        overlay.layer?.shadowRadius = 10
        overlay.layer?.shadowOffset = CGSize(width: 0, height: -2)

        let label = NSTextField(labelWithString: "拖到列表：")
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = .secondaryLabelColor

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(label)
        for list in lists {
            let button = DropListChipButton(
                list: list,
                onDropItem: { [weak self] itemID in
                    self?.dropItem(itemID, on: list)
                },
                onClick: { [weak self] in
                    self?.hideListDropOverlay()
                }
            )
            stack.addArrangedSubview(button)
        }
        overlay.addSubview(stack)
        backgroundView.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: railHost.topAnchor, constant: 10),
            overlay.leadingAnchor.constraint(equalTo: railHost.leadingAnchor, constant: 12),
            overlay.heightAnchor.constraint(equalToConstant: 40),
            stack.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor)
        ])
        listDropOverlay = overlay

        let work = DispatchWorkItem { [weak self] in
            self?.hideListDropOverlay()
        }
        dropOverlayHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    private func dropItem(_ itemID: String, on list: CustomList) {
        let added = Database.shared.addItemToList(itemID: itemID, listID: list.id)
        if added {
            HUDController.shared.show("已添加到“\(list.name)”")
            if case .custom(let currentID) = currentScope, currentID == list.id {
                reload(preferredID: itemID, preserveSelection: true)
            }
        } else {
            HUDController.shared.show("“\(list.name)”中已有这个条目")
        }
        hideListDropOverlay()
    }

    private func hideListDropOverlay() {
        dropOverlayHideWorkItem?.cancel()
        dropOverlayHideWorkItem = nil
        listDropOverlay?.removeFromSuperview()
        listDropOverlay = nil
    }

    // MARK: - List selector

    private func scopeKey(_ scope: ListScope) -> String {
        switch scope {
        case .all: return "all"
        case .custom(let id): return "custom:\(id)"
        case .smart(let id): return "smart:\(id)"
        }
    }

    private func scope(from key: String) -> ListScope {
        if key.hasPrefix("custom:") {
            return .custom(String(key.dropFirst("custom:".count)))
        }
        if key.hasPrefix("smart:") {
            return .smart(String(key.dropFirst("smart:".count)))
        }
        return .all
    }

    private func reloadListSelector() {
        let lists = Database.shared.fetchLists()
        let smartLists = Database.shared.fetchSmartLists()

        switch currentScope {
        case .all:
            break
        case .custom(let id):
            if !lists.contains(where: { $0.id == id }) {
                currentScope = .all
            }
        case .smart(let id):
            if !smartLists.contains(where: { $0.id == id }) {
                currentScope = .all
            }
        }

        let menu = NSMenu()
        menu.autoenablesItems = false

        let allItem = NSMenuItem(title: "所有条目", action: nil, keyEquivalent: "")
        allItem.representedObject = "all"
        allItem.isEnabled = true
        menu.addItem(allItem)

        if !lists.isEmpty {
            menu.addItem(.separator())
            let header = NSMenuItem(title: "普通列表", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for list in lists {
                let item = NSMenuItem(title: list.name, action: nil, keyEquivalent: "")
                item.representedObject = "custom:\(list.id)"
                item.isEnabled = true
                item.image = listMenuImage(symbol: list.icon ?? "folder", colorHex: list.colorHex)
                menu.addItem(item)
            }
        }

        if !smartLists.isEmpty {
            menu.addItem(.separator())
            let header = NSMenuItem(title: "智能列表", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for list in smartLists {
                let item = NSMenuItem(title: list.name, action: nil, keyEquivalent: "")
                item.representedObject = "smart:\(list.id)"
                item.isEnabled = true
                item.image = listMenuImage(symbol: list.icon ?? "bolt.fill", colorHex: list.colorHex)
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        let saveFilterItem = NSMenuItem(title: "将当前筛选存为智能列表…", action: nil, keyEquivalent: "")
        saveFilterItem.representedObject = "saveSmart"
        saveFilterItem.isEnabled = true
        menu.addItem(saveFilterItem)
        let manageItem = NSMenuItem(title: "管理列表…", action: nil, keyEquivalent: "")
        manageItem.representedObject = "manage"
        manageItem.isEnabled = true
        menu.addItem(manageItem)

        listPopUpButton.menu = menu
        let key = scopeKey(currentScope)
        if let selected = menu.items.first(where: { ($0.representedObject as? String) == key }) {
            listPopUpButton.select(selected)
        } else {
            listPopUpButton.select(allItem)
        }
    }

    private func listMenuImage(symbol: String, colorHex: String?) -> NSImage {
        if let colorHex, let color = NSColor(hex: colorHex) {
            let image = NSImage(size: NSSize(width: 14, height: 14))
            image.lockFocus()
            let path = NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 10, height: 10))
            color.setFill()
            path.fill()
            image.unlockFocus()
            image.isTemplate = false
            return image
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage()
        image.size = NSSize(width: 14, height: 14)
        image.isTemplate = true
        return image
    }

    // MARK: - Paste destination chooser

    private func runningAppsForPaste() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter {
                $0.activationPolicy == .regular
                    && !$0.isTerminated
                    && $0.bundleIdentifier != AppPaths.bundleIdentifier
            }
            .sorted {
                ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending
            }
    }

    private func rebuildPasteToMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let titleItem = NSMenuItem(title: "粘贴到…", action: nil, keyEquivalent: "")
        titleItem.isEnabled = true
        menu.addItem(titleItem)

        for app in runningAppsForPaste() {
            let item = NSMenuItem(
                title: app.localizedName ?? app.bundleIdentifier ?? "应用",
                action: nil,
                keyEquivalent: ""
            )
            item.representedObject = app
            item.image = app.icon
            item.isEnabled = true
            menu.addItem(item)
        }

        pasteToPopUpButton.menu = menu
        pasteToPopUpButton.selectItem(at: 0)
    }

    @objc private func pasteToDestinationSelected() {
        cancelPendingClickPaste()
        let selected = pasteToPopUpButton.selectedItem
        pasteToPopUpButton.selectItem(at: 0)
        guard let app = selected?.representedObject as? NSRunningApplication else { return }
        let targets = selectedItems
        guard !targets.isEmpty else {
            NSSound.beep()
            return
        }
        performPaste(items: targets, to: app, forcePaste: true)
    }

    // MARK: - Data

    private var selectedItems: [ClipboardItem] {
        guard !railModel.selectedIDs.isEmpty else { return [] }
        return items.filter { railModel.selectedIDs.contains($0.id) }
    }

    private var selectedItem: ClipboardItem? {
        if let primary = railModel.primaryID,
           let item = items.first(where: { $0.id == primary }) {
            return item
        }
        return selectedItems.first
    }

    private func focusSearchField() {
        closeQuickLook()
        clearHoverPreview()
        focusMode = .search
        panel.makeFirstResponder(searchField)
    }

    private func focusResults() {
        focusMode = .results
        panel.makeFirstResponder(backgroundView)
    }

    private func showQuickLook(for item: ClipboardItem) {
        if quickLookPanel == nil {
            let window = QuickLookPanel(
                contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            window.title = "Quick Look"
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.level = .floating
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let host = NSHostingView(rootView: ItemPreviewView(item: item))
            window.contentView = host
            quickLookHost = host
            quickLookPanel = window
        }

        quickLookHost?.rootView = ItemPreviewView(item: item)
        if let window = quickLookPanel {
            positionQuickLook(window)
            window.orderFrontRegardless()
        }
    }

    private func positionQuickLook(_ window: NSWindow) {
        let size = window.frame.size
        let screen = panel.screen ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let x = visible.midX - size.width / 2
        var y = panel.frame.maxY + 16
        if y + size.height > visible.maxY - 12 {
            y = visible.maxY - size.height - 12
        }
        y = max(y, visible.minY + 12)
        window.setFrameOrigin(NSPoint(x: max(x, visible.minX + 12), y: y))
    }

    private func closeQuickLook() {
        quickLookPanel?.orderOut(nil)
    }

    private func toggleQuickLook() {
        guard let item = selectedItem else {
            NSSound.beep()
            return
        }
        if quickLookPanel?.isVisible == true {
            closeQuickLook()
        } else {
            showQuickLook(for: item)
        }
    }

    private func cancelPendingClickPaste() {
        pendingClickPasteWorkItem?.cancel()
        pendingClickPasteWorkItem = nil
        pendingClickPasteItemID = nil
        pendingClickPasteToken = nil
    }

    private func scheduleClickPaste(_ item: ClipboardItem) {
        cancelPendingClickPaste()
        let token = UUID()
        pendingClickPasteItemID = item.id
        pendingClickPasteToken = token

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingClickPasteToken == token else { return }
            self.pendingClickPasteWorkItem = nil
            self.pendingClickPasteItemID = nil
            self.pendingClickPasteToken = nil
            guard self.panel.isVisible else { return }
            if AppSettings.shared.clickBehavior == .singleClickPaste {
                self.performPaste(item: item)
            }
        }
        pendingClickPasteWorkItem = work
        // Wait one full system double-click interval before treating this as
        // a single click. Otherwise a slower double-click could lose its
        // second click to the target app while we are already pasting.
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
    }

    private func handleHover(id: String, hovering: Bool) {
        if hovering {
            guard hoveredID != id,
                  items.contains(where: { $0.id == id }) else { return }
            hoveredID = id
            updatePreview()
        } else if hoveredID == id {
            hoveredID = nil
            updatePreview()
        }
    }

    private func clearHoverPreview() {
        guard hoveredID != nil else { return }
        hoveredID = nil
        updatePreview()
    }

    private func setSelection(
        _ ids: Set<String>,
        primary: String?,
        anchor: String?,
        scroll: Bool = true
    ) {
        hoveredID = nil
        railModel.selectedIDs = ids
        railModel.primaryID = primary
        railModel.anchorID = anchor
        if quickLookPanel?.isVisible == true {
            if let item = selectedItem {
                quickLookHost?.rootView = ItemPreviewView(item: item)
            } else {
                closeQuickLook()
            }
        }
        if scroll {
            railModel.requestScroll()
        }
        updatePreview()
        updateChrome()
    }

    private func selectOnly(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        setSelection([id], primary: id, anchor: id)
    }

    private func handleSelectionClick(
        id: String,
        toggle: Bool,
        extend: Bool,
        selectionOnly: Bool
    ) {
        guard let clickedIndex = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items[clickedIndex]

        if !toggle, !extend, !selectionOnly {
            if pendingClickPasteItemID == id {
                // Second click of a double-click: paste exactly once, now.
                // performPaste cancels the pending single-click paste.
                performPaste(item: item)
                return
            }
            cancelPendingClickPaste()
            setSelection([id], primary: id, anchor: id, scroll: false)
            focusResults()
            scheduleClickPaste(item)
            return
        }

        cancelPendingClickPaste()

        if extend {
            let anchorID = railModel.anchorID ?? railModel.primaryID ?? id
            let anchorIndex = items.firstIndex(where: { $0.id == anchorID }) ?? clickedIndex
            let lower = min(anchorIndex, clickedIndex)
            let upper = max(anchorIndex, clickedIndex)
            let ids = Set(items[lower...upper].map(\.id))
            setSelection(ids, primary: id, anchor: anchorID, scroll: false)
        } else if toggle {
            var ids = railModel.selectedIDs
            if ids.contains(id) {
                ids.remove(id)
                let primary: String?
                if railModel.primaryID == id {
                    primary = ids.first
                } else {
                    primary = railModel.primaryID
                }
                let anchor = railModel.anchorID == id ? primary : railModel.anchorID
                setSelection(ids, primary: primary, anchor: anchor, scroll: false)
            } else {
                ids.insert(id)
                setSelection(ids, primary: id, anchor: id, scroll: false)
            }
        } else {
            setSelection([id], primary: id, anchor: id, scroll: false)
        }

        focusResults()
    }

    private func moveSelection(by delta: Int, extending: Bool) {
        guard !items.isEmpty else {
            NSSound.beep()
            return
        }

        let currentIndex = railModel.primaryID.flatMap { id in
            items.firstIndex(where: { $0.id == id })
        }
        let targetIndex: Int
        if let currentIndex {
            targetIndex = min(max(currentIndex + delta, 0), items.count - 1)
        } else {
            targetIndex = delta >= 0 ? 0 : items.count - 1
        }

        let target = items[targetIndex]
        if extending {
            let anchorID = railModel.anchorID ?? railModel.primaryID ?? target.id
            let anchorIndex = items.firstIndex(where: { $0.id == anchorID }) ?? targetIndex
            let lower = min(anchorIndex, targetIndex)
            let upper = max(anchorIndex, targetIndex)
            let ids = Set(items[lower...upper].map(\.id))
            setSelection(ids, primary: target.id, anchor: anchorID)
        } else {
            setSelection([target.id], primary: target.id, anchor: target.id)
        }
    }

    private func selectItem(at index: Int, extending: Bool) {
        guard items.indices.contains(index) else { return }
        let target = items[index]
        if extending {
            let anchorID = railModel.anchorID ?? railModel.primaryID ?? target.id
            let anchorIndex = items.firstIndex(where: { $0.id == anchorID }) ?? index
            let lower = min(anchorIndex, index)
            let upper = max(anchorIndex, index)
            let ids = Set(items[lower...upper].map(\.id))
            setSelection(ids, primary: target.id, anchor: anchorID)
        } else {
            setSelection([target.id], primary: target.id, anchor: target.id)
        }
    }

    private func selectAllItems() {
        guard !items.isEmpty else {
            NSSound.beep()
            return
        }
        let ids = Set(items.map(\.id))
        let primary = railModel.primaryID.flatMap { ids.contains($0) ? $0 : nil } ?? items.first?.id
        setSelection(ids, primary: primary, anchor: items.first?.id)
        focusResults()
    }

    private func cycleListScope(forward: Bool) {
        var scopes: [ListScope] = [.all]
        scopes.append(contentsOf: Database.shared.fetchLists().map { .custom($0.id) })
        scopes.append(contentsOf: Database.shared.fetchSmartLists().map { .smart($0.id) })
        guard scopes.count > 1 else { return }

        let currentKey = scopeKey(currentScope)
        let currentIndex = scopes.firstIndex { scopeKey($0) == currentKey } ?? 0
        let nextIndex = (currentIndex + (forward ? 1 : -1) + scopes.count) % scopes.count
        currentScope = scopes[nextIndex]
        reloadListSelector()
        reload(preferredID: nil, preserveSelection: true)
    }

    private func reload(preferredID: String?, preserveSelection: Bool) {
        hoveredID = nil
        let previousIDs = railModel.selectedIDs
        let previousPrimary = railModel.primaryID
        let previousAnchor = railModel.anchorID

        items = Database.shared.fetchItems(
            filter: filter,
            search: query,
            limit: 500,
            scope: currentScope,
            sourceAppBundle: currentSourceAppBundle,
            dateFilter: currentDateFilter,
            pinnedOnly: pinnedOnly
        )
        railModel.items = items
        if case .custom(let listID) = currentScope {
            railModel.activeCustomListID = listID
        } else {
            railModel.activeCustomListID = nil
        }

        let preferred = preferredID.flatMap { id in
            items.contains(where: { $0.id == id }) ? id : nil
        }

        if let preferred {
            setSelection([preferred], primary: preferred, anchor: preferred)
        } else if preserveSelection {
            let valid = previousIDs.filter { id in
                items.contains(where: { $0.id == id })
            }
            if !valid.isEmpty {
                let primary = previousPrimary.flatMap { valid.contains($0) ? $0 : nil }
                    ?? valid.first
                let anchor = previousAnchor.flatMap { valid.contains($0) ? $0 : nil }
                    ?? primary
                setSelection(valid, primary: primary, anchor: anchor)
            } else if let first = items.first {
                setSelection([first.id], primary: first.id, anchor: first.id)
            } else {
                setSelection([], primary: nil, anchor: nil)
            }
        } else if let first = items.first {
            setSelection([first.id], primary: first.id, anchor: first.id)
        } else {
            setSelection([], primary: nil, anchor: nil)
        }
    }

    private func updateChrome() {
        let trusted = Permissions.isAccessibilityTrusted
        lastKnownTrustState = trusted
        let copyOnly = AppSettings.shared.pasteActionMode == .copyOnly
        if trusted || copyOnly {
            permissionButton.isHidden = true
            permissionButtonWidth.constant = 0
            hintLabel.stringValue = copyOnly
                ? "仅复制模式 · 悬停预览 · ⌘/Shift 多选 · ⌘1–9 快速复制 · esc 关闭"
                : Self.defaultHint
            hintLabel.textColor = .secondaryLabelColor
            hintLabel.toolTip = nil
        } else {
            permissionButton.isHidden = false
            permissionButtonWidth.constant = 118
            hintLabel.stringValue = "⚠︎ 未授权：单击只会复制"
            hintLabel.textColor = .systemOrange
            hintLabel.toolTip = "开启辅助功能权限后，单击条目可直接粘贴到当前应用的光标处"
        }

        var parts: [String] = []
        if !AppSettings.shared.monitorEnabled {
            parts.append("已暂停")
        }
        parts.append("\(items.count) 条")
        if railModel.selectedIDs.count > 1 {
            parts.append("已选 \(railModel.selectedIDs.count)")
        }
        countLabel.stringValue = parts.joined(separator: " · ")
    }

    @objc private func permissionButtonClicked() {
        Permissions.requestAccessibilityPrompt()
        Permissions.openAccessibilitySettings()
        HUDController.shared.show("请在系统设置中开启 PasteClone 的辅助功能权限")
    }

    private func updatePreview() {
        let hoveredItem = hoveredID.flatMap { id in
            items.first(where: { $0.id == id })
        }
        if let item = hoveredItem ?? selectedItem {
            let signature = "item:\(item.id):\(item.updatedAt.timeIntervalSince1970):\(item.contentHash):\(item.isPinned):\(item.title ?? "")"
            guard signature != lastPreviewSignature else { return }
            lastPreviewSignature = signature
            previewHost.rootView = ItemPreviewView(item: item)
            return
        }
        let title: String
        let hint: String
        if !AppSettings.shared.monitorEnabled {
            title = "监控已暂停"
            hint = "可在菜单栏选择“恢复监控”"
        } else if !items.isEmpty, railModel.selectedIDs.isEmpty {
            title = "没有选中条目"
            hint = "使用方向键或点击选择一个条目"
        } else if !query.isEmpty {
            title = "没有结果"
            hint = "没有匹配“\(query)”的条目"
        } else if hasAdHocFilters {
            title = "没有结果"
            hint = "没有符合当前来源、时间或置顶筛选的条目"
        } else if filter != .all {
            title = "当前列表为空"
            hint = "复制一些内容，或切换到“全部”"
        } else if case .smart = currentScope {
            title = "智能列表为空"
            hint = "没有符合条件的条目"
        } else if case .custom = currentScope {
            title = "列表为空"
            hint = "右键条目并选择“添加到列表”"
        } else {
            title = "没有可预览的内容"
            hint = "复制一些内容，再按 ⌘⇧V"
        }
        let signature = "empty:\(title):\(hint)"
        guard signature != lastPreviewSignature else { return }
        lastPreviewSignature = signature
        previewHost.rootView = ItemPreviewView(item: nil, emptyTitle: title, emptyHint: hint)
    }

    // MARK: - Keyboard

    private static let quickPasteKeyCodes: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 0,
        UInt16(kVK_ANSI_2): 1,
        UInt16(kVK_ANSI_3): 2,
        UInt16(kVK_ANSI_4): 3,
        UInt16(kVK_ANSI_5): 4,
        UInt16(kVK_ANSI_6): 5,
        UInt16(kVK_ANSI_7): 6,
        UInt16(kVK_ANSI_8): 7,
        UInt16(kVK_ANSI_9): 8
    ]

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        // Do not steal keys while an input method (e.g. Pinyin) is composing.
        if let editor = searchField.currentEditor() as? NSTextView, editor.hasMarkedText() {
            return event
        }

        cancelPendingClickPaste()
        clearHoverPreview()

        let code = event.keyCode
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let command = mods.contains(.command)
        let option = mods.contains(.option)
        let shift = mods.contains(.shift)
        let control = mods.contains(.control)

        if command, let index = Self.quickPasteKeyCodes[code] {
            guard index < items.count else {
                NSSound.beep()
                return nil
            }
            let item = items[index]
            setSelection([item.id], primary: item.id, anchor: item.id)
            performPaste(item: item, asPlainText: shift)
            return nil
        }

        if code == UInt16(kVK_Escape), !command, !control, !option {
            if quickLookPanel?.isVisible == true {
                closeQuickLook()
                return nil
            }
            if !query.isEmpty {
                searchField.stringValue = ""
                query = ""
                reload(preferredID: nil, preserveSelection: true)
                focusSearchField()
                return nil
            }
            hide(restoreFocus: true)
            return nil
        }

        if code == UInt16(kVK_Tab), !command, !control, !option {
            if focusMode == .search {
                focusResults()
            } else {
                focusSearchField()
            }
            return nil
        }

        if code == UInt16(kVK_Space),
           focusMode == .results,
           !command, !control, !option {
            toggleQuickLook()
            return nil
        }

        let isArrow = code == UInt16(kVK_LeftArrow)
            || code == UInt16(kVK_RightArrow)
            || code == UInt16(kVK_UpArrow)
            || code == UInt16(kVK_DownArrow)
        if isArrow {
            if option || control {
                return event
            }
            if command {
                if code == UInt16(kVK_UpArrow) || code == UInt16(kVK_DownArrow) {
                    guard !items.isEmpty else {
                        NSSound.beep()
                        return nil
                    }
                    let targetIndex = code == UInt16(kVK_UpArrow) ? 0 : items.count - 1
                    selectItem(at: targetIndex, extending: shift)
                    return nil
                }
                if code == UInt16(kVK_LeftArrow) || code == UInt16(kVK_RightArrow) {
                    cycleListScope(forward: code == UInt16(kVK_RightArrow))
                    return nil
                }
                return event
            }
            guard !items.isEmpty else {
                NSSound.beep()
                return nil
            }
            let backwards = code == UInt16(kVK_LeftArrow) || code == UInt16(kVK_UpArrow)
            moveSelection(by: backwards ? -1 : 1, extending: shift)
            return nil
        }

        if code == UInt16(kVK_Return) || code == UInt16(kVK_ANSI_KeypadEnter) {
            if option {
                copySelected()
            } else if shift {
                performPaste(asPlainText: true)
            } else if focusMode == .search, !query.isEmpty {
                focusResults()
            } else {
                performPaste()
            }
            return nil
        }

        if focusMode == .results,
           (code == UInt16(kVK_Delete) || code == UInt16(kVK_ForwardDelete)),
           !command, !control, !option {
            deleteSelected()
            return nil
        }

        if command {
            switch code {
            case UInt16(kVK_ANSI_C):
                copySelected()
                return nil
            case UInt16(kVK_ANSI_P):
                togglePinSelected()
                return nil
            case UInt16(kVK_ANSI_E):
                editSelectedItem()
                return nil
            case UInt16(kVK_ANSI_R):
                renameSelectedItem()
                return nil
            case UInt16(kVK_ANSI_N):
                hide(restoreFocus: false)
                onNewText?()
                return nil
            case UInt16(kVK_ANSI_O):
                openSelectedItem()
                return nil
            case UInt16(kVK_ANSI_F):
                focusSearchField()
                return nil
            case UInt16(kVK_ANSI_A):
                selectAllItems()
                return nil
            case UInt16(kVK_Delete):
                deleteSelected()
                return nil
            case UInt16(kVK_ANSI_Comma):
                hide(restoreFocus: false)
                onOpenSettings?()
                return nil
            default:
                break
            }
        }

        // When results are focused, starting to type should return focus to
        // the search field and feed the character into the search query.
        if focusMode == .results,
           !command, !control, !option,
           let chars = event.characters, !chars.isEmpty,
           chars.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) {
            focusSearchField()
            return event
        }

        return event
    }

    // MARK: - Rail commands

    private func handleRailCommand(_ command: ClipboardRailCommand) {
        switch command {
        case .select(let id, let toggle, let extend, let selectionOnly):
            handleSelectionClick(
                id: id,
                toggle: toggle,
                extend: extend,
                selectionOnly: selectionOnly
            )
        case .hover(let id, let hovering):
            handleHover(id: id, hovering: hovering)
        case .paste(let item):
            performPaste(item: item)
        case .pastePlainText(let item):
            performPaste(item: item, asPlainText: true)
        case .copy(let item):
            copy(item: item)
        case .togglePin(let item):
            togglePin(item: item)
        case .delete(let item):
            delete(item: item)
        case .editSnippet(let item):
            editSnippet(item: item)
        case .toggleList(let item, let listID):
            toggleListMembership(item: item, listID: listID)
        case .manageLists:
            hide(restoreFocus: false)
            onManageLists?()
        case .pasteTo(let item, let app):
            performPaste(item: item, to: app)
        case .moveInList(let item, let up):
            if case .custom(let listID) = currentScope {
                if Database.shared.moveItemInList(listID: listID, itemID: item.id, up: up) {
                    reload(preferredID: item.id, preserveSelection: true)
                    HUDController.shared.show(up ? "已上移" : "已下移")
                } else {
                    NSSound.beep()
                }
            } else {
                NSSound.beep()
            }
        case .addToPasteStack(let item):
            addIDsToPasteStack([item.id])
        case .open(let item):
            open(item: item)
        case .dragStarted(let item):
            beginListDrop(for: item)
        case .textTransform(let item, let transform):
            showTextTransformPreview(item: item, transform: transform)
        }
    }

    // MARK: - Actions

    private func restoreFocusAfterAction() {
        if focusMode == .search {
            panel.makeFirstResponder(searchField)
        } else {
            panel.makeFirstResponder(backgroundView)
        }
    }

    private func activateApplication(_ app: NSRunningApplication) {
        guard !app.isTerminated else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
            return
        }
        if !NSApp.isActive {
            NSApp.activate()
        }
        NSApp.yieldActivation(to: app)
        _ = app.activate(from: .current, options: [.activateAllWindows])
    }

    private func pasteTarget(explicit: NSRunningApplication?) -> NSRunningApplication? {
        if let explicit, !explicit.isTerminated {
            return explicit
        }
        if let front = NSWorkspace.shared.frontmostApplication,
           !front.isTerminated,
           front.bundleIdentifier != AppPaths.bundleIdentifier {
            return front
        }
        if let targetApp, !targetApp.isTerminated {
            return targetApp
        }
        return nil
    }

    private func sendPasteKeystrokeWhenFrontmost(
        to target: NSRunningApplication,
        attempt: Int = 0
    ) {
        guard !target.isTerminated else { return }
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        if frontPID == target.processIdentifier {
            // Give the newly activated app a moment to install its key
            // window before injecting Cmd+V, then verify it is still front.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self else { return }
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier {
                    Self.sendPasteKeystroke()
                } else {
                    self.sendPasteKeystrokeWhenFrontmost(to: target, attempt: attempt + 1)
                }
            }
            return
        }

        guard attempt < 80 else {
            HUDController.shared.show("已复制；目标应用未能激活，请手动按 ⌘V")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            self?.sendPasteKeystrokeWhenFrontmost(to: target, attempt: attempt + 1)
        }
    }

    @discardableResult
    private func performPaste(asPlainText: Bool = false) -> Bool {
        performPaste(items: selectedItems, asPlainText: asPlainText)
    }

    @discardableResult
    private func performPaste(item: ClipboardItem, asPlainText: Bool = false) -> Bool {
        performPaste(items: [item], asPlainText: asPlainText)
    }

    @discardableResult
    private func performPaste(item: ClipboardItem, to app: NSRunningApplication) -> Bool {
        performPaste(items: [item], to: app, forcePaste: true)
    }

    @discardableResult
    private func performPaste(
        items: [ClipboardItem],
        asPlainText: Bool = false,
        to explicitApp: NSRunningApplication? = nil,
        forcePaste: Bool = false
    ) -> Bool {
        cancelPendingClickPaste()
        guard !items.isEmpty else {
            NSSound.beep()
            return false
        }
        let trusted = Permissions.isAccessibilityTrusted
        let wrote: Bool
        if asPlainText {
            wrote = PasteboardWriter.writePlainText(items: items)
        } else {
            wrote = PasteboardWriter.write(items: items)
        }
        guard wrote else {
            NSSound.beep()
            return false
        }

        for item in items {
            Database.shared.touchItem(id: item.id)
        }

        let shouldAutoPaste = forcePaste || AppSettings.shared.pasteActionMode == .autoPaste
        guard shouldAutoPaste else {
            hide(restoreFocus: true)
            HUDController.shared.show("已复制到剪贴板（仅复制模式）")
            return true
        }

        // Determine the destination before hiding. This mirrors Paste's
        // "Paste Items: To active app": use the app that is active while the
        // shelf is open, falling back to the app that was active before.
        let target = pasteTarget(explicit: explicitApp)
        hide(restoreFocus: false)

        guard let target, !target.isTerminated else {
            HUDController.shared.show("已复制到剪贴板")
            return true
        }
        activateApplication(target)

        if trusted {
            sendPasteKeystrokeWhenFrontmost(to: target)
        } else {
            Permissions.requestAccessibilityPrompt()
            HUDController.shared.show("已复制；开启辅助功能权限后单击即可直接粘贴")
        }
        return true
    }

    private func copySelected() {
        let targets = selectedItems
        guard !targets.isEmpty else {
            NSSound.beep()
            return
        }
        guard PasteboardWriter.write(items: targets) else {
            NSSound.beep()
            return
        }
        for item in targets {
            Database.shared.touchItem(id: item.id)
        }
        hide(restoreFocus: true)
        HUDController.shared.show("已复制到剪贴板")
    }

    private func copy(item: ClipboardItem) {
        guard PasteboardWriter.write(items: [item]) else {
            NSSound.beep()
            return
        }
        Database.shared.touchItem(id: item.id)
        hide(restoreFocus: true)
        HUDController.shared.show("已复制到剪贴板")
    }

    private func showTextTransformPreview(item: ClipboardItem, transform: TextTransformation) {
        guard let source = item.transformSourceText,
              let result = transform.apply(to: source) else {
            NSSound.beep()
            HUDController.shared.show("此转换不适用于当前内容")
            return
        }
        cancelPendingClickPaste()
        let alert = NSAlert()
        alert.messageText = transform.title
        let delta = result.count - source.count
        let description = delta == 0 ? "字符数不变" : "\(delta > 0 ? "+" : "")\(delta) 字符"
        alert.informativeText = "\(source.count) 个字符 → \(result.count) 个字符（\(description)）"
        alert.addButton(withTitle: "复制结果")
        let replaceTitle: String
        if item.isSnippet {
            replaceTitle = "替换片段内容"
        } else if item.isImage {
            replaceTitle = "替换 OCR 文字"
        } else {
            replaceTitle = "替换原条目"
        }
        alert.addButton(withTitle: replaceTitle)
        alert.addButton(withTitle: "取消")
        alert.buttons.last?.keyEquivalent = "\u{1b}"
        alert.accessoryView = transformPreviewView(for: result)

        switch runPanelModal(alert) {
        case .alertFirstButtonReturn:
            copyTransformResult(result)
        case .alertSecondButtonReturn:
            replaceContent(of: item, with: result)
        default:
            focusSearchField()
        }
    }

    private func transformPreviewView(for text: String) -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 520, height: 260))
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .textColor
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        var preview = text
        let previewLimit = 6000
        if text.count > previewLimit {
            let end = text.index(text.startIndex, offsetBy: previewLimit)
            preview = String(text[..<end]) + "\n\n… 预览已截断；复制或替换仍使用完整的 \(text.count) 个字符。"
        }
        textView.string = preview
        scroll.documentView = textView
        return scroll
    }

    private func copyTransformResult(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            NSSound.beep()
            return
        }
        ClipboardMonitor.shared.markCurrentChangeCount()
        hide(restoreFocus: true)
        HUDController.shared.show("已复制转换结果")
    }

    private func replaceContent(of item: ClipboardItem, with text: String) {
        if item.isSnippet {
            Database.shared.updateSnippet(id: item.id, title: item.title ?? "未命名片段", content: text)
            reload(preferredID: item.id, preserveSelection: true)
            HUDController.shared.show("已替换片段内容")
        } else if item.isImage {
            Database.shared.updateOCR(itemID: item.id, ocrText: text)
            reload(preferredID: item.id, preserveSelection: true)
            HUDController.shared.show("已替换 OCR 文字")
        } else if Database.shared.updateTextItem(id: item.id, title: item.title, plainText: text) {
            reload(preferredID: item.id, preserveSelection: true)
            HUDController.shared.show("已替换原条目")
        } else {
            NSSound.beep()
        }
        focusSearchField()
    }

    private func deleteSelected() {
        let targets = selectedItems
        guard !targets.isEmpty else {
            NSSound.beep()
            return
        }
        for item in targets {
            Database.shared.deleteItem(id: item.id)
        }
        reload(preferredID: nil, preserveSelection: true)
        restoreFocusAfterAction()
        HUDController.shared.show(targets.count > 1 ? "已删除 \(targets.count) 项" : "已删除")
    }

    private func delete(item: ClipboardItem) {
        Database.shared.deleteItem(id: item.id)
        reload(preferredID: nil, preserveSelection: true)
        restoreFocusAfterAction()
        HUDController.shared.show("已删除")
    }

    private func togglePinSelected() {
        let targets = selectedItems
        guard !targets.isEmpty else {
            NSSound.beep()
            return
        }
        let shouldPin = !targets.allSatisfy(\.isPinned)
        for item in targets where item.isPinned != shouldPin {
            _ = Database.shared.togglePinned(id: item.id)
        }
        reload(preferredID: nil, preserveSelection: true)
        restoreFocusAfterAction()
        if targets.count > 1 {
            HUDController.shared.show(shouldPin ? "已置顶 \(targets.count) 项" : "已取消置顶 \(targets.count) 项")
        } else {
            HUDController.shared.show(shouldPin ? "已置顶" : "已取消置顶")
        }
    }

    private func togglePin(item: ClipboardItem) {
        let pinned = Database.shared.togglePinned(id: item.id)
        reload(preferredID: nil, preserveSelection: true)
        restoreFocusAfterAction()
        HUDController.shared.show(pinned ? "已置顶" : "已取消置顶")
    }

    private func editSelectedSnippet() {
        let targets = selectedItems
        guard targets.count == 1, let item = targets.first, item.isSnippet else {
            NSSound.beep()
            return
        }
        editSnippet(item: item)
    }

    private func editSnippet(item: ClipboardItem) {
        guard item.isSnippet else {
            NSSound.beep()
            return
        }
        hide(restoreFocus: false)
        onEditSnippet?(item)
    }

    private func toggleListMembership(item: ClipboardItem, listID: String) {
        let isMember = Database.shared.itemListMemberships(itemID: item.id).contains(listID)
        let changed: Bool
        if isMember {
            changed = Database.shared.removeItemFromList(itemID: item.id, listID: listID)
        } else {
            changed = Database.shared.addItemToList(itemID: item.id, listID: listID)
        }
        if changed {
            reload(preferredID: nil, preserveSelection: true)
            restoreFocusAfterAction()
            HUDController.shared.show(isMember ? "已从列表移除" : "已添加到列表")
        }
    }

    @objc private func filterChanged() {
        cancelPendingClickPaste()
        let index = filterControl.selectedSegment
        guard index >= 0, index < ItemFilter.allCases.count else { return }
        filter = ItemFilter.allCases[index]
        reload(preferredID: nil, preserveSelection: false)
        focusSearchField()
    }

    @objc private func listSelectionChanged() {
        cancelPendingClickPaste()
        guard let key = listPopUpButton.selectedItem?.representedObject as? String else { return }
        if key == "manage" {
            hide(restoreFocus: false)
            onManageLists?()
            return
        }
        if key == "saveSmart" {
            // Restore the pop-up selection before showing the modal sheet.
            reloadListSelector()
            saveCurrentFiltersAsSmartList()
            return
        }
        currentScope = scope(from: key)
        reload(preferredID: nil, preserveSelection: true)
        focusSearchField()
    }

    @objc private func addSnippetClicked() {
        hide(restoreFocus: false)
        onNewSnippet?()
    }

    @objc private func settingsClicked() {
        hide(restoreFocus: false)
        onOpenSettings?()
    }

    static func sendPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) {
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidBeginEditing(_ obj: Notification) {
        focusMode = .search
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSSearchField, field === searchField else { return }
        focusMode = .search
        query = field.stringValue
        reload(preferredID: nil, preserveSelection: false)
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        guard !isHiding, panel.isVisible else { return }
        hide(restoreFocus: false)
    }
}
