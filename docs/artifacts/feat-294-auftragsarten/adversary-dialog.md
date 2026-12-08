# Adversary Dialog — feat-294-auftragsarten
Spec: docs/specs/services/claude-auftraege-ausfuehren.md
Datum: 2026-12-08 06:11

## Checkliste
- [x] **AC-1 (`check_off`, `uncheck`, Einkaufsweg):** Given ein offener bzw. abgehakter Artikel mit passendem Stand / When der Auftrag ausgeführt wird / Then läuft er über `markCompleted()` bzw. `markPending()`, der Einkaufsweg wird nicht gelernt (kein `Store.recordCheckOff`, kein `recordUncheck`) und der Auftrag ist `done` mit `itemID` (A7-T1 bis A7-T3).
- [x] **AC-2 (`update_item`, `move_item`, `lastModified`):** Given ein Artikel / When `update_item` oder `move_item` ausgeführt wird / Then ist `lastModified` gesetzt; Given der erwartete Stand weicht ab / Then `stale` und nichts ändert sich (A7-T4 bis A7-T8, A7-T14, A7-T15).
- [x] **AC-3 (`withdraw_item`):** Given ein Auftrag `withdraw_item` / When ausgeführt / Then entfernt er nur offene Artikel, die Claude angelegt hat (`addedByClaude`); jeden anderen Fall lehnt die App ab (A7-T9, A7-T10).
- [x] **AC-4 (Beispiele als Testfälle):** Given je Art ein Beispiel aus `contracts/claude/valid/` / When es ausgeführt wird / Then ist es ein eigener Testfall (A7-T1, A7-T3, A7-T4, A7-T7, A7-T9), dazu ein Durchlauf im Simulator je Art (A7-T40); der erste rote Test ist `order-check_off.json` (A7-T1).
- [x] **AC-5 (vier Lücken):** Given die vier Stellen ohne `lastModified` / When der Schritt fertig ist / Then setzen `QuickAddTargetViews.assign` und `HomeView.correctQuickAddStore` (über `move(to:)`) `lastModified`, `ReceiptScannerView` (`.rateOnly`) und `CommunityPriceService.apply` (`unitOverride`) nur bei tatsächlich geänderter Einheit; je Lücke ein Test (A7-T28 bis A7-T31).
- [x] **AC-6 (Formprüfung):** Given jede der fünf Arten / When Schlüssel oder Werte verletzt sind / Then `rejected/invalid` und nichts ändert sich; `.skip` entfällt, A6-T7c wird `rejected/invalid` (A7-T11, A7-T12, A7-T26).
- [x] **AC-7 (Prüfreihenfolge):** Given mehrere Verletzungen zugleich / When geprüft wird / Then gilt Form (`invalid`), vorhanden und aktiv (`missing`), Stand (`stale`), Zustand (`invalid`) in dieser Reihenfolge; erst danach wird einmal geschrieben (A7-T13, A7-T16).
- [x] **AC-8 (Durchlauf):** Given `server/scripts/dev-up.sh` im Testmodus und der Simulator `Restock-Validate-iMac` / When je Art ein echter `tools/call` (`check_off`, `uncheck`, `update_item`, `move_item`, `withdraw_item`) angelegt und die App geöffnet wird / Then ist die Wirkung sichtbar und beim Dienst `done`, Belegbilder hell und dunkel je Art unter `docs/artifacts/claude-auftraege-ausfuehren/`, und mindestens ein `stale` und ein `rejected` (`withdraw_item` auf einen Artikel des Nutzers) werden herbeigeführt und stimmen (A7-T40).
- [x] **AC-9 (ganze Sekunden):** Given ein Stand auf dem Gerät mit Bruchteil / When verglichen wird / Then entscheidet nur die ganze Sekunde (A7-T15).
- [x] **AC-10 (Ergebnis mit `itemID`):** Given jeder Auftrag auf einen Artikel / When er endet / Then trägt das Ergebnis `orderID` und, wo ein Artikel betroffen ist, `itemID`; es entspricht den Schemata und Beispielen (A7-T11, A7-T17).
- [x] **AC-11 (nichts ändert sich bei Ablehnung):** Given jede Ablehnung / When gemeldet / Then sind Container, Ledger, Kennungsliste, Abgleich und Löschvermerke unverändert (A7-T18).
- [x] **AC-12 (geteilte Läden):** Given ein Artikel in einem geteilten Laden / When er gelöscht oder verschoben wird / Then steht der Löschvermerk vor dem Löschen oder Verschieben, danach folgt der Abgleich beider betroffenen Läden (A7-T19 bis A7-T21, A7-T24).
- [x] **AC-13 (Speichern scheitert):** Given die Speicher-Naht wirft / When ausgeführt wird / Then Rollback samt Rücknahme eines gesetzten Löschvermerks, kein Ergebnis, `stopped(.executionFailed)`, Wiederholung nach 10 Minuten möglich (A7-T22, A7-T35).
- [x] **AC-14 (Wiederholung):** Given derselbe Auftrag ein zweites Mal / When ausgeführt / Then `stale` (`lastModified` weitergerückt) bzw. bei `withdraw_item` `missing`; nichts wird zweimal wirksam (A7-T23).
- [x] **AC-15 (Umfang, Herkunft, Projektdatei):** Given der Diff / When gezählt wird / Then höchstens 250 Zeilen App-Code (Schätzung ~190), Funktionen höchstens 50 Zeilen, Zeile 1 der übernommenen Datei nennt `loose-ends`, `df675ef` und die Anpassung, die neuen Dateien stehen an den vier Stellen der Projektdatei nur im richtigen Ziel (A7-T37, A7-T38).
- [x] **AC-16 (Vertrag und Bestand):** Given der Vertrag, `projektwissen.md` und die Bestandssuite / When A7 fertig ist / Then sind „Ausgeführt wird in dieser Version nur `add_items`“ und die Tabellenzeile „Art, die diese App-Version noch nicht ausführt“ aktualisiert, die Lücken im Befund als geschlossen vermerkt, `projektwissen.md` verweist auf diese Spec, und die Bestandssuite ist grün (A7-T36, A7-T37, A7-T39).

