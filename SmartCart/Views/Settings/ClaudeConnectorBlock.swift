import SwiftUI

/// Die Adresse für den Connector in Claude mit „Kopieren“ (#299, Entwurf A), eine Zeile im Abschnitt „Claude“.
struct ClaudeConnectorBlock: View {
    let address: String
    @State private var copied = false
    @State private var copiedReset: Task<Void, Never>?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Markierbarer Text reagiert bis 16 pt über seinen Rand hinaus; so überdeckt er den Knopf darunter nicht.
        let large = dynamicTypeSize.isAccessibilitySize
        let row = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: large ? 10 : 4) {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "settings.claude.connect.title"))
                Text(String(localized: "settings.claude.connect.text")).font(.footnote).foregroundStyle(.secondary)
            }
            row {
                Text(verbatim: address)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("claude.address")
                Button(action: copyAddress) {
                    Text(copied ? String(localized: "settings.claude.connect.copied") : String(localized: "settings.claude.connect.copy"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.tint).fixedSize()
                        .frame(minHeight: 44).contentShape(.rect)
                }
                // Eigener Stil, sonst löst ein Tipp irgendwo in der Zeile aus; .borderless reicht über die Adresse hinaus.
                .buttonStyle(.plain)
                .accessibilityIdentifier("claude.copyAddress")
            }
        }
    }

    /// Ein zweiter Tipp beginnt die Frist von „Kopiert“ neu.
    private func copyAddress() {
        UIPasteboard.general.string = address
        Haptics.success()
        var seconds = 2.0
        #if DEBUG
        // Nur UI-Tests (#299): `-claudeCopiedSecondsForUITests <s>` ersetzt die Frist.
        let override = UserDefaults.standard.double(forKey: "claudeCopiedSecondsForUITests")
        if override > 0 { seconds = override }
        #endif
        copied = true
        copiedReset?.cancel()
        copiedReset = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { copied = false }
        }
    }
}
