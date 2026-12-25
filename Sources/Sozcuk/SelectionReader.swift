import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum SelectionResult: Equatable {
    case text(String)
    case none
    /// Parola alanı: ne okunur ne kopyalanır.
    case secure
}

enum SelectionReader {
    private static let queue = DispatchQueue(label: "sozcuk.selection", qos: .userInitiated)

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Yalnız Erişilebilirlik API'siyle okur. Yanıt vermeyen uygulama arayüzü kilitlemesin diye arka planda çalışır.
    static func readAccessibility(pid: pid_t? = nil) async -> SelectionResult {
        guard isTrusted, let pid = pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier else { return .none }
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: read(pid: pid)) }
        }
    }

    /// Kullanıcı kısayola bastığında: önce Erişilebilirlik, olmazsa panoyu koruyarak ⌘C.
    @MainActor
    static func readForShortcut() async -> SelectionResult {
        guard isTrusted, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return .none }
        let result = await readAccessibility(pid: pid)
        guard result == .none, !IsSecureEventInputEnabled() else { return result }
        return await PasteboardCopy.run(target: pid)
    }

    private static func read(pid: pid_t) -> SelectionResult {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.6)
        // Electron uygulamaları (VS Code vb.) erişilebilirlik ağacını bu istekle açar.
        AXUIElementSetAttributeValue(application, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // Chromium, uygulamanın rolü sorulunca erişilebilirliği etkinleştirir.
        _ = attribute(application, kAXRoleAttribute)

        guard var element = elementAttribute(application, kAXFocusedUIElementAttribute) else { return .none }
        for _ in 0..<12 {
            AXUIElementSetMessagingTimeout(element, 0.6)
            if attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole as String { return .secure }
            if let text = attribute(element, kAXSelectedTextAttribute) as? String, !text.isEmpty { return .text(text) }
            if let text = webSelection(element), !text.isEmpty { return .text(text) }
            guard let role = attribute(element, kAXRoleAttribute) as? String,
                  role != "AXWebArea", role != kAXWindowRole as String,
                  let parent = elementAttribute(element, kAXParentAttribute) else { break }
            element = parent
        }
        return .none
    }

    /// WebKit ve Chromium, sayfa seçimini metin işaretçileriyle verir.
    private static func webSelection(_ element: AXUIElement) -> String? {
        guard let range = attribute(element, "AXSelectedTextMarkerRange") else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, "AXStringForTextMarkerRange" as CFString, range, &value) == .success
        else { return nil }
        return value as? String
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}

/// ⌘C ile seçimi alır ve panonun eski içeriğini geri koyar.
@MainActor
enum PasteboardCopy {
    private static var isRunning = false

    static func run(target: pid_t) async -> SelectionResult {
        guard !isRunning else { return .none }
        isRunning = true
        defer { isRunning = false }

        let pasteboard = NSPasteboard.general
        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny { return .none }
        // Kısayolun tuşları hâlâ basılıyken gönderilen ⌘C başka bir kısayola dönüşebilir.
        for _ in 0..<40 {
            let held = CGEventSource.flagsState(.hidSystemState).intersection([.maskAlternate, .maskShift, .maskControl, .maskCommand])
            if held.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(25))
        }

        // Beklerken odak parola alanına ya da başka uygulamaya geçmiş olabilir.
        if await SelectionReader.readAccessibility(pid: target) == .secure { return .secure }

        // Görüntü ⌘C'den hemen önce alınır; araya giren yeni pano verisi ezilmez.
        let before = pasteboard.changeCount
        guard let saved = snapshot(pasteboard), pasteboard.changeCount == before else { return .none }
        guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == target else { return .none }
        guard postCopy() else { return .none }
        for _ in 0..<40 where pasteboard.changeCount == before {
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard pasteboard.changeCount != before else { return .none }
        // Bazı uygulamalar önce temizleyip sonra yazar.
        try? await Task.sleep(for: .milliseconds(30))
        let copied = pasteboard.changeCount
        let text = pasteboard.string(forType: .string)
        if pasteboard.changeCount == copied { restore(saved, to: pasteboard) }
        guard let text, !text.isEmpty else { return .none }
        return .text(text)
    }

    /// Pano eksiksiz okunamıyorsa nil döner; bu durumda ⌘C hiç gönderilmez, kullanıcının verisi kaybolmaz.
    static func snapshot(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]]? {
        var items: [[NSPasteboard.PasteboardType: Data]] = []
        guard let current = pasteboard.pasteboardItems else { return nil }
        for item in current {
            var contents: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                contents[type] = data
            }
            items.append(contents)
        }
        if items.isEmpty, pasteboard.types?.isEmpty == false { return nil }
        return items
    }

    static func restore(_ saved: [[NSPasteboard.PasteboardType: Data]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !saved.isEmpty else { return }
        pasteboard.writeObjects(saved.map { contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            return item
        })
    }

    private static func postCopy() -> Bool {
        let source = CGEventSource(stateID: .privateState)
        let code = KeyboardLayout.keyCode(for: "c", fallback: kVK_ANSI_C)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