## Dialog

### Runde 1
**Adversary:** Testlauf aus docs/artifacts/feat-294-auftragsarten/test-run-output.txt gelesen: 1101 Tests, 1 übersprungen (AccountLiveServiceTests.testT20, Live-Test mit Umgebungsvariable, schon vorher so), 0 Fehlschläge. Code gelesen: OrderExecutor.swift, OrderExecutor+Items.swift, ShoppingItem+Move.swift, Diff gegen origin/main.

Finding:
  ID: F001
  Severity: MEDIUM
  Category: spec_violation
  Code reference: SmartCart/Claude/OrderExecutor.swift:49
  Description: `execute` liest die Auftrags-`id` mit `UUID(uuidString:)`; Kleinbuchstaben werden akzeptiert und der Auftrag wird ausgeführt (ändert den Artikel), das Ergebnis meldet dann die großgeschriebene `orderID`.
  Spec requirement: AC-6 / Ablauf Schritt 1 — `id` eine UUID in Großbuchstaben, sonst `stopped(.unreadableOrder)`.
  Conflict: Die Großschreibung wird nur für `itemID` und `storeID` (`uuid(_:)`) geprüft, nicht für `id`; der Testfall „klein“ (OrderExecutorItemsTests.swift:532) deckt nur itemID und storeID ab. Die Ergebnis-`orderID` weicht dann vom abgeholten Auftrag ab.
  Remediation: `id` über `Self.uuid(order["id"])` lesen (gilt dann auch für add_items, dort Verhalten von A6 prüfen) und Test mit kleiner `id` ergänzen.

Finding:
  ID: F002
  Severity: MEDIUM
  Category: edge_case
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:65
  Description: `update_item` schreibt `unit` unverändert; die Formprüfung (OrderExecutor.swift, isWellFormed(fields:)) lässt über `isKnownUnit` (lowercased) auch "KG" oder "G" zu. Der Artikel steht dann mit "G" im Bestand, Code wie ItemRow.swift:46 vergleicht exakt `unit == "g"`.
  Spec requirement: AC-2 / update_item — Einheit eine Einheit der Schnell-Eingabe.
  Conflict: Der Wert wird nicht auf die Schreibweise der Schnell-Eingabe normiert; Preis- und Anzeigelogik behandelt "G" anders als "g". Vorlage der Spec nennt das nicht ausdrücklich, daher MEDIUM.
  Remediation: unit vor dem Schreiben `lowercased()` (oder die kanonische Einheit aus QuickAddParser) und Test.

Finding:
  ID: F003
  Severity: MEDIUM
  Category: edge_case
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:68
  Description: Preisneuberechnung nach Einheitwechsel übergibt immer `priceCategory: item.category`. Die Bearbeiten-Ansicht (EditItemView.swift:532) nimmt bei einer eigenen Kategorie (`isCustomCategory`) die automatische Kategorie, weil eine eigene keinen Katalogpreis hat.
  Spec requirement: AC-2 — update_item rechnet wie `EditItemView.applyPriceEdit` in der Bearbeiten-Ansicht.
  Conflict: Bei einem Artikel in eigener Kategorie liefert PriceEstimator.resolve mit unbekannter Kategorie ein anderes (schlechteres) Ergebnis als die App-Bearbeitung.
  Remediation: wie EditItemView `store.isCustomCategory(item.category) ? AssignmentService.category(for: item.name) : item.category`; Test mit eigener Kategorie und Einheitwechsel.

