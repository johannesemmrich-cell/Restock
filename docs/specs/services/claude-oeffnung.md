---
entity_id: claude-oeffnung
type: feature
created: 2026-12-10
updated: 2026-12-10
status: draft
workflow: feat-299-claude-oeffnung
tags: [feature, server, einstellungen, app-store, claude-verbindung]
---

# Claude-Verbindung: Öffnung für alle, Schritt F2 (Issue #299, Epic #279)

## Approval

- [ ] Approved

Offenlegung für die Freigabe:

1. **Nach Merge und grünen Prüfläufen wird der echte Dienst für jedes Apple-Konto geöffnet**, höchstens 20 neue Konten in 24 Stunden. Vorher geht eine Meldung an den Leitstand. Die Freigabe dieser Spec deckt das Öffnen ab. Zurück geht es jederzeit durch den alten Wert in der Umgebungsdatei.
2. **Ist die Grenze erreicht, wird auch Apples Prüfer abgewiesen.** Der Wert lässt sich ohne neue App-Fassung anheben.
3. **Die Verbindung gilt nur für Claude.** Andere KI-Programme lässt der Dienst nicht hinein; das ist #359 (PO 2026-12-10: erst Claude, dann alle).
4. **Umfang:** sieben App- und Dienst-Dateien statt der üblichen fünf, aber nur rund 120 Zeilen. Dienst und App sind getrennte Commits.
5. **Nichts geht an Apple.** Kein Upload, kein Einreichen, kein Eintrag in App Store Connect. Die Bildschirmaufnahme kann nur Henning auf seinem iPhone machen; hier entsteht das Drehbuch. Die Adresse in der App braucht vor dem Einreichen eine neue TestFlight-Fassung.
6. **Die Store-Texte unten gelten mit der Freigabe als freigegebener Wortlaut.**

## Purpose

Jeder Nutzer kann Restock kostenlos mit Claude verbinden. Dafür lässt der Dienst jedes Apple-Konto zu (mit Tagesgrenze neuer Konten), die App zeigt nach der Anmeldung die Connector-Adresse, und die Unterlagen für App Store und App-Prüfung beschreiben die Verbindung richtig.

## Source

- Issue #299 samt Kommentaren (PO-Entscheidungen 2026-12-10: kostenlos für alle; Adresse in der App; Entwurf A; erst Claude, dann alle), Vermerk aus #298.
- Vorschau: `docs/artifacts/feat-299-claude-oeffnung/entwurf.html`, Bilder im Kommentar am Issue.
- Vorlage Loose Ends #625: S5a (`server/src/accounts.ts` @ bf1fccf) und S5d (`docs/reference/app-review-notizen.md`, `app-store-texte.md`).
- Kontext und Analyse: `docs/context/feat-299-claude-oeffnung.md`.

## Dependencies

| Abhängigkeit | Art | Wofür |
|---|---|---|
| #282, #284 (Tür, Rückweg für claude.ai) | Vorgänger, `main` | `admit`, beide Wege |
| #290, #344 (Abschnitt „Claude“ in jedem Build) | Vorgänger, `main` | Sichtbarkeit, UI-Tests |
| #298 (Datenschutz) | Vorgänger, `main` | Text, Manifest, Angaben für den Fragebogen |
| henemm-infra `deploy-restock.sh`, `restock-runbook.md` | eigenes Repo | Ausrollen und Öffnen |
| #359 (andere KI-Programme) | Nachfolger | offene Formulierung |

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine neue; ADR-0001 bleibt gültig.
- **Rationale:** Übernahme der erprobten Tür aus Loose Ends. Alternative Einladungscode verworfen (Feld in der App, Code für den Prüfer, widerspricht „für alle“). Die Pflicht zu einem Wert bleibt: Ohne `ALLOWED_APPLE_SUBS` startet der Dienst nicht.

## Scope

