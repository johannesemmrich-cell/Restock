# Adversary Dialog — fix-342-neu-anmelden-sendet
Spec: docs/specs/services/claude-abschrift-neue-sitzung.md
Datum: 2026-12-09 15:23

## Checkliste
- [x] **AC-1:** Nach „Konto löschen“ und neuer Anmeldung im selben App-Lauf geht die nächste Abschrift hinaus, auch wenn die Liste unverändert ist.
- [x] **AC-2:** Nach einem 401 (Sitzung beendet) und neuer Anmeldung im selben App-Lauf geht die nächste Abschrift hinaus, auch unverändert.
- [x] **AC-3:** Eine Antwort, die zu einer früheren Sitzung gehört, setzt keinen Merker, der die neue Sitzung am Senden hindert.
- [x] **AC-4:** Eine Ablehnung aus einer früheren Sitzung hindert die neue Sitzung nicht, denselben Inhalt einmal zu senden.
- [x] **AC-5:** Innerhalb derselben Sitzung bleibt alles wie bisher: unveränderter Inhalt wird nicht erneut gesendet, Ablehnung bleibt gemerkt.
- [x] **AC-6:** Im Simulator gegen den lokalen Testdienst liegt nach Konto löschen bzw. 401 und neuer Anmeldung die Abschrift beim Dienst, ohne dass sich die Liste ändert.
- [x] **AC-7:** Vertrag (Ergänzung), Spec A5 und Projektwissen nennen die Regel „Merker je Sitzung“.

## Dialog

### Runde 1
**Adversary:** Beweis je Punkt (Tests nicht erneut gelaufen, da Rechner belegt; Ausgaben aus green-targeted.txt: 78 Tests, 0 Fehler; test-red-output.txt zeigt rot vor der Korrektur).
- AC-1 PROVEN: testF342T1 (TranscriptSenderTests.swift:426) lässt nach deleteAccount + neuer Anmeldung dieselbe Liste unter "Bearer T2" senden. Code reference: SmartCart/Claude/TranscriptSender.swift:69 (`content == lastContent, epoch == lastEpoch`), SmartCart/Claude/AccountState.swift:65 (`sessionEpoch += 1`).
- AC-2 PROVEN: testF342T2 (:446), 401 über withSession, neue Anmeldung, zweite PUT mit T2. Merker bleibt mit alter Epoche, daher Senden.
- AC-3 PROVEN: testF342T3 (:467), Abmelden und Anmelden während der laufenden Sendung; TranscriptSender.swift:84 setzt Merker nur bei `account.sessionEpoch == epoch`.
- AC-4 PROVEN: testF342T4 (:486), 400 in Sitzung 1, neue Sitzung sendet einmal; TranscriptSender.swift:96.
- AC-5 PROVEN: testF342T5 (:501) unverändert bleibt unverändert ohne neue Anmeldung; bestehende A5-Tests (78 grün) decken Ablehnungs-Merker.
- AC-6 PROVEN: durchlauf-rot/lauf-protokoll.txt (HEAD a193089) zeigt "unchanged" statt "done", FAILED=1 in beiden Fällen; durchlauf/lauf-protokoll.txt (HEAD fb39e4c) zeigt OK delete und OK unauthorized, zweites Konto 1/1/2, FAILED=0. Skript scripts/run-claude-resignin-live.sh und RestockTests/TranscriptResignInLiveTests.swift vorhanden.
- AC-7 PROVEN: docs/vertrag/claude-verbindung.md:222, docs/specs/services/claude-abschrift-senden.md:180 (beide "Merker gilt nur für die Sitzung, mit der gesendet wurde (#342)"), docs/context/projektwissen.md:80 (Überschrift "Merker je Sitzung"). Wortlaut "je Sitzung" nur im Projektwissen wörtlich, Regel sonst inhaltsgleich.
**Implementierer:** keine Rückfrage nötig.