Finding:
  ID: F004
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/OrderExecutor.swift:49
  Description: `order["version"] as? Int == 1` ist auch für JSON `true` wahr (NSNumber-Brücke, im Swift-Skript bestätigt); das Schema (const 1) lehnt `true` ab. Gilt gleich für add_items aus A6.
  Spec requirement: AC-6 — Formprüfung gegen das Schema.
  Conflict: Ein Auftrag mit "version": true würde ausgeführt.
  Remediation: Bool-Prüfung wie `isBool` auch für version.

Finding:
  ID: F005
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:13
  Description: "aktiv" wird nur für den Ziel-Laden bei move_item geprüft, nicht für den Laden des Artikels selbst; ein Artikel in einem deaktivierten Laden lässt sich abhaken, ändern, löschen.
  Spec requirement: AC-7 — Spec Schritt 2 verlangt nur Artikel vorhanden und Ziel-Laden aktiv; Vertrag Zeile 393 „oder der Laden ist deaktiviert“ ist mehrdeutig.
  Conflict: Code folgt dem Wortlaut der Spec; die Abschrift enthält keine Artikel deaktivierter Läden, Claude müsste die Kennung also kennen. Kein Bruch, aber Auslegung nötig.
  Remediation: PO/Tech Lead klären; falls gewollt: `item.store?.isActive == false` → missing.

Bestätigt (je mit Code-Stelle): ganze Sekunden über ISO8601Format auf beiden Seiten (Items.swift:15; Skript: 1700000000.9 wird zu ...20Z, abgeschnitten, keine Rundung); Reihenfolge Form (OrderExecutor.swift, isWellFormed) → missing (Items.swift:14) → stale (:15) → invalid (:17) vor jedem Schreiben (:18 ff.); Löschvermerk vor Schreiben nur bei move/withdraw im geteilten Laden (:18-19); Rollback samt Rücknahme (:27-31); push beider Läden bei move (:32); withdraw nur offen und im Ledger (:44); update ohne Änderung invalid (:45, Prüfung ohne Schreiben, :53-58); assignedTo-Regel in ShoppingItem+Move.swift:13; Lücken 3/4 nur bei echter Änderung (ReceiptScannerView.swift `if item.unit != "g"`, CommunityPriceService.swift `unitOverride != item.unit`); Lücken 1/2 über move(to:) (QuickAddTargetViews, HomeView; `move(to:)` setzt zusätzlich lastModified und assignedTo, was für Schnell-Eingabe-Läden ohne shareID ein No-op bleibt); Funktion `change` 26 Zeilen; pbxproj: neue Dateien an je vier Stellen (App-Ziel, Tests im Testziel), 8 Zeilen im Diff; Herkunftszeile 1 von OrderExecutor+Items.swift nennt loose-ends, df675ef und Anpassung.

**Implementierer:** (nicht beteiligt, Kontextisolation)

### Runde 2
**Adversary:** Gegenprobe der Bestätigungen gegen Angriffe. Zusatzschlüssel: `Set(order.keys) == keys` lehnt jeden Zusatzschlüssel und fehlende Pflichtschlüssel ab (OrderExecutor.swift isWellFormed). quantity: Bool durch isBool ausgeschlossen, String scheitert an `as? Double`, 0 und über 9999 invalid; Zahl über Double-Bereich kann JSONSerialization gar nicht lesen (NaN-Fehler, Auftrag dann `unreadableOrder`). Zeitstempel mit Offset oder Bruchteil: Rundlauf-Vergleich ISO8601 lehnt ab. note-Länge zählt Swift-Zeichen (Graphem), Schema zählt Codepunkte: bei Emoji-Folgen zulässig strenger oder lockerer, praktisch ohne Wirkung. Wiederholung: nach check_off ist lastModified weitergerückt, stale (Items.swift:15); withdraw: Artikel weg, missing (:14). Speichern scheitert: `context.rollback()` setzt alle ungespeicherten Änderungen (auch `context.delete`) zurück; Löschvermerk wird zurückgenommen, Ergebnis `nil` ergibt `.stopped(.executionFailed)` (OrderExecutor.swift:56). Keine weitere Bruchstelle gefunden. AC-8: ausstehend (docs/artifacts/claude-auftraege-ausfuehren/ existiert noch nicht), nicht als BROKEN gewertet.
**Implementierer:** (nicht beteiligt)

## Bestätigungen

Confirmation:
  AC: AC-1
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:21
  Evidence: markCompleted/markPending ohne recordCheckOff
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: SmartCart/Claude/ShoppingItem+Move.swift:14
  Evidence: move(to:) setzt lastModified
  Status: CONFIRMED

