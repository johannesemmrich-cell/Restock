---
spec_file: docs/specs/services/claude-dienst-anmeldung.md
spec_sha256: f088b74d9ec7d0bfcc4ac1933de387e30231a75ffdab10a2618ac4957a68f45d
spec_frozen_sha256: 0a72f063f3fd53a68398dba4bdd44993a96e933bfd0f2b321ad9966182b03d14
---

# PO-Briefing: feat-284-dienst-claude-anmeldung

- **Spec:** docs/specs/services/claude-dienst-anmeldung.md
- **Issue:** #284
- **Erstellt:** 2026-12-06

## Was gebaut wird

Claude kann sich beim Restock-Dienst per Apple-Anmeldung im Browser verbinden und sieht vorher eine Zustimmungsseite.

## Definition of Done

Ein Testlauf meldet Claude mit einem erlaubten Apple-Konto an und bekommt Zugang; ein nicht erlaubtes Konto bekommt keinen.

## Wie geprüft wird

Automatische Tests gegen nachgebaute Apple- und Claude-Gegenstellen belegen den Ablauf; echtes Apple und echtes claude.ai werden erst bei der Inbetriebnahme geprüft.

## Kritische Anmerkungen

- Die Zustimmungsseite verspricht Lesen, Eintragen und Abhaken; diese Funktionen gibt es erst mit dem nächsten Schritt. Der Wortlaut ist vorläufig.
- Wird jemand von der Erlaubnisliste gestrichen, behält Claude den Zugang bis zu 30 Tage; nur Löschen des Kontos sperrt sofort.
- Gebaut wird eine Übernahme aus Healthy Habits; Claude kann sich danach anmelden, aber noch nichts lesen oder eintragen.

## Zustimmungsseite (Wortlaut, das Einzige, was du im Browser siehst)

`<Host>` ist die Adresse, von der Claude kommt (zum Beispiel claude.ai).

**Überschrift:** „`<Host>` möchte auf Restock zugreifen“

Wenn du zustimmst, kann `<Host>` in deinem Namen:

- deine Einkaufslisten lesen: Läden, offene und in den letzten 7 Tagen erledigte Artikel, fällige Nachkäufe
- Artikel auf deine Listen setzen und eigene Einträge wieder zurückziehen
- Artikel abhaken, in einen anderen Laden verschieben und Menge, Einheit, Notiz oder „dringend“ ändern

Grau, Absatz 1: „Nicht möglich: Artikel löschen, die du oder andere eingetragen haben, Läden anlegen oder ändern, Namen und Kategorien ändern. Preise, Bons, Fotos, Kaufhistorie und die Namen der Mitglieder geteilter Läden kann `<Host>` nicht lesen.“

Grau, Absatz 2: „Du kannst den Zugriff jederzeit in `<Host>` beenden. In den Einstellungen von Restock lässt sich die Verbindung trennen; dabei wird alles gelöscht, was der Dienst von dir hat.“

Knöpfe: **Zulassen** (hervorgehoben) und **Ablehnen**.

Hinweis: Der letzte Satz des zweiten grauen Absatzes setzt voraus, dass die App später einen Trennen-Knopf bekommt; den gibt es noch nicht.

## Was in diesem Schritt noch nicht geht

Claude kann sich anmelden, aber noch nichts lesen oder eintragen; die Werkzeuge dafür kommen im nächsten Schritt. Die echte Verbindung mit claude.ai und Apple (Apple-Portal, Server-Einrichtung) folgt erst bei der Inbetriebnahme. Claude Code auf dem Rechner kann sich nicht verbinden. Der eingesetzte Anmelde-Baustein ist bewusst nicht die neueste Version.

## Freigabe-Frage

Ist der Wortlaut der Zustimmungsseite so in Ordnung, obwohl er Funktionen verspricht, die erst im nächsten Schritt kommen?

## Ampel

Ampel: rot
