// Aus henemm/loose-ends (Stand df675ef, LooseEnds/Views/AccountSection.swift), angepasst für Restock (Issue #290): sichtbar nur über AccountState != nil statt Entwicklermodus; Zeile „Letzter Abgleich“ (lastSync) neu; Ersatzknopf nur unter DEBUG mit den Debug-Argumenten aus A2; nur iPhone, Texte über Localizable.strings; Rückfrage als .alert statt confirmationDialog (iOS 26 ohne „Abbrechen“); Protokoll-Subsystem Restock.
import AuthenticationServices
import OSLog
import SwiftUI

/// Die Zeilen des Abschnitts „Claude“ (Issue #290): mit Apple anmelden, abmelden, Konto löschen nach Rückfrage. Jede
/// Entscheidung kommt aus `layout(status:problem:)`; die Ansicht zeichnet sie nur. Vor einem Tipp wird nichts gesendet.
struct ClaudeAccountSection: View {
    enum Hint: Equatable, Sendable { case intro, signedIn, notAllowed, retryLater, signOutFailed, deleteFailed }

    struct Layout: Equatable, Sendable {
        /// Während `signingIn` bleibt der Knopf in der Ansicht (Apples Dialog behält seine Antwort), ist aber gesperrt.
        let showsAppleButton: Bool, appleButtonEnabled: Bool, showsProgress: Bool, showsSignedInRows: Bool, hint: Hint
    }

    static func layout(status: AccountState.Status, problem: AccountState.Problem?) -> Layout {
        let button = [.signedOut, .signingIn, .notAllowed, .retryLater].contains(status)
        let hint: Hint = switch (status, problem) {
        case (.signedOut, _), (.signingIn, _): .intro
        case (.signedIn, nil), (.deleting, _): .signedIn
        case (.signedIn, .signOutFailed): .signOutFailed
        case (.signedIn, .deleteFailed): .deleteFailed
        case (.notAllowed, _): .notAllowed
        case (.signedIn, .retryLater), (.retryLater, _): .retryLater
        }
        return Layout(showsAppleButton: button, appleButtonEnabled: button && status != .signingIn,
                      showsProgress: status == .signingIn || status == .deleting,
                      showsSignedInRows: status == .signedIn, hint: hint)
    }

    static func hintKey(_ hint: Hint) -> String { "settings.claude.hint.\(hint)" }

    static func hintView(_ account: AccountState) -> some View {
        let hint = layout(status: account.status, problem: account.lastProblem).hint
        return Text(String(localized: String.LocalizationValue(hintKey(hint))))
            .accessibilityIdentifier("claude.hint")
    }

    /// „noch keiner“ ohne Datum, sonst relativ zu `now` („Heute, 14:32“) in der Sprache und Zeitzone der Argumente.
    static func lastSyncText(_ date: Date?, now: Date = .now, calendar: Calendar = .current,
                             locale: Locale = .current) -> String {
        guard let date else {
            let language = locale.language.languageCode?.identifier ?? "de"
            let bundle = Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
            return bundle.localizedString(forKey: "settings.claude.lastSync.none", value: nil, table: nil)
        }
        let formatter = DateFormatter()
        (formatter.locale, formatter.calendar, formatter.timeZone) = (locale, calendar, calendar.timeZone)
        (formatter.dateStyle, formatter.timeStyle) = (.medium, .short)
        // DateFormatter bezieht „Heute“ auf die echte Uhr; nahe Tage deshalb auf denselben Abstand zu heute verschieben.
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        let time = calendar.dateComponents([.hour, .minute], from: date)
        guard abs(days) <= 2, let day = calendar.date(byAdding: .day, value: days, to: Date()),
              let shifted = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day)
        else { return formatter.string(from: date) }
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: shifted)
    }

    private static let logger = Logger(subsystem: "com.johannesemmrich.Restock", category: "account")
    let account: AccountState
    @State private var confirmsDelete = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let layout = Self.layout(status: account.status, problem: account.lastProblem)
        if layout.showsAppleButton { appleButton(enabled: layout.appleButtonEnabled) }
        if layout.showsProgress {
            HStack(spacing: 8) {
                ProgressView()
                Text(account.status == .deleting ? String(localized: "settings.claude.progress.deleting")
                     : String(localized: "settings.claude.progress.signingIn")).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("claude.progress")
        }
        if layout.showsSignedInRows { signedInRows }
    }

    @ViewBuilder private var signedInRows: some View {
        LabeledContent(String(localized: "settings.claude.row.signedIn"), value: String(localized: "settings.claude.row.place"))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("claude.signedInRow")
        LabeledContent(String(localized: "settings.claude.row.lastSync"), value: Self.lastSyncText(account.lastSync))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("claude.lastSyncRow")
        ClaudeConnectorBlock(address: account.connectorAddress)
        textButton("settings.claude.signOut") { Task { await account.signOut() } }
        textButton("settings.claude.delete") { confirmsDelete = true }
            .alert(String(localized: "settings.claude.dialog.title"), isPresented: $confirmsDelete) {
                Button(String(localized: "settings.claude.dialog.confirm"), role: .destructive) {
                    Task { await account.deleteAccount() }
                }
                Button(String(localized: "settings.claude.dialog.cancel"), role: .cancel) {}
            } message: {
                Text(String(localized: "settings.claude.dialog.message"))
            }
    }

    private func textButton(_ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(String(localized: String.LocalizationValue(key))).foregroundStyle(.tint) }
            .accessibilityIdentifier(String(key.dropFirst("settings.".count))) // „claude.signOut“, „claude.delete“
    }

    /// Apples Knopf; unter DEBUG mit den Debug-Argumenten aus A2 ein Ersatzknopf, weil Apples Dialog im Simulator hakt.
    private func appleButton(enabled: Bool) -> some View {
        Group {
            #if DEBUG
            if ClaudeService.debugService(arguments: ProcessInfo.processInfo.arguments) != nil {
                Button {
                    Task {
                        guard (try? account.beginSignIn()) != nil else { return }
                        await account.completeSignIn(identityToken: "UITEST-IDENTITY", code: "UITEST-CODE")
                    }
                } label: { Label(String(localized: "settings.claude.signInButton"), systemImage: "apple.logo") }
            } else { realAppleButton }
            #else
            realAppleButton
            #endif
        }
        .disabled(!enabled)
        .accessibilityIdentifier("claude.appleButton")
    }

    private var realAppleButton: some View {
        SignInWithAppleButton(.signIn, onRequest: request, onCompletion: complete)
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 44)
    }

    /// Keine Scopes: der Dienst braucht weder Name noch Mail. Nur die gehashte Nonce geht an Apple.
    private func request(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = []
        do { request.nonce = try account.beginSignIn() } catch {
            Self.logger.error("sign-in not started: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// Token und Code als Text an den Dienst; fehlende Teile, Fehler oder Abbruch verwerfen die Anmeldung.
    private func complete(_ result: Result<ASAuthorization, any Error>) {
        guard case .success(let authorization) = result,
              let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken, let token = String(data: tokenData, encoding: .utf8),
              let codeData = credential.authorizationCode, let code = String(data: codeData, encoding: .utf8) else {
            return account.cancelSignIn()
        }
        Task { await account.completeSignIn(identityToken: token, code: code) }
    }
}