Confirmation:
  AC: AC-10
  Code reference: SmartCart/Claude/OrderExecutor.swift:56
  Evidence: Ergebnis mit orderID und itemID
  Status: CONFIRMED

Confirmation:
  AC: AC-14
  Code reference: SmartCart/Claude/OrderPuller.swift:60
  Evidence: async execute, Ergebnis wird gemeldet, stopped beendet Durchgang
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Services/CommunityPriceService.swift:290
  Evidence: lastModified nur bei geänderter Einheit
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Services/QuickAddParser.swift:26
  Evidence: isKnownUnit
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: SmartCart/Services/SharedStoreService.swift:329
  Evidence: discardLocalDeletion
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Views/Home/HomeView.swift:1571
  Evidence: correctQuickAddStore über move(to:)
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Views/Home/QuickAddTargetViews.swift:356
  Evidence: assign über move(to:)
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: SmartCart/Views/Prices/ReceiptScannerView.swift:276
  Evidence: rateOnly lastModified nur bei Einheitänderung
  Status: CONFIRMED

## Herkunft der Vorbedingungen

Kein Sprachprofil konfiguriert (`precondition_origins.default_lang`); keine Tabelle angehängt. Bedingung davor / Test für diesen Weg für die schreibenden Stellen: `lastModified` in `ShoppingItem.move(to:)`, `update`, `CommunityPriceService.apply`, `.rateOnly` — alle nur bei tatsächlicher Änderung beziehungsweise Auftrag; Tests A7-T28 bis A7-T31 laut Spec vorhanden (Testlauf grün).

## Verdict
VERDICT: BROKEN
F001 (MEDIUM, spec_violation): Auftrags-`id` in Kleinbuchstaben wird akzeptiert, Spec verlangt unreadableOrder.
F002 (MEDIUM): unit nicht normiert ("G"/"KG" im Bestand).
F003 (MEDIUM): priceCategory bei eigener Kategorie weicht von EditItemView ab.
F004 (LOW): version true akzeptiert.
F005 (LOW, auslegungsbedürftig): Laden des Artikels selbst nicht auf aktiv geprüft.
AC-1 bis AC-5, AC-7, AC-9 bis AC-16 bestätigt; AC-6 wegen F001 (und F004) verletzt; AC-8 ausstehend.
Tests: 1101 ausgeführt, 1 übersprungen (Live-Test, vorher schon), 0 Fehlschläge.

## Geprüfte Dateien

- sha256:6c2b618f7f3320153125ad16f89262490e2a36bcaecd26a51c071c7653ba4ccb  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:77c1e4af5cfadc35600c9cf389879b60b1bc441075aaf46ce29fe230533cf4bc  SmartCart/Claude/OrderExecutor.swift

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:853f9136fe1b1dad6297c29d32d83dbe2114c374  SmartCart/Claude/OrderExecutor+Items.swift
- blob:a76b84e148a85a57f10ee92e0f26bdac4e799823  SmartCart/Claude/OrderExecutor.swift
- fp:e1e598e973ea76837c53580f510e6e38195ab8fb3d0a7028922d711bb30d3256  SmartCart/Claude/OrderExecutor+Items.swift
- fp:314c445f23992a12ba8fe24179aebb094b82e1901cf9b368ad616d4a21f40769  SmartCart/Claude/OrderExecutor.swift

## Geprüfte Dateien

