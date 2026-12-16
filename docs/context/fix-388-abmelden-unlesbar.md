# Kontext: #388 Abmelden bei unlesbarer Sitzungsablage

Workflow `fix-388-abmelden-unlesbar`, Epic #279, Befund aus der Analyse von #353 (dort gemergt, PR #391).

## Problem

Wer sich abmeldet, während die App ihr Sitzungstoken nicht lesen kann (Schlüsselbund-Status wie -34018), sieht
„abgemeldet“. Das Token bleibt aber gespeichert und der Dienst erfährt nichts; beim nächsten Start ist die App wieder
angemeldet. Beim Kontolöschen ist die Wirkung schwerer: die App zeigt denselben abgemeldeten Zustand wie nach einer
erfolgreichen Löschung, obwohl kein Request hinausging.

## Betroffene Stellen

- `SmartCart/Claude/AccountState.swift`: `storedToken(in:)` macht aus jedem Lesefehler `nil`. Verwender: `init`,
  `signOut()`, `deleteAccount()`, `dropSession(_:)`. `clearStore()` protokolliert einen Löschfehler nur.
- `SmartCart/Claude/KeychainSessionStore.swift`: `load()` wirft `keychain(status)` oder `corruptData` (leer, kein UTF-8);
  `errSecItemNotFound` ist kein Fehler. `clear()` liest nicht, kann also trotz Lesefehler gelingen.
- `SmartCart/Claude/SessionStore.swift`: `InMemorySessionStore.failNext(load:save:clear:)` wirft je einmal.
- `SmartCart/Views/Settings/ClaudeAccountSection.swift`: `layout(status:problem:)` bildet `Problem` auf den Hinweis ab;
  einziger Fall heute `.retryLater` („Der Dienst ist gerade nicht erreichbar …“), der hier sachlich falsch wäre.
- Texte: `SmartCart/Resources/{de,en}.lproj/Localizable.strings` (`settings.claude.hint.*`).

## Tests, die das heutige Verhalten festschreiben

- `testT10_SignOutWithoutReadableTokenSendsNothing` (Lesefehler → `signedOut`, Neustart ungeprüft).
- `testT10_SignOutWhenClearFailsStillSignsOutAndSendsOneLogout` (Token bleibt liegen, Neustart ungeprüft).
- `testT11_DeleteAccountWithoutReadableTokenEndsSignedOutWithoutRequest`,
  `testT11_DeleteAccountWhenClearFailsStillEndsSignedOut`.

## Vorhandene Muster

- `withSession` trennt Lesefehler (`AccountError.sessionUnreadable`, Status bleibt) von „kein Token“ (`signedOut`).
- Regel „ein Lesefehler der Ablage heißt nie abgemeldet“: `docs/specs/services/claude-abschrift-senden.md`, Nr. 8.
- Offene Abmeldungen (`PendingLogouts`, #353) brauchen das Token; ohne lesbares Token ist kein Nachholen möglich.
- `AccountState.init` bildet einen Lesefehler auf `signedOut` ab (Entscheidung A2, `claude-kontozustand.md` T3).

## Risiken

1. Leeren ohne gelesenes Token verliert die Sitzung, ohne dass der Dienst je davon erfährt (Gerätezeile bleibt, #353).
2. Nur „bleibt angemeldet“ bei dauerhaft unbrauchbarem Eintrag (`corruptData`) sperrt den Nutzer für immer ein.
3. Neuer sichtbarer Text: Produktfrage an den Leitstand (w2A:p3), mit Vorschau hell/dunkel und Alternative.
4. `server/` bleibt unberührt (#389 läuft dort parallel).

## Vorgaben des Leitstands (2026-12-16, gelten für alle Phasen)

- Meldeadresse Leitstand Epic #279: `w2A:p3`. Jede Phase in einem Satz melden (`herdr agent prompt w2A:p3 "#388 …"`),
  den Abschluss ausdrücklich mit dem Wort ABSCHLUSS. Intake und Phase 1 sind gemeldet.
- Keine Rückfragen an Henning, Produktfragen an `w2A:p3`. Kommt mit der nächsten App-Version; #353 ist gemergt.
- `server/` nicht anfassen (#389 läuft parallel). Nichts auf Hennings Geräten, nichts in App Store Connect.
- Erst mergen, wenn alle CI-Jobs sichtbar grün sind; abgebrochene Jobs (Rechnermangel) selbst neu starten.
- Am Ende Worktree wegräumen und den eigenen Arbeitsbereich mit `herdr workspace close` schließen (geht das nicht, melden).
- In der Analyse entscheiden, ob Kontolöschen mit Lesefehler und der scheiternde `store.clear()` dazugehören.
- Vorschlag des Leitstands, keine Entscheidung: bei `corruptData` leeren (Token unbrauchbar, sonst käme der Nutzer nie
  heraus), bei anderen Lesefehlern `signedIn` bleiben mit sichtbarem Hinweis. Alternative: immer leeren versuchen.
  `settings.claude.hint.retryLater` passt nicht; ein neuer sichtbarer Text ist eine Produktfrage an `w2A:p3`, dazu die
  Vorschau-Regel beachten.
- Der Fehler ist noch nicht nachgestellt (nur gelesen).

## Zwischenstand Analyse (2026-12-16)

- Recherche: `SecItemDelete` darf gelingen, obwohl der Eintrag gerade nicht lesbar ist (Apple-Forum, Thread 788736: auf
  gesperrtem Gerät löscht es ohne Fehler, laut Apple gewollt). -34018 tritt im Feld vereinzelt und vorübergehend auf
  (Threads 64700, 4743). „Leeren trotz Lesefehler“ ist also ein echter Weg, keine Theorie.
- Tendenz: Abmelden versucht immer zu leeren (unabhängig von der Fehlerart); scheitert das, bleibt der Status und ein Hinweis
  erscheint. Kontolöschen mit Lesefehler: `signedIn` bleibt, Hinweis, kein „abgemeldet“.
