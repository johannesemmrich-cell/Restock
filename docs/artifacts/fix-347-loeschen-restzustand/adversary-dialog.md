# Adversary Dialog — fix-347-loeschen-restzustand
Spec: docs/specs/services/claude-kontowechsel-restzustand.md
Datum: 2026-12-10 21:29

## Checkliste
- [x] **AC-1:** Given ein Konto mit von Claude angelegten Artikeln / When der Nutzer „Konto löschen“ bestätigt und der Dienst zusagt / Then merkt sich die App nichts mehr davon, was Claude angelegt hat, und keine Auftragsergebnisse.
- [x] **AC-2:** Given das Löschen scheitert / When der Nutzer weiter angemeldet bleibt / Then ist die Liste unverändert und Claude kann eigene Einträge weiter zurückziehen.
- [x] **AC-3:** Given der Nutzer meldet sich ab / When er sich mit derselben Apple-ID wieder anmeldet / Then kann Claude seine früheren Einträge weiter zurückziehen.
- [x] **AC-4:** Given Artikel, die Claude über Konto A angelegt hat / When sich auf demselben iPhone Konto B anmeldet / Then lehnt die App das Zurückziehen dieser Artikel durch Claude ab und die Artikel bleiben stehen.
- [x] **AC-5:** Given das vorige Konto ist nicht bekannt oder das neue nicht erkennbar / When eine Anmeldung gelingt / Then wird die Liste geleert statt übernommen.
- [x] **AC-6:** Given ein Kontowechsel / When ein schon ausgeführter Auftrag erneut eintrifft / Then wirkt er nicht ein zweites Mal, weil die Ledger den Wechsel überstehen.
- [x] **AC-7:** Given eine gescheiterte Anmeldung / When der Dienst ablehnt oder nicht erreichbar ist / Then bleibt der gemerkte Stand unverändert.
- [x] **AC-8:** Given das gemerkte Konto / When man die lokale Ablage ansieht / Then steht dort nur ein Hash, nie die Apple-Kennung.
- [x] **AC-9:** Given der Vertrag zur Claude-Verbindung / When man „Absender“ liest / Then steht dort, was bei Abmelden, Löschen und Kontowechsel mit der Liste geschieht.

## Dialog

### Runde 1

**Adversary:** Diff, Spec, Testcode und Belege gelesen, Python-Strukturtests selbst ausgeführt (35 und 8 Tests grün). Kein Bruch.
AC-1 bis AC-9 sind im Unit-Test belegt (F347-T1 bis T12), ebenso alle neun Zeilen der Fall-Tabelle und die Reihenfolge Zusage, Übernehmen,
Speichern, `signedIn` (T8). Befunde:
- F-R1-1 (LOW, edge_case): `RestockTests/AccountLiveServiceTests.swift:58` nutzt ohne eigenes Ledger die echte App-Gruppe; der Löschfall leert sie.
- F-R1-2 (LOW, edge_case): `adopt`/`clear` sind nicht atomar gegenüber einem gleichzeitigen `record`.
- F-R1-3 (LOW, Beweislücke): „weder `sub` noch Merkmal im Protokoll“ ist nur durch Durchsicht belegt.
- Forderungen: Protokolle F347-T13 und F347-T14 auf committetem Stand, Gesamtlauf der Unit-Suite, Erklärung des Filters im Durchlauf.

**Implementierer:**
- F-R1-1 behoben: eigene `UserDefaults`-Suite im Live-Test.
- F-R1-2 steht unter „Offene Grenzen“ der Spec, hingenommen.
- F-R1-3 bleibt Review-Beleg: `OrderExecutor.swift` hat keinen Logger, die Logger-Zeilen in `AccountState.swift` nennen beides nicht.
- F347-T13 und F347-T14 auf Commit cecac97 gefahren: `durchlauf-einstellungen/lauf-protokoll.txt`, `durchlauf-neu-anmelden/lauf-protokoll.txt`.
- Der dritte Parameter ist nur ein Filter (Vorgabe alle Fälle); die Fälle a und b betreffen die Darstellung aus #290.

### Runde 2

**Adversary:** Protokolle und Korrektur geprüft, AC-1, AC-3 und AC-4 gezielt angegriffen.
- T13: Abmelden hell und dunkel, vier Schlüssel vorher und nachher mit gleicher Prüfsumme; Löschen hell und dunkel, vorher vier Schlüssel, nachher leer.
- T14: nach Löschen 0 von 4 Schlüsseln; nach 401 noch 4 von 4, nach Anmeldung des zweiten Kontos Liste 0.
- `clear()` steht nur im Erfolgszweig des Löschens, `signOut` und `dropSession` rufen das Ledger nicht auf, `adopt` steht vor `store.save`.
- Keine Lücke gefunden. Restbefunde nur LOW (F-R1-2, F-R1-3). Vorbehalt: Gesamtlauf über `qa_gate.py --run` grün.

