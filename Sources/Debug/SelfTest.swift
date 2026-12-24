import Foundation
import AppKit
import Carbon

enum SelfTest {
    static func run() -> Int32 {
        var failures: [String] = []

        func check(_ condition: Bool, _ message: String) {
            if condition {
                print("PASS: \(message)")
            } else {
                failures.append(message)
                print("FAIL: \(message)")
            }
        }

        let db = Database.shared
        let now = Date()

        check(db.countItems() == 0, "开始测试时数据库为空")

        // Text + search + duplicate lookup.
        let text = ClipboardItem.makeText(
            "Hello PasteClone world",
            sourceBundle: "com.test.app",
            sourceName: "Test",
            createdAt: now.addingTimeInterval(-120)
        )
        db.insertItem(text)
        check(db.countItems() == 1, "插入一条文本")
        check(db.itemByHash(text.contentHash)?.id == text.id, "按内容哈希找到原条目")
        check(db.fetchItems(search: "PasteClone").count == 1, "FTS 搜索英文")
        check(db.fetchItems(search: "world").count == 1, "FTS 搜索英文单词")

        // Chinese search (FTS trigram >= 3 chars, LIKE fallback for 2 chars).
        let chinese = ClipboardItem.makeText(
            "剪贴板管理器测试内容",
            sourceBundle: "com.test.app",
            sourceName: "Test"
        )
        db.insertItem(chinese)
        check(db.fetchItems(search: "剪贴板").contains(where: { $0.id == chinese.id }), "FTS 搜索 3 个中文字")
        check(db.fetchItems(search: "贴板").contains(where: { $0.id == chinese.id }), "LIKE 回退搜索 2 个中文字")
        check(db.fetchItems(search: "不存在的词").isEmpty, "无匹配时返回空")

        // Snippets.
        let snippet = db.addSnippet(title: "日报模板", content: "今日完成：\n- {date} 内容")
        check(snippet.isSnippet, "新建片段标记为 snippet")
        check(db.fetchItems(filter: .snippet, search: "日报").count == 1, "按片段过滤 + 搜索标题")
        check(db.fetchItems(filter: .text, search: "日报").isEmpty, "文本过滤不包含片段")

        // Pin.
        let pinned = db.togglePinned(id: text.id)
        check(pinned, "置顶条目")
        check(db.item(id: text.id)?.isPinned == true, "置顶状态已持久化")

        // OCR update.
        let imageID = UUID().uuidString
        let image = ClipboardItem(
            id: imageID,
            type: ClipType.image,
            createdAt: now,
            updatedAt: now,
            lastUsedAt: now,
            sourceAppBundle: "com.test.app",
            sourceAppName: "Test",
            title: "图像 10 × 10",
            plainText: nil,
            searchText: "图像 10 × 10",
            rtfData: nil,
            htmlData: nil,
            imagePath: nil,
            filePaths: [],
            ocrText: nil,
            colorHex: nil,
            isPinned: false,
            isSnippet: false,
            contentHash: ContentHashing.sha256(strings: ["image", imageID]),
            byteSize: 0
        )
        db.insertItem(image)
        db.updateOCR(itemID: imageID, ocrText: "识别出的文字 Hello")
        check(db.fetchItems(search: "识别出").contains(where: { $0.id == imageID }), "OCR 文本可被搜索")

        // Cleanup: old unpinned removed; pinned and snippets survive.
        let old = ClipboardItem.makeText(
            "这条很旧",
            createdAt: now.addingTimeInterval(-40 * 86_400),
            lastUsedAt: now.addingTimeInterval(-40 * 86_400)
        )
        db.insertItem(old)
        let oldPinned = ClipboardItem.makeText(
            "这条很旧但置顶",
            createdAt: now.addingTimeInterval(-40 * 86_400),
            lastUsedAt: now.addingTimeInterval(-40 * 86_400),
            isPinned: true
        )
        db.insertItem(oldPinned)
        let oldSnippet = ClipboardItem.makeText(
            "旧片段",
            createdAt: now.addingTimeInterval(-40 * 86_400),
            lastUsedAt: now.addingTimeInterval(-40 * 86_400),
            isSnippet: true
        )
        db.insertItem(oldSnippet)

        _ = db.cleanup(retentionDays: 30, maxItems: 100)
        check(db.item(id: old.id) == nil, "过期未置顶历史被清理")
        check(db.item(id: oldPinned.id) != nil, "置顶条目不被清理")
        check(db.item(id: oldSnippet.id) != nil, "片段不被清理")

        // Delete removes item and FTS row.
        db.deleteItem(id: text.id)
        check(db.item(id: text.id) == nil, "删除条目")
        check(db.fetchItems(search: "world").isEmpty, "删除后 FTS 不再命中原条目")

        // Max item cap only applies to unpinned, non-snippet history.
        for index in 0..<8 {
            db.insertItem(ClipboardItem.makeText("cap item \(index)"))
        }
        _ = db.cleanup(retentionDays: 0, maxItems: 3)
        let unpinnedHistoryCount = db.fetchItems(filter: .all, search: "", limit: 500)
            .filter { !$0.isPinned && !$0.isSnippet }
            .count
        check(unpinnedHistoryCount == 3, "maxItems 将未置顶历史限制为 3 条")

        // Ensure there is an image and a known source app for the list tests.
        let listImageID = UUID().uuidString
        db.insertItem(ClipboardItem(
            id: listImageID,
            type: ClipType.image,
            createdAt: now,
            updatedAt: now,
            lastUsedAt: now,
            sourceAppBundle: "com.test.app",
            sourceAppName: "Test",
            title: "智能列表图片测试",
            plainText: nil,
            searchText: "智能列表图片测试",
            rtfData: nil,
            htmlData: nil,
            imagePath: nil,
            filePaths: [],
            ocrText: nil,
            colorHex: nil,
            isPinned: false,
            isSnippet: false,
            contentHash: ContentHashing.sha256(strings: ["image", listImageID]),
            byteSize: 0
        ))

        // Lists and smart lists.
        let seededSmartLists = db.fetchSmartLists()
        check(seededSmartLists.contains(where: { $0.name == "最近 7 天" }), "迁移创建默认智能列表：最近 7 天")
        check(seededSmartLists.contains(where: { $0.name == "图片" }), "迁移创建默认智能列表：图片")

        if let imageSmartList = seededSmartLists.first(where: { $0.name == "图片" }) {
            let scoped = db.fetchItems(scope: .smart(imageSmartList.id))
            check(!scoped.isEmpty && scoped.allSatisfy { $0.type == ClipType.image }, "智能列表“图片”只返回图片")
        }

        let listName = db.uniqueListName(base: "自测列表")
        if let list = db.createList(name: listName) {
            check(db.createList(name: listName) == nil, "重名普通列表被拒绝")

            let member = ClipboardItem.makeText("列表成员内容")
            db.insertItem(member)
            check(db.addItemToList(itemID: member.id, listID: list.id), "把条目加入普通列表")
            check(db.listItemCount(listID: list.id) == 1, "普通列表条目计数")
            check(db.itemListMemberships(itemID: member.id).contains(list.id), "查询条目所属列表")
            check(db.fetchItems(scope: .custom(list.id)).contains(where: { $0.id == member.id }), "普通列表作用域过滤")
            check(db.renameList(id: list.id, name: listName + " 改名"), "重命名普通列表")
            check(!db.renameList(id: list.id, name: "图片"), "普通列表不能与智能列表重名")

            db.deleteItem(id: member.id)
            check(db.listItemCount(listID: list.id) == 0, "删除条目会级联移除列表归属")
            check(db.deleteList(id: list.id), "删除普通列表")
        } else {
            check(false, "创建普通列表")
        }

        let smartText = ClipboardItem.makeText("PasteClone smart list content")
        db.insertItem(smartText)
        let smartName = db.uniqueListName(base: "自测智能列表")
        if let smartList = db.createSmartList(
            name: smartName,
            matchAll: true,
            rules: [
                SmartListRule(field: .text, op: .contains, value: "PasteClone"),
                SmartListRule(field: .type, op: .equals, value: ClipType.text)
            ]
        ) {
            let andScoped = db.fetchItems(scope: .smart(smartList.id))
            check(andScoped.contains(where: { $0.id == smartText.id }), "智能列表 AND 条件匹配")
            check(andScoped.allSatisfy { $0.type == ClipType.text }, "智能列表 AND 条件过滤非文本")
            check(
                db.fetchItems(search: "PasteClone", scope: .smart(smartList.id))
                    .contains(where: { $0.id == smartText.id }),
                "搜索与智能列表作用域组合"
            )

            check(db.updateSmartList(
                id: smartList.id,
                name: smartList.name,
                matchAll: false,
                rules: [
                    SmartListRule(field: .type, op: .equals, value: ClipType.image),
                    SmartListRule(field: .text, op: .contains, value: "PasteClone")
                ]
            ), "更新智能列表为 OR 条件")
            let orScoped = db.fetchItems(scope: .smart(smartList.id))
            check(orScoped.contains(where: { $0.type == ClipType.image }), "智能列表 OR 条件包含图片")
            check(orScoped.contains(where: { $0.id == smartText.id }), "智能列表 OR 条件包含文本")
            check(db.deleteSmartList(id: smartList.id), "删除智能列表")
        } else {
            check(false, "创建智能列表")
        }

        check(db.knownApps().contains(where: { $0.bundleID == "com.test.app" }), "knownApps 汇总来源 App")

        // Batch 1: editing, new text items, title search, paste-stack data model.
        let editable = ClipboardItem.makeText(
            "旧的正文需要替换",
            sourceBundle: "com.edit.test",
            sourceName: "EditTest"
        )
        db.insertItem(editable)
        check(
            db.updateTextItem(id: editable.id, title: "新标题", plainText: "全新编辑内容 ZZZ"),
            "普通文本条目可编辑内容"
        )
        let edited = db.item(id: editable.id)
        check(edited?.title == "新标题" && edited?.plainText == "全新编辑内容 ZZZ", "编辑保存标题与正文")
        check(db.fetchItems(search: "全新编辑").contains(where: { $0.id == editable.id }), "编辑后 FTS 搜索新正文")
        check(db.updateTitle(id: editable.id, title: "改名后的标题"), "普通条目重命名")
        check(db.fetchItems(search: "改名后的标题").contains(where: { $0.id == editable.id }), "重命名后可被搜索")
        let manualText = db.addTextItem(title: "手动条目", text: "手动新建的文本 QQQ")
        check(!manualText.isSnippet && manualText.plainText == "手动新建的文本 QQQ", "新建普通文本条目")
        check(db.fetchItems(search: "QQQ").contains(where: { $0.id == manualText.id }), "新建文本可搜索")
        PasteStackManager.shared.add(ids: [manualText.id, editable.id])
        check(PasteStackManager.shared.nextItem()?.id == manualText.id, "粘贴栈按顺序取下一项")
        PasteStackManager.shared.advance()
        PasteStackManager.shared.reversePending()
        check(PasteStackManager.shared.nextItem()?.id == editable.id, "粘贴栈支持倒序剩余项")
        PasteStackManager.shared.clear()
        check(!PasteStackManager.shared.hasNext, "粘贴栈清空")

        // Batch 2: source/date/pin filters.
        let filterFresh = ClipboardItem.makeText(
            "筛选来源 今天",
            sourceBundle: "com.filter.test",
            sourceName: "FilterTest",
            createdAt: now.addingTimeInterval(-60),
            lastUsedAt: now,
            isPinned: true
        )
        let filterOld = ClipboardItem.makeText(
            "筛选来源 十天前",
            sourceBundle: "com.filter.test",
            sourceName: "FilterTest",
            createdAt: now.addingTimeInterval(-10 * 86_400),
            lastUsedAt: now.addingTimeInterval(-10 * 86_400)
        )
        db.insertItem(filterFresh)
        db.insertItem(filterOld)
        check(db.fetchItems(sourceAppBundle: "com.filter.test").count == 2, "按来源 App 过滤")
        let recent = db.fetchItems(sourceAppBundle: "com.filter.test", dateFilter: .last7Days)
        check(recent.count == 1 && recent.first?.id == filterFresh.id, "按最近 7 天过滤")
        let pinnedOnly = db.fetchItems(sourceAppBundle: "com.filter.test", pinnedOnly: true)
        check(pinnedOnly.count == 1 && pinnedOnly.first?.id == filterFresh.id, "仅置顶过滤")

        // Batch 2: list appearance, list sorting, manual item sorting.
        let styledName = db.uniqueListName(base: "样式自测列表")
        if let styled = db.createList(name: styledName, colorHex: "#FF5A5F", icon: "star.fill") {
            check(db.fetchLists().contains(where: { $0.id == styled.id && $0.colorHex == "#FF5A5F" && $0.icon == "star.fill" }), "普通列表颜色与图标")
            check(db.updateListAppearance(id: styled.id, smart: false, colorHex: "#30D158", icon: "tray.fill"), "更新列表外观")
            let m1 = ClipboardItem.makeText("手动排序成员一")
            let m2 = ClipboardItem.makeText("手动排序成员二")
            let m3 = ClipboardItem.makeText("手动排序成员三")
            for member in [m1, m2, m3] {
                db.insertItem(member)
                check(db.addItemToList(itemID: member.id, listID: styled.id), "加入手动排序列表")
            }
            let before = db.fetchItems(scope: .custom(styled.id)).map(\.id)
            check(before == [m1.id, m2.id, m3.id], "自定义列表按加入顺序排列")
            check(db.moveItemInList(listID: styled.id, itemID: m3.id, up: true), "列表内条目上移")
            let after = db.fetchItems(scope: .custom(styled.id)).map(\.id)
            check(after == [m1.id, m3.id, m2.id], "列表内手动排序生效")
            db.deleteList(id: styled.id)
        } else {
            check(false, "创建带外观的普通列表")
        }

        let secondName = db.uniqueListName(base: "排序自测列表")
        let anchorName = db.uniqueListName(base: "排序锚点列表")
        if let anchorList = db.createList(name: anchorName),
           let secondList = db.createList(name: secondName) {
            let beforeIDs = db.fetchLists().map(\.id)
            let secondIDs = db.fetchLists().map(\.id)
            let beforeIndex = secondIDs.firstIndex(of: secondList.id) ?? 0
            check(beforeIDs.first == anchorList.id && beforeIndex == 1, "新列表默认排在末尾")
            check(db.moveList(id: secondList.id, smart: false, up: true), "列表上移排序")
            let afterIDs = db.fetchLists().map(\.id)
            check(afterIDs.first == secondList.id, "列表手动排序生效")
            check(afterIDs != beforeIDs, "列表排序已持久化")
            db.deleteList(id: secondList.id)
            db.deleteList(id: anchorList.id)
        } else {
            check(false, "创建用于排序的普通列表")
        }

        let smartPinName = db.uniqueListName(base: "置顶自测智能列表")
        if let pinnedSmart = db.createSmartList(
            name: smartPinName,
            matchAll: true,
            rules: [SmartListRule(field: .pinned, op: .equals, value: "1")]
        ) {
            let pinnedResults = db.fetchItems(scope: .smart(pinnedSmart.id))
            check(!pinnedResults.isEmpty && pinnedResults.allSatisfy(\.isPinned), "智能列表支持置顶条件")
            check(db.deleteSmartList(id: pinnedSmart.id), "删除置顶智能列表")
        } else {
            check(false, "创建置顶智能列表")
        }
        let smartTodayName = db.uniqueListName(base: "今天自测智能列表")
        if let todaySmart = db.createSmartList(
            name: smartTodayName,
            matchAll: true,
            rules: [
                SmartListRule(field: .date, op: .today, value: ""),
                SmartListRule(field: .text, op: .contains, value: "筛选来源")
            ]
        ) {
            let todayResults = db.fetchItems(scope: .smart(todaySmart.id))
            check(todayResults.contains(where: { $0.id == filterFresh.id }), "智能列表“今天”包含今天的条目")
            check(!todayResults.contains(where: { $0.id == filterOld.id }), "智能列表“今天”排除较早条目")
            check(db.deleteSmartList(id: todaySmart.id), "删除今天智能列表")
        } else {
            check(false, "创建今天智能列表")
        }

        // Text transformations / Quick Actions.
        check(TextTransformation.trim.apply(to: "  hello \n") == "hello", "清理首尾空白")
        check(
            TextTransformation.collapseBlankLines.apply(to: "a\n\n \n\nb\n\nc") == "a\n\nb\n\nc",
            "合并连续空行"
        )
        check(
            TextTransformation.sortLines.apply(to: "banana\napple\n\ncherry\n") == "apple\nbanana\ncherry",
            "按行排序"
        )
        check(TextTransformation.uniqueLines.apply(to: "a\nb\na\nc\nb") == "a\nb\nc", "行去重")
        check(TextTransformation.uppercase.apply(to: "Go 1") == "GO 1", "转为大写")
        check(TextTransformation.lowercase.apply(to: "Go 1") == "go 1", "转为小写")
        check(
            TextTransformation.prettyJSON.apply(to: "{\"b\":1,\"a\":[true,null]}")?.contains("\n") == true,
            "JSON 格式化"
        )
        check(
            TextTransformation.minifyJSON.apply(to: "{\n  \"b\": 1,\n  \"a\": [true, null]\n}")
                == "{\"a\":[true,null],\"b\":1}",
            "JSON 压缩"
        )
        check(TextTransformation.prettyJSON.apply(to: "not json") == nil, "无效 JSON 不显示格式化")
        check(
            TextTransformation.stripTracking.apply(
                to: "https://example.com/page?utm_source=x&id=42&utm_medium=y#part"
            ) == "https://example.com/page?id=42#part",
            "移除 URL 跟踪参数"
        )
        check(
            TextTransformation.markdownLink.apply(to: "https://www.example.com/foo?x=1")
                == "[example.com/foo](https://www.example.com/foo?x=1)",
            "转为 Markdown 链接"
        )
        let encoded = TextTransformation.base64Encode.apply(to: "Hello 世界")
        check(encoded != nil && TextTransformation.base64Decode.apply(to: encoded!) == "Hello 世界", "Base64 编解码")
        check(TextTransformation.base64Decode.apply(to: "not base64!") == nil, "无效 Base64 解码返回 nil")
        check(
            TextTransformation.available(for: "not json").contains(.trim)
                && !TextTransformation.available(for: "not json").contains(.prettyJSON),
            "快捷处理只提供适用的转换"
        )

        // Modifier double-tap shortcuts (for example ⌘ twice).
        let doubleTapCommand = KeyCombo.doubleTap(UInt32(cmdKey))
        check(
            doubleTapCommand.isDoubleTapShortcut && doubleTapCommand.isValidDoubleTapShortcut,
            "双击 ⌘ 是合法快捷键"
        )
        check(doubleTapCommand.display == "双击 ⌘", "双击快捷键显示为“双击 ⌘”")
        check(
            doubleTapCommand.menuKeyEquivalent == nil && doubleTapCommand.menuModifiers.isEmpty,
            "双击快捷键不占用菜单键等价"
        )
        check(
            !KeyCombo.doubleTap(UInt32(cmdKey | optionKey)).isValidDoubleTapShortcut,
            "双击只接受单个修饰键"
        )
        check(
            KeyCombo.defaultTogglePanel.isValidGlobalShortcut
                && !KeyCombo.defaultTogglePanel.isDoubleTapShortcut,
            "常规组合键仍然有效"
        )

        var detector = DoubleTapModifierDetector(
            allowedModifiers: KeyCombo.doubleTapModifierMask,
            interval: 0.4
        )
        check(
            detector.handleFlagsChanged(modifiers: .command, timestamp: 1.0) == nil,
            "按下 ⌘ 本身不触发"
        )
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 1.1)
                == .firstTap(UInt32(cmdKey)),
            "第一下 ⌘ 进入等待第二击"
        )
        check(detector.pendingTapModifier == UInt32(cmdKey), "记录等待中的修饰键")
        check(
            detector.handleFlagsChanged(modifiers: .command, timestamp: 1.2) == nil,
            "第二下 ⌘ 按下时不提前触发"
        )
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 1.3)
                == .doubleTap(UInt32(cmdKey)),
            "连续两下 ⌘ 触发双击快捷键"
        )
        check(detector.pendingTapModifier == nil, "双击触发后状态重置")
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 1.4)
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 1.5)
                == .firstTap(UInt32(cmdKey)),
            "触发后的下一次单击重新开始计数"
        )

        detector.reset()
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 2.0)
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 2.1)
                == .firstTap(UInt32(cmdKey)),
            "慢速第一击不触发"
        )
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 2.6)
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 2.7)
                == .firstTap(UInt32(cmdKey)),
            "超过间隔后重新算作第一击"
        )

        detector.reset()
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 3.0)
        _ = detector.handleFlagsChanged(modifiers: [], timestamp: 3.1)
        detector.handleKeyDown()
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 3.2)
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 3.3)
                == .firstTap(UInt32(cmdKey)),
            "两击之间按下其他键会打断双击"
        )

        detector.reset()
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 4.0)
        detector.handleKeyDown()
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 4.1) == nil,
            "⌘C 这类组合键不会被当作单击"
        )

        detector.reset()
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 5.0)
        _ = detector.handleFlagsChanged(modifiers: [], timestamp: 5.1)
        _ = detector.handleFlagsChanged(modifiers: .shift, timestamp: 5.15)
        _ = detector.handleFlagsChanged(modifiers: [], timestamp: 5.2)
        _ = detector.handleFlagsChanged(modifiers: .command, timestamp: 5.25)
        check(
            detector.handleFlagsChanged(modifiers: [], timestamp: 5.3)
                == .firstTap(UInt32(cmdKey)),
            "中间按下其他修饰键会打断双击"
        )

        var commandOnly = DoubleTapModifierDetector(
            allowedModifiers: UInt32(cmdKey),
            interval: 0.4
        )
        _ = commandOnly.handleFlagsChanged(modifiers: .option, timestamp: 6.0)
        check(
            commandOnly.handleFlagsChanged(modifiers: [], timestamp: 6.1) == nil,
            "未配置为双击快捷键的修饰键不触发"
        )

        // Batch 2: JSON backup round trip.
        let backupURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("PasteClone-selftest-\(UUID().uuidString).json")
        do {
            let exportedCount = try BackupService.export(to: backupURL)
            check(exportedCount == db.countItems(), "导出备份包含全部条目")
            let summary = try BackupService.importBackup(from: backupURL)
            check(summary.totalBackupItems == exportedCount && summary.newlyImportedItems == 0, "同库导入备份按 ID 合并且不重复")
            try? FileManager.default.removeItem(at: backupURL)
        } catch {
            check(false, "JSON 备份导出/导入：\(error.localizedDescription)")
        }

        if failures.isEmpty {
            print("SELF TEST PASSED")
            return 0
        }
        print("SELF TEST FAILED: \(failures.count) failure(s)")
        return 1
    }
}