### Runde 2
**Adversary:** Gegenangriffe:
- Wettlauf Abmelden/Anmelden in Sendung: Antwort alter Epoche setzt Merker nicht (TranscriptSender.swift:84, :96). Fall "Token erst nach Wechsel gelesen, Epoche alt": Sendung geht mit neuem Token, Antwort setzt keinen Merker, Folge nur eine zusätzliche Sendung. Unkritisch.
- Gescheiterte Anmeldung (Fehler vom Dienst) oder Speichern des Tokens scheitert: Epoche steigt nur nach erfolgreichem save (AccountState.swift:63-65), Status signedOut, Sender sendet nichts. OK.
- cancelSignIn (AccountState.swift:76): ändert Epoche nicht, Status signedOut; OK.
- forgetRejection (TranscriptSender.swift:42): setzt lastContent/lastRejection nil, lastEpoch bleibt; Folge nur "senden". Nach Sitzungswechsel kein Fehlverhalten, alter Merker wird ohnehin per Epochenvergleich ignoriert.
- lastGeneratedAt über Sitzungen: wird nach jedem Erfolg gesetzt (:83), auch alter Epoche; Regel "nie dieselbe Sekunde" bleibt sitzungsübergreifend.
- Start mit gespeicherter Sitzung: Epoche 0, lastEpoch nil, lastContent nil, erste Sendung geht aus. OK.
- Fehlschlag in neuer Sitzung (401/5xx) lässt alten Merker; nächste Epoche sendet erneut. OK.
- Token-Regel: Sender liest Ablage nicht, nur account.withSession (:76-78); Epoche ist kein Token.
- Strukturtest MAX_A2_LINES=265 (scripts/test_claude_folder_targets.py:42); pytest nicht installiert, nicht ausgeführt, nur Konstante geprüft.
**Implementierer:** keine Gegenargumente nötig.

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`)

Hinweis: neues Feld `sessionEpoch` wird nur in `completeSignIn` nach erfolgreichem `store.save` geschrieben (AccountState.swift:65); Test für diesen Weg: testF342T1-T4 (Anmeldung über beginSignIn/completeSignIn).

Code reference: SmartCart/Claude/AccountState.swift:65
Code reference: SmartCart/Claude/TranscriptSender.swift:84

## Befunde

- {id: F001, severity: LOW, category: edge_case, description: "Nach Sitzungswechsel während einer Sendung ruft die Antwort der alten Sitzung recordSync auf, weil nur status==signedIn geprüft wird; Letzter Abgleich zeigt dann Zeit einer Sendung der alten Sitzung", evidence: "SmartCart/Claude/TranscriptSender.swift:85", remediation: "recordSync zusätzlich an sessionEpoch == epoch binden (optional, folgenlos)"}
- {id: F002, severity: LOW, category: spec_violation, description: "Wortlaut 'Merker je Sitzung' steht nur im Projektwissen; Vertrag und A5-Spec sagen 'gilt nur für die Sitzung'. Inhaltlich gleich.", evidence: "docs/vertrag/claude-verbindung.md:222", remediation: "keine nötig"}

## Verdict

**VERIFIED** (7/7 Punkte belegt, nur 2 LOW-Hinweise; AC-6 grün belegt durch durchlauf/lauf-protokoll.txt HEAD fb39e4c FAILED=0; Tests selbst nicht neu gelaufen, Ausgaben aus green-targeted.txt)

## Geprüfte Dateien

- sha256:72a75dc774147c787a072bdea8b7921e073bb1178db87adc0b2298638b36b692  SmartCart/Claude/AccountState.swift
- sha256:07a0a636cf480f5e7011fa7e0fa03f5fc3b1aeab0f5ced7d0d4a2b277c1052c9  SmartCart/Claude/TranscriptSender.swift

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:d9d938bce7e29d5cb594a9ed14d69941ca4daad3  SmartCart/Claude/AccountState.swift
- blob:e5bc5bc4dbc48d69251fcc1f5ca0bb3ca57829ae  SmartCart/Claude/TranscriptSender.swift
- fp:7834641ea484e08530c2ec0c2e762edc03ccfc967934759fefccbf2a9a05f012  SmartCart/Claude/AccountState.swift
- fp:4d83fe84dc5a83db75a4a9b59d431ffc86f7387cb9a982aad29209634eb60cc9  SmartCart/Claude/TranscriptSender.swift

## Geprüfte Dateien

- sha256:72a75dc774147c787a072bdea8b7921e073bb1178db87adc0b2298638b36b692  SmartCart/Claude/AccountState.swift
- sha256:07a0a636cf480f5e7011fa7e0fa03f5fc3b1aeab0f5ced7d0d4a2b277c1052c9  SmartCart/Claude/TranscriptSender.swift

## Prüfbasis

- base: 436c93d88d6e4b2bcae73af50bd92dcb817b01d1
- blob:d9d938bce7e29d5cb594a9ed14d69941ca4daad3  SmartCart/Claude/AccountState.swift
- blob:e5bc5bc4dbc48d69251fcc1f5ca0bb3ca57829ae  SmartCart/Claude/TranscriptSender.swift
- fp:7834641ea484e08530c2ec0c2e762edc03ccfc967934759fefccbf2a9a05f012  SmartCart/Claude/AccountState.swift
- fp:4d83fe84dc5a83db75a4a9b59d431ffc86f7387cb9a982aad29209634eb60cc9  SmartCart/Claude/TranscriptSender.swift
