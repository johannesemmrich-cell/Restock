# Übergabe #358 nach dem ersten CI-Lauf (2026-12-17)

PR 404 ist offen (Zweig `worktree-foamy-puzzling-plum`). Befunde und Entscheidungen: Issue-Kommentare „CI-Befund 1“ und „CI-Befund 2“. Spec nachgezogen (UI-Limit 90, AC-1, AC-22, N-2) und automatisch freigegeben. Lokale Commits sind noch nicht gepusht.

## Nächste Schritte
1. Rot: `TIMEOUTS["ui-test"]` in `scripts/test_ci_path_filter.py` auf 90. AC-22 ist schon gebaut und getestet (Commit 8d62d92: Test erst rot, dann grün; Gegenproben „Fehler geworfen“ Exit 0, „unlesbar“ Exit 1).
2. Grün: in `.github/workflows/ci.yml` nur beim Job `ui-test` `timeout-minutes: 90`; Kommentar darüber und die Zeile „je 60 min Limit“ in `CLAUDE.md` anpassen; in `docs/specs/ci/ui-test-job-in-zwei-haelften.md` bei Variante a vermerken, dass #358 sie ablöst.
3. Prüfung und Validierung nach Workflow, dann pushen. Ein Push bricht den laufenden CI-Lauf desselben Zweigs ab.
4. Zweiter CI-Lauf. Beobachten: `PurchaseUITests.testProductsLoadLateStillPurchasable` war einmal rot („Paywall öffnet sich nicht“), Ursache offen. Teilen-Lauf ist auf `xcode-27` noch nie durchgelaufen.
5. PR-Text ergänzen: Laufzeiten gegen Lauf 49807985151 (`test` 19, `release-build` 7, `share-extension` 18, A 55, B 51, C 50, D 46, E 29), UI-Limit, Bon-Bild-Skript. Erster Lauf: `test` 13, `release-build` 7, C 56, D 56, E 37, A und B bei 61 abgebrochen, `share-extension` rot nach 7.
6. Zusammenführen erst, wenn alle Jobs sichtbar grün sind (`ship.py` kann ohne Checks zu früh zusammenführen). Danach `testflight.yml` als `dry_run` von `main` (N-4). ITMS-90725 belegt erst der nächste echte Upload.

## Vorgaben vom Leitstand (w2A:p3), wörtlich, bei jeder weiteren Übergabe mitgeben
Spec ist docs/specs/ci/xcode-27-umstellung.md (freigegeben), Hintergrund docs/context/ci-358-xcode-27.md und der Issue-Kommentar „Vorklärung Intake“. PO 2026-12-17: jetzt umsetzen; CI und TestFlight-Ablauf auf Xcode 27/iOS-27-SDK, Mindestversion iOS 18 bleibt. Version 1.3 ist bei Apple in Prüfung: KEIN Upload, nichts in App Store Connect, testflight.yml nur als dry_run (geht nur von main). Jede Phase in einem Satz melden: herdr agent prompt w2A:p3 "#358 …", Abschluss mit dem Wort ABSCHLUSS. Keine Rückfragen an Henning, Produktfragen an w2A:p3. Erst mergen, wenn alle Jobs sichtbar grün sind; abgebrochene Jobs (Rechnermangel) selbst neu anstoßen, dafür eigene Wache setzen. Am Ende Worktree wegräumen und den eigenen Bereich mit herdr workspace close schließen (geht das nicht, melden).
