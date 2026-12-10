# Adversary Dialog — fix-347-loeschen-restzustand
Spec: docs/specs/services/claude-kontowechsel-restzustand.md
Datum: 2026-12-10 21:29

## Checkliste
- [ ] **AC-1:** Given ein Konto mit von Claude angelegten Artikeln / When der Nutzer „Konto löschen“ bestätigt und der Dienst zusagt / Then merkt sich die App nichts mehr davon, was Claude angelegt hat, und keine Auftragsergebnisse.
- [ ] **AC-2:** Given das Löschen scheitert / When der Nutzer weiter angemeldet bleibt / Then ist die Liste unverändert und Claude kann eigene Einträge weiter zurückziehen.
- [ ] **AC-3:** Given der Nutzer meldet sich ab / When er sich mit derselben Apple-ID wieder anmeldet / Then kann Claude seine früheren Einträge weiter zurückziehen.
- [ ] **AC-4:** Given Artikel, die Claude über Konto A angelegt hat / When sich auf demselben iPhone Konto B anmeldet / Then lehnt die App das Zurückziehen dieser Artikel durch Claude ab und die Artikel bleiben stehen.
- [ ] **AC-5:** Given das vorige Konto ist nicht bekannt oder das neue nicht erkennbar / When eine Anmeldung gelingt / Then wird die Liste geleert statt übernommen.
- [ ] **AC-6:** Given ein Kontowechsel / When ein schon ausgeführter Auftrag erneut eintrifft / Then wirkt er nicht ein zweites Mal, weil die Ledger den Wechsel überstehen.
- [ ] **AC-7:** Given eine gescheiterte Anmeldung / When der Dienst ablehnt oder nicht erreichbar ist / Then bleibt der gemerkte Stand unverändert.
- [ ] **AC-8:** Given das gemerkte Konto / When man die lokale Ablage ansieht / Then steht dort nur ein Hash, nie die Apple-Kennung.
- [ ] **AC-9:** Given der Vertrag zur Claude-Verbindung / When man „Absender“ liest / Then steht dort, was bei Abmelden, Löschen und Kontowechsel mit der Liste geschieht.

## Dialog

### Runde 1
**Adversary:**
**Implementierer:**

### Runde 2
**Adversary:**
**Implementierer:**

## Herkunft der Vorbedingungen

<!-- vom Prüfer auszufüllen, siehe `precondition_origins.py` -->

## Verdict
