import AppKit
import Carbon
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var panelController: ClipboardPanelController!
    private var settingsController: SettingsWindowController?
    private var listsManagerController: ListsManagerWindowController?
    private var snippetEditorController: SnippetEditorController?
    private var textItemEditorController: TextItemEditorController?
    private var pasteStackController: PasteStackWindowController?

    private var lastExternalApp: NSRunningApplication?
    private var workspaceObserver: NSObjectProtocol?
    private var itemsObserver: NSObjectProtocol?
    private var listsObserver: NSObjectProtocol?
    private var settingsObserver: NSObjectProtocol?
    private var showPanelObserver: NSObjectProtocol?
    private var shortcutRecordingObserver: NSObjectProtocol?

    private var cleanupTimer: Timer?
    private var lastCleanupSignature = ""
    private var lastHotKeySignature = ""
    private var didPromptAccessibilityOnShow = false

    private var countMenuItem: NSMenuItem?
    private var monitorMenuItem: NSMenuItem?
    private var accessibilityMenuItem: NSMenuItem?
    private var openPanelMenuItem: NSMenuItem?
    private var stackNextMenuItem: NSMenuItem?

    private let arguments = CommandLine.arguments

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppPaths.ensureDirectories()
        setupMainMenu()
        updateLastExternalApp()
        setupPanelController()
        setupStatusItem()
        setupObservers()

        if arguments.contains("--demo-data") {
            DemoData.insertIfNeeded()
        }

        let settings = AppSettings.shared
        lastCleanupSignature = "\(settings.retentionDays)-\(settings.maxItems)"
        _ = Database.shared.cleanup(
            retentionDays: settings.retentionDays,
            maxItems: settings.maxItems
        )

        ClipboardMonitor.shared.start()
        setupHotKey()
        setupCleanupTimer()
        updateMenuStates()
        handleLaunchArguments()

        // With an empty database, open the panel so the app is discoverable
        // (in particular on first launch). Debug/automation runs pass
        // arguments and skip this.
        if arguments.count <= 1, Database.shared.countItems() == 0 {
            DispatchQueue.main.async { [weak self] in
                self?.showPanel()
            }
        }

    }

    func applicationWillTerminate(_ notification: Notification) {
        ClipboardMonitor.shared.stop()
        HotKeyManager.shared.unregister()
        DoubleTapShortcutMonitor.shared.configure(modifier: nil)
        cleanupTimer?.invalidate()

        if let workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver) }
        if let itemsObserver { NotificationCenter.default.removeObserver(itemsObserver) }
        if let listsObserver { NotificationCenter.default.removeObserver(listsObserver) }
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        if let showPanelObserver { NotificationCenter.default.removeObserver(showPanelObserver) }
        if let shortcutRecordingObserver { NotificationCenter.default.removeObserver(shortcutRecordingObserver) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panelController.isVisible {
            showPanel()
        }
        return true
    }

    // MARK: - Setup

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 PasteClone", action: NSSelectorFromString("orderFrontStandardAboutPanel:"), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出 PasteClone", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: NSSelectorFromString("redo:"), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "剪切", action: NSSelectorFromString("cut:"), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: NSSelectorFromString("copy:"), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: NSSelectorFromString("paste:"), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: NSSelectorFromString("selectAll:"), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    private func setupPanelController() {
        let controller = ClipboardPanelController()
        controller.onOpenSettings = { [weak self] in
            self?.presentSettings()
        }
        controller.onNewSnippet = { [weak self] in
            self?.presentSnippetEditor(item: nil, reopenPanel: true)
        }
        controller.onEditSnippet = { [weak self] item in
            self?.presentSnippetEditor(item: item, reopenPanel: true)
        }
        controller.onEditItem = { [weak self] item in
            self?.presentItemEditor(item: item)
        }
        controller.onNewText = { [weak self] in
            self?.presentNewTextEditor()
        }
        controller.onShowPasteStack = { [weak self] in
            self?.presentPasteStack()
        }
        controller.onManageLists = { [weak self] in
            self?.presentListsManager()
        }
        panelController = controller
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "PasteClone")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "PasteClone（⌘⇧V）"
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let openItem = makeMenuItem("打开 PasteClone", action: #selector(openPanelAction), key: "v", modifiers: [.command, .shift])
        openPanelMenuItem = openItem
        menu.addItem(openItem)

        let newSnippetItem = makeMenuItem("新建片段…", action: #selector(newSnippetAction), key: "")
        menu.addItem(newSnippetItem)

        let newTextItem = makeMenuItem("新建文本…", action: #selector(newTextAction), key: "")
        menu.addItem(newTextItem)

        let manageListsItem = makeMenuItem("管理列表…", action: #selector(manageListsAction), key: "")
        menu.addItem(manageListsItem)

        let stackItem = makeMenuItem("粘贴栈…", action: #selector(pasteStackAction), key: "")
        menu.addItem(stackItem)

        let stackNextItem = makeMenuItem("粘贴下一项", action: #selector(pasteStackNextAction), key: "")
        stackNextMenuItem = stackNextItem
        menu.addItem(stackNextItem)

        countMenuItem = {
            let item = NSMenuItem(title: "共 0 条", action: nil, keyEquivalent: "")
            item.isEnabled = false
            return item
        }()
        if let countMenuItem { menu.addItem(countMenuItem) }

        menu.addItem(NSMenuItem.separator())

        monitorMenuItem = makeMenuItem("暂停监控", action: #selector(toggleMonitoringAction), key: "")
        if let monitorMenuItem { menu.addItem(monitorMenuItem) }

        let clearItem = makeMenuItem("清空未置顶历史…", action: #selector(clearHistoryAction), key: "")
        menu.addItem(clearItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = makeMenuItem("设置…", action: #selector(openSettingsAction), key: ",", modifiers: [.command])
        menu.addItem(settingsItem)

        accessibilityMenuItem = makeMenuItem("辅助功能权限：未授权…", action: #selector(openAccessibilityAction), key: "")
        if let accessibilityMenuItem { menu.addItem(accessibilityMenuItem) }

        menu.addItem(NSMenuItem.separator())
        let quitItem = makeMenuItem("退出 PasteClone", action: #selector(quitAction), key: "q", modifiers: [.command])
        menu.addItem(quitItem)

        statusItem = item
        statusItem.menu = menu
        updateShortcutDisplay()
    }

    private func makeMenuItem(
        _ title: String,
        action: Selector,
        key: String,
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        item.isEnabled = true
        return item
    }

    private func setupObservers() {
        // NSWorkspace posts activation notifications on its own notification
        // center, not NotificationCenter.default. Using the default center
        // meant this observer never fired and lastExternalApp stayed whatever
        // happened to be frontmost when PasteClone launched.
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.bundleIdentifier != AppPaths.bundleIdentifier {
                self?.lastExternalApp = app
            }
        }

        itemsObserver = NotificationCenter.default.addObserver(
            forName: .itemsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.panelController.databaseDidChange()
            self.updateMenuStates()
        }

        listsObserver = NotificationCenter.default.addObserver(
            forName: .listsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.panelController.listsDidChange()
        }

        settingsObserver = NotificationCenter.default.addObserver(
            forName: .settingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.settingsDidChange()
        }

        showPanelObserver = NotificationCenter.default.addObserver(
            forName: .showPanelRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.showPanel()
        }

        shortcutRecordingObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecordingDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let isRecording = notification.userInfo?["isRecording"] as? Bool ?? false
            if isRecording {
                HotKeyManager.shared.unregister()
                DoubleTapShortcutMonitor.shared.setSuspended(true)
            } else {
                DoubleTapShortcutMonitor.shared.setSuspended(false)
                self.applyHotKeys(reportErrors: false)
            }
        }
    }

    private func setupHotKey() {
        HotKeyManager.shared.onTogglePanel = { [weak self] in
            self?.togglePanel()
        }
        HotKeyManager.shared.onStackNext = { [weak self] in
            self?.pasteStackNextFromAnywhere()
        }
        DoubleTapShortcutMonitor.shared.onTrigger = { [weak self] in
            self?.togglePanel()
        }
        applyHotKeys(reportErrors: false)
    }

    private func applyHotKeys(reportErrors: Bool) {
        let settings = AppSettings.shared
        let main = settings.mainShortcut
        let stack = settings.stackNextShortcut
        lastHotKeySignature = "\(main.signature)|\(stack.signature)"
        DoubleTapShortcutMonitor.shared.configure(
            modifier: main.isDoubleTapShortcut ? main.doubleTapModifier : nil
        )
        let result = HotKeyManager.shared.configure(main: main, stackNext: stack)
        if reportErrors {
            if !result.main {
                HUDController.shared.show("快捷键 \(main.display) 注册失败")
            } else if !result.stack {
                HUDController.shared.show("粘贴栈快捷键 \(stack.display) 注册失败")
            } else if main.isDoubleTapShortcut && !Permissions.isAccessibilityTrusted {
                HUDController.shared.show("双击 \(main.modifierSymbols) 需要辅助功能权限")
            }
        }
    }

    private func pasteStackNextFromAnywhere() {
        let target = currentExternalApp()
        panelController.pasteNextStackItem(to: target)
    }

    private func updateShortcutDisplay() {
        let settings = AppSettings.shared
        if let openPanelMenuItem {
            openPanelMenuItem.keyEquivalent = settings.mainShortcut.menuKeyEquivalent ?? ""
            openPanelMenuItem.keyEquivalentModifierMask = settings.mainShortcut.menuModifiers
        }
        stackNextMenuItem?.title = "粘贴下一项（\(settings.stackNextShortcut.display)）"
        statusItem?.button?.toolTip = "PasteClone（\(settings.mainShortcut.display)）"
    }

    private func setupCleanupTimer() {
        let timer = Timer(timeInterval: 300, repeats: true) { _ in
            let settings = AppSettings.shared
            _ = Database.shared.cleanup(
                retentionDays: settings.retentionDays,
                maxItems: settings.maxItems
            )
        }
        RunLoop.main.add(timer, forMode: .common)
        cleanupTimer = timer
    }

    // MARK: - Last external app tracking

    private func updateLastExternalApp() {
        if let app = NSWorkspace.shared.frontmostApplication,
           app.bundleIdentifier != AppPaths.bundleIdentifier {
            lastExternalApp = app
        }
    }

    private func currentExternalApp() -> NSRunningApplication? {
        if let app = NSWorkspace.shared.frontmostApplication,
           app.bundleIdentifier != AppPaths.bundleIdentifier {
            return app
        }
        return lastExternalApp
    }

    // MARK: - Panel

    private func showPanel(
        filter: ItemFilter = .all,
        preferredID: String? = nil,
        scope: ListScope? = nil
    ) {
        settingsController?.window?.close()
        if arguments.count <= 1,
           !Permissions.isAccessibilityTrusted,
           !didPromptAccessibilityOnShow {
            didPromptAccessibilityOnShow = true
            Permissions.requestAccessibilityPrompt()
        }
        // Prefer the app that is actually frontmost right now. This also
        // makes target selection robust if an activation notification is
        // still queued; lastExternalApp is the fallback while PasteClone
        // itself (or one of its editor windows) is active.
        var target = currentExternalApp() ?? lastExternalApp
        if target?.isTerminated == true { target = nil }
        if let target, target.bundleIdentifier != AppPaths.bundleIdentifier {
            lastExternalApp = target
        }
        panelController.show(targetApp: target, filter: filter, preferredID: preferredID, scope: scope)
    }

    private func togglePanel() {
        if panelController.isVisible {
            panelController.hide(restoreFocus: true)
        } else {
            showPanel()
        }
    }

    private func presentSettings() {
        panelController.hide(restoreFocus: false)
        if settingsController == nil {
            settingsController = SettingsWindowController()
        }
        settingsController?.present()
    }

    private func presentListsManager() {
        panelController.hide(restoreFocus: false)
        settingsController?.window?.close()
        if listsManagerController == nil {
            listsManagerController = ListsManagerWindowController(onDone: { [weak self] in
                self?.listsManagerController?.window?.close()
                self?.showPanel()
            })
        }
        listsManagerController?.present()
    }

    private func presentSnippetEditor(item: ClipboardItem?, reopenPanel: Bool) {
        panelController.hide(restoreFocus: false)
        let controller = SnippetEditorController(
            item: item,
            onSave: { [weak self] title, content in
                guard let self else { return }
                if let item, item.isSnippet {
                    Database.shared.updateSnippet(id: item.id, title: title, content: content)
                    self.showPanel(filter: .snippet, preferredID: item.id, scope: .all)
                } else {
                    let newItem = Database.shared.addSnippet(title: title, content: content)
                    self.showPanel(filter: .snippet, preferredID: newItem.id, scope: .all)
                }
            },
            onCancel: { [weak self] in
                guard let self, reopenPanel else { return }
                self.showPanel()
            }
        )
        snippetEditorController = controller
        controller.present()
    }

    private func presentItemEditor(item: ClipboardItem) {
        panelController.hide(restoreFocus: false)
        let isImage = item.isImage
        let controller = TextItemEditorController(
            windowTitle: isImage ? "编辑图片 OCR 文字" : "编辑条目",
            heading: isImage ? "编辑图片 OCR 文字" : "编辑文本",
            contentLabel: isImage ? "OCR 识别文字" : "内容",
            footnote: isImage
                ? "修改用于搜索和纯文本粘贴的识别文本；图片本身不会改变。"
                : "保存后仅保留纯文本，原有 RTF/HTML 格式会被清除；搜索索引会同步更新。",
            initialTitle: item.title ?? "",
            initialContent: isImage ? (item.ocrText ?? "") : (item.plainText ?? ""),
            requiresContent: !isImage,
            onSave: { [weak self] title, content in
                guard let self else { return }
                if isImage {
                    _ = Database.shared.updateTitle(id: item.id, title: title)
                    Database.shared.updateOCR(itemID: item.id, ocrText: content)
                } else {
                    Database.shared.updateTextItem(id: item.id, title: title, plainText: content)
                }
                self.showPanel(preferredID: item.id)
            },
            onCancel: { [weak self] in
                self?.showPanel()
            }
        )
        textItemEditorController = controller
        controller.present()
    }

    private func presentNewTextEditor() {
        panelController.hide(restoreFocus: false)
        let controller = TextItemEditorController(
            windowTitle: "新建文本",
            heading: "新建文本条目",
            contentLabel: "内容",
            footnote: "保存后会加入剪贴板历史，不会自动写入系统剪贴板。",
            initialTitle: "",
            initialContent: "",
            onSave: { [weak self] title, content in
                guard let self else { return }
                let item = Database.shared.addTextItem(title: title, text: content)
                self.showPanel(preferredID: item.id)
            },
            onCancel: { [weak self] in
                self?.showPanel()
            }
        )
        textItemEditorController = controller
        controller.present()
    }

    private func presentPasteStack() {
        panelController.hide(restoreFocus: false)
        pasteStackController?.window?.close()
        let controller = PasteStackWindowController(
            shortcutDisplay: AppSettings.shared.stackNextShortcut.display,
            onPasteNext: { [weak self] in
                self?.pasteStackNextFromAnywhere()
            },
            onPasteAll: { [weak self] in
                self?.pasteStackAllFromAnywhere()
            },
            onClose: {}
        )
        pasteStackController = controller
        controller.present()
    }

    private func pasteStackAllFromAnywhere() {
        let target = currentExternalApp()
        panelController.pasteAllStackItems(to: target)
    }

    private func settingsDidChange() {
        updateMenuStates()
        let settings = AppSettings.shared
        let signature = "\(settings.retentionDays)-\(settings.maxItems)"
        if signature != lastCleanupSignature {
            lastCleanupSignature = signature
            _ = Database.shared.cleanup(
                retentionDays: settings.retentionDays,
                maxItems: settings.maxItems
            )
        }
        let hotKeySignature = "\(settings.mainShortcut.signature)|\(settings.stackNextShortcut.signature)"
        if hotKeySignature != lastHotKeySignature {
            applyHotKeys(reportErrors: true)
            updateShortcutDisplay()
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenuStates()
    }

    private func updateMenuStates() {
        let settings = AppSettings.shared
        monitorMenuItem?.title = settings.monitorEnabled ? "暂停监控" : "恢复监控"
        accessibilityMenuItem?.title = Permissions.isAccessibilityTrusted ? "辅助功能权限：已授权" : "辅助功能权限：未授权…"
        countMenuItem?.title = "共 \(Database.shared.countItems()) 条"
    }

    @objc private func openPanelAction() {
        showPanel()
    }

    @objc private func newSnippetAction() {
        presentSnippetEditor(item: nil, reopenPanel: false)
    }

    @objc private func newTextAction() {
        presentNewTextEditor()
    }

    @objc private func manageListsAction() {
        presentListsManager()
    }

    @objc private func pasteStackAction() {
        presentPasteStack()
    }

    @objc private func pasteStackNextAction() {
        pasteStackNextFromAnywhere()
    }

    @objc private func toggleMonitoringAction() {
        let settings = AppSettings.shared
        settings.monitorEnabled.toggle()
        HUDController.shared.show(settings.monitorEnabled ? "监控已恢复" : "监控已暂停")
    }

    @objc private func clearHistoryAction() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "清空未置顶历史？"
        alert.informativeText = "置顶条目和片段会保留，此操作无法撤销。"
        alert.addButton(withTitle: "清空")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            let removed = Database.shared.deleteUnpinnedHistory()
            HUDController.shared.show("已删除 \(removed) 条")
        }
    }

    @objc private func openSettingsAction() {
        presentSettings()
    }

    @objc private func openAccessibilityAction() {
        if Permissions.isAccessibilityTrusted {
            Permissions.openAccessibilitySettings()
        } else {
            Permissions.requestAccessibilityPrompt()
        }
        updateMenuStates()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Debug / launch arguments

    private func handleLaunchArguments() {
        if arguments.contains("--show-panel") || arguments.contains("--screenshot") {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.showPanel()
                if let rowString = self.value(for: "--select-row"), let row = Int(rowString) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                        self?.panelController.selectRowForDebug(row)
                    }
                }
                if let listName = self.value(for: "--select-list") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                        self?.panelController.selectListForDebug(named: listName)
                    }
                }
                if self.arguments.contains("--show-filters") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                        self?.panelController.showFiltersForDebug()
                    }
                }
            }

            if let screenshotPath = value(for: "--screenshot") {
                let delay = value(for: "--screenshot-delay").flatMap(Double.init) ?? 2.5
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.captureWindowScreenshot(self?.panelController.panel, to: screenshotPath)
                    NSApp.terminate(nil)
                }
            }
        }

        if let settingsPath = value(for: "--screenshot-settings") {
            let delay = value(for: "--screenshot-delay").flatMap(Double.init) ?? 2.0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentSettings()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.captureWindowScreenshot(self.settingsController?.window, to: settingsPath)
                NSApp.terminate(nil)
            }
        } else if arguments.contains("--show-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentSettings()
            }
        }

        if let snippetPath = value(for: "--screenshot-snippet-editor") {
            let delay = value(for: "--screenshot-delay").flatMap(Double.init) ?? 2.0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentSnippetEditor(item: nil, reopenPanel: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.captureWindowScreenshot(self.snippetEditorController?.window, to: snippetPath)
                NSApp.terminate(nil)
            }
        } else if arguments.contains("--show-snippet-editor") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentSnippetEditor(item: nil, reopenPanel: false)
            }
        }

        if let managerPath = value(for: "--screenshot-lists-manager") {
            let delay = value(for: "--screenshot-delay").flatMap(Double.init) ?? 2.0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentListsManager()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.captureWindowScreenshot(self.listsManagerController?.window, to: managerPath)
                NSApp.terminate(nil)
            }
        } else if arguments.contains("--show-lists-manager") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.presentListsManager()
            }
        }
    }

    private func value(for flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private func captureWindowScreenshot(_ window: NSWindow?, to path: String) {
        guard let view = window?.contentView else { return }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()

        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            fputs("[PasteClone] screenshot write failed: \(error.localizedDescription)\n", stderr)
        }
    }
}
