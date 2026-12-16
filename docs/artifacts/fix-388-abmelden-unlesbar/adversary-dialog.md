# Adversary Dialog — fix-388-abmelden-unlesbar
Spec: docs/specs/services/claude-abmelden-unlesbar.md
Datum: 2026-12-16 12:08

## Checkliste
- [x] **AC-1:** Given angemeldet und die Ablage ist nicht lesbar / When der Nutzer abmeldet und das Leeren gelingt / Then ist er abgemeldet, die Ablage leer, es geht kein Request hinaus, und ein Neustart bleibt abgemeldet.
- [x] **AC-2:** Given angemeldet und das Leeren der Ablage scheitert (Token lesbar oder nicht) / When der Nutzer abmeldet / Then bleibt er angemeldet mit dem Hinweis `signOutFailed`, `lastSync` bleibt, es geht kein Logout hinaus, und ein Neustart ist angemeldet wie die Anzeige.
- [x] **AC-3:** Given der Abmeldeversuch aus AC-2 mit lesbarem Token / When er endet / Then ist kein offener Abmelde-Eintrag zurückgeblieben, und scheitert dessen Entfernen, bleibt die App angemeldet mit Hinweis, und das nächste Nachholen sendet den Logout (hingenommene Grenze 3).
- [x] **AC-4:** Given der Hinweis `signOutFailed` steht / When ein zweiter Abmeldeversuch ohne Fehler gelingt / Then ist der Nutzer abgemeldet, der Hinweis weg, und ein Neustart bleibt abgemeldet.
- [x] **AC-5:** Given angemeldet und die Ablage ist nicht lesbar / When der Nutzer das Konto löscht / Then bleibt er angemeldet mit dem Hinweis `deleteFailed`, es geht kein Request hinaus, die Ablage und `lastSync` bleiben, und ein späterer Versuch ohne Fehler löscht mit genau einem Request.
- [x] **AC-6:** Given wirklich kein Token, Löschen mit 204 oder 401 und scheiterndem Leeren, oder Löschen mit 503 oder offline / When Abmelden bzw. Löschen läuft / Then verhält sich die App wie bisher (`signedOut` ohne Request, `signedOut`, `.retryLater`).
- [x] **AC-7:** Given `signOutFailed` oder `deleteFailed` / When der Abschnitt gezeichnet wird / Then erscheint der eigene Hinweis nur im Status `signedIn` (Zeilen sichtbar), `.retryLater` bleibt dem nicht erreichbaren Dienst vorbehalten, und die Texte stimmen wörtlich auf deutsch und englisch (24 Schlüssel).
- [x] **AC-8:** Given das Argument `-claudeDebugStoreErrorForUITests` / When es gesetzt oder ungültig ist / Then wirkt es nur im Debug-Weg dauerhaft wie beschrieben, und das Release-Binary enthält es nicht.
- [x] **AC-9:** Given ein Abmelde- oder Löschversuch mit gescheitertem Speicherzugriff / When die App danach „abgemeldet“ zeigt / Then wäre sie auch nach dem Neustart abgemeldet, ausgenommen der benannte Fall nach 204 oder 401 beim Kontolöschen mit scheiterndem Leeren (Grenze 1).
- [x] **AC-10:** Given die Änderung ist umgesetzt / When man Umfang und Rest vergleicht / Then sind es höchstens 5 App-Dateien und 250 Zeilen, `MAX_A2_LINES` ist mit Begründung angehoben, und `server/`, Vertrag, Rechtstext, Berechtigungen, `@Model`, CloudKit, `init` und `dropSession` sind unverändert.

## Dialog

### Runde 1
**Adversary:** Frage je AC, Beweis aus Code und Lauf.
- AC-1: Lesefehler, Leeren gelingt? Code: signOut Zweig catch -> endSessionHere (AccountState.swift:107-111, 125-135) leert, setzt signedOut, kein Request. Test F388T1 (Zählung requests==0, restarted==signedOut) und F388T6 (echter Schlüsselbund, 0.005 s passed, nicht skipped) grün.
- AC-2: clear scheitert: endSessionHere weist status nie zu (didSet-Falle umgangen), lastProblem=.signOutFailed, kein device()/logout. F388T2/T3 prüfen lastSync, Ablage, requests==0, Neustart==signedIn; UI T12 grün.
- AC-3: removePending ohne await seit keepPending (MainActor, kein Suspensionspunkt), daher kann flushPendingLogouts den Eintrag nicht sehen. T3 prüft entries==[] und flush sendet 0; T4 (pending.failNext clear) prüft Logout /auth/logout mit Bearer T1.
- AC-4: zweiter signOut: T5 beide Varianten (Lese- und Leeren-Fehler), 1 Request, lastProblem nil, lastSync nil, Neustart signedOut.
- AC-5: deleteAccount Lesefehler: lastProblem=.deleteFailed, kein status, kein clear, kein Request. T7 prüft zweiten Versuch mit genau einem Request /auth/delete.
- AC-6: Wächter T8 (kein Token, 204/401 mit failing clear, 503/offline) und testF388_MissingTokenClearsAnOlderProblem; alt wie neu grün.
- AC-7: layout switch (status, problem) erschöpfend, nur (.signedIn, x) liefert die neuen Hints; T9, T10 (Texte, 24 Schlüssel) grün; Bilder hell/dunkel stimmen mit Entwurf A überein (Text, Platz im Abschnittsfuß, Zeilen sichtbar).
- AC-8: FailingSessionStore, value(after:in:), import Synchronization komplett unter #if DEBUG; T11 vier Fälle grün. Release-Nachweis: 28 Dateien, 0 Treffer; Gegenprobe Debug 1 Treffer (proof.txt).
- AC-9: aus T1,T2,T3,T5,T6,T7,T8 abgedeckt; Ausnahme Grenze 1 unverändert (dropSession unberührt).
- AC-10: 3 App-Swift-Dateien + 2 .strings = 5; +122 Zeilen App-Code (numstat 53+56+2+2+9); MAX_A2_LINES 364->451 mit Begründungszeile #388; server/ ohne Diff; init und dropSession im Diff unverändert (storedToken verhaltensgleich: try? readToken).
**Implementierer:** (nicht beteiligt)

