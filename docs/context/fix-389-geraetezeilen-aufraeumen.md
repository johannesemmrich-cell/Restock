# Kontext: #389 Gerätezeilen ohne gültige Sitzung aufräumen

Workflow `fix-389-geraetezeilen-aufraeumen`, Epic #279, Befund aus #353. Nur Dienst (`server/`), keine App-Änderung.

## Problem

`device_tokens` verliert eine Zeile nur durch Abmelden mit gültiger Sitzung und `X-Device`, Kontolöschung, APNs-Ungültigkeit,
Verdrängung über 10 Geräte oder Neuregistrierung desselben Tokens. Nach Zeit räumt nichts auf. Meldet sich ein Gerät offline ab und
kommt erst nach über 90 Tagen wieder online, oder wird die App nach dem Abmelden gelöscht, bleibt die Zeile unbegrenzt.

## Betroffene Stellen

- `server/src/auth.ts:98` `logout`: abgelaufene Sitzung → Konto unbekannt → `dropDevice` entfällt, 204.
- `server/src/accounts.ts` `SESSION_IDLE_DAYS = 90`, `resolveSession` (gleitend, Datenbankuhr; abgelaufene Zeilen bleiben liegen).
- `server/src/devices.ts` `putDevice` setzt `updated_at = now()` bei jeder Meldung.
- `server/src/main.ts` `start()` / `shutdown()`: hier hinge ein regelmäßiger Lauf; bisher kennt der Dienst keinen Zeitgeber.
- `server/src/oauth-adapter.ts` `cleanup`: vorhandenes Muster „beim Schreiben mit aufräumen, höchstens alle 10 Minuten“.

## Analysis

### Befunde

1. `sessions` und `device_tokens` hängen nur über das Konto zusammen; welche Sitzung zu welchem Gerät gehört, ist nicht gespeichert.
   Die Regel „Konto ohne gültige Sitzung“ allein lässt deshalb die Zeile eines alten Geräts stehen, solange ein zweites Gerät
   desselben Kontos aktiv ist.
2. Die App meldet ihr Gerät bei jedem Start mit Anmeldung neu (`PushWakeUp.observeSignIn`, `DeviceRegistration.sent` nur im
   Arbeitsspeicher) und nach jeder Neuanmeldung (Schlüssel enthält die Sitzung). `updated_at` ist damit ein brauchbares Lebenszeichen,
   und eine zu Unrecht entfernte Zeile entsteht beim nächsten Start von selbst neu. Aufträge holt die App beim Öffnen auch ohne Weckruf.
3. `last_woken_at` ist kein Lebenszeichen: Es hält fest, was der Dienst gesendet hat.
4. Stand live (2026-12-16, nur Zählwerte): 1 Konto, 1 Sitzung, 1 Gerätezeile von 2026-12-14; keine Zeile wäre betroffen.

### Varianten

| | A: Zeitgeber im Dienst | B: beim Schreiben (Muster `cleanup`) | C: Cronjob auf dem Server |
|---|---|---|---|
| Läuft ohne Zugriffe | ja | nein, ungenutzter Dienst räumt nie | ja |
| Teile | 1 Funktion, Start/Stopp in `main.ts` | Aufruf in fremder Route | Skript, Cron, Heartbeat in anderem Repo |
| Test gegen Postgres | ja | ja | nur von Hand |

**Entscheidung (Tech Lead): A.** Gerade der Fall ohne Zugriffe ist der Anlass. Lauf direkt nach der Migration und dann alle 24 Stunden.
Keine frühere Entscheidung (ADR 0001) kippt; C bliebe Rückfall, falls der Dienst je mehrfach liefe (der Lauf ist idempotent, mehrfach schadet nicht).

### Regel

Weg ist eine Zeile, wenn (a) das Konto keine gültige Sitzung hat oder (b) das Gerät sich seit `SESSION_IDLE_DAYS` nicht gemeldet hat.
Wettlauf bei (a): Eine Neuanmeldung mit Registrierung während des Laufs darf ihre frische Zeile nicht verlieren; deshalb gilt (a) nur für
Zeilen, die älter als eine Stunde sind (Postgres prüft nach dem Warten auf die Zeilensperre die Zeile neu, die Unterabfrage auf `sessions`
aber mit dem alten Stand).

### Risiko

Niedrig bis mittel: Es wird gelöscht, aber nur eine wiederherstellbare Weckadresse. Sitzungen, Konten, OAuth-Verbindungen, Aufträge und
Abschriften bleiben unberührt.

### Datenschutztext

„Das Gerätetoken bleibt gespeichert, bis …“ nennt den neuen, früheren Löschgrund nicht. Der Dienst löscht künftig eher als zugesagt, nie
später. Ein Nachtrag im Text ist App-Text und damit eine Frage an den Leitstand, nicht Teil dieses Issues.

## Vorgaben des Leitstands (Epic #279), gelten bis zum Schluss

- Dienst steht auf dem Stand nach #393 (5dafb87). Ausrollen mit Rückweg-Abbild `restock-server:5dafb87`, Tür und Kontogrenze
  unverändert, danach Claude- und ChatGPT-Verbindung live prüfen.
- #388 läuft parallel in der App: nicht anfassen. Keine App-Änderung, nichts auf Hennings Geräten, nichts in App Store Connect.
- Jede Phase in einem Satz an den Leitstand melden (`herdr agent prompt w2A:p3 "#389 …"`), den Abschluss mit dem Wort ABSCHLUSS. Intake
  und Analyse sind gemeldet. Keine Rückfragen an Henning, Produktfragen an w2A:p3.
- Erst mergen, wenn alle CI-Jobs sichtbar grün sind (`ship.py` merged sonst ohne CI); abgebrochene Jobs selbst neu anstoßen.
- Am Ende Worktree wegräumen und den eigenen Arbeitsbereich mit `herdr workspace close` schließen (geht das nicht, melden).

## Hinweise für Spec und Umsetzung

- Log nur mit Anzahl, ein Fehler beendet weder Lauf noch Dienst; Stopp des Zeitgebers in `shutdown()`.
- Keine neue Umgebungsvariable (`testmodus.test.ts` hält die Liste fest), keine Migration nötig.
- Server: `ssh hem@rennwienix`, `~/henemm-infra` (`docs/restock-runbook.md`, `scripts/deploy-restock.sh`, `RS_COMMIT` per PR ändern).