- sha256:6c2b618f7f3320153125ad16f89262490e2a36bcaecd26a51c071c7653ba4ccb  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:77c1e4af5cfadc35600c9cf389879b60b1bc441075aaf46ce29fe230533cf4bc  SmartCart/Claude/OrderExecutor.swift
- sha256:6a9ee595ea56e78fe77ad677650bd1253e53155f0908fc68d8a97ec8b5ae667d  SmartCart/Claude/OrderPuller.swift
- sha256:27b71a1929870b0d0b92dd256099c5eb13aa965125f0534c71ebed2a7b40a5ee  SmartCart/Claude/ShoppingItem+Move.swift
- sha256:94af2c67c33f1a1a0288df9e829d8643e516b4374354cf828c65dc9879243c8c  SmartCart/Services/CommunityPriceService.swift
- sha256:41234725dbced0221d1c7b2269c904ba2d4691d4c4a67df956a60b76e9560671  SmartCart/Services/QuickAddParser.swift
- sha256:6a35220560a079f9b1254b20b92ea221c77c1e14319fb8ad96fbf2ba5a0fa804  SmartCart/Services/SharedStoreService.swift
- sha256:92ebc5b15e8676ef1f5545efa41f6208fda0d8778291af1a57d8446f8aa93ae1  SmartCart/Views/Home/HomeView.swift
- sha256:1eb0be72c819e4a0f6c1486e1a13cd15e860885f1451cb76b950c53ccf104660  SmartCart/Views/Home/QuickAddTargetViews.swift
- sha256:08981b2634eefd04d2c09716011f0c1067e33f982b5c9a2f96f767fa34f64e68  SmartCart/Views/Prices/ReceiptScannerView.swift

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:853f9136fe1b1dad6297c29d32d83dbe2114c374  SmartCart/Claude/OrderExecutor+Items.swift
- blob:a76b84e148a85a57f10ee92e0f26bdac4e799823  SmartCart/Claude/OrderExecutor.swift
- blob:933077c20a564e36813677ebade0ed816d8496fd  SmartCart/Claude/OrderPuller.swift
- blob:d0adc418c4dc299f8a74aace4b25e4703c92e013  SmartCart/Claude/ShoppingItem+Move.swift
- blob:d0bdc83b11830f804b4a108295d25f8e7bfb2fd7  SmartCart/Services/CommunityPriceService.swift
- blob:584680e2a883a6d4c1e7e827c6a14f2a42017c9c  SmartCart/Services/QuickAddParser.swift
- blob:12169368c732d6670356121f906714d3aa272e23  SmartCart/Services/SharedStoreService.swift
- blob:322e3d5166c0d94f3718313ce498aef72438c17d  SmartCart/Views/Home/HomeView.swift
- blob:bdd2277401d62e54f417bd96927fc874d896a057  SmartCart/Views/Home/QuickAddTargetViews.swift
- blob:8d25ab3a047efdeea41247ebc8891babb2439141  SmartCart/Views/Prices/ReceiptScannerView.swift
- fp:e1e598e973ea76837c53580f510e6e38195ab8fb3d0a7028922d711bb30d3256  SmartCart/Claude/OrderExecutor+Items.swift
- fp:314c445f23992a12ba8fe24179aebb094b82e1901cf9b368ad616d4a21f40769  SmartCart/Claude/OrderExecutor.swift
- fp:966368db545780cdff2a3c99b34e704a21cda5fee9a9822bb4968ea8c25a2bfd  SmartCart/Claude/OrderPuller.swift
- fp:06ea3d8f10b3fa5f1f34ed95e0927dff5efc08aca657e99105289f8835265a64  SmartCart/Claude/ShoppingItem+Move.swift
- fp:ee9d5e091b8fe1152e2ee278c7ba1acff442e05034b52c403fd72fc25d3f62b2  SmartCart/Services/CommunityPriceService.swift
- fp:3e8010e8ac8b54a1b8795830dc1f52d1e573c2e858d0f2a56451e4b92e5392a5  SmartCart/Services/QuickAddParser.swift
- fp:c8e20f6ac25d6a7dbb7569c6fe3d156cbce5447b3b2e60347e6ff2c2ec8bd33a  SmartCart/Services/SharedStoreService.swift
- fp:089f4af71ca6093afa503fc7a2993d0701defb1b8690543e71e6b1e3ede05cab  SmartCart/Views/Home/HomeView.swift
- fp:908f5fb6c6356a5086a655082decf05d88fd3d3d0e6fd03a34775cbe003de50a  SmartCart/Views/Home/QuickAddTargetViews.swift
- fp:1222fb154579a48ed7fefd02b4bb27b4e276ae290d007d33bde0c291c57bca51  SmartCart/Views/Prices/ReceiptScannerView.swift

# Iteration 2

### Runde 1 (Iteration 2)
**Adversary:** Testlauf test-run-output.txt gelesen: 1106 Tests, 1 übersprungen (Live-Test AccountLiveServiceTests.testT20, wie in Iteration 1), 0 Fehlschläge. Fixes F001-F005 an der Code-Stelle und im Test geprüft.
- F001: OrderExecutor.uuid verlangt `id.uuidString == text` (Großbuchstaben); execute liest `id` damit, auch für add_items. Test testA7F001 sendet alle sechs Arten mit kleingeschriebener id und erwartet unreadableOrder ohne Änderung: scheitert ohne Fix. Regression add_items: server/src/write-tools.ts:17 `newId` = randomUUID().toUpperCase(), orders.ts:110 und write-tools.ts:48 setzen orderID in Großbuchstaben; der Dienst liefert nur große ids, der echte MCP-Durchlauf (add_items done) bestätigt es.
- F002: update liest `unit` mit lowercased() und vergleicht mit item.unit; isKnownUnit ist schreibungsunabhängig. Test testA7F002: "G" wird "g", "KG" wird "kg", "Kg" bei "kg" ist invalid; scheitert ohne Fix. Randfall: Altbestand "Kg" gilt bei Auftrag "kg" als Änderung und wird normiert, akzeptabel.
- F003: Kategorie für applyPriceEdit ist die automatische, wenn `store.isCustomCategory`; der Test wählt per Vorbedingung einen Namen mit verschiedenen Preisen je Kategorie: trifft den Fehlerfall.
- F004: version wird mit `as? Int == 1 && !isBool` geprüft; Test deckt alle Arten inkl. add_items (kein Artikel angelegt); ohne Fix ginge true als Int 1 durch.
- F005: `item.store?.isActive != false` im guard, also missing; Artikel ohne Laden bleibt zulässig (Test mit losem Artikel). Test A7T12b angepasst (Einheit "Dose"), keine Abschwächung.

