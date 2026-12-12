import XCTest

/// Issue #364 (`docs/specs/services/sync-fremde-haken-datum.md`, Y1 / AC-7): Hakt ein anderes Mitglied eines
/// geteilten Ladens einen Artikel ab, zählt der Haken im Fortschritt „x von y erledigt“ der Ladenliste mit.
///
/// Seed: `-seedRemoteCheckOffForUITests` (Laden „Fremdladen“, geteilt, „Brot“, „Apfel“, „Gouda“; „Ben“ hakt „Apfel“
/// über den echten Abgleich-Weg `SyncCoordinator.apply` ab). `-skipCloudKitForScreenshots` verhindert den Pull
/// gegen CloudKit beim Öffnen der Liste.
final class RemoteCheckOffProgressUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Der App-Group-Container überlebt den einzelnen Test (siehe CLAUDE.md).
    override func tearDown() {
        super.tearDown()
        let cleaner = XCUIApplication()
        cleaner.launchArguments = ["-hasCompletedOnboarding", "YES", "-clearRemoteCheckOffSeedForUITests"]
        cleaner.launch()
        cleaner.terminate()
    }

    // Y1 / AC-7
    func testRemoteCheckOffCountsInStoreProgress() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedOnboarding", "YES", "-seedRemoteCheckOffForUITests",
                                "-skipCloudKitForScreenshots"]
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Fremdladen,")).firstMatch
        UITestLaunch.start(app, expecting: tile, description: "Kachel „Fremdladen“")
        tile.tap()
        XCTAssertTrue(app.staticTexts["Brot"].waitForExistence(timeout: UITestWait.defaultTimeout),
                      "Ladenliste nicht geöffnet")

        let progress = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "erledigt")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: UITestWait.defaultTimeout), "Fortschrittszeile fehlt")
        let counted = progress.waitForLabel(contains: "1 von 3 erledigt")
        XCTAssertTrue(counted.matched, "Fremder Haken zählt nicht im Fortschritt — zuletzt: „\(counted.lastLabel)“")
    }
}