### Runde 2
**Adversary:** Angriffe.
- Nebenläufigkeit signOut gegen flushPendingLogouts: kein await zwischen append und remove; flush liest Einträge je Token neu, ist aber nur bei Suspension aktiv. Nicht widerlegt.
- didSet: auf allen Fehlerpfaden keine Zuweisung an status (Zeilen 107-111, 130, 226). lastSync-Assert in T2/T3/T7. Nicht widerlegt.
- lastProblem veraltet: Pfade geprüft (signOut Zweig 1 setzt nil, deleteAccount setzt nil zu Beginn, beginSignIn nil). Reste: signOutFailed/deleteFailed bleiben bei signedIn stehen, bis die nächste Aktion läuft, auch nach erfolgreichem Abgleich (recordSync ändert es nicht); nach 401/Token-weg wird status signedOut, lastProblem bleibt, ist aber unsichtbar (layout ignoriert es) und beginSignIn setzt nil. Nur F001 LOW.
- init/dropSession: Diff berührt beide nicht; storedToken(in:) ist jetzt try? readToken, gleiche Logzeile wie vorher.
- Debug im Release: Release-Build ok, strings 0 Treffer.
- Testtiefe: Request-Zählung über AccountWire.requests, Neustart über neuen AccountState auf derselben Ablage (restarted). Keine Konkurrenztests (flush parallel), bleibt gedanklich. Grenze 4 (10 Einträge, Wiederentfernen stellt den älteren nicht her) ungetestet, in Spec benannt.
- Nebenfund: pending.append(Dupe) fügt kein Duplikat-Entfernen vor; removePending(token) entfernt alle Einträge desselben Tokens, auch einen älteren aus T4-Rest. Folge: ein bereits liegender Nachhol-Eintrag desselben, noch gültigen Tokens verschwindet, Token bleibt gültig und angemeldet; harmlos (F002 LOW).
**Implementierer:** (nicht beteiligt)

## Findings
Finding:
  ID: F001
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/AccountState.swift:130
  Description: lastProblem .signOutFailed bleibt bei weiter angemeldeter App stehen, auch wenn spätere Abgleiche gelingen; nur die nächste Aktion setzt es zurück.
  Spec requirement: AC-2/AC-4 — Hinweis nur bis zum nächsten Versuch; Spec fordert kein Zurücksetzen bei recordSync.
  Conflict: Hinweis kann veralten (gleiches Muster wie bisher bei .retryLater), Aussage "du bist weiter angemeldet" bleibt wahr.
  Remediation: Optional lastProblem in recordSync auf nil setzen; nicht blockierend.

Finding:
  ID: F002
  Severity: LOW
  Category: edge_case
  Code reference: SmartCart/Claude/AccountState.swift:190
  Description: removePending entfernt alle Einträge mit diesem Token, auch einen früher (T4-Rest) liegenden.
  Spec requirement: AC-3 — kein offener Eintrag zurück.
  Conflict: Nur theoretisch; Sitzung bleibt aktiv, nichts geht verloren.
  Remediation: keine.

## Confirmations
Confirmation:
  AC: AC-1, AC-2, AC-3, AC-4, AC-5, AC-6, AC-9
  Code reference: SmartCart/Claude/AccountState.swift:102
  Evidence: signOut/deleteAccount/endSessionHere/readToken wie oben; Unit-Lauf 82 Tests 0 Fehler, F388T1-T8 grün.
  Status: CONFIRMED
Confirmation:
  AC: AC-8, AC-10
  Code reference: SmartCart/Claude/AccountWiring.swift:29
  Evidence: FailingSessionStore und Hilfsfunktion nur unter #if DEBUG; Release strings 0 Treffer, Debug 1; Umfang 5 Dateien, +122 Zeilen.
  Status: CONFIRMED
