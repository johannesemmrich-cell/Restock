# Kontext: #353 Gerätetoken beim Abmelden auch offline löschen

Workflow `fix-353-abmelden-offline`, Epic #279, Befund F001 aus der Gegenprüfung von #298.

## Problem

`LegalView.privacyPolicy` (Zeile ~224) sagt ohne Einschränkung: „Abmelden“ beendet die Sitzung auf diesem Gerät und
löscht das Gerätetoken dieses Geräts. `AccountState.signOut()` (`SmartCart/Claude/AccountState.swift:92`) leert die
Ablage, setzt `.signedOut` und schickt danach genau einmal `POST /auth/logout` mit `X-Device: try? device()`. Scheitert
der Request (offline, 5xx, 429, Abbruch), wird nur protokolliert; das Sitzungstoken ist dann vergessen und kann nie
mehr nachgeschickt werden. Folge: Gerätezeile (APNs-Token) und Sitzung bleiben beim Dienst, bis Kontolöschung,
Apple-Ungültigkeit, Verdrängung (>10 Geräte) oder 90 Tage Sitzungsablauf.

Zweiter, kleinerer Fall: Installationskennung nicht lesbar → Logout ohne `X-Device`, der Dienst beendet die Sitzung,
löscht aber die Gerätezeile nicht.

## Betroffene Stellen

