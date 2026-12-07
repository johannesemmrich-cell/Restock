# Befund Durchlauf #333 „Letzter Abgleich“

Lauf: `scripts/run-claude-settings-walkthrough.sh docs/artifacts/fix-333-letzter-abgleich/durchlauf`, 2026-12-07 22:17–22:21 MEZ,
HEAD a554ea5 (App-, Test- und Dienst-Code committet), Simulator Restock-Validate-272, je Fall frischer `server/scripts/dev-up.sh`
(Testmodus, keine Apple-Anmeldung). Alle Fälle: je 1 Test, 0 Fehlschläge, keiner übersprungen (`lauf-protokoll.txt`).

- `b-verbunden-hell.png`: Abschnitt CLAUDE, „Letzter Abgleich · Heute, 22:19“ statt „noch keiner“; die App hat die Abschrift beim
  Start an den Dienst gesendet, der sie mit 204 angenommen hat. U2 (`assertLastSyncToday`) im Fall `connected` grün.
- `b-verbunden-dunkel.png`: dasselbe im dunklen Modus, „Heute, 22:19“, Wert gut lesbar.
- `b-verbunden-groesste-schrift-hell.png`, `b-verbunden-englisch-hell.png`: Uhrzeit ebenfalls geprüft (englisch „Today“).
- Übrige Bilder (a-fehler, c-abmelden, d-loeschen): Bestandsfälle aus #290 unverändert grün; nach Abmelden steht „Letzter
  Abgleich“ nicht mehr (Abschnitt abgemeldet).
