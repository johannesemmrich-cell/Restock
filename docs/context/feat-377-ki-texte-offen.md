# Kontext: feat-377-ki-texte-offen (Issue #377, Epic #359 S4)

## Auftrag
App-Texte (Einstellungsabschnitt „Claude“) und die Anleitung für die KI (`server/src/anleitung.ts`) so öffnen, dass neben Claude auch ChatGPT genannt wird. Nur nachweislich funktionierende KIs: Claude (seit #299) und ChatGPT (#376, 2026-12-13: Anmeldung, Lesen, Eintragen auf PO-Wort bestätigt). ChatGPT-Weg: chatgpt.com/plugins → + → „Add custom MCP server“, Adresse https://restock.henemm.com/mcp; offiziell nur Business/Enterprise/Edu, Hennings Konto ging trotzdem. Kimi wird nirgends erwähnt.
Nicht anfassen: `LegalView`, `docs/appstore/datenschutz.md` (#379), Store-Texte (#378).

## Betroffene Stellen
- `SmartCart/Resources/{de,en}.lproj/Localizable.strings` Z. 551–573: 22 Schlüssel `settings.claude.*`; Claude genannt in header, hint.intro, hint.signedIn, connect.title, connect.text, dialog.message.
- `SmartCart/Views/Settings/SettingsView.swift:309-318`: Abschnitt mit Kopf `settings.claude.header`, Inhalt `ClaudeAccountSection`, Fuß `hintView`.
- `SmartCart/Views/Settings/ClaudeConnectorBlock.swift`: Titel + Text + Adresse + „Kopieren“ (eine Anleitungszeile).
- `server/src/anleitung.ts`: nennt keine KI beim Namen (nur Feldname `addedByClaude`, bleibt, Vertragsfeld). Tests `server/test/mcp-anleitung.test.ts` (≤ 2048 Byte, nur vorhandene Werkzeuge).
- Tests mit wörtlichen Texten: `RestockTests/ClaudeAccountSectionTests.swift` (alle 22 Schlüssel de/en), `RestockUITests/ClaudeSettingsUITests.swift` (intro, signedInHint, connectTitle, englische Werte).
- Specs: `docs/specs/views/claude-einstellungen.md`, `docs/specs/services/claude-oeffnung.md` (Wortlaut-Quelle).
- Dienst: `oauth-provider.ts` kennt ChatGPT schon als feste Liste (#375); Einwilligungsseite nennt das Programm über den Host – nichts zu tun.

## Ähnliche Lösung
#299: Entwurfsvorschau `docs/artifacts/feat-299-claude-oeffnung/entwurf.html` mit Heute/Entwurf hell/dunkel; dieselbe Form wiederverwenden.

## Risiken
- UI-Tests prüfen deutschen Wortlaut: alle Stellen gemeinsam ändern.
- Längere Texte in AccessibilityXXXL (Adresszeile, Fußtext).
- Abo-Einschränkung ehrlich formulieren, ohne falsche Zusage.
- `LocalizationKeyParityTests`: Schlüssel de/en gleich halten.

## Analysis
- Art: Textänderung (Feature), nur Wortlaut in `Localizable.strings` de/en (6 Schlüssel: header, hint.intro, hint.signedIn, connect.title, connect.text, dialog.message); keine neue Logik, kein neuer Schlüssel in Entwurf A; Entwurf B bräuchte neue Schlüssel und Layoutänderung im Block.
- Anleitung `server/src/anleitung.ts` nennt keine KI beim Namen (nur Vertragsfeld `addedByClaude`) → bleibt; Gegentest, dass sie keinen Assistentennamen nennt (außer dem Feldnamen).
- Tests mit Wortlaut: `ClaudeAccountSectionTests` (Tabelle), `ClaudeSettingsUITests` (intro, signedInHint, connectTitle, englische Werte) mitziehen.
- Risiko: niedrig; AX-Größe: längerer Block-Text, bestehende Umschaltung ab Accessibility-Größe greift.
- Entwurfsvorschau: `docs/artifacts/feat-377-ki-texte-offen/entwurf.html` (A empfohlen, B neutral „KI-Assistent“).
- Alternative B kippt keine ADR; A wäre neu zu bewerten, sobald eine dritte KI dazukommt.
- #379 (Datenschutz) ist laut PO 2026-12-13 ohne Änderung geschlossen; LegalView bleibt unberührt.
