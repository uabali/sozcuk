import SwiftUI

struct PanelSearchField: View {
    let title: String
    @Binding var text: String
    var focusRequest = 0
    var focusChanged: (Bool) -> Void = { _ in }
    var submit: () -> Void = {}
    @FocusState private var focused: Bool
    @State private var selection: TextSelection?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(title, text: $text, selection: $selection)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .frame(minWidth: 0, maxWidth: .infinity)
                .accessibilityLabel(title)
                .focused($focused)
                .onChange(of: focused) { focusChanged(focused) }
                .onSubmit {
                    focused = false
                    submit()
                }
                .onChange(of: focusRequest, initial: true) {
                    guard focusRequest > 0 else { return }
                    focused = true
                    selection = TextSelection(range: text.startIndex..<text.endIndex)
                }
            if !text.isEmpty {
                Button {
                    text = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aramayı temizle")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(.background, in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(focused ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: focused ? 2 : 1)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
