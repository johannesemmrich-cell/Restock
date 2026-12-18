# Übergabe #358 (Stand 2026-12-18, nach Gegenprüfung 2)

PR 404 ist offen (Zweig `worktree-foamy-puzzling-plum`). Befunde und Entscheidungen: Issue-Kommentare „CI-Befund 1“ und „CI-Befund 2“. UI-Limit 90 min umgesetzt, Doku nachgezogen, Gegenprüfung 2 VERIFIED nach PO-override (`docs/artifacts/ci-358-xcode-27/adversary-dialog.md`, erster Durchgang `adversary-dialog-1.md`), qa_gate 8d grün. Befund F001 (Test der Bon-Bild-Selbstprüfung) ausgelagert in #405. Lokale Commits sind noch nicht gepusht; der erste CI-Lauf ist beendet, ein Push bricht nichts ab.

## Nächste Schritte
1. `/60-validate #358`.
2. Pushen, zweiter CI-Lauf. Beobachten: `PurchaseUITests.testProductsLoadLateStillPurchasable` war einmal rot („Paywall öffnet sich nicht“), Ursache offen. Teilen-Lauf ist auf `xcode-27` noch nie durchgelaufen. Abgebrochene Jobs (Rechnermangel) selbst neu anstoßen, eigene Wache setzen.
3. PR-Text ergänzen: Laufzeiten gegen Lauf 49807985151 (`test` 19, `release-build` 7, `share-extension` 18, A 55, B 51, C 50, D 46, E 29), UI-Limit 90, Bon-Bild-Skript, entfernter Wächter `test_a8_t28_testflight_workflow_unchanged`, Folge #405. Erster Lauf: `test` 13, `release-build` 7, C 56, D 56, E 37, A und B bei 61 abgebrochen, `share-extension` rot nach 7.
4. Zusammenführen erst, wenn alle Jobs sichtbar grün sind (`ship.py` kann ohne Checks zu früh zusammenführen). Danach `testflight.yml` als `dry_run` von `main` (N-4). ITMS-90725 belegt erst der nächste echte Upload.

## Vorgaben vom Leitstand (w2A:p3), wörtlich, bei jeder weiteren Übergabe mitgeben
Spec ist docs/specs/ci/xcode-27-umstellung.md (freigegeben), Hintergrund docs/context/ci-358-xcode-27.md und der Issue-Kommentar „Vorklärung Intake“. PO 2026-12-17: jetzt umsetzen; CI und TestFlight-Ablauf auf Xcode 27/iOS-27-SDK, Mindestversion iOS 18 bleibt. Version 1.3 ist bei Apple in Prüfung: KEIN Upload, nichts in App Store Connect, testflight.yml nur als dry_run (geht nur von main). Jede Phase in einem Satz melden: herdr agent prompt w2A:p3 "#358 …", Abschluss mit dem Wort ABSCHLUSS. Keine Rückfragen an Henning, Produktfragen an w2A:p3. Erst mergen, wenn alle Jobs sichtbar grün sind; abgebrochene Jobs (Rechnermangel) selbst neu anstoßen, dafür eigene Wache setzen. Am Ende Worktree wegräumen und den eigenen Bereich mit herdr workspace close schließen (geht das nicht, melden).