### Runde 2 (Iteration 2)
**Adversary:** Regressionen und Belege. App-Code laut Diffstatistik 196 Zeilen (Grenze 250), längste geänderte Funktion update unter 30 Zeilen. Durchlaufbeleg: je Art outcome done, Gegenproben stale/invalid/missing mit passender reason, itemID in jedem Ergebnis, orderID groß, keine 43-Zeichen-Tokenfolge (Suche leer, nur Platzhalter MCP_TOKEN), 32 Bilder vorhanden, UI-Tests Schnell-Eingabe 3 ohne Fehlschlag. Die Fixes betreffen nur Ränder; die belegten Wege laufen unverändert durch, der Nachweis genügt, die Randfälle decken die Unit-Tests.
**Implementierer:** (nicht beteiligt)

## Bestätigungen (Iteration 2)

Confirmation:
  AC: AC-1 bis AC-5, AC-7, AC-9, AC-10
  Code reference: SmartCart/Claude/OrderExecutor+Items.swift:14
  Evidence: Reihenfolge missing, stale, invalid, genau ein Schreiben, Rollback mit Rücknahme des Löschvermerks; Tests grün (1106, 0 Fehlschläge)
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: SmartCart/Claude/OrderExecutor.swift:48
  Evidence: id, itemID, storeID nur in Großbuchstaben, version nicht Bool, Formprüfung der fünf Arten und fields; F001 und F004 behoben
  Status: CONFIRMED

Confirmation:
  AC: AC-8
  Code reference: SmartCart/Claude/OrderPuller.swift:1
  Evidence: durchlauf-simulator.txt und durchlauf-dienst-mcp.txt stimmig
  Status: CONFIRMED

Confirmation:
  AC: AC-11, AC-12
  Code reference: SmartCart/Claude/ShoppingItem+Move.swift:1
  Evidence: move setzt Laden und lastModified
  Status: CONFIRMED

Confirmation:
  AC: AC-13
  Code reference: SmartCart/Services/QuickAddParser.swift:26
  Evidence: isKnownUnit ohne Rücksicht auf Schreibung
  Status: CONFIRMED

Confirmation:
  AC: AC-14
  Code reference: SmartCart/Services/SharedStoreService.swift:1
  Evidence: Löschvermerk setzen und zurücknehmen
  Status: CONFIRMED

Confirmation:
  AC: AC-15
  Code reference: SmartCart/Services/CommunityPriceService.swift:1
  Evidence: Preisanpassung wie Bearbeiten-Ansicht
  Status: CONFIRMED

Confirmation:
  AC: AC-16
  Code reference: SmartCart/Views/Home/HomeView.swift:1
  Evidence: Anpassung ohne Verhaltensänderung, UI-Tests Schnell-Eingabe grün
  Status: CONFIRMED

Confirmation:
  AC: AC-16
  Code reference: SmartCart/Views/Home/QuickAddTargetViews.swift:1
  Evidence: wie oben
  Status: CONFIRMED

Confirmation:
  AC: AC-12
  Code reference: SmartCart/Views/Prices/ReceiptScannerView.swift:1
  Evidence: Aufruf mit angepasster Signatur
  Status: CONFIRMED

## Herkunft der Vorbedingungen (Iteration 2)

Kein Sprachprofil konfiguriert (`precondition_origins.default_lang`); keine Tabelle angehängt. `lastModified` schreibt in Produktion nur update (bei echter Änderung) und move; Tests A7T6, A7T28 bis A7T31 und testA7F002 lösen genau diesen Weg aus.

## Verdict
VERDICT: VERIFIED
F001-F005 behoben, jeder Test trifft den Fehlerfall. Keine neuen Findings. AC-1 bis AC-16 bestätigt (AC-8 durch Durchlaufbeleg).
Tests: 1106 ausgeführt, 1 übersprungen (Live-Test, vorher schon), 0 Fehlschläge.

## Geprüfte Dateien

- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:3ad7ca926e45f6ecf88e2824f88d02b4f90f12d25f45d106ea761757581a48b5  SmartCart/Claude/OrderExecutor.swift
- sha256:6a9ee595ea56e78fe77ad677650bd1253e53155f0908fc68d8a97ec8b5ae667d  SmartCart/Claude/OrderPuller.swift
- sha256:27b71a1929870b0d0b92dd256099c5eb13aa965125f0534c71ebed2a7b40a5ee  SmartCart/Claude/ShoppingItem+Move.swift
- sha256:94af2c67c33f1a1a0288df9e829d8643e516b4374354cf828c65dc9879243c8c  SmartCart/Services/CommunityPriceService.swift
- sha256:41234725dbced0221d1c7b2269c904ba2d4691d4c4a67df956a60b76e9560671  SmartCart/Services/QuickAddParser.swift
- sha256:6a35220560a079f9b1254b20b92ea221c77c1e14319fb8ad96fbf2ba5a0fa804  SmartCart/Services/SharedStoreService.swift
- sha256:92ebc5b15e8676ef1f5545efa41f6208fda0d8778291af1a57d8446f8aa93ae1  SmartCart/Views/Home/HomeView.swift
- sha256:1eb0be72c819e4a0f6c1486e1a13cd15e860885f1451cb76b950c53ccf104660  SmartCart/Views/Home/QuickAddTargetViews.swift
- sha256:08981b2634eefd04d2c09716011f0c1067e33f982b5c9a2f96f767fa34f64e68  SmartCart/Views/Prices/ReceiptScannerView.swift

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:66f243dd82334688e10523fc322c95e718a45530  SmartCart/Claude/OrderExecutor.swift
- blob:933077c20a564e36813677ebade0ed816d8496fd  SmartCart/Claude/OrderPuller.swift
- blob:d0adc418c4dc299f8a74aace4b25e4703c92e013  SmartCart/Claude/ShoppingItem+Move.swift
- blob:d0bdc83b11830f804b4a108295d25f8e7bfb2fd7  SmartCart/Services/CommunityPriceService.swift
- blob:584680e2a883a6d4c1e7e827c6a14f2a42017c9c  SmartCart/Services/QuickAddParser.swift
- blob:12169368c732d6670356121f906714d3aa272e23  SmartCart/Services/SharedStoreService.swift
- blob:322e3d5166c0d94f3718313ce498aef72438c17d  SmartCart/Views/Home/HomeView.swift
- blob:bdd2277401d62e54f417bd96927fc874d896a057  SmartCart/Views/Home/QuickAddTargetViews.swift
- blob:8d25ab3a047efdeea41247ebc8891babb2439141  SmartCart/Views/Prices/ReceiptScannerView.swift
- fp:c9488f325fdaf21b61fadf809f8b10e5eb6cd9964e63af13ce5b1cffa9c5cc4b  SmartCart/Claude/OrderExecutor+Items.swift
- fp:223f0b188099de0b1c0662609e954ca70780aa76a54d5c1c996c54e0f26cf72b  SmartCart/Claude/OrderExecutor.swift
- fp:966368db545780cdff2a3c99b34e704a21cda5fee9a9822bb4968ea8c25a2bfd  SmartCart/Claude/OrderPuller.swift
- fp:06ea3d8f10b3fa5f1f34ed95e0927dff5efc08aca657e99105289f8835265a64  SmartCart/Claude/ShoppingItem+Move.swift
- fp:ee9d5e091b8fe1152e2ee278c7ba1acff442e05034b52c403fd72fc25d3f62b2  SmartCart/Services/CommunityPriceService.swift
- fp:3e8010e8ac8b54a1b8795830dc1f52d1e573c2e858d0f2a56451e4b92e5392a5  SmartCart/Services/QuickAddParser.swift
- fp:c8e20f6ac25d6a7dbb7569c6fe3d156cbce5447b3b2e60347e6ff2c2ec8bd33a  SmartCart/Services/SharedStoreService.swift
- fp:089f4af71ca6093afa503fc7a2993d0701defb1b8690543e71e6b1e3ede05cab  SmartCart/Views/Home/HomeView.swift
- fp:908f5fb6c6356a5086a655082decf05d88fd3d3d0e6fd03a34775cbe003de50a  SmartCart/Views/Home/QuickAddTargetViews.swift
- fp:1222fb154579a48ed7fefd02b4bb27b4e276ae290d007d33bde0c291c57bca51  SmartCart/Views/Prices/ReceiptScannerView.swift

## Geprüfte Dateien

