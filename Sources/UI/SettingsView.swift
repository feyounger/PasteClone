import SwiftUI
import AppKit
import UniformTypeIdentifiers

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case paste
    case shortcuts
    case exclusions
    case data

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "通用"
        case .paste: return "粘贴"
        case .shortcuts: return "快捷键"
        case .exclusions: return "排除"
        case .data: return "数据"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings

    @State private var launchAtLogin = LoginItemManager.isEnabled
    @State private var accessibilityTrusted = Permissions.isAccessibilityTrusted
    @State private var showClearConfirm = false
    @State private var showLaunchError = false
    @State private var showAppPicker = false
    @State private var launchError = ""
    @State private var statusMessage = ""
    @State private var backupMessage = ""
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(PasteTheme.blue.opacity(0.12))
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text("设置")
                        .font(.system(size: 18, weight: .bold))
                    Text("让剪贴板更合你的习惯")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .padding(.bottom, 10)

            Picker("设置分类", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .padding(.bottom, 8)

            Divider()

            Group {
                switch selectedTab {
                case .general: generalTab
                case .paste: pasteTab
                case .shortcuts: shortcutTab
                case .exclusions: exclusionTab
                case .data: dataTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(12)
        .frame(width: 640, height: 650)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
        .onAppear {
            launchAtLogin = LoginItemManager.isEnabled
            accessibilityTrusted = Permissions.isAccessibilityTrusted
            statusMessage = "当前共 \(Database.shared.countItems()) 条"
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            accessibilityTrusted = Permissions.isAccessibilityTrusted
            launchAtLogin = LoginItemManager.isEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: .itemsDidChange)) { _ in
            statusMessage = "当前共 \(Database.shared.countItems()) 条"
        }
        .sheet(isPresented: $showAppPicker) {
            AppExclusionPickerView(settings: settings) {
                showAppPicker = false
            }
        }
        .alert("清空未置顶历史？", isPresented: $showClearConfirm) {
            Button("清空", role: .destructive) {
                let removed = Database.shared.deleteUnpinnedHistory()
                statusMessage = "已删除 \(removed) 条"
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("置顶条目和片段会保留，此操作无法撤销。")
        }
        .alert("无法设置开机启动", isPresented: $showLaunchError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(launchError)
        }
    }

    // MARK: - Tabs

    private var generalTab: some View {
        Form {
            Section("剪贴板") {
                Toggle("启用剪贴板监控", isOn: $settings.monitorEnabled)
                Toggle("随系统启动", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            try LoginItemManager.setEnabled(newValue)
                            launchAtLogin = LoginItemManager.isEnabled
                        } catch {
                            launchError = error.localizedDescription
                            launchAtLogin = LoginItemManager.isEnabled
                            showLaunchError = true
                        }
                    }
                ))
                HStack {
                    Text("呼出面板")
                    Spacer()
                    Text(settings.mainShortcut.display)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Section("历史") {
                Picker("保留时长", selection: $settings.retentionDays) {
                    Text("7 天").tag(7)
                    Text("30 天").tag(30)
                    Text("90 天").tag(90)
                    Text("1 年").tag(365)
                    Text("永久保留").tag(0)
                }
                Picker("未置顶历史最多保留", selection: $settings.maxItems) {
                    Text("1000 条").tag(1000)
                    Text("5000 条").tag(5000)
                    Text("20000 条").tag(20000)
                    Text("不限制").tag(0)
                }
                HStack {
                    Button("立即清理") {
                        let removed = Database.shared.cleanup(
                            retentionDays: settings.retentionDays,
                            maxItems: settings.maxItems
                        )
                        statusMessage = "已清理 \(removed) 条"
                    }
                    Spacer()
                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("界面") {
                Toggle("紧凑模式", isOn: $settings.compactMode)
                Text("紧凑模式使用更小的卡片和更短的窗口。窗口可拖动边缘调整大小，最小高度会随模式变化。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Text("PasteClone 原型版：本地剪贴板历史、FTS5 搜索、OCR、片段与列表。iCloud 同步、登录与授权尚未接入。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var pasteTab: some View {
        Form {
            Section("粘贴行为") {
                Picker("粘贴方式", selection: $settings.pasteActionMode) {
                    ForEach(PasteActionMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Picker("单击卡片", selection: $settings.clickBehavior) {
                    ForEach(CardClickBehavior.allCases) { behavior in
                        Text(behavior.title).tag(behavior)
                    }
                }
                Text("“直接粘贴到当前 App”会模拟 ⌘V，需要辅助功能权限。选择“仅复制到剪贴板”后，单击、回车和 Quick Paste 都只复制，不激活目标 App。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("“单击等待双击间隔后粘贴”会在系统双击间隔后粘贴；“单击只选中，双击才粘贴”更接近 Paste 原生行为，单击响应更快。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("安全与隐私") {
                Toggle("安全输入保护", isOn: $settings.secureInputProtection)
                Text("开启后，当系统处于安全输入状态时暂停采集，并自动忽略 1Password、Bitwarden、KeePassXC、LastPass、Dashlane、Enpass 和钥匙串访问等密码相关 App。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var shortcutTab: some View {
        Form {
            Section("全局快捷键") {
                HStack {
                    Text("呼出/隐藏面板")
                    Spacer()
                    ShortcutRecorderButton(
                        title: "呼出/隐藏面板",
                        combo: $settings.mainShortcut,
                        allowsDoubleTap: true
                    )
                }
                HStack {
                    Text("粘贴栈下一项")
                    Spacer()
                    ShortcutRecorderButton(title: "粘贴栈下一项", combo: $settings.stackNextShortcut)
                }
                Text("点击按钮后按下新快捷键；组合键需要包含 ⌘、⌥ 或 ⌃。呼出/隐藏面板还支持连续双击单个修饰键（⌘、⌥、⌃、⇧），例如连按两下 ⌘。按 Esc 取消。两个快捷键不能相同，否则其中一个会注册失败。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if settings.mainShortcut.isDoubleTapShortcut && !accessibilityTrusted {
                    Label("双击修饰键依赖辅助功能权限，请在“数据”页授权。", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var exclusionTab: some View {
        Form {
            Section("排除 App") {
                HStack {
                    Text("当前已排除 \(settings.excludedBundleIdentifiers.count) 个 App")
                    Spacer()
                    Button("选择 App…") {
                        showAppPicker = true
                    }
                }
                Text("从正在运行的 App 中勾选，可搜索名称或 Bundle ID；也可以手动编辑下方的 Bundle ID。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("手动编辑") {
                Text("每行一个 Bundle ID，以 # 开头为注释")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $settings.excludedAppsText)
                    .font(.system(size: 11, design: .monospaced))
                    .frame(height: 100)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                Text("已自动忽略机密标记、临时内容、自动生成内容、iOS 远程剪贴板和安全输入状态。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var dataTab: some View {
        Form {
            Section("权限与数据") {
                HStack {
                    Text("辅助功能权限")
                    Spacer()
                    Text(accessibilityTrusted ? "已授权" : "未授权")
                        .font(.caption)
                        .foregroundStyle(accessibilityTrusted ? .green : .orange)
                    Button(accessibilityTrusted ? "打开设置" : "去授权…") {
                        accessibilityTrusted = Permissions.isAccessibilityTrusted
                        Permissions.requestAccessibilityPrompt()
                        Permissions.openAccessibilitySettings()
                    }
                }
                HStack {
                    Button("打开数据文件夹") {
                        NSWorkspace.shared.open(AppPaths.dataDir)
                    }
                    Button("刷新权限状态") {
                        accessibilityTrusted = Permissions.isAccessibilityTrusted
                    }
                    Spacer()
                }
                Button("打开剪贴板面板") {
                    NotificationCenter.default.post(name: .showPanelRequested, object: nil)
                }
            }

            Section("备份与恢复") {
                HStack {
                    Button("导出备份…") {
                        exportBackup()
                    }
                    Button("导入备份…") {
                        importBackup()
                    }
                }
                Text("备份为 JSON，包含文本、片段、列表、智能列表和图片数据；文件条目只保留路径。导入采用合并方式，不会删除现有条目。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !backupMessage.isEmpty {
                    Text(backupMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("历史") {
                Button("清空未置顶历史…", role: .destructive) {
                    showClearConfirm = true
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Backup

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.title = "导出 PasteClone 备份"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmm"
        panel.nameFieldStringValue = "PasteClone-\(formatter.string(from: Date())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let count = try BackupService.export(to: url)
            backupMessage = "已导出 \(count) 条记录到 \(url.lastPathComponent)"
        } catch {
            backupMessage = "导出失败：\(error.localizedDescription)"
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.title = "导入 PasteClone 备份"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let summary = try BackupService.importBackup(from: url)
            backupMessage = "已导入 \(summary.newlyImportedItems) 条新记录（备份共 \(summary.totalBackupItems) 条，\(summary.listCount) 个列表）"
        } catch {
            backupMessage = "导入失败：\(error.localizedDescription)"
        }
    }
}
