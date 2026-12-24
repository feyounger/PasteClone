import SwiftUI
import AppKit

struct ListsManagerView: View {
    let onDone: () -> Void

    @State private var lists: [CustomList] = []
    @State private var smartLists: [SmartList] = []
    @State private var selection: ManagedListRef?
    @State private var knownApps: [KnownApp] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(PasteTheme.blue.opacity(0.12))
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text("列表")
                        .font(.system(size: 22, weight: .bold))
                    Text("普通列表用来手动整理；智能列表按条件自动匹配。右键列表可上移或下移。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("完成") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .tint(PasteTheme.blue)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()

            HStack(spacing: 0) {
                sidebar
                    .frame(width: 230)
                Divider()
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 820, height: 700)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: .listsDidChange)) { _ in
            reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: .itemsDidChange)) { _ in
            reload()
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    sectionHeader("普通列表")
                    if lists.isEmpty {
                        emptySidebarText("还没有普通列表")
                    } else {
                        ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                            listRow(
                                title: list.name,
                                symbol: list.icon ?? "folder",
                                colorHex: list.colorHex,
                                canMoveUp: index > 0,
                                canMoveDown: index < lists.count - 1,
                                onMoveUp: { moveList(smart: false, id: list.id, up: true) },
                                onMoveDown: { moveList(smart: false, id: list.id, up: false) },
                                isSelected: selection == .custom(list.id)
                            ) {
                                selection = .custom(list.id)
                            }
                        }
                    }

                    sectionHeader("智能列表")
                    if smartLists.isEmpty {
                        emptySidebarText("还没有智能列表")
                    } else {
                        ForEach(Array(smartLists.enumerated()), id: \.element.id) { index, list in
                            listRow(
                                title: list.name,
                                symbol: list.icon ?? "bolt.fill",
                                colorHex: list.colorHex,
                                canMoveUp: index > 0,
                                canMoveDown: index < smartLists.count - 1,
                                onMoveUp: { moveList(smart: true, id: list.id, up: true) },
                                onMoveDown: { moveList(smart: true, id: list.id, up: false) },
                                isSelected: selection == .smart(list.id)
                            ) {
                                selection = .smart(list.id)
                            }
                        }
                    }
                }
                .padding(10)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Button {
                    addCustomList()
                } label: {
                    Label("新建普通列表", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PasteTheme.subtleSurface)
                        )
                }

                Button {
                    addSmartList()
                } label: {
                    Label("新建智能列表", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PasteTheme.subtleSurface)
                        )
                }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(PasteTheme.blue)
            .font(.system(size: 12.5, weight: .medium))
            .padding(10)
        }
        .background(PasteTheme.previewEmptySurface)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .some(.custom(let id)):
            if let list = lists.first(where: { $0.id == id }) {
                CustomListDetailView(
                    list: list,
                    itemCount: Database.shared.listItemCount(listID: list.id),
                    onDeleted: {
                        self.selection = nil
                        self.reload()
                    }
                )
                .id("custom-\(id)")
            } else {
                placeholder
            }
        case .some(.smart(let id)):
            if let list = smartLists.first(where: { $0.id == id }) {
                SmartListDetailView(
                    list: list,
                    knownApps: knownApps,
                    onDeleted: {
                        self.selection = nil
                        self.reload()
                    }
                )
                .id("smart-\(id)")
            } else {
                placeholder
            }
        case .none:
            placeholder
        }
    }

    private var placeholder: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(PasteTheme.blue.opacity(0.10))
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(PasteTheme.blue)
            }
            .frame(width: 54, height: 54)
            Text("选择或新建一个列表")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.6)
            .padding(.top, 8)
            .padding(.bottom, 2)
            .padding(.horizontal, 8)
    }

    private func emptySidebarText(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
    }

    private func listRow(
        title: String,
        symbol: String,
        colorHex: String?,
        canMoveUp: Bool,
        canMoveDown: Bool,
        onMoveUp: (() -> Void)? = nil,
        onMoveDown: (() -> Void)? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11))
                    .frame(width: 14)
                    .foregroundStyle(iconColor(colorHex: colorHex, isSelected: isSelected))
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? PasteTheme.blue.opacity(0.13) : Color.clear)
            )
            .foregroundStyle(isSelected ? PasteTheme.blue : Color.primary.opacity(0.82))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let onMoveUp {
                Button("上移") { onMoveUp() }.disabled(!canMoveUp)
            }
            if let onMoveDown {
                Button("下移") { onMoveDown() }.disabled(!canMoveDown)
            }
        }
    }

    private func iconColor(colorHex: String?, isSelected: Bool) -> Color {
        if isSelected { return PasteTheme.blue }
        if let colorHex, let color = NSColor(hex: colorHex) {
            return Color(nsColor: color)
        }
        return Color.primary.opacity(0.62)
    }

    private func moveList(smart: Bool, id: String, up: Bool) {
        if Database.shared.moveList(id: id, smart: smart, up: up) {
            reload()
        }
    }

    private func reload() {
        lists = Database.shared.fetchLists()
        smartLists = Database.shared.fetchSmartLists()
        knownApps = Database.shared.knownApps()

        if let selection {
            switch selection {
            case .custom(let id):
                if !lists.contains(where: { $0.id == id }) {
                    self.selection = nil
                }
            case .smart(let id):
                if !smartLists.contains(where: { $0.id == id }) {
                    self.selection = nil
                }
            }
        }

        if selection == nil {
            if let firstSmart = smartLists.first {
                selection = .smart(firstSmart.id)
            } else if let firstCustom = lists.first {
                selection = .custom(firstCustom.id)
            }
        }
    }

    private func addCustomList() {
        let name = Database.shared.uniqueListName(base: "新列表")
        if let list = Database.shared.createList(name: name) {
            selection = .custom(list.id)
            reload()
        }
    }

    private func addSmartList() {
        let name = Database.shared.uniqueListName(base: "新智能列表")
        if let list = Database.shared.createSmartList(
            name: name,
            matchAll: true,
            rules: [SmartListRule.defaultRule()]
        ) {
            selection = .smart(list.id)
            reload()
        }
    }
}