- sha256:a0b9dc327e84454e26fadda5648282d6df5b29b64709e3cd4af9319677fcce35  SmartCart/Claude/OrderExecutor+Items.swift
- sha256:3ad7ca926e45f6ecf88e2824f88d02b4f90f12d25f45d106ea761757581a48b5  SmartCart/Claude/OrderExecutor.swift
- sha256:6a9ee595ea56e78fe77ad677650bd1253e53155f0908fc68d8a97ec8b5ae667d  SmartCart/Claude/OrderPuller.swift
- sha256:27b71a1929870b0d0b92dd256099c5eb13aa965125f0534c71ebed2a7b40a5ee  SmartCart/Claude/ShoppingItem+Move.swift
- sha256:94af2c67c33f1a1a0288df9e829d8643e516b4374354cf828c65dc9879243c8c  SmartCart/Services/CommunityPriceService.swift
- sha256:41234725dbced0221d1c7b2269c904ba2d4691d4c4a67df956a60b76e9560671  SmartCart/Services/QuickAddParser.swift
- sha256:6a35220560a079f9b1254b20b92ea221c77c1e14319fb8ad96fbf2ba5a0fa804  SmartCart/Services/SharedStoreService.swift
- sha256:92ebc5b15e8676ef1f5545efa41f6208fda0d8778291af1a57d8446f8aa93ae1  SmartCart/Views/Home/HomeView.swift
- sha256:1eb0be72c819e4a0f6c1486e1a13cd15e860885f1451cb76b950c53ccf104660  SmartCart/Views/Home/QuickAddTargetViews.swift
- sha256:08981b2634eefd04d2c09716011f0c1067e33f982b5c9a2f96f767fa34f64e68  SmartCart/Views/Prices/ReceiptScannerView.swift

## Prüfbasis

- base: a9d270a8d3d0eda895fe7f10500d5a614df6f364
- blob:36397c1742a6670ca6a33de5f6d81ef6ef76c629  SmartCart/Claude/OrderExecutor+Items.swift
- blob:66f243dd82334688e10523fc322c95e718a45530  SmartCart/Claude/OrderExecutor.swift
- blob:933077c20a564e36813677ebade0ed816d8496fd  SmartCart/Claude/OrderPuller.swift
- blob:d0adc418c4dc299f8a74aace4b25e4703c92e013  SmartCart/Claude/ShoppingItem+Move.swift
- blob:d0bdc83b11830f804b4a108295d25f8e7bfb2fd7  SmartCart/Services/CommunityPriceService.swift
- blob:584680e2a883a6d4c1e7e827c6a14f2a42017c9c  SmartCart/Services/QuickAddParser.swift
- blob:12169368c732d6670356121f906714d3aa272e23  SmartCart/Services/SharedStoreService.swift
- blob:322e3d5166c0d94f3718313ce498aef72438c17d  SmartCart/Views/Home/HomeView.swift
- blob:bdd2277401d62e54f417bd96927fc874d896a057  SmartCart/Views/Home/QuickAddTargetViews.swift
- blob:8d25ab3a047efdeea41247ebc8891babb2439141  SmartCart/Views/Prices/ReceiptScannerView.swift
- fp:c9488f325fdaf21b61fadf809f8b10e5eb6cd9964e63af13ce5b1cffa9c5cc4b  SmartCart/Claude/OrderExecutor+Items.swift
- fp:223f0b188099de0b1c0662609e954ca70780aa76a54d5c1c996c54e0f26cf72b  SmartCart/Claude/OrderExecutor.swift
- fp:966368db545780cdff2a3c99b34e704a21cda5fee9a9822bb4968ea8c25a2bfd  SmartCart/Claude/OrderPuller.swift
- fp:06ea3d8f10b3fa5f1f34ed95e0927dff5efc08aca657e99105289f8835265a64  SmartCart/Claude/ShoppingItem+Move.swift
- fp:ee9d5e091b8fe1152e2ee278c7ba1acff442e05034b52c403fd72fc25d3f62b2  SmartCart/Services/CommunityPriceService.swift
- fp:3e8010e8ac8b54a1b8795830dc1f52d1e573c2e858d0f2a56451e4b92e5392a5  SmartCart/Services/QuickAddParser.swift
- fp:c8e20f6ac25d6a7dbb7569c6fe3d156cbce5447b3b2e60347e6ff2c2ec8bd33a  SmartCart/Services/SharedStoreService.swift
- fp:089f4af71ca6093afa503fc7a2993d0701defb1b8690543e71e6b1e3ede05cab  SmartCart/Views/Home/HomeView.swift
- fp:908f5fb6c6356a5086a655082decf05d88fd3d3d0e6fd03a34775cbe003de50a  SmartCart/Views/Home/QuickAddTargetViews.swift
- fp:1222fb154579a48ed7fefd02b4bb27b4e276ae290d007d33bde0c291c57bca51  SmartCart/Views/Prices/ReceiptScannerView.swift