- `SmartCart/Claude/AccountState.swift` — `signOut()`, `completeSignIn()`; Initialisierer mit `device`-Closure (#295).
- `SmartCart/Claude/ServiceClient.swift:69` — `logout(sessionToken:device:)`, Erfolg nur 204.
- `SmartCart/Claude/KeychainSessionStore.swift` — Schlüsselbund-Speicher mit wählbarem `service`; dasselbe Muster nutzt
  `DeviceIdentity` (`OrderPuller.swift:6`, Dienst `…claude.device`). Ein dritter Eintrag (z. B. `…claude.pendingLogout`)
  ist ohne neues Muster möglich.
- `SmartCart/Claude/AccountWiring.swift` — baut `AccountState` (Schlüsselbund bzw. Debug-Weg im Speicher).
- `SmartCart/SmartCartApp.swift:1035` — `.onChange(of: scenePhase, initial: true)`: Haken für „beim Start und bei
  Rückkehr in die App nachholen“.
- `SmartCart/Claude/PushWakeUp.swift:68` — Gerät registriert sich bei jedem Übergang nach `.signedIn` neu.

## Dienstseite (unverändert nötig?)

`server/src/auth.ts:98` `logout`: mit gültiger Sitzung und UUID in `X-Device` wird die Gerätezeile **des Kontos dieser
Sitzung** gelöscht, dann die Sitzung; immer 204, auch für unbekannte Sitzungen (sagt nie, ob das Token gültig war). Ein
Nachholen ist damit idempotent: eine schon beendete oder gelöschte Sitzung ergibt 204 ohne Wirkung. Keine
Dienständerung nötig.

## Risiken

1. **Nachholen nach neuer Anmeldung mit demselben Konto:** Die alte Sitzung ist beim Dienst noch gültig; ein spätes
   Logout mit `X-Device` würde die Gerätezeile löschen, die das Gerät nach der neuen Anmeldung registriert hat
   (gleiches Konto, gleiche Kennung) → Weckruf still tot. Abhilfe: offenes Abmelden vor dem Übergang nach `.signedIn`
   abarbeiten (Registrierung folgt erst diesem Übergang) und es nach einer neuen Anmeldung nie mehr mit `X-Device`
   schicken.
2. **Geheimnis-Ablage:** Das offene Sitzungstoken ist ein Geheimnis → nur Schlüsselbund, nie `UserDefaults`, nie im Log.
3. **Unendliche Wiederholung:** 4xx außer Netz/5xx/429 soll das Offene beenden (sonst ewiges Nachholen). Da der Dienst
   für jede Sitzung 204 antwortet, sind 401 (fehlendes Bearer) und 4xx praktisch nur Programmfehler.
4. Bestehende Tests (`AccountStateTests` T10, A8T25/26, `ClaudeAccountSectionTests`, `TranscriptSenderTests`,
   `PushWakeUpTests`) erwarten genau einen Logout-Request beim Abmelden; die Nachholung darf das nicht ändern.

## Ähnliche Lösungen

- Loose Ends (Vorlage, `henemm/loose-ends`) hat dieselbe Lücke (Code stammt von dort).
- `TranscriptTrigger`/`TranscriptSender`: Senden beim Start und bei Rückkehr in die App — gleicher Takt passt hier.

## Abnahme laut Issue

Abmelden offline → nach Rückkehr des Netzes ist das Gerätetoken beim Dienst gelöscht (Test gegen
`server/scripts/dev-up.sh`).

## Analysis

Stand 2026-12-14, aus Fehleraufnahme (bug-intake) und strategischer Bewertung (Plan/Sonnet), gegengelesen.

### Root Cause

1. `SmartCart/Claude/AccountState.swift:98-105`: Ablage wird vor dem Request geleert, der Request läuft genau einmal,
   jeder Fehler wird nur protokolliert; das Token wird nirgends für ein Nachholen gehalten.
2. `AccountState.swift:102`: `try? device()` — Kennung nicht lesbar → Request ohne `X-Device`
   (`ServiceClient.swift:121`), der Dienst überspringt `dropDevice` (`server/src/auth.ts:103`).

Korrektur der Notizen oben: Die Gerätezeile bleibt nicht „bis 90 Tage“, sondern unbegrenzt. `SESSION_IDLE_DAYS = 90`
betrifft nur die Sitzung; `device_tokens` hat keinen Zeit-Aufräumjob (Löschen nur über Kontolöschung/CASCADE,
APNs-ungültig, Verdrängung >10, Logout mit `X-Device`, oder `putDevice` desselben APNs-Tokens unter anderem Besitzer).

### Wichtige Eigenschaft des Dienstes

`putDevice` (`server/src/devices.ts:32`) nimmt ein APNs-Token jedem anderen Besitzer weg und überschreibt
`(account, device)`. Jede erfolgreiche Neuanmeldung mit Registrierung räumt die alte Zeile also ohnehin ab. Deshalb
darf ein offenes Abmelden nach einer neuen Anmeldung ohne `X-Device` nachgeholt werden (beendet nur noch die alte
Sitzung) — so trifft es nie die frisch registrierte Zeile desselben Kontos (Risiko 1).

### Varianten

| | A: Liste im Schlüsselbund | B: ein Eintrag | C: Text „versucht zu löschen“ | D: Abmelden blockiert bis Dienst bestätigt |
|---|---|---|---|---|
| App-Code | ~130–150 Z., 4 Dateien (1 neu) | ~100–120 Z. | 0 (Rechtstext) | ~60–80 Z. + UI/Texte |
| offline/5xx/429/Abbruch | behoben | behoben außer 2× offline nacheinander | nicht behoben | behoben, aber offline kein Abmelden |
| Kennung unlesbar | behoben (beim Nachholen neu lesen) | wie A | nicht behoben | behoben |
| PO-Freigabe nötig | nein | nein | ja (Datenschutztext) | ja (UX) |
| Bestehende Tests | unverändert (1 Request je `signOut`) | unverändert | keine | T10, A8T25/26, Wiring brechen |

**Entscheidung (Tech Lead): A.** Rechtstext bleibt unverändert und wird wahr. Alternative C bleibt Rückfall, falls A
die Grenzen sprengt; ADR 0001 (Antwort des Dienstes ändert das lokale Abmelden nie) würde nur bei D kippen.

### Entwurf A (für die Spec)

- Neuer Typ `PendingLogouts` (neue Datei `SmartCart/Claude/PendingLogout.swift`, nur App-Ziel) über
  `SessionStoring`, echter Speicher `KeychainSessionStore(service: "com.johannesemmrich.Restock.claude.pendingLogout")`;
  Inhalt: JSON-Liste von `{token, withDevice, at}`. Kennung wird nie gespeichert, beim Nachholen neu gelesen.
- `signOut()`: Eintrag anhängen (vor dem Leeren der Ablage, überlebt Prozessabbruch) → Ablage leeren → `.signedOut` →
  genau ein Versuch → bei Erfolg oder endgültigem Fehler Eintrag entfernen. Weiter genau ein Request je `signOut()`.
- `flushPendingLogouts()` auf `AccountState`: sendet offene Einträge nacheinander, eigene Sperre gegen Doppellauf;
  Auslöser App-Start (`.task`, `SmartCartApp.swift:~1020`) und Rückkehr in den Vordergrund (`scenePhase == .active`,
  `:1035`), unabhängig vom Anmeldestatus.
- `completeSignIn`: vor `store.save(token)` alle offenen Einträge lokal auf `withDevice = false` setzen.
- Endgültig (Eintrag weg): 204, 401, sonstige 4xx, ungültige Antwort. Behalten: `unavailable`, `serverError` (5xx),
  `tooManyRequests` (429), `CancellationError`. Kein Backoff, ein Versuch je Auslöser.
- Grenzen: höchstens 10 Einträge (ältester fällt), älter als `SESSION_IDLE_DAYS` (90 Tage) wird verworfen, weil die
  Sitzung beim Dienst dann ohnehin abgelaufen ist (Rest → #389).
- `AccountState.init` erhält `pending: (any SessionStoring)?` mit Standard `nil` (Tests unverändert); `AccountWiring`
  übergibt im echten Weg den Schlüsselbund, im Debug-Weg einen Speicher im Arbeitsspeicher.
- Geheimnis: Token nur im Schlüsselbund (`ThisDeviceOnly`), nie in UserDefaults oder im Protokoll.

### Tests (Plan)

Unit (AccountStateTests bzw. neue PendingLogoutTests): 503/offline → Eintrag bleibt, Nachholen sendet und räumt auf;
401/4xx → Eintrag weg; Kennung unlesbar → Nachholen mit Kennung, sobald lesbar; Neuanmeldung → Nachholen ohne
`X-Device`; 11. Eintrag verdrängt ältesten; Eintrag >90 Tage verworfen; zwei parallele Nachholläufe senden nicht
doppelt; Eintrag steht vor dem Request in der Ablage. Bestehende Zähltests (T10, A8T25/26, AccountWiring:100,
TranscriptSender F333S4/F342, PushWakeUp) bleiben grün. Abnahme-Durchlauf gegen `server/scripts/dev-up.sh`:
Abmelden bei gestopptem Dienst → Dienst wieder an → App in den Vordergrund → Gerätezeile weg (Muster
`run-claude-weckruf-walkthrough.sh`).

### Ausgegliedert

- #388: Abmelden bei unlesbarer Sitzungsablage wird still zurückgenommen (Befund c, eigene Ursache, Verhaltensfrage).
- #389: Dienst räumt Gerätezeilen ohne gültige Sitzung nicht auf (Befund e, Randfall >90 Tage offline).
- henemm/loose-ends#1076: dieselbe Lücke in der Vorlage.
- Abmelden während `.signingIn`/`.deleting` (d): kein Leck (kein Token bzw. Kontolöschung räumt ab), kein Handlungsbedarf.

### Risiko

Mittel: Schlüsselbund-Geheimnis und Zusammenspiel mit Neuanmeldung/Weckruf; Datenmodell und Dienst unverändert.
