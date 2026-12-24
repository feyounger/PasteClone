import SwiftUI
import AppKit

struct PanelScopeTab: Identifiable, Equatable {
    let key: String
    let title: String
    let colorHex: String?
    let symbol: String?
    let isSmart: Bool

    var id: String { key }
}

final class PanelScopeTabsModel: ObservableObject {
    @Published var tabs: [PanelScopeTab] = []
    @Published var selectedKey = "all"
}

/// Horizontal pinboard strip used at the top of the clipboard panel.
/// Mirrors Paste's quiet, typographic scope tabs instead of a stacked form.
struct PanelScopeTabsView: View {
    @ObservedObject var model: PanelScopeTabsModel
    let onSelect: (String) -> Void
    let onManage: () -> Void
    let onSaveSmart: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(model.tabs) { tab in
                        tabButton(tab)
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(height: 30)

            Menu {
                Button {
                    onSaveSmart()
                } label: {
                    Label("将当前筛选存为智能列表…", systemImage: "sparkles")
                }
                Divider()
                Button {
                    onManage()
                } label: {
                    Label("管理列表…", systemImage: "slider.horizontal.3")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.55))
                    .frame(width: 25, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("列表选项")
        }
        .padding(.trailing, 2)
    }

    private func tabButton(_ tab: PanelScopeTab) -> some View {
        let selected = model.selectedKey == tab.key
        let tint = tab.colorHex.flatMap { NSColor(hex: $0) }.map { Color(nsColor: $0) }
            ?? Color.primary.opacity(selected ? 0.68 : 0.36)

        return Button {
            onSelect(tab.key)
        } label: {
            HStack(spacing: 5) {
                if tab.isSmart {
                    Image(systemName: tab.symbol ?? "bolt.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 10)
                } else {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                }

                Text(tab.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(selected ? Color.primary.opacity(0.92) : Color.primary.opacity(0.58))
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                Capsule(style: .continuous)
                    .fill(selected ? Color.primary.opacity(0.085) : Color.clear)
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tab.title)
    }
}