**Dazu gehört:** offene Tür im Dienst, Adressblock und Abweisungssatz in der App, Store-Block, Werbetext, „Was ist neu“, Review-Notizen, Drehbuch, Ausrollen und Öffnen. **Schon erfüllt, nur nachgewiesen:** Abschnitt ohne Entwicklermodus und ohne Pro-Sperre sichtbar. **Nicht dazu:** andere KI-Programme (#359), Einreichen, Upload, Eintragen in App Store Connect, #310, #311, #314, Aufnahme selbst.

### Affected Files

| Datei | Änderung |
|---|---|
| `server/src/accounts.ts` | MODIFY: `Door`, `admitOpen`, `doorFromEnv` statt `allowedSubsFromEnv` |
| `server/src/auth.ts`, `server/src/main.ts`, `server/src/oauth-return.ts` | MODIFY: Typ `Door`, Startprüfung, Meldung `door invalid: <VARIABLE>` |
| `server/test/{konto,auth,oauth-return,config,testmodus,main-doors}.test.ts` | MODIFY: Tests T1–T9 |
| `SmartCart/Views/Settings/ClaudeAccountSection.swift` | MODIFY: Adressblock |
| `SmartCart/Claude/AccountState.swift` | MODIFY: Connector-Adresse aus `ServiceClient.baseURL` |
| `SmartCart/Resources/{de,en}.lproj/Localizable.strings` | MODIFY: Texte |
| `RestockTests/ClaudeAccountSectionTests.swift`, `RestockUITests/ClaudeSettingsUITests.swift` | MODIFY: T10–T14 |
| `docs/appstore/{de,en}.md`, `docs/appstore/neu-in-1.1.md`, `docs/appstore/review-notes.md`, `docs/appstore/bildschirmaufnahme.md` | MODIFY/CREATE |
| `scripts/test_asc_texts.py` | MODIFY: T15–T17 |
| `docs/vertrag/claude-verbindung.md`, `docs/claude-anmeldung-pruefliste.md`, `docs/context/projektwissen.md`, `docs/specs/views/claude-einstellungen.md` | MODIFY: Tür, Adresse, Satz |
| henemm-infra: `scripts/deploy-restock.sh`, `docs/restock-runbook.md` | MODIFY: Stand, `NEW_ACCOUNTS_PER_DAY`, Öffnen und Schließen |

## Implementation Details

### Tür im Dienst

`Door = ReadonlySet<string> | { open: true; perDay: number }`.

- `doorFromEnv`: `ALLOWED_APPLE_SUBS` fehlt oder ist leer → Fehler (wie heute). Genau `*` (auch mit Leerraum) → offen, `NEW_ACCOUNTS_PER_DAY` nur Ziffern, 1 bis 10000, Vorgabe 20. Sonst Liste wie heute; `*` neben anderen Einträgen ist ein Fehler, ebenso `NEW_ACCOUNTS_PER_DAY` ohne `*`. Fehler nennen nur den Variablennamen.
- `admit` offen: eine Transaktion unter einer eigenen Kontensperre (Advisory-Lock, verschieden von der Migrationssperre). Ein Bestandskonto kommt immer hinein, auch über der Grenze. Ein neues nur, solange in den letzten 24 Stunden (Datenbankuhr, gleitend) weniger als `perDay` Konten entstanden sind. Gelöschte Konten zählen nicht mehr.
- Abweisung an der Grenze sieht aus wie heute: App-Weg 401 ohne Körper, Claude-Weg `access_denied`, Log nur `account refused`. Nichts wird geschrieben.
- `start()` verlangt weiter eine Tür und wirft sonst vor Pool und Port.

### Adresse in der App

Block zwischen „Letzter Abgleich“ und „Abmelden“, nur angemeldet: Titel, Satz, Adresse (markierbar), Knopf „Kopieren“ (`claude.copyAddress`, Adresse `claude.address`). Ein Tipp legt genau die Adresse in die Zwischenablage, gibt `Haptics.success()` und zeigt rund 2 Sekunden „Kopiert“. Die Adresse ist `<RSServiceURL>/mcp` aus derselben Quelle wie alle Dienstwege, keine zweite Konstante. In Bedienungshilfen-Schriftgrößen steht der Knopf unter der Adresse.

| Schlüssel (`settings.claude.`) | Deutsch | Englisch |
|---|---|---|
| `connect.title` | Restock in Claude hinzufügen | Add Restock to Claude |
| `connect.text` | In Claude unter „Connectors“ einen eigenen Connector anlegen, diese Adresse einfügen und noch einmal mit Apple anmelden. | In Claude, add a custom connector under “Connectors”, paste this address and sign in with Apple once more. |
| `connect.copy` | Kopieren | Copy |
| `connect.copied` | Kopiert | Copied |
| `hint.notAllowed` | Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen. | Signing in isn’t possible right now. Please try again tomorrow. |

### Store-Texte

Abgelöst durch `docs/specs/fast/feat-378-store-texte-chatgpt.md` (#378, Claude und ChatGPT); der Wortlaut unten ist der Stand von #299, der Test liest die neue Spec.

Der Block steht in der Beschreibung unmittelbar vor „RESTOCK PRO“; Name, Untertitel, Schlüsselwörter und Adressen bleiben. „Claude“ steht nie in den Schlüsselwörtern (Richtlinie 2.3.7). Bis #378 prüfte `scripts/test_asc_texts.py` Block, Werbetext und „Was ist neu“ wörtlich gegen diesen Abschnitt; seitdem gegen die neue Spec, den Rest weiter gegen `docs/specs/appstore/app-store-auftritt.md`.

#### de description

```
MIT CLAUDE, WENN DU WILLST
Melde dich in den Einstellungen mit Apple an und füge Restock in Claude als Connector hinzu (Adresse: https://restock.henemm.com/mcp). Dann kann Claude die Zutaten eines Rezepts auf deine Listen setzen, abhaken, Mengen ändern und dir sagen, was noch fehlt. Jede Änderung führt die App auf deinem iPhone aus. Dafür brauchst du kein Restock Pro. Nur wenn du dich dafür anmeldest, liegt eine Abschrift deiner Listen auf unserem Server in Deutschland; „Konto löschen“ in der App entfernt sie.
```

#### en description

```
WITH CLAUDE, IF YOU LIKE
Sign in with Apple in Settings and add Restock to Claude as a connector (address: https://restock.henemm.com/mcp). Claude can then put a recipe's ingredients on your lists, tick items off, change quantities and tell you what is still missing. The app makes every change on your iPhone. You don't need Restock Pro for this. Only if you sign in for it is a copy of your lists kept on our server in Germany; "Delete account" in the app removes it.
```

#### de promotional_text

```
Schreib auf, was fehlt. Restock sortiert es in den passenden Laden und lernt deinen Weg durch den Markt. Neu: Fülle deine Listen mit Claude.
```

#### en promotional_text

```
Jot down what's missing. Restock files it under the right store and learns your path through the supermarket. New: fill your lists with Claude.
```

#### de whats_new

```
Restock arbeitet jetzt mit Claude zusammen. Melde dich in den Einstellungen unter „Claude“ mit Apple an und füge Restock in Claude als Connector hinzu; die Adresse steht dort zum Kopieren. Dann kann Claude deine Einkaufslisten lesen, Artikel eintragen, abhaken, ändern und verschieben. Jede Änderung führt die App auf deinem iPhone aus. Die Verbindung ist freiwillig, und du brauchst dafür kein Restock Pro.
```

#### en whats_new

```
Restock now works with Claude. Sign in with Apple under Settings › Claude and add Restock to Claude as a connector; the address is there to copy. Claude can then read your shopping lists and add, tick off, change and move items. The app makes every change on your iPhone. The connection is optional and doesn't need Restock Pro.
```

### Review-Notizen und Drehbuch

`docs/appstore/review-notes.md` wird für die nächste Version neu gefasst (englisch, Gliederung wie bisher, höchstens 4000 Byte): App ohne Konto voll nutzbar; die Claude-Verbindung ist freiwillig und kostenlos; Anmeldung nur mit Apple, der Prüfer nimmt seine eigene Apple-ID; Connector-Adresse und Schritte; „Konto löschen“ an derselben Stelle (5.1.1(v)); eigener Dienst in Deutschland und was er speichert; Claude als externer Dienst. Die Aussagen „no account registration or login“ und „No login“ entfallen.

`docs/appstore/bildschirmaufnahme.md` ist das Drehbuch in einfacher Sprache, mit Reihenfolge, Dauer und dem, was nicht zu sehen sein darf (private Chats, Mitteilungen): anmelden, Adresse kopieren, in Claude hinzufügen, Claude trägt etwas ein, Artikel erscheint in der App, Konto löschen. Aufgenommen wird nur mit einer TestFlight-Fassung, die den Adressblock enthält, und nur auf Hennings Wort.

### Ausrollen und Öffnen (nach Merge und grünen Prüfläufen)

1. henemm-infra: `RS_COMMIT` auf den Merge-Stand; Runbook nennt `*`, `NEW_ACCOUNTS_PER_DAY`, Öffnen, Schließen und Zurückrollen.
2. Ausrollen mit unveränderter Tür, Gesundheitsprüfung.
3. Meldung an den Leitstand, dann `ALLOWED_APPLE_SUBS=*` und `NEW_ACCOUNTS_PER_DAY=20` setzen und neu starten. Der bisherige Wert bleibt in einer Kopie im selben geschützten Ordner; kein Wert erscheint in Ausgabe, Issue oder Repo.
4. Nachweis: Dienst gesund, kein Startfehler, die Claude-Verbindung des Bestandskontos antwortet weiter.

## Test Plan

### Automated Tests (TDD RED)

Dienst (echtes Postgres, `server/scripts/test-local.sh`):

- [ ] T1: GIVEN offene Tür mit Grenze 3 WHEN drei neue Kennungen kommen THEN drei Konten; die vierte `null`, nichts geschrieben.
- [ ] T2: GIVEN Grenze erreicht WHEN ein Bestandskonto kommt THEN dasselbe Konto.
- [ ] T3: GIVEN Konten, die älter als 24 Stunden sind WHEN ein neues kommt THEN zählen sie nicht; mit 23 Stunden zählen sie.
- [ ] T4: GIVEN zwölf gleichzeitige neue Kennungen und Grenze 5 THEN genau fünf Konten; achtmal dieselbe Kennung ergibt ein Konto.
- [ ] T5: GIVEN Ablehnungen THEN ist keine Verbindung und keine Transaktion offen.
- [ ] T6: GIVEN Umgebungswerte WHEN `doorFromEnv` liest THEN gelten die Regeln oben (leer, `*`, ` * `, `*,a`, Grenze 0, 10001, `1e2`, Grenze ohne `*`), der Fehler nennt nur den Namen.
- [ ] T7: GIVEN offene Tür mit Grenze 1 WHEN zwei Kennungen über `/auth/apple` kommen THEN 200 und 401 ohne Körper, Log nur `account refused`.
- [ ] T8: dasselbe über den Rückweg für claude.ai: Ticket mit Konto, dann `access_denied` ohne Konto und ohne Token.
- [ ] T9: GIVEN der Dienst als Prozess WHEN die Tür ungültig ist THEN Exit 1 vor Pool und Port, `door invalid: <VARIABLE>` ohne Wert; mit `*` läuft er an der Türprüfung vorbei.

App:

- [ ] T10: Texte de/en wörtlich (Unit).
- [ ] T11: Adresse ist `<Dienstadresse>/mcp`, auch bei einer Dienstadresse mit Schrägstrich am Ende (Unit).
- [ ] T12: angemeldet stehen Titel, Adresse und „Kopieren“ zwischen „Letzter Abgleich“ und „Abmelden“; abgemeldet nicht (UI).
- [ ] T13: „Kopieren“ zeigt „Kopiert“ und danach wieder „Kopieren“; die Zwischenablage trägt genau die Adresse (UI).
- [ ] T14: in größter Schrift sind Adresse und Knopf erreichbar; englisch die englischen Texte (UI).

- [ ] T14a (AC-3): GIVEN abgemeldet und ein lokaler Stummel, der die Anmeldung mit 401 beantwortet WHEN der Nutzer sich anmeldet THEN erscheint der Satz „Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen.“ und der Anmelde-Knopf bleibt bedienbar (UI).
- [ ] T14b (AC-1): GIVEN ein Start ohne Debug-Argumente, ohne Entwicklermodus und ohne Restock Pro WHEN die Einstellungen offen sind THEN ist der Anmelde-Knopf antippbar und im Abschnitt steht kein Kaufhinweis (UI, erweitert `testClaudeSectionVisibleWithoutDebugArguments`; Wächter, schon vorher grün).

Texte (`scripts/test_asc_texts.py`):

- [ ] T15: Block, Werbetext und „Was ist neu“ gleichen dieser Spec; Grenzen 170 und 4000 Zeichen; „Claude“ nicht in den Schlüsselwörtern.
- [ ] T16: Review-Notizen höchstens 4000 Byte, nennen „Sign in with Apple“, die Adresse und „Delete account“, behaupten kein fehlendes Konto mehr.
- [ ] T17: Die Adresse in Store-Texten und Notizen gleicht `RSServiceURL` aus `project.yml` plus `/mcp`.

### Zuordnung und Nachweise ohne Automatik

AC-1: T14b · AC-2: T1, T3, T7, T8 · AC-3: T1, T5, T7, T8, T10, T14a · AC-4: T2, T4 · AC-5: T6, T9 · AC-6: T10–T13 · AC-7: T14 · AC-8: T15, T17 · AC-9: T16 und Gegenlesen. AC-10 belegt die fertige Anleitung am Issue, AC-11 das Protokoll vom Ausrollen und Öffnen.

## Acceptance Criteria

- **AC-1:** Given ein Build ohne Entwicklermodus und ohne Restock Pro / When die Einstellungen geöffnet werden / Then ist der Abschnitt „Claude“ sichtbar und die Anmeldung bedienbar, ohne Hinweis auf einen Kauf.
- **AC-2:** Given die offene Tür / When sich ein beliebiges Apple-Konto über die App oder über claude.ai anmeldet / Then bekommt es Zugang, solange in den letzten 24 Stunden weniger als 20 neue Konten entstanden sind.
- **AC-3:** Given die erreichte Tagesgrenze / When sich ein neues Konto anmeldet / Then wird es abgewiesen, ohne dass etwas gespeichert wird, und die App zeigt „Die Anmeldung ist gerade nicht möglich. Bitte morgen noch einmal versuchen.“
- **AC-4:** Given die erreichte Tagesgrenze / When sich ein Bestandskonto anmeldet / Then kommt es wie immer hinein.
- **AC-5:** Given eine fehlende oder ungültige Tür-Einstellung / When der Dienst startet / Then endet er vor Datenbank und Port und nennt nur den Namen der Einstellung, nie den Wert.
- **AC-6:** Given ein angemeldeter Nutzer / When er Einstellungen › Claude öffnet / Then sieht er den Block aus Entwurf A mit der Adresse, und „Kopieren“ legt genau diese Adresse in die Zwischenablage und bestätigt mit „Kopiert“.
- **AC-7:** Given die größte Schrift oder englische Oberfläche / When der Block angezeigt wird / Then sind Text, Adresse und Knopf vollständig erreichbar und in der richtigen Sprache.
- **AC-8:** Given die Store-Unterlagen / When sie geprüft werden / Then tragen sie die Texte dieser Spec wörtlich, und „Claude“ steht in keinem Schlüsselwort.
- **AC-9:** Given die Review-Notizen / When ein Prüfer sie liest / Then erfährt er, wie er sich mit eigener Apple-ID anmeldet, Claude verbindet und das Konto löscht, und keine Aussage widerspricht der App.
- **AC-10:** Given das Drehbuch / When Henning die Aufnahme macht / Then führt es ihn ohne Rückfrage durch anmelden, eintragen und Konto löschen. Die Aufnahme selbst bleibt am Issue offen, bis Henning sie auf sein Wort gemacht hat.
- **AC-11:** Given Merge und grüne Prüfläufe / When der Leitstand die Meldung hat / Then ist die Tür am echten Dienst offen mit Grenze 20, der Dienst gesund und die bestehende Verbindung unverändert nutzbar.

## Definition of Done

- Dienst-Tests, Unit- und UI-Tests sowie Strukturtests grün, zuerst rot belegt; alle Prüfläufe des Pull Requests grün.
- Der Ablauf ist im Simulator als Nutzer durchgespielt (angemeldet gegen den lokalen Dienst, Adresse kopiert), Bilder hell, dunkel und in größter Schrift liegen unter `docs/artifacts/feat-299-claude-oeffnung/`.
- Dienst ausgerollt, Leitstand gemeldet, Tür offen, Nachweis ohne Werte am Issue.
- Review-Notizen, Store-Texte und Drehbuch liegen bereit; nichts ist bei Apple eingetragen.
- Das Issue bleibt offen, bis die Bildschirmaufnahme vorliegt oder der PO sie ausdrücklich in das Einreichen verschiebt.

## Known Limitations

- Die Grenze zählt Konten, nicht Anfragen. Ein Kontingent je Konto für Abschrift und Aufträge gibt es nicht; Körpergrenzen, nginx-Zonen und fail2ban wirken (wie Loose Ends).
- Jemand mit vielen Apple-Konten könnte die 20 Plätze eines Tages belegen.
- Der Satz bei einer Abweisung erscheint auch, wenn Apples Anmeldung aus anderem Grund ungültig ist; der Dienst verrät den Grund nicht.
- Im Claude-Weg (Browser) zeigt Claude bei einer Abweisung seine eigene Fehlermeldung.
- Dass sich eine fremde Apple-ID am echten Dienst anmelden kann, ist erst mit einer zweiten Apple-ID oder mit Apples Prüfer belegt; vorher nur durch Tests.
- Erledigt mit #311 (`claude-abschrift-grenzen.md`): Sehr große Listen oder doppelte Kennungen nahm der Dienst nicht an. Betroffen bleiben App-Versionen vor dieser Änderung.

## Changelog

- 2026-12-10: Erstfassung nach PO-Entscheidungen (Entwurf A, Adresse in der App, erst Claude).
