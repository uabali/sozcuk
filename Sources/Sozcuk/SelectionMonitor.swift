import AppKit
import SozcukCore

/// Fareyle yapılan seçimi algılar ve imlecin yanında küçük bir simge gösterir.
/// Seçim simgeye tıklanana kadar uygulamadan çıkmaz.
@MainActor
final class SelectionMonitor {
    var onLookup: ((String, CGPoint) -> Void)?
    private var monitors: [Any] = []
    private var pressLocation = CGPoint.zero
    private var generation = 0
    private var bubble: NSPanel?
    private var pending: (text: String, anchor: CGPoint)?

    func start() {
        guard monitors.isEmpty else { return }
        add(.leftMouseDown) { [weak self] _ in
            self?.pressLocation = NSEvent.mouseLocation
            self?.hide()
        }
        add([.rightMouseDown, .scrollWheel]) { [weak self] _ in
            if self?.bubble?.isVisible == true { self?.hide() }
        }
        add(.leftMouseUp) { [weak self] event in self?.mouseUp(clicks: event.clickCount) }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        hide()
    }

    private func add(_ mask: NSEvent.EventTypeMask, _ handler: @escaping (NSEvent) -> Void) {
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) { monitors.append(monitor) }
    }

    private func mouseUp(clicks: Int) {
        let location = NSEvent.mouseLocation
        let dragged = hypot(location.x - pressLocation.x, location.y - pressLocation.y) > 4
        guard dragged || clicks >= 2 else { return }
        generation += 1
        let current = generation
        Task {
            // Uygulamanın seçimi güncellemesine zaman tanı.
            try? await Task.sleep(for: .milliseconds(140))
            guard current == generation, case .text(let raw) = await SelectionReader.readAccessibility(),
                  current == generation, case .query(let query) = QueryNormalizer.normalize(raw) else { return }
            show(query, at: location, generation: current)
        }
    }

    private func show(_ text: String, at anchor: CGPoint, generation current: Int) {
        pending = (text, anchor)
        let panel = bubble ?? makeBubble()
        bubble = panel
        panel.contentView?.toolTip = "“\(text)” – Longman'da bak"
        let visible = (NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main)?.visibleFrame ?? .zero
        panel.setFrame(PanelPlacement.frame(anchor: anchor, size: CGSize(width: 32, height: 32), visible: visible, gap: 8), display: true)
        panel.orderFrontRegardless()
        Task {
            try? await Task.sleep(for: .seconds(4))
            if current == generation { hide() }
        }
    }

    func hide() {
        generation += 1
        pending = nil
        bubble?.orderOut(nil)
    }

    @objc private func clicked() {
        guard let pending else { return }
        hide()
        onLookup?(pending.text, pending.anchor)
    }

    private func makeBubble() -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 32, height: 32),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let button = FirstClickButton(frame: panel.contentLayoutRect)
        button.image = NSImage(systemSymbolName: "character.book.closed.fill", accessibilityDescription: "Longman'da bak")
        button.contentTintColor = .white
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        button.layer?.cornerRadius = 9
        button.target = self
        button.action = #selector(clicked)
        panel.contentView = button
        return panel
    }
}

private final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