struct CustomListDetailView: View {
    let list: CustomList
    let itemCount: Int
    let onDeleted: () -> Void

    @State private var name: String
    @State private var icon: String
    @State private var colorHex: String
    @State private var showDelete = false
    @State private var message = ""
    @State private var errorMessage = ""

    init(list: CustomList, itemCount: Int, onDeleted: @escaping () -> Void) {
        self.list = list
        self.itemCount = itemCount
        self.onDeleted = onDeleted
        _name = State(initialValue: list.name)
        _icon = State(initialValue: list.icon ?? "folder")
        _colorHex = State(initialValue: list.colorHex ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(colorHex.isEmpty ? Color.secondary : Color(nsColor: NSColor(hex: colorHex) ?? .secondaryLabelColor))
                Text("普通列表")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(itemCount) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TextField("列表名称", text: $name)
                .textFieldStyle(.roundedBorder)

            ListAppearancePicker(icon: $icon, colorHex: $colorHex)

            HStack {
                Button("保存") {
                    let renamed = Database.shared.renameList(id: list.id, name: name)
                    let appearance = Database.shared.updateListAppearance(
                        id: list.id,
                        smart: false,
                        colorHex: colorHex.isEmpty ? nil : colorHex,
                        icon: icon
                    )
                    if renamed && appearance {
                        message = "已保存"
                        errorMessage = ""
                    } else {
                        message = ""
                        errorMessage = "名称不能为空，也不能与其他列表重复"
                    }
                }
                Spacer()
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.green)
            }
            if !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()

            Text("在面板中右键任意条目，选择“添加到列表”即可加入此列表。删除列表不会删除条目本身。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button("删除此列表…", role: .destructive) {
                showDelete = true
            }
        }
        .padding(24)
        .alert("删除列表“\(list.name)”？", isPresented: $showDelete) {
            Button("删除", role: .destructive) {
                if Database.shared.deleteList(id: list.id) {
                    onDeleted()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("列表内的条目不会被删除，只会移除它们与该列表的关联。")
        }
    }
}

struct SmartListDetailView: View {
    let list: SmartList
    let knownApps: [KnownApp]
    let onDeleted: () -> Void

    @State private var name: String
    @State private var icon: String
    @State private var colorHex: String
    @State private var matchAll: Bool
    @State private var rules: [SmartListRule]
    @State private var showDelete = false
    @State private var message = ""
    @State private var errorMessage = ""