**Implementierer:** Die Bilder hat der Prüfer nicht angesehen; die Hauptsitzung hat das Bild nach dem Löschen angesehen. Gesamtlauf: `test-run-output.txt`.

Code reference: SmartCart/Claude/AccountState.swift:68
Code reference: SmartCart/Claude/AccountState.swift:117
Code reference: SmartCart/Claude/AccountWiring.swift:36
Code reference: SmartCart/Claude/OrderExecutor.swift:50

## Herkunft der Vorbedingungen

Kein Sprachprofil konfiguriert (`precondition_origins.default_lang`), deshalb beschrieben statt erzeugt:
- Von den Tests hergestellt: Kennungsliste und Ledger über die echten Schreibwege `record` und `remember`; das Merkmal in T1, T2, T6, T7, T8 direkt gesetzt.
- Echter Weg: in T3, T4, T5, T9, T10, T11 schreibt `completeSignIn` das Merkmal über `OrderLedger.adopt`, die einzige Schreibstelle.
- Nur im Durchlauf: echte App-Gruppe, echter Kontozustand und echter Dienst (T13, T14). Die Apple-Anmeldung ist im Simulator ersetzt.

## Verdict

**VERIFIED**

## Geprüfte Dateien

- sha256:fbd2bdb80e785995150dacb381b8216d5054daed008219ecc2633d8f5142e7b6  SmartCart/Claude/AccountState.swift
- sha256:0d2ea246b7ef2c73d54bc718ae255ca9c01c5a4aa839d6efd3a8d2ad7812f0e0  SmartCart/Claude/AccountWiring.swift
- sha256:ccd478490c0aede2db709cf98cde235f122787e4a82e09d99b2d9820d59cd038  SmartCart/Claude/OrderExecutor.swift

## Prüfbasis

- base: 0a12dc53e8b1957e18a50d0fe7a6691c6866d609
- blob:8caf1d6f0d634dcc554940ad942999960b1f113d  SmartCart/Claude/AccountState.swift
- blob:e643e80ad8bc11b00da5b7811f769d6c2fe63d8a  SmartCart/Claude/AccountWiring.swift
- blob:f86afcf9e05d511759d5a5296409fef600a97c8b  SmartCart/Claude/OrderExecutor.swift
- fp:f9dd35d049903ab7df295fa4a76c917ac5444eeb86856e0d3899deab46a8508e  SmartCart/Claude/AccountState.swift
- fp:2a63785e472df3d847c48a8daf409f23cebc09ff0cac91538adb93da774d7e1c  SmartCart/Claude/AccountWiring.swift
- fp:ca307abc94f79b65d017f686046833d41eb82c3fed656f5970d8d25270fb041c  SmartCart/Claude/OrderExecutor.swift

## Geprüfte Dateien

- sha256:fbd2bdb80e785995150dacb381b8216d5054daed008219ecc2633d8f5142e7b6  SmartCart/Claude/AccountState.swift
- sha256:0d2ea246b7ef2c73d54bc718ae255ca9c01c5a4aa839d6efd3a8d2ad7812f0e0  SmartCart/Claude/AccountWiring.swift
- sha256:ccd478490c0aede2db709cf98cde235f122787e4a82e09d99b2d9820d59cd038  SmartCart/Claude/OrderExecutor.swift

## Prüfbasis

- base: 0a12dc53e8b1957e18a50d0fe7a6691c6866d609
- blob:8caf1d6f0d634dcc554940ad942999960b1f113d  SmartCart/Claude/AccountState.swift
- blob:e643e80ad8bc11b00da5b7811f769d6c2fe63d8a  SmartCart/Claude/AccountWiring.swift
- blob:f86afcf9e05d511759d5a5296409fef600a97c8b  SmartCart/Claude/OrderExecutor.swift
- fp:f9dd35d049903ab7df295fa4a76c917ac5444eeb86856e0d3899deab46a8508e  SmartCart/Claude/AccountState.swift
- fp:2a63785e472df3d847c48a8daf409f23cebc09ff0cac91538adb93da774d7e1c  SmartCart/Claude/AccountWiring.swift
- fp:ca307abc94f79b65d017f686046833d41eb82c3fed656f5970d8d25270fb041c  SmartCart/Claude/OrderExecutor.swift
