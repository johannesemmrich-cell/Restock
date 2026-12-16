import Network
import XCTest

/// Issue #290 (Epic #279, A3): der Einstellungsabschnitt „Claude“. Spec `docs/specs/views/claude-einstellungen.md`,
/// Test Plan T7–T16.
///
/// Der Kontozustand entsteht über die Debug-Argumente aus A2 (`-claudeDebugServiceForUITests`,
/// `-claudeDebugSessionForUITests`): Sitzung nur im Speicher, nichts außerhalb des Prozesses, deshalb kein Aufräumer.
/// Die Adresse `http://127.0.0.1:9` lauscht nicht: jede Anfrage scheitert als Transportfehler, kein echter Dienst.
/// Argument-Domain-Falle: `-developerMode` wird nur gelesen, die Klasse schreibt den Schlüssel nie.
///
/// T16 ist der Durchlauf gegen `server/scripts/dev-up.sh` (AC-13): nur mit den Umgebungswerten
/// `TEST_RUNNER_RESTOCK_CLAUDE_UI_*`, sonst übersprungen; kein Tor, läuft nicht in CI.
///
/// Issue #333 (U1, U2): „Letzter Abgleich“ zeigt nach einer angenommenen Abschrift „Heute“ und die Uhrzeit. U1 nimmt
/// die Abschrift mit einem Stummel im Testprozess an (`TranscriptStub`), U2 prüft dasselbe im Fall `connected` von T16.
///
/// Issue #299 (Spec `docs/specs/services/claude-oeffnung.md`, T12–T14b): der Block mit der Connector-Adresse und der
/// Satz bei einer Abweisung. Die Adresse ist die Dienstadresse des Starts mit `/mcp`.
final class ClaudeSettingsUITests: XCTestCase {

    private static let deadService = "http://127.0.0.1:9"
    private static let intro = "Mit Apple anmelden, damit Claude oder ChatGPT deine offenen Einkaufslisten lesen und Artikel ergänzen kann."
    private static let signedInHint = "Claude und ChatGPT sehen deine offenen Listen, sobald du Restock dort hinzugefügt hast."
    private static let notAllowed = "Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen."
    private static let connectTitle = "Restock in Claude oder ChatGPT hinzufügen"
    private static let connectText = "füge diese Adresse ein und melde dich mit Apple an."
    private static let retryLater = "Der Dienst ist gerade nicht erreichbar. Bitte später erneut versuchen."

    private static let signOutFailed = "Abmelden hat nicht geklappt, du bist weiter angemeldet. Bitte später erneut versuchen."
    private static let deleteFailed = "Dein Konto wurde nicht gelöscht. Bitte später erneut versuchen. Hilft das nicht, melde dich ab und neu an."

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Hilfen

    private func launch(claude: Bool, developerMode: Bool = false, service: String = deadService,
                        token: String = "UITEST-TOKEN", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedOnboarding", "YES", "-developerMode", developerMode ? "YES" : "NO"]
        if claude {
            app.launchArguments += ["-claudeDebugServiceForUITests", service, "-claudeDebugSessionForUITests", token]
        }
        app.launchArguments += extra
        UITestLaunch.start(app, expecting: app.buttons["gearshape"], description: "Zahnrad auf der Startseite")
        return app
    }

    private func tapWhenHittable(_ element: XCUIElement, _ what: String,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let result = element.waitUntilHittable()
        XCTAssertTrue(result.matched, "\(what) nicht antippbar, zuletzt: \(result.last)", file: file, line: line)
        element.tap()
    }

