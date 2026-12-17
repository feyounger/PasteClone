import AppKit
import Foundation

/// Seed data used by `--demo-data` for screenshots and manual smoke tests.
/// It never runs unless the data directory is empty.
enum DemoData {
    static func insertIfNeeded() {
        let db = Database.shared
        guard db.countItems() == 0 else { return }
        let now = Date()

        // 1. A longer text item.
        let text = ClipboardItem.makeText(
            """
            产品发布检查清单：
            1. 确认剪贴板历史可以搜索
            2. 验证 iCloud 同步冲突处理
            3. 检查键盘快捷键与辅助功能权限
            4. 准备发布说明和截图
            """,
            sourceBundle: "com.apple.Notes",
            sourceName: "备忘录",
            createdAt: now.addingTimeInterval(-300),
            lastUsedAt: now.addingTimeInterval(-300)
        )
        db.insertItem(text)

        // 2. A link.
        let link = ClipboardItem.makeText(
            "https://pastenow.app",
            type: ClipType.link,
            sourceBundle: "com.apple.Safari",
            sourceName: "Safari",
            createdAt: now.addingTimeInterval(-240),
            lastUsedAt: now.addingTimeInterval(-240)
        )
        db.insertItem(link)

        // 3. A color.
        let color = ClipboardItem.makeText(
            "#FF6B35",
            sourceBundle: "com.apple.DigitalColorMeter",
            sourceName: "数码测色计",
            createdAt: now.addingTimeInterval(-180),
            lastUsedAt: now.addingTimeInterval(-180),
            colorHex: "#FF6B35"
        )
        db.insertItem(color)

        // 4. A file item, if the installed app is present.
        let samplePath = "/Applications/PasteNow.app"
        if FileManager.default.fileExists(atPath: samplePath) {
            let fileItem = ClipboardItem(
                id: UUID().uuidString,
                type: ClipType.file,
                createdAt: now.addingTimeInterval(-150),
                updatedAt: now.addingTimeInterval(-150),
                lastUsedAt: now.addingTimeInterval(-150),
                sourceAppBundle: "com.apple.finder",
                sourceAppName: "访达",
                title: "PasteNow.app",
                plainText: samplePath,
                searchText: "PasteNow.app\n\(samplePath)",
                rtfData: nil,
                htmlData: nil,
                imagePath: nil,
                filePaths: [samplePath],
                ocrText: nil,
                colorHex: nil,
                isPinned: false,
                isSnippet: false,
                contentHash: ContentHashing.sha256(strings: ["file", samplePath]),
                byteSize: 0
            )
            db.insertItem(fileItem)
        }

        // 5. A screenshot-like image that Vision can OCR.
        if let image = makeDemoImage() {
            let id = UUID().uuidString
            let path = AppPaths.imagesDir.appendingPathComponent("\(id).png")
            if (try? image.png.write(to: path, options: .atomic)) != nil {
                let title = "图像 \(image.width) × \(image.height)"
                let imageItem = ClipboardItem(
                    id: id,
                    type: ClipType.image,
                    createdAt: now.addingTimeInterval(-120),
                    updatedAt: now.addingTimeInterval(-120),
                    lastUsedAt: now.addingTimeInterval(-120),
                    sourceAppBundle: "com.apple.screencaptureui",
                    sourceAppName: "截屏",
                    title: title,
                    plainText: nil,
                    searchText: title,
                    rtfData: nil,
                    htmlData: nil,
                    imagePath: path.path,
                    filePaths: [],
                    ocrText: nil,
                    colorHex: nil,
                    isPinned: false,
                    isSnippet: false,
                    contentHash: ContentHashing.sha256(strings: ["image"], datas: [image.png]),
                    byteSize: image.png.count
                )
                db.insertItem(imageItem)
                OCRService.shared.recognizeAndUpdate(itemID: id, imagePath: path.path)
            }
        }

        // 6. A snippet, newest so it appears first.
        _ = db.addSnippet(
            title: "日报模板",
            content: "今日完成：\n- \n\n明日计划：\n- \n\n日期：{date}\n生成时间：{time}"
        )
    }

    private static func makeDemoImage() -> (png: Data, width: Int, height: Int)? {
        let size = NSSize(width: 720, height: 360)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            return nil
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics

        NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.15, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()

        NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.21, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 40, y: 40, width: 84, height: 14), xRadius: 7, yRadius: 7).fill()

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 46, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        ("PasteClone OCR Demo" as NSString).draw(
            at: NSPoint(x: 40, y: 205),
            withAttributes: titleAttributes
        )

        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 30, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.86, alpha: 1)
        ]
        ("剪贴板截图文字识别" as NSString).draw(
            at: NSPoint(x: 40, y: 145),
            withAttributes: subtitleAttributes
        )

        let smallAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18, weight: .regular),
            .foregroundColor: NSColor(calibratedWhite: 0.65, alpha: 1)
        ]
        ("Searchable clipboard history • on-device OCR" as NSString).draw(
            at: NSPoint(x: 40, y: 95),
            withAttributes: smallAttributes
        )

        graphics.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        guard let png = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        return (png, rep.pixelsWide, rep.pixelsHigh)
    }
}
