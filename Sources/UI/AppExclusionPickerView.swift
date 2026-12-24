import SwiftUI
import AppKit

private struct ExcludableApp: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage?
    let isRunning: Bool

    var id: String { bundleID }
}

struct AppExclusionPickerView: View {
    @ObservedObject var settings: AppSettings
    let onDone: () -> Void

    @State private var searchText = ""
    @State private var apps: [ExcludableApp] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("排除 App")
                        .font(.system(size: 22, weight: .bold))
                    Text("勾选后，这些 App 复制的内容不会进入剪贴板历史。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("刷新") {
                    reload()
                }
                .buttonStyle(.bordered)
                Button("完成") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .tint(PasteTheme.blue)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索 App 名称或 Bundle ID", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(PasteTheme.previewSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(PasteTheme.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 14)

            Text("当前已排除 \(settings.excludedBundleIdentifiers.count) 个 App。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.top, 8)

            if !settings.secureInputProtection {
                Text("安全输入保护已关闭；建议开启以自动忽略密码输入和常见密码管理器。")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
            }

            Divider()
                .padding(.top, 10)

            if filteredApps.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("没有匹配的 App")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(filteredApps) { app in
                            row(app)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .frame(width: 600, height: 520)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
        .onAppear { reload() }
    }

    private var filteredApps: [ExcludableApp] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return apps }
        return apps.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    private func row(_ app: ExcludableApp) -> some View {
        HStack(spacing: 10) {
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                } else {
                    Image(systemName: "app")
                        .resizable()
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, height: 28)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    if !app.isRunning {
                        Text("未运行")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(app.bundleID)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(
                get: { settings.excludedBundleIdentifiers.contains(app.bundleID) },
                set: { settings.setExcluded(app.bundleID, excluded: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PasteTheme.previewSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(PasteTheme.hairline, lineWidth: 1)
        )
    }

    private func reload() {
        var byID: [String: ExcludableApp] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard let bundle = app.bundleIdentifier,
                  !bundle.isEmpty,
                  bundle != AppPaths.bundleIdentifier else { continue }
            let name = app.localizedName ?? bundle
            let url = app.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            byID[bundle] = ExcludableApp(bundleID: bundle, name: name, icon: icon, isRunning: true)
        }
        for bundle in settings.excludedBundleIdentifiers where byID[bundle] == nil {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            let name = url.map { FileManager.default.displayName(atPath: $0.path) } ?? bundle
            let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            byID[bundle] = ExcludableApp(bundleID: bundle, name: name, icon: icon, isRunning: false)
        }
        apps = byID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}