    private func openSettings(_ app: XCUIApplication, done: String = "Fertig") {
        tapWhenHittable(app.buttons["gearshape"], "Zahnrad")
        XCTAssertTrue(app.buttons[done].waitForExistence(timeout: UITestWait.defaultTimeout),
                      "Einstellungen öffnen sich nicht")
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func text(_ value: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", value, value)).firstMatch
    }

    private func developerHeader(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Entwickler")).firstMatch
    }

    /// Wischt nach oben, bis `element` antippbar ist (höchstens zwölfmal), danach ebenso oft nach unten
    /// (Element über dem Fenster, z. B. nach Abmelden in größter Schrift); liefert, ob es gelang.
    @discardableResult
    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return revealBelowBar(element, in: app) }
            app.swipeUp()
        }
        for _ in 0..<12 {
            if element.exists && element.isHittable { return revealBelowBar(element, in: app) }
            app.swipeDown()
        }
        return element.waitUntilHittable(timeout: 2).matched && revealBelowBar(element, in: app)
    }

    /// `isHittable` gilt auch für eine Zeile unter der durchscheinenden Navigationsleiste; ein Tipp dort trifft die
    /// Leiste, nicht die Zeile (CI, iOS 26.5, größte Schrift: „Abmelden“ unter „Einstellungen“, run 47826714474).
    /// Deshalb in kleinen Schritten ziehen, bis die Zeile ganz zwischen Leiste und Fensterunterkante liegt.
    @discardableResult
    private func revealBelowBar(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let bar = app.navigationBars.firstMatch
        for _ in 0..<8 {
            guard element.exists else { return false }
            let top = bar.exists ? bar.frame.maxY : 0
            let bottom = app.windows.firstMatch.frame.maxY
            let frame = element.frame
            // Höher als der freie Bereich (Hinweistext in größter Schrift): nicht hin- und herziehen.
            if frame.height > bottom - top { return element.isHittable }
            if frame.minY >= top && frame.maxY <= bottom { return element.isHittable }
            let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let step: CGFloat = frame.minY < top ? 160 : -160
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: step)))
        }
        return element.isHittable
    }

    private func assertHittable(_ element: XCUIElement, _ what: String, in app: XCUIApplication,
                                file: StaticString = #filePath, line: UInt = #line) {
        scrollUntilHittable(element, in: app)
        let result = element.waitUntilHittable()
        XCTAssertTrue(result.matched, "\(what) nicht antippbar, zuletzt: \(result.last)", file: file, line: line)
    }

    private func assertHint(_ expected: String, in app: XCUIApplication,
                            file: StaticString = #filePath, line: UInt = #line) {
        let hint = element("claude.hint", in: app)
        scrollUntilHittable(hint, in: app)
        let label = hint.waitForLabel(contains: expected)
        XCTAssertTrue(label.matched, "Hinweis ohne „\(expected)“, zuletzt: \(label.lastLabel)", file: file, line: line)
    }

    /// Der Hinweis liegt nach Wischen mit endlichem, nicht leerem Rahmen im Fenster (größte Schrift).
    private func assertHintReachable(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let hint = element("claude.hint", in: app)
        scrollUntilHittable(hint, in: app)
        XCTAssertTrue(hint.exists, "Hinweis fehlt", file: file, line: line)
        let frame = hint.frame
        XCTAssertFalse(frame.isInfinite || frame.isNull || frame.isEmpty, "Hinweis-Rahmen \(frame)", file: file, line: line)
        XCTAssertTrue(app.windows.firstMatch.frame.intersects(frame), "Hinweis außerhalb des Fensters: \(frame)",
                      file: file, line: line)
    }

    private func signedInRowsVisible(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for value in ["Mit Apple angemeldet", "Dieses iPhone", "Letzter Abgleich", "noch keiner"] {
            assertHittable(text(value, in: app), "„\(value)“", in: app, file: file, line: line)
        }
        assertHittable(element("claude.signOut", in: app), "„Abmelden“", in: app, file: file, line: line)
        assertHittable(element("claude.delete", in: app), "„Konto löschen …“", in: app, file: file, line: line)
    }

    /// #333: Die Zeile „Letzter Abgleich“ nennt „Heute“ (englisch „Today“) und eine Uhrzeit H:MM/HH:MM, nicht „noch keiner“.
    private func assertLastSyncToday(_ app: XCUIApplication, english: Bool = false,
                                     file: StaticString = #filePath, line: UInt = #line) {
        let row = element("claude.lastSyncRow", in: app)
        scrollUntilHittable(row, in: app)
        let today = english ? "Today" : "Heute"
        let pattern = "\\b\\d{1,2}:\\d{2}\\b"
        let result = UITestWait.poll(timeout: UITestWait.defaultTimeout, read: { () -> String in
            guard row.exists else { return "" }
            return "\(row.label) \((row.value as? String) ?? "")"
        }, done: { text in
            text.contains(today) && text.range(of: pattern, options: .regularExpression) != nil
        })
        XCTAssertTrue(result.matched, "„Letzter Abgleich“ ohne „\(today)“ und Uhrzeit, zuletzt: \(result.last)",
                      file: file, line: line)
        XCTAssertFalse(result.last.contains(english ? "none yet" : "noch keiner"),
                       "„Letzter Abgleich“ steht noch auf „noch keiner“", file: file, line: line)
    }

    private func signOut(_ app: XCUIApplication) {
        let signOut = element("claude.signOut", in: app)
        scrollUntilHittable(signOut, in: app)
        tapWhenHittable(signOut, "„Abmelden“")
        assertHittable(element("claude.appleButton", in: app), "Apple-Knopf nach Abmelden", in: app)
    }

    private func assertAddress(_ expected: String, in app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        let address = element("claude.address", in: app)
        assertHittable(address, "Adresse", in: app, file: file, line: line)
        XCTAssertTrue([address.label, address.value as? String ?? ""].contains(expected),
                      "Adresse „\(address.label)“ statt „\(expected)“", file: file, line: line)
    }

    private func openDeleteDialog(_ app: XCUIApplication) {
        let delete = element("claude.delete", in: app)
        scrollUntilHittable(delete, in: app)
        tapWhenHittable(delete, "„Konto löschen …“")
        XCTAssertTrue(app.staticTexts["Konto löschen?"].waitForExistence(timeout: UITestWait.defaultTimeout),
                      "Rückfrage „Konto löschen?“ erscheint nicht")
    }

    // MARK: - T7–T9 Sichtbarkeit (AC-6)

    func testSectionVisibleWithoutDeveloperMode() {
        let app = launch(claude: true, developerMode: false)
        openSettings(app)
        XCTAssertTrue(scrollUntilHittable(element("claude.signedInRow", in: app), in: app),
                      "Abschnitt „Claude“ fehlt ohne Entwicklermodus")
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertFalse(developerHeader(app).exists, "„Entwickler“ steht ohne Entwicklermodus da")
    }

    func testSectionAboveDeveloperSection() {
        let app = launch(claude: true, developerMode: true)
        openSettings(app)
        let header = developerHeader(app)
        XCTAssertTrue(scrollUntilHittable(header, in: app), "„Entwickler“ fehlt im Entwicklermodus")
        let hint = element("claude.hint", in: app)
        if !hint.exists || !hint.isHittable { app.swipeDown() }
        XCTAssertTrue(hint.waitUntilHittable().matched, "Abschnitt „Claude“ fehlt im Entwicklermodus")
        XCTAssertTrue(header.exists, "„Entwickler“ nach dem Zurückwischen verschwunden")
        XCTAssertLessThanOrEqual(hint.frame.maxY, header.frame.minY,
                                 "„Claude“ (\(hint.frame)) liegt nicht oberhalb von „Entwickler“ (\(header.frame))")
    }

    /// #344: Die Quelle trägt `RSClaudeEnabled` = true und die Dienstadresse. Ohne `-claudeDebug…`-Argumente zeigt
    /// jeder Build den Abschnitt „Claude“ abgemeldet, mit Entwicklermodus an und aus.
    func testClaudeSectionVisibleWithoutDebugArguments() {
        for developerMode in [true, false] {
            let app = launch(claude: false, developerMode: developerMode)
            openSettings(app)
            assertHittable(element("claude.appleButton", in: app),
                           "Apple-Knopf ohne Debug-Argumente (Entwicklermodus \(developerMode))", in: app)
            assertHint(Self.intro, in: app)
            XCTAssertFalse(element("claude.signedInRow", in: app).exists,
                           "Zeile „verbunden“ ohne Sitzung (Entwicklermodus \(developerMode))")
            assertNoPurchaseHint(in: app)
            app.terminate()
        }
    }

    /// #299 T14b (AC-1): zwischen Apple-Knopf und Ende des Hinweises steht nichts von Pro, Kauf oder Abo.
    private func assertNoPurchaseHint(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = element("claude.appleButton", in: app), hint = element("claude.hint", in: app)
        XCTAssertTrue(button.isEnabled, "Apple-Knopf gesperrt", file: file, line: line)
        let section = button.frame.union(hint.frame)
        let purchase = NSPredicate(format: "label CONTAINS[c] 'Restock Pro' OR label CONTAINS[c] 'freischalten' OR label CONTAINS[c] 'kaufen' OR label MATCHES[c] '.*\\\\babo\\\\b.*'")
        for type in [XCUIElement.ElementType.staticText, .button] {
            for found in app.descendants(matching: type).matching(purchase).allElementsBoundByIndex {
                XCTAssertFalse(section.contains(CGPoint(x: found.frame.midX, y: found.frame.midY)),
                               "Kaufhinweis im Abschnitt „Claude“: \(found.label)", file: file, line: line)
            }
        }
    }

    // MARK: - #299 T12/T13 Connector-Adresse (AC-6)

    func testConnectorAddressStandsBetweenLastSyncAndSignOut() {
        let app = launch(claude: true)
        openSettings(app)
        assertHittable(text(Self.connectTitle, in: app), "„\(Self.connectTitle)“", in: app)
        assertHittable(text(Self.connectText, in: app), "Satz zum Connector", in: app)
        assertAddress(Self.deadService + "/mcp", in: app)
        let copy = element("claude.copyAddress", in: app)
        assertHittable(copy, "„Kopieren“", in: app)
        XCTAssertEqual(copy.label, "Kopieren")
        let lastSync = element("claude.lastSyncRow", in: app), signOutRow = element("claude.signOut", in: app)
        let title = text(Self.connectTitle, in: app), address = element("claude.address", in: app)
        XCTAssertLessThanOrEqual(lastSync.frame.maxY, title.frame.minY, "Block nicht unter „Letzter Abgleich“")
        XCTAssertLessThan(title.frame.minY, address.frame.minY, "Adresse nicht unter dem Titel")
        XCTAssertLessThanOrEqual(max(address.frame.maxY, copy.frame.maxY), signOutRow.frame.minY, "Block nicht über „Abmelden“")

        signOut(app)
        XCTAssertFalse(element("claude.address", in: app).exists, "Adresse ohne Anmeldung")
        XCTAssertFalse(element("claude.copyAddress", in: app).exists, "„Kopieren“ ohne Anmeldung")
        XCTAssertFalse(text(Self.connectTitle, in: app).exists, "Titel ohne Anmeldung")
    }

    /// Die Zwischenablage prüft der Test auf dem Weg des Nutzers: einsetzen ins Eingabefeld der Startseite. So liest
    /// die App ihren eigenen Inhalt, und iOS fragt nicht nach Erlaubnis. „Kopiert“ steht im Test 10 statt 2 Sekunden da:
    /// eine Abfrage dauert in der CI bis zu 14 Sekunden und verpasste sonst das Fenster.
    func testCopyConfirmsAndPutsExactlyTheAddressOnThePasteboard() {
        let app = launch(claude: true, extra: ["-claudeCopiedSecondsForUITests", "10"])
        openSettings(app)
        let copy = element("claude.copyAddress", in: app)
        assertHittable(copy, "„Kopieren“", in: app)
        copy.tap()
        let copied = copy.waitForLabel(contains: "Kopiert")
        XCTAssertTrue(copied.matched, "keine Bestätigung „Kopiert“, zuletzt: \(copied.lastLabel)")
        let back = copy.waitForLabel(contains: "Kopieren")
        XCTAssertTrue(back.matched, "Knopf kehrt nicht zu „Kopieren“ zurück, zuletzt: \(back.lastLabel)")

        tapWhenHittable(app.buttons["Fertig"], "„Fertig“")
        let field = app.textFields["Schnell hinzufügen…"].firstMatch
        tapWhenHittable(field, "Eingabefeld der Startseite")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: UITestWait.defaultTimeout), "keine Tastatur")
        let paste = app.menuItems["Einsetzen"]
        for _ in 0..<3 where !paste.exists {
            field.press(forDuration: 1.2)
            _ = paste.waitForExistence(timeout: 5)
        }
        tapWhenHittable(paste, "„Einsetzen“")
        let expected = Self.deadService + "/mcp"
        let pasted = UITestWait.poll(timeout: UITestWait.defaultTimeout, read: { field.value as? String ?? "" },
                                     done: { $0 == expected })
        XCTAssertTrue(pasted.matched, "Zwischenablage trägt „\(pasted.last)“ statt „\(expected)“")
    }

    // MARK: - #299 T14a Abweisung (AC-3)

    func testRefusedSignInShowsTryAgainTomorrow() throws {
        let stub = TranscriptStub(statuses: ["POST /auth/apple ": "401 Unauthorized"])
        defer { stub.stop() }
        let port = try XCTUnwrap(stub.start(), "Stummel lauscht nicht")
        let app = launch(claude: true, service: "http://127.0.0.1:\(port)", token: "UITEST-299-\(UUID().uuidString)")
        openSettings(app)
        signOut(app)
        let apple = element("claude.appleButton", in: app)
        tapWhenHittable(apple, "Apple-Knopf (Ersatz)")
        assertHint(Self.notAllowed, in: app)
        assertHittable(apple, "Apple-Knopf nach Abweisung", in: app)
        XCTAssertTrue(apple.isEnabled, "Apple-Knopf nach Abweisung gesperrt")
        XCTAssertTrue(stub.requestHeads.contains { $0.hasPrefix("POST /auth/apple ") }, "keine Anmeldung beim Stummel")
    }

    // MARK: - T10 verbunden (AC-2)

    func testSignedInRowsAndHint() {
        let app = launch(claude: true)
        openSettings(app)
        signedInRowsVisible(app)
        assertHint(Self.signedInHint, in: app)
    }

    // MARK: - T11/T12 Rückfrage vor dem Löschen (AC-3, AC-4, AC-5)

    func testDeleteDialogCancelChangesNothing() {
        let app = launch(claude: true)
        openSettings(app)
        openDeleteDialog(app)
        XCTAssertTrue(app.buttons["Konto löschen"].waitUntilHittable().matched, "„Konto löschen“ fehlt in der Rückfrage")
        tapWhenHittable(app.buttons["Abbrechen"], "„Abbrechen“")
        XCTAssertTrue(app.staticTexts["Konto löschen?"].waitForNonExistence(timeout: UITestWait.defaultTimeout),
                      "Rückfrage schließt nicht")
        signedInRowsVisible(app)
        assertHint(Self.signedInHint, in: app)
        XCTAssertFalse(text(Self.retryLater, in: app).exists, "Abbrechen hat eine Anfrage ausgelöst")
    }

    func testConfirmedDeleteWithUnreachableServiceStaysSignedIn() {
        let app = launch(claude: true)
        openSettings(app)
        openDeleteDialog(app)
        tapWhenHittable(app.buttons["Konto löschen"], "„Konto löschen“ (Bestätigung)")
        XCTAssertTrue(app.staticTexts["Konto löschen?"].waitForNonExistence(timeout: UITestWait.defaultTimeout),
                      "Rückfrage schließt nicht")
        assertHint(Self.retryLater, in: app)
        XCTAssertTrue(element("claude.signedInRow", in: app).exists, "nach gescheitertem Löschen nicht mehr verbunden")
        XCTAssertFalse(app.staticTexts["Konto löschen?"].exists, "zweite Rückfrage erschienen")
    }

    // MARK: - T13 Abmelden und Fehler beim Anmelden (AC-1, AC-4)

    func testSignOutThenFailedSignInShowsPlainError() {
        let app = launch(claude: true)
        openSettings(app)
        let signOut = element("claude.signOut", in: app)
        scrollUntilHittable(signOut, in: app)
        tapWhenHittable(signOut, "„Abmelden“")
        let apple = element("claude.appleButton", in: app)
        assertHittable(apple, "Apple-Knopf nach Abmelden", in: app)
        assertHint(Self.intro, in: app)
        XCTAssertFalse(element("claude.signedInRow", in: app).exists, "Zeile „verbunden“ nach Abmelden")

        tapWhenHittable(apple, "Apple-Knopf (Ersatz)")
        assertHint(Self.retryLater, in: app)
        assertHittable(apple, "Apple-Knopf nach Fehler", in: app)
        XCTAssertTrue(apple.isEnabled, "Apple-Knopf nach Fehler gesperrt")
    }

    // MARK: - #388 Abmelden und Löschen, wenn die Ablage nicht mitspielt (F388-T12, F388-T13)

    func testSignOutThatCannotClearStaysSignedInAndSaysSo() {
        let app = launch(claude: true, extra: ["-claudeDebugStoreErrorForUITests", "clear"])
        openSettings(app)
        let signOut = element("claude.signOut", in: app)
        scrollUntilHittable(signOut, in: app)
        tapWhenHittable(signOut, "„Abmelden“")
        assertHint(Self.signOutFailed, in: app)
        shot(app, "388-signOutFailed")
        assertHittable(text("Mit Apple angemeldet", in: app), "„Mit Apple angemeldet“ nach gescheitertem Abmelden", in: app)
        XCTAssertFalse(element("claude.appleButton", in: app).exists, "Apple-Knopf trotz bestehender Anmeldung")
    }

    func testDeleteWithUnreadableSessionSaysSoAndSignOutIsTheWayOut() {
        let app = launch(claude: true, extra: ["-claudeDebugStoreErrorForUITests", "load"])
        openSettings(app)
        openDeleteDialog(app)
        tapWhenHittable(app.buttons["Konto löschen"], "„Konto löschen“ (Bestätigung)")
        XCTAssertTrue(app.staticTexts["Konto löschen?"].waitForNonExistence(timeout: UITestWait.defaultTimeout),
                      "Rückfrage schließt nicht")
        assertHint(Self.deleteFailed, in: app)
        shot(app, "388-deleteFailed")
        assertHittable(element("claude.signedInRow", in: app), "„Mit Apple angemeldet“ nach gescheitertem Löschen", in: app)
        signOut(app)
        assertHint(Self.intro, in: app)
        XCTAssertFalse(element("claude.signedInRow", in: app).exists, "nach dem Abmelden noch angemeldet")
    }

    // MARK: - T14 größte Schrift (AC-8)

    func testLargestTextKeepsEverythingReachable() {
        let app = launch(claude: true, extra: ["-UIPreferredContentSizeCategoryName",
                                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openSettings(app)
        // verbunden
        assertHittable(element("claude.signedInRow", in: app), "Zeile „verbunden“", in: app)
        assertHittable(element("claude.lastSyncRow", in: app), "Zeile „Letzter Abgleich“", in: app)
        // #299 T14 (AC-7): Adresse und Knopf erreichbar, der Knopf steht unter der Adresse
        assertAddress(Self.deadService + "/mcp", in: app)
        let copy = element("claude.copyAddress", in: app)
        assertHittable(copy, "„Kopieren“", in: app)
        XCTAssertGreaterThanOrEqual(copy.frame.minY, element("claude.address", in: app).frame.maxY,
                                    "„Kopieren“ steht in größter Schrift nicht unter der Adresse")
        assertHittable(element("claude.signOut", in: app), "„Abmelden“", in: app)
        assertHittable(element("claude.delete", in: app), "„Konto löschen …“", in: app)
        assertHintReachable(app)
        // Rückfrage
        openDeleteDialog(app)
        XCTAssertTrue(app.buttons["Konto löschen"].waitUntilHittable().matched, "„Konto löschen“ nicht antippbar")
        tapWhenHittable(app.buttons["Abbrechen"], "„Abbrechen“")
        // nicht verbunden
        let signOut = element("claude.signOut", in: app)
        scrollUntilHittable(signOut, in: app)
        tapWhenHittable(signOut, "„Abmelden“")
        let apple = element("claude.appleButton", in: app)
        assertHittable(apple, "Apple-Knopf", in: app)
        assertHintReachable(app)
        // Fehler
        scrollUntilHittable(apple, in: app)
        tapWhenHittable(apple, "Apple-Knopf (Ersatz)")
        assertHint(Self.retryLater, in: app)
        assertHintReachable(app)
        assertHittable(apple, "Apple-Knopf nach Fehler", in: app)
    }

    // MARK: - T15 Englisch (AC-7)

    func testEnglishTexts() {
        let app = launch(claude: true, extra: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        openSettings(app, done: "Done")
        for value in ["Signed in with Apple", "This iPhone", "Last sync", "none yet", "Add Restock to Claude or ChatGPT",
                      "paste this address and sign in with Apple.", "Copy", "Sign out", "Delete account …"] {
            assertHittable(text(value, in: app), "„\(value)“", in: app)
        }
        assertHint("Claude and ChatGPT see your open lists once you have added Restock there.", in: app)
        let signOut = element("claude.signOut", in: app)
        tapWhenHittable(signOut, "„Sign out“")
        assertHint("Sign in with Apple so Claude or ChatGPT can read your open shopping lists and add items.", in: app)
    }

    // MARK: - #333 U1 angenommene Abschrift → „Letzter Abgleich · Heute, HH:MM“

    func testLastSyncShowsTodayAfterAcceptedTranscript() throws {
        let stub = TranscriptStub()
        defer { stub.stop() }
        let port = try XCTUnwrap(stub.start(), "Stummel lauscht nicht")
        let token = "UITEST-333-\(UUID().uuidString)"
        let app = launch(claude: true, service: "http://127.0.0.1:\(port)", token: token)
        openSettings(app)
        assertLastSyncToday(app)
        let heads = stub.requestHeads
        let transcripts = heads.filter { $0.hasPrefix("POST /app/transcript ") }
        XCTAssertFalse(transcripts.isEmpty, "keine Abschrift beim Stummel, Anfragen: \(heads.map { $0.prefix(40) })")
        XCTAssertTrue(transcripts.allSatisfy { $0.lowercased().contains("authorization: bearer \(token.lowercased())") },
                      "Abschrift ohne das Sitzungs-Token")
    }

    // MARK: - T16 Durchlauf gegen den Testmodus des Dienstes (AC-13, kein Tor)

    func testWalkthroughAgainstLocalService() throws {
        let env = ProcessInfo.processInfo.environment
        guard let service = env["RESTOCK_CLAUDE_UI_SERVICE"], !service.isEmpty,
              let token = env["RESTOCK_CLAUDE_UI_TOKEN"], !token.isEmpty,
              let walkCase = env["RESTOCK_CLAUDE_UI_CASE"], !walkCase.isEmpty else {
            throw XCTSkip("Durchlauf nur mit TEST_RUNNER_RESTOCK_CLAUDE_UI_SERVICE/_TOKEN/_CASE (AC-13)")
        }
        var extra: [String] = []
        if env["RESTOCK_CLAUDE_UI_XXXL"] == "1" {
            extra += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        let english = env["RESTOCK_CLAUDE_UI_EN"] == "1"
        if english { extra += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] }
        let app = launch(claude: true, service: service, token: token, extra: extra)
        openSettings(app, done: english ? "Done" : "Fertig")
        scrollUntilHittable(element("claude.hint", in: app), in: app)

        switch walkCase {
        case "connected":
            assertHittable(element("claude.signedInRow", in: app), "Zeile „verbunden“", in: app)
            assertLastSyncToday(app, english: english)
            shot(app, "connected")
        case "error":
            tapWhenHittable(element("claude.signOut", in: app), "„Abmelden“")
            tapWhenHittable(element("claude.appleButton", in: app), "Apple-Knopf (Ersatz)")
            if !english { assertHint(Self.retryLater, in: app) }
            shot(app, "error")
        case "logout":
            shot(app, "logout-before")
            tapWhenHittable(element("claude.signOut", in: app), "„Abmelden“")
            assertHittable(element("claude.appleButton", in: app), "Apple-Knopf nach Abmelden", in: app)
            shot(app, "logout-after")
        case "logout-offline":
            try walkLogoutOffline(app, env: env)
        case "delete":
            openDeleteDialog(app)
            shot(app, "delete-dialog")
            tapWhenHittable(app.buttons[english ? "Delete account" : "Konto löschen"], "Bestätigung")
            assertHittable(element("claude.appleButton", in: app), "Apple-Knopf nach Löschen", in: app)
            shot(app, "delete-after")
        default:
            XCTFail("unbekannter Fall \(walkCase)")
        }
    }

    /// #353 F353-T14: abmelden, während das Skript den Dienst sperrt (Datei `service-down`), App in den Hintergrund, Datei
    /// `signed-out` schreiben; nach `service-up` Rückkehr in den Vordergrund, die das Nachholen auslöst.
    private func walkLogoutOffline(_ app: XCUIApplication, env: [String: String]) throws {
        let dir = URL(fileURLWithPath: env["RESTOCK_CLAUDE_UI_SHOTS"] ?? NSTemporaryDirectory())
        awaitSignal(dir.appendingPathComponent("service-down"))
        tapWhenHittable(element("claude.signOut", in: app), "„Abmelden“")
        assertHittable(element("claude.appleButton", in: app), "Apple-Knopf nach Abmelden", in: app)
        shot(app, "logout-offline-after-signout")
        XCUIDevice.shared.press(.home)
        try Data().write(to: dir.appendingPathComponent("signed-out"))
        awaitSignal(dir.appendingPathComponent("service-up"))
        app.activate()
        assertHittable(element("claude.appleButton", in: app), "Apple-Knopf nach Rückkehr", in: app)
        shot(app, "logout-offline-foreground")
    }

    /// Wartet bis zu 180 s auf eine Datei, die das Durchlauf-Skript anlegt.
    private func awaitSignal(_ file: URL) {
        let deadline = Date().addingTimeInterval(180)
        while !FileManager.default.fileExists(atPath: file.path), Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Signal \(file.lastPathComponent) kam nicht")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "claude-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["RESTOCK_CLAUDE_UI_SHOTS"], !dir.isEmpty {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("claude-\(name).png")
            try? app.screenshot().pngRepresentation.write(to: url)
        }
    }
}

/// #333 U1: ein HTTP-Stummel nur auf 127.0.0.1 (freier Port) im Testprozess. Er nimmt `POST /app/transcript` mit 204
/// an, Anfragen aus `statuses` (Beginn der Anfragezeile) mit deren Antwort, jede andere mit 404, und merkt sich Anfragezeile und Kopf jeder vollständig gelesenen Anfrage.
private final class TranscriptStub: @unchecked Sendable {
    private let queue = DispatchQueue(label: "restock.uitest.transcript-stub")
    private let lock = NSLock()
    private var heads: [String] = []
    private var listener: NWListener?
    private let statuses: [String: String]

    init(statuses: [String: String] = [:]) {
        self.statuses = ["POST /app/transcript ": "204 No Content"].merging(statuses) { _, new in new }
    }

    var requestHeads: [String] {
        lock.lock()
        defer { lock.unlock() }
        return heads
    }

    /// Startet den Stummel und liefert seinen Port, oder `nil`, wenn er nach 10 s nicht bereit ist.
    func start() -> UInt16? {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let listener = try? NWListener(using: parameters) else { return nil }
        self.listener = listener
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed, .cancelled: ready.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.serve(connection) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 10) == .success, listener.state == .ready else { return nil }
        return listener.port?.rawValue
    }

    func stop() { listener?.cancel() }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, done, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let head = Self.completeHead(in: buffer) {
                self.lock.lock()
                self.heads.append(head)
                self.lock.unlock()
                let status = self.statuses.first { head.hasPrefix($0.key) }?.value ?? "404 Not Found"
                let reply = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                return
            }
            if done || error != nil { return connection.cancel() }
            self.receive(connection, buffer: buffer)
        }
    }

    /// Anfragezeile und Kopf, sobald Kopf und Körper (nach `Content-Length`) vollständig da sind.
    private static func completeHead(in buffer: Data) -> String? {
        guard let end = buffer.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
        let length = head.components(separatedBy: "\r\n")
            .first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
        return buffer.count - end.upperBound >= length ? head : nil
    }
}
