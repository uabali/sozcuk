import AppKit

final class KeyablePanel: NSPanel, NSWindowDelegate {
    override var canBecomeKey: Bool { true }
    private let defaults: UserDefaults?
    private static let sizeKey = "lookupPanelSize"

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        super.init(contentRect: CGRect(x: 0, y: 0, width: 460, height: 600),
                   styleMask: [.titled, .fullSizeContentView, .resizable, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        title = "Sözcük"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = CGSize(width: 360, height: 320)
        if let saved = defaults?.string(forKey: Self.sizeKey) {
            let size = NSSizeFromString(saved)
            if size.width >= minSize.width, size.height >= minSize.height {
                setFrame(CGRect(origin: .zero, size: size), display: false)
            }
        }
        delegate = self
    }

    // İmlece göre konumlandırırken küçük ekrana sığdırılan boyutu kaydetme.
    func windowDidEndLiveResize(_ notification: Notification) {
        defaults?.set(NSStringFromSize(frame.size), forKey: Self.sizeKey)
    }
}