    init(list: SmartList, knownApps: [KnownApp], onDeleted: @escaping () -> Void) {
        self.list = list
        self.knownApps = knownApps
        self.onDeleted = onDeleted
        _name = State(initialValue: list.name)
        _icon = State(initialValue: list.icon ?? "bolt.fill")
        _colorHex = State(initialValue: list.colorHex ?? "")
        _matchAll = State(initialValue: list.matchAll)
        _rules = State(initialValue: list.rules)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(colorHex.isEmpty ? Color.orange : Color(nsColor: NSColor(hex: colorHex) ?? .orange))
                Text("智能列表")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(rules.count) 个条件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TextField("列表名称", text: $name)
                .textFieldStyle(.roundedBorder)

            ListAppearancePicker(icon: $icon, colorHex: $colorHex)

            Picker("匹配方式", selection: $matchAll) {
                Text("满足所有条件").tag(true)
                Text("满足任一条件").tag(false)
            }
            .pickerStyle(.segmented)

            HStack {
                Text("条件")
                    .font(.headline)
                Spacer()
                Button {
                    rules.append(SmartListRule.defaultRule())
                } label: {
                    Label("添加条件", systemImage: "plus")
                }
            }

            if rules.isEmpty {
                Text("还没有条件。添加一个条件后，这个智能列表就会开始匹配条目。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                            SmartListRuleRow(
                                rule: Binding(
                                    get: { rules[index] },
                                    set: { rules[index] = $0 }
                                ),
                                knownApps: knownApps,
                                onRemove: {
                                    rules.removeAll { $0.id == rule.id }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(minHeight: 80)
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.green)
            }
            if !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer(minLength: 4)

            HStack {
                Button("保存") {
                    if rules.isEmpty {
                        message = ""
                        errorMessage = "至少添加一个条件"
                        return
                    }
                    let updated = Database.shared.updateSmartList(
                        id: list.id,
                        name: name,
                        matchAll: matchAll,
                        rules: rules
                    )
                    let appearance = Database.shared.updateListAppearance(
                        id: list.id,
                        smart: true,
                        colorHex: colorHex.isEmpty ? nil : colorHex,
                        icon: icon
                    )
                    if updated && appearance {
                        message = "已保存"
                        errorMessage = ""
                    } else {
                        message = ""
                        errorMessage = "名称不能为空，也不能与其他列表重复"
                    }
                }
                .keyboardShortcut(.defaultAction)

                Spacer()

                Button("删除此智能列表…", role: .destructive) {
                    showDelete = true
                }
            }
        }
        .padding(24)
        .alert("删除智能列表“\(list.name)”？", isPresented: $showDelete) {
            Button("删除", role: .destructive) {
                if Database.shared.deleteSmartList(id: list.id) {
                    onDeleted()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只删除列表和它的条件，不会删除任何剪贴板条目。")
        }
    }
}

struct SmartListRuleRow: View {
    @Binding var rule: SmartListRule
    let knownApps: [KnownApp]
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Picker("字段", selection: fieldBinding) {
                ForEach(SmartListField.allCases) { field in
                    Text(field.title).tag(field)
                }
            }
            .labelsHidden()
            .frame(width: 104)

            Picker("条件", selection: $rule.op) {
                ForEach(SmartListOperator.options(for: rule.field)) { op in
                    Text(op.title).tag(op)
                }
            }
            .labelsHidden()
            .frame(width: 132)

            valueEditor

            Button {
                onRemove()
            } label: {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("移除条件")
        }
    }

    private var fieldBinding: Binding<SmartListField> {
        Binding(
            get: { rule.field },
            set: { newField in
                var updated = rule
                updated.field = newField
                updated.op = SmartListOperator.options(for: newField).first ?? .equals
                updated.value = SmartListRule.defaultValue(for: newField)
                rule = updated
            }
        )
    }

    @ViewBuilder
    private var valueEditor: some View {
        switch rule.field {
        case .app:
            HStack(spacing: 6) {
                TextField("Bundle ID", text: $rule.value)
                    .textFieldStyle(.roundedBorder)
                if !knownApps.isEmpty {
                    Menu("选择") {
                        ForEach(knownApps) { app in
                            Button("\(app.name) — \(app.bundleID)") {
                                rule.value = app.bundleID
                            }
                        }
                    }
                    .fixedSize()
                }
            }
        case .type:
            Picker("类型", selection: $rule.value) {
                Text("文本").tag(ClipType.text)
                Text("链接").tag(ClipType.link)
                Text("图片").tag(ClipType.image)
                Text("文件").tag(ClipType.file)
                Text("片段").tag("snippet")
            }
            .labelsHidden()
        case .text:
            TextField("包含的文字", text: $rule.value)
                .textFieldStyle(.roundedBorder)
        case .date:
            if rule.op == .today {
                Text("今天")
                    .foregroundStyle(.secondary)
                    .frame(width: 80, alignment: .leading)
            } else {
                Stepper(value: daysBinding, in: 1...3650) {
                    Text("\(daysBinding.wrappedValue) 天")
                        .frame(width: 60, alignment: .leading)
                }
            }
        case .pinned:
            Picker("置顶", selection: $rule.value) {
                Text("仅置顶").tag("1")
                Text("未置顶").tag("0")
            }
            .labelsHidden()
        }
    }

    private var daysBinding: Binding<Int> {
        Binding(
            get: { max(1, Int(rule.value) ?? 7) },
            set: { rule.value = String($0) }
        )
    }
}

struct ListAppearancePicker: View {
    @Binding var icon: String
    @Binding var colorHex: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("颜色")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .leading)

                Button {
                    colorHex = ""
                } label: {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.7), lineWidth: 1.5)
                        .frame(width: 18, height: 18)
                        .overlay(Text("A").font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary))
                        .overlay(Circle().stroke(Color.primary, lineWidth: colorHex.isEmpty ? 2 : 0).padding(-2))
                }
                .buttonStyle(.plain)
                .help("默认强调色")

                ForEach(ListAppearance.colors, id: \.hex) { color in
                    Button {
                        colorHex = color.hex
                    } label: {
                        Circle()
                            .fill(Color(nsColor: NSColor(hex: color.hex) ?? .gray))
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: colorHex == color.hex ? 2 : 0)
                                    .padding(-2)
                            )
                            .overlay(Circle().stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .help(color.name)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Text("图标")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .leading)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(24), spacing: 5), count: 12),
                    spacing: 5
                ) {
                    ForEach(ListAppearance.icons, id: \.self) { symbol in
                        Button {
                            icon = symbol
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 11))
                                .frame(width: 22, height: 22)
                                .foregroundStyle(icon == symbol ? PasteTheme.blue : Color.secondary)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(icon == symbol ? PasteTheme.blue.opacity(0.16) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(symbol)
                    }
                }
            }
        }
    }
}
