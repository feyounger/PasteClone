import SwiftUI

struct SnippetEditorView: View {
    @State private var title: String
    @State private var content: String
    private let isEditing: Bool
    private let onSave: (String, String) -> Void
    private let onCancel: () -> Void

    init(
        item: ClipboardItem?,
        onSave: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _title = State(initialValue: item?.title ?? "")
        _content = State(initialValue: item?.plainText ?? "")
        isEditing = item != nil
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(PasteTheme.blue.opacity(0.12))
                    Image(systemName: isEditing ? "pencil.line" : "text.badge.plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(isEditing ? "编辑片段" : "新建片段")
                        .font(.system(size: 22, weight: .bold))
                    Text("把常用的文字留在手边，需要时一键贴上。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel("标题")
                TextField("给这个片段起个名字", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 13)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(PasteTheme.previewSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(PasteTheme.hairline, lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel("内容")
                TextEditor(text: $content)
                    .font(.system(size: 13.5))
                    .lineSpacing(2)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(PasteTheme.previewSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(PasteTheme.hairline, lineWidth: 1)
                    )
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "curlybraces")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PasteTheme.blue)
                    .padding(.top, 1)
                Text("支持占位符：{date}、{time}、{datetime}、{clipboard}。片段不会随历史清理被删除。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("保存") {
                    onSave(title, content)
                }
                .buttonStyle(.borderedProminent)
                .tint(PasteTheme.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520, height: 430)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 2)
    }
}
