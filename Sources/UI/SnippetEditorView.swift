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
        VStack(alignment: .leading, spacing: 12) {
            Text(isEditing ? "编辑片段" : "新建片段")
                .font(.headline)

            TextField("标题", text: $title)
                .textFieldStyle(.roundedBorder)

            Text("内容")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $content)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )

            Text("支持占位符：{date}、{time}、{datetime}、{clipboard}。片段不会随历史清理被删除。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
                Button("保存") {
                    onSave(title, content)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500, height: 400)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
