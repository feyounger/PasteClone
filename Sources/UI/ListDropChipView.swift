import AppKit

/// A normal custom-list button that also accepts PasteClone cards dragged
/// from the panel, via the private item-id pasteboard type added to each card.
final class DropListChipButton: NSButton {
    let listID: String
    var onDropItem: ((String) -> Void)?
    var onClick: (() -> Void)?

    init(list: CustomList, onDropItem: @escaping (String) -> Void, onClick: @escaping () -> Void) {
        listID = list.id
        self.onDropItem = onDropItem
        self.onClick = onClick
        super.init(frame: .zero)

        setButtonType(.momentaryPushIn)
        bezelStyle = .rounded
        controlSize = .small
        font = .systemFont(ofSize: 11, weight: .medium)
        title = "＋ " + list.name
        let symbol = list.icon ?? "folder"
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        imagePosition = .imageLeading
        contentTintColor = list.colorHex.flatMap { NSColor(hex: $0) } ?? .labelColor
        target = self
        action = #selector(clicked)
        registerForDraggedTypes([NSPasteboard.PasteboardType(ClipboardDragType.itemID)])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc private func clicked() {
        onClick?()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.types?.contains(
            NSPasteboard.PasteboardType(ClipboardDragType.itemID)
        ) == true else { return [] }
        alphaValue = 0.65
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.types?.contains(
            NSPasteboard.PasteboardType(ClipboardDragType.itemID)
        ) == true ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        alphaValue = 1
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        alphaValue = 1
        guard let itemID = sender.draggingPasteboard.string(
            forType: NSPasteboard.PasteboardType(ClipboardDragType.itemID)
        ), !itemID.isEmpty else { return false }
        onDropItem?(itemID)
        return true
    }
}
