---
entity_id: ki-texte-claude-chatgpt
type: feature
created: 2026-12-13
updated: 2026-12-13
status: draft
workflow: feat-377-ki-texte-offen
tags: [feature, claude-verbindung, chatgpt, einstellungen, texte, issue-377, epic-359]
---

# KI-Verbindung S4: App-Texte nennen Claude und ChatGPT (Issue #377)

## Approval

- [ ] Approved

Entwurf entschieden vom PO am 2026-12-13 (AskUserQuestion über den Leitstand #279, Kommentar am Issue #377): **Entwurf A mit Änderung.** Überschrift „Claude und ChatGPT“, keine Menünamen (Connectors, Plugins, +, MCP-Server) und kein Abo-Hinweis, „weil sich dies jederzeit ändern kann“. Verworfen: Entwurf B („KI-Assistent“, „deine KI“) und Entwurf A mit Menüpfaden und Abo-Hinweis. Vorschau: `docs/artifacts/feat-377-ki-texte-offen/` (`entwurf.html`, `heute-*.png`, `entwurf-*.png`).

## Purpose

Restock ist seit dem 2026-12-13 nachweislich auch mit ChatGPT verbunden (Anmeldung, Lesen, Eintragen; Protokoll in #376). Der Einstellungsabschnitt spricht bisher nur von Claude. Danach nennt er genau Claude und ChatGPT, keine weitere KI, und beschreibt den Weg allgemein, ohne Menünamen der Anbieter.

## Source

- `SmartCart/Resources/de.lproj/Localizable.strings` und `en.lproj/Localizable.strings`, Schlüssel `settings.claude.*` (Issue #290, #299).
- Anzeige unverändert: `SmartCart/Views/Settings/SettingsView.swift` (Kopf, Fuß), `ClaudeAccountSection.swift`, `ClaudeConnectorBlock.swift`.
- Anleitung für die KI: `server/src/anleitung.ts` (wird nicht geändert, siehe Implementation Details).
- Befund: Issue #376 (ChatGPT echt verbunden), Kontext `docs/context/feat-377-ki-texte-offen.md`.

## Dependencies

- #376 (S3, ChatGPT end-to-end) erledigt; #375 (S2, ChatGPT als zugelassenes Programm) ausgeliefert.
- Nicht Teil dieser Änderung: Store-Texte und Review-Notizen (#378), Datenschutztext (#379, laut PO ohne Änderung geschlossen), `LegalView`, `docs/appstore/datenschutz.md`.

## Scope

- Sechs Werte in beiden `Localizable.strings` ändern (Schlüssel bleiben): `header`, `hint.intro`, `hint.signedIn`, `connect.title`, `connect.text`, `dialog.message`.
- Tests mit wörtlichem Text nachziehen: `RestockTests/ClaudeAccountSectionTests.swift`, `RestockUITests/ClaudeSettingsUITests.swift`.
- Neuer Dienst-Test: die Anleitung nennt keine KI beim Namen.
- Kein neuer Schlüssel, keine Layoutänderung, kein Swift-Code in `SmartCart/`.

## Implementation Details

### Texte

| Schlüssel | Deutsch | Englisch |
|---|---|---|
| `header` | Claude und ChatGPT | Claude and ChatGPT |
| `hint.intro` | Mit Apple anmelden, damit Claude oder ChatGPT deine offenen Einkaufslisten lesen und Artikel ergänzen kann. Restock zeigt dem Dienst deine Läden, offenen Artikel, kürzlich Erledigtes und fällige Nachkäufe, nie Preise, Bons, Fotos oder Kaufverlauf. Ohne Anmeldung verlässt nichts dieses iPhone. | Sign in with Apple so Claude or ChatGPT can read your open shopping lists and add items. Restock shows the service your stores, open items, recently completed items and items due again, never prices, receipts, photos or purchase history. Without signing in, nothing leaves this iPhone. |
| `hint.signedIn` | Claude und ChatGPT sehen deine offenen Listen, sobald du Restock dort hinzugefügt hast. Abmelden trennt nur dieses iPhone. Konto löschen entfernt alles, was der Dienst dafür von dir aufbewahrt. | Claude and ChatGPT see your open lists once you have added Restock there. Signing out disconnects only this iPhone. Deleting the account removes everything the service keeps of yours for this. |
| `connect.title` | Restock in Claude oder ChatGPT hinzufügen | Add Restock to Claude or ChatGPT |
| `connect.text` | Füge Restock dort als eigene Verbindung hinzu, füge diese Adresse ein und melde dich mit Apple an. | Add Restock there as a custom connection, paste this address and sign in with Apple. |
| `dialog.message` | Claude und ChatGPT sehen deine Listen danach nicht mehr. Deine Listen in der App bleiben, wie sie sind. | Claude and ChatGPT will no longer see your lists. Your lists in the app stay as they are. |

Alle übrigen `settings.claude.*`-Werte bleiben wörtlich wie bisher.

### Anleitung für die KI

`server/src/anleitung.ts` nennt heute keine KI beim Namen; das einzige Vorkommen von „Claude“ ist das Vertragsfeld `addedByClaude`, das nicht umbenannt wird (Vertrag `docs/vertrag/claude-verbindung.md`). Die Anleitung bleibt deshalb unverändert und für jede verbundene KI gleich gültig. Ein Test hält fest, dass sie außer im Feldnamen keinen Assistentennamen enthält (Claude, ChatGPT, OpenAI, Kimi, Gemini, Mistral).

## Test Plan

- T1 (Unit, `ClaudeAccountSectionTests`): die Tabelle der 22 Schlüssel trägt die neuen Werte de/en; der Test liest die kompilierten Tabellen und vergleicht wörtlich.
- T2 (UI, `ClaudeSettingsUITests`): Konstanten `intro`, `signedInHint`, `connectTitle` und der englische Lauf auf die neuen Texte; die bestehenden Tests prüfen Sichtbarkeit, Lage und größte Schrift weiter.
- T3 (Dienst, `server/test/mcp-anleitung.test.ts`): die Anleitung ohne `addedByClaude` enthält keinen der Namen Claude, ChatGPT, OpenAI, Kimi, Gemini, Mistral (Groß/Klein egal).
- T4 (Unit, `LocalizationKeyParityTests`, Bestand): Schlüssel und Platzhalter de/en gleich.
- T5 (Durchlauf): App im Simulator mit den neuen Texten öffnen, Einstellungen angemeldet hell, dunkel und in größter Schrift aufnehmen; Bilder unter `docs/artifacts/feat-377-ki-texte-offen/durchlauf/`, je Bild ein Befund.

## Acceptance Criteria

- **AC-1:** GIVEN Einstellungen mit Kontozustand WHEN der Abschnitt gezeichnet wird THEN lautet die Überschrift „Claude und ChatGPT“ (englisch „Claude and ChatGPT“) und alle sechs geänderten Texte stehen wörtlich wie in der Tabelle „Texte“, in beiden Sprachen (T1, T2).
- **AC-2:** GIVEN die App-Texte WHEN sie nach KI-Namen durchsucht werden THEN nennen sie genau Claude und ChatGPT, keine weitere KI (kein Kimi, Gemini, Mistral) und keine Menünamen oder Abo-Hinweise der Anbieter (T1, Wortlaut der Tabelle).
- **AC-3:** GIVEN die Anleitung für die KI WHEN `initialize` sie liefert THEN ist sie unverändert, höchstens 2048 Byte, und enthält außer dem Feldnamen `addedByClaude` keinen Assistentennamen (T3, bestehende AC-10/AC-11 der Anleitung).
- **AC-4:** GIVEN die übrigen Schlüssel `settings.claude.*` WHEN geprüft THEN sind sie unverändert, die Schlüsselmenge de/en ist gleich (T1, T4).
- **AC-5:** GIVEN größte Schrift (AccessibilityXXXL) WHEN der Abschnitt angemeldet gezeigt wird THEN liegen Titel, Satz, Adresse und „Kopieren“ vollständig erreichbar im Fenster (bestehender Test der größten Schrift in `ClaudeSettingsUITests`, mit neuen Texten grün; T5-Bild).
- **AC-6:** GIVEN die Änderung WHEN der Diff geprüft wird THEN gibt es keinen neuen Schlüssel, keinen geänderten Swift-Code in `SmartCart/`, keine Schema-, Rechte- oder Datenänderung, und `LegalView` sowie `docs/appstore/datenschutz.md` sind unberührt.
- **AC-7:** Benutzen statt nur testen: GIVEN der fertige Stand WHEN die App im Simulator angemeldet geöffnet wird THEN belegen Bilder hell, dunkel und in größter Schrift aus einem echten Lauf die neuen Texte; Claude vermerkt je Bild „sichtbar, vollständig, lesbar“ in `durchlauf/befund.md` (T5).

## Alternativen

- **Entwurf B (neutral „KI-Assistent“, „deine KI“):** leichter um weitere KIs erweiterbar, nennt die Namen aber weniger deutlich. Vom PO verworfen.
- **Entwurf A mit Menüpfaden und Abo-Hinweis:** genauer, veraltet aber, sobald die Anbieter ihre Oberfläche ändern. Vom PO verworfen.
- **Schlüssel umbenennen (`settings.ai.*`):** sauberer Name, aber Änderung an Swift-Code und Tests ohne sichtbaren Nutzen; verworfen.

Keine frühere ADR wird gekippt. Kommt eine dritte KI dazu, wäre die Überschrift neu zu bewerten (dann spräche mehr für B).

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** reine Textänderung an bestehenden Schlüsseln.

## Offene Grenzen

- Die Texte beschreiben den Weg in Claude und ChatGPT bewusst allgemein; wer die Menüs nicht findet, bekommt in der App keine Schrittfolge (PO-Entscheidung).
- Dass ChatGPT eigene Verbindungen offiziell nur in Business-, Enterprise- und Edu-Konten erlaubt, steht nicht in der App (PO-Entscheidung); Hennings privates Konto ging trotzdem (#376).
- Die Schlüssel heißen weiter `settings.claude.*`, ebenso Typ- und Dateinamen (`ClaudeAccountSection`) und das Vertragsfeld `addedByClaude`.
- Store-Texte und Review-Notizen nennen seit #378 Claude und ChatGPT (`docs/specs/fast/feat-378-store-texte-chatgpt.md`); die Webseite nennt weiter nur Claude.
- Nichts auf Hennings Geräten geprüft.

## Definition of Done

- [ ] App-Build für den Simulator grün
- [ ] T1–T4 grün, betroffene UI-Tests grün, Durchlauf T5 mit Bildern und Befund
- [ ] Dienst-Tests der Anleitung grün
- [ ] Issue #377 kommentiert, Spec `docs/specs/views/claude-einstellungen.md` im Changelog verwiesen

## Changelog

- 2026-12-13: Initiale Spec (Issue #377, Epic #359 S4), Entwurf A mit allgemeinem Satz vom PO gewählt.
