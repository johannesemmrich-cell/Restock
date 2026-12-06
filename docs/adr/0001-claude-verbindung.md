# ADR 0001: Claude-Verbindung über Abschrift und Aufträge, iCloud bleibt die Datenhaltung

Stand: 2026-12-06 · Status: angenommen · Issue #280 (Epic #279) · Vertrag: `docs/vertrag/claude-verbindung.md`

## Kontext

Henning (später jeder Nutzer) soll in Claude fragen können, was auf seinen Einkaufslisten steht, und Claude Artikel
eintragen, abhaken, ändern und verschieben lassen. Restock speichert alles in SwiftData mit privater CloudKit-Spiegelung;
geteilte Läden laufen über einen Eigenbau auf der öffentlichen CloudKit-Datenbank (`SharedStoreService`,
`SyncCoordinator`). Ein fremder Server kommt an die private iCloud-Datenbank eines Nutzers nicht heran. Loose Ends
(ADR-21) und Healthy Habits haben dieselbe Frage schon gelöst.

## Entscheidung

1. **iCloud bleibt die einzige Datenhaltung.** Ein eigener Dienst (Ordner `server/`, Betrieb in henemm-infra) hält je
   Konto nur eine **Abschrift** (von der App berechnet und gesendet) und eine **Auftragswarteschlange** (von Claude
   gefüllt, von der App abgeholt). Er rechnet nichts nach und spricht nie mit CloudKit.
2. **Aufträge laufen auf dem Gerät wie eine Änderung des Nutzers**, über dieselben Wege wie die Ansichten. Geteilte Läden
   brauchen dadurch keinen eigenen Weg: Die Änderung reist über den bestehenden Abgleich.
3. **Höchstens einmal wirksam.** Jeder Auftrag hat eine feste Kennung. Aufträge auf vorhandene Artikel tragen den
   erwarteten Stand (`lastModified`); `add_items` hat zusätzlich je Zeile eine Kennung, deren Ergebnis die App sich merkt.
4. **Schmale Abschrift.** Nur Läden, offene und kürzlich erledigte Artikel und fällige Nachkäufe; nie Fotos,
   Mitgliedernamen, Preise, Bons, Kaufhistorie, Menüplan, Rezepte, Entwickler-Daten (Freigabe PO 2026-12-06).
5. **Kein neues gespiegeltes Modellfeld.** „Von Claude hinzugefügt“ und das Zeilen-Ledger liegen lokal in der App-Gruppe;
   Version 1 braucht keinen CloudKit-Schema-Schritt.

## Alternativen

- **Direkter Zugriff des Dienstes auf CloudKit** (Web Services mit Nutzer-Token): verworfen; der Dienst würde zur zweiten
  Datenhaltung mit eigenem Konfliktverhalten, und geteilte Läden kämen über zwei Wege.
- **Aufträge ohne erwarteten Stand, letzter Schreiber gewinnt:** verworfen; ein zurückgeholter oder verspäteter Auftrag
  würde eine neuere Änderung des Nutzers oder eines Mitglieds überschreiben.
- **Markierung „von Claude“ als Modellfeld:** verworfen für Version 1; braucht einen Schema-Schritt (Development und
  Production) und würde für andere Mitglieder sichtbar, was der PO nicht wollte.

## Folgen

- Claude sieht den Stand der letzten Abschrift, nicht den Live-Stand; Aufträge können `stale` werden.
- Wirksam wird ein Auftrag erst, wenn die App läuft (Start, Vordergrund, stiller Weckruf); der Weckruf ist bei iOS nie
  garantiert.
- Vier Schreibstellen setzen heute `lastModified` nicht (Befund im Vertrag); A6 schließt sie vor dem ersten Schreibauftrag.
