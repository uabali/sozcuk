import AppKit
import Carbon.HIToolbox

enum Shortcut: String, CaseIterable, Identifiable {
    case optionD, controlOptionD, commandShiftD
    var id: String { rawValue }
    var title: String {
        switch self {
        case .optionD: "⌥D"
        case .controlOptionD: "⌃⌥D"
        case .commandShiftD: "⇧⌘D"
        }
    }
    var carbonModifiers: UInt32 {
        switch self {
        case .optionD: UInt32(optionKey)
        case .controlOptionD: UInt32(controlKey | optionKey)
        case .commandShiftD: UInt32(cmdKey | shiftKey)
        }
    }
}

/// Tuş kodları fizikseldir; harfin kullanıcının klavye düzenindeki yerini bulur (ör. Türkçe F).
enum KeyboardLayout {
    static func keyCode(for character: Character, fallback: Int) -> CGKeyCode {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return CGKeyCode(fallback) }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> CGKeyCode in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return CGKeyCode(fallback) }
            for code in 0..<51 {
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
                if status == noErr, length > 0, String(utf16CodeUnits: chars, count: length) == String(character) {
                    return CGKeyCode(code)
                }
            }
            return CGKeyCode(fallback)
        }
    }
}

/// Tek bir genel kısayolu macOS'a kaydeder; klavyeyi dinlemez.
@MainActor
final class HotKey {
    var onPress: (() -> Void)?
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.onPress?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    func register(_ shortcut: Shortcut) -> Bool {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        let id = EventHotKeyID(signature: OSType(0x535A434B), id: 1)
        let code = KeyboardLayout.keyCode(for: "d", fallback: kVK_ANSI_D)
        return RegisterEventHotKey(UInt32(code), shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &reference) == noErr
    }
}