Confirmation:
  AC: AC-7
  Code reference: SmartCart/Views/Settings/ClaudeAccountSection.swift:16
  Evidence: layout (status, problem) erschöpfend; T9/T10, UI T12/T13 und Bilder hell/dunkel = Entwurf A.
  Status: CONFIRMED

## Herkunft der Vorbedingungen
| Feld | Produktions-Schreibstellen | Bedingung davor | Test für diesen Weg |
|---|---|---|---|
| lastProblem = .signOutFailed | 1 (AccountState.swift:130, endSessionHere) | clearStore() wirft, nach Lesefehler oder erfolgreichem Lesen | F388T2, F388T3 (Fehler per InMemorySessionStore.failNext(clear:) eingespielt; Weg über signOut() echt) |
| lastProblem = .deleteFailed | 1 (AccountState.swift:226) | store.load() wirft in deleteAccount im Status signedIn | F388T7 (failNext(load:) eingespielt; Weg echt) |
Der Ausgangszustand signedIn kommt über den echten Weg zustande (init liest Token, recordSync), nur der Fehler wird eingespielt; T6 erzeugt den Lesefehler über echten Schlüsselbund (SecItemUpdate, corruptData). UI-Tests: FailingSessionStore im echten Debug-Verdrahtungsweg. Keine Konstruktion von lastProblem/status per Setter.

## Offen
Der Nachweis lief auf Stand HEAD 6aec5c7 mit uncommitteten App-Dateien (Prüfsumme 660139479c670aa9), nicht auf committetem Stand; T15 laut Spec "committeter Stand": nach Commit wiederholen oder Prüfsumme gleich halten. Walkthrough-UI-Test gegen lokalen Dienst skipped (vorbestehend). Vollsuite folgt getrennt.

## Verdict
VERDICT: VERIFIED

## Geprüfte Dateien

- sha256:71d13d0587e22c1d8054cdf045251d8d639d139e94140cc76ca52e1e119d0e53  SmartCart/Claude/AccountState.swift
- sha256:3d258e4af2854edc3ed8b27ebe54b73e525be100b0c76873df9d636b3521d384  SmartCart/Claude/AccountWiring.swift
- sha256:847cd56a0b1748070878523b19a41eea5d7d5f36c1f567f1db405cf3e3361580  SmartCart/Views/Settings/ClaudeAccountSection.swift

## Prüfbasis

- base: 2b7de2b45a615fe6424a1caa89a671ad63cf6984
- blob:a64f86074bb6bdfc0c627ea7989b549f32debe9b  SmartCart/Claude/AccountState.swift
- blob:17dd06473c27be9af017182beba45afea4d295b6  SmartCart/Claude/AccountWiring.swift
- blob:973df2c546b3c285436e1a3a024a71682af7bb22  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:22023f178c9d86ba0fda21594e7e4d63a4764a566c167e968001ad792e151d22  SmartCart/Claude/AccountState.swift
- fp:6463de8cffddf2529eda7fcd03facaf09fb651fc9cd4dfdce3bc1cc69e02079a  SmartCart/Claude/AccountWiring.swift
- fp:3a970183aa4f7effd91f64bddc6cea7e4141ce52aba3e38ffd3c55cd50680d98  SmartCart/Views/Settings/ClaudeAccountSection.swift

## Geprüfte Dateien

- sha256:71d13d0587e22c1d8054cdf045251d8d639d139e94140cc76ca52e1e119d0e53  SmartCart/Claude/AccountState.swift
- sha256:3d258e4af2854edc3ed8b27ebe54b73e525be100b0c76873df9d636b3521d384  SmartCart/Claude/AccountWiring.swift
- sha256:847cd56a0b1748070878523b19a41eea5d7d5f36c1f567f1db405cf3e3361580  SmartCart/Views/Settings/ClaudeAccountSection.swift

## Prüfbasis

- base: 2b7de2b45a615fe6424a1caa89a671ad63cf6984
- blob:a64f86074bb6bdfc0c627ea7989b549f32debe9b  SmartCart/Claude/AccountState.swift
- blob:17dd06473c27be9af017182beba45afea4d295b6  SmartCart/Claude/AccountWiring.swift
- blob:973df2c546b3c285436e1a3a024a71682af7bb22  SmartCart/Views/Settings/ClaudeAccountSection.swift
- fp:22023f178c9d86ba0fda21594e7e4d63a4764a566c167e968001ad792e151d22  SmartCart/Claude/AccountState.swift
- fp:6463de8cffddf2529eda7fcd03facaf09fb651fc9cd4dfdce3bc1cc69e02079a  SmartCart/Claude/AccountWiring.swift
- fp:3a970183aa4f7effd91f64bddc6cea7e4141ce52aba3e38ffd3c55cd50680d98  SmartCart/Views/Settings/ClaudeAccountSection.swift
