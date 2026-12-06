# Nachweis Pfadprüfung (Issue #114)

## AC-2: App-relevante Änderung fährt die volle macOS-Suite

PR #300 (ändert `.github/workflows/ci.yml`), zusammengeführt als `9be1bf3`. Alle Checks grün, volle Laufzeit:

| Check | Dauer |
|---|---|
| changes | 9 s |
| test | 13 min |
| release-build | 8 min |
| ui-test (A) | 52 min |
| ui-test (B) | 49 min |
| ui-test (C) | 53 min |
| ui-test (D) | 43 min |
| share-extension | 22 min |

## AC-1, AC-4, AC-5: Reine Doku-Änderung

Diese Datei allein ist der Inhalt des Nachweis-PRs (nur `docs/**`). Erwartet: `changes` meldet `macos=false`, alle
macOS-Check-Namen enden grün auf `ubuntu-latest` ohne Xcode-Schritt, „Strukturtests (Python)“ läuft im Job `test`.
Ergebnis steht im Kommentar an Issue #114.
