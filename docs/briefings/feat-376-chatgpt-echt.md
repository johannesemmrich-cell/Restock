---
spec_file: docs/specs/services/chatgpt-lauf-pruefen.md
spec_sha256: 38d2b205fcc7e4ca03addf6b590ae110edcce55b19960c9646eae8b553db2d1c
spec_frozen_sha256: b5a1598e323c381d337fb7964925a4c3f90a4c108298d5260ed2eddd2e77fbbe
---

# PO-Briefing: feat-376-chatgpt-echt

- **Spec:** docs/specs/services/chatgpt-lauf-pruefen.md
- **Issue:** #376
- **Erstellt:** 2026-12-13

## Was gebaut wird

Eine Anleitung und ein Prüfskript, mit denen Henning ChatGPT einmal echt mit Restock verbindet und das Ergebnis belegt wird.

## Definition of Done

Henning hat ChatGPT verbunden, Liste gelesen und Testartikel eingetragen, das Protokoll zeigt sechs Schritte mit Ja oder Nein, oder die belegte Einschränkung.

## Wie geprüft wird

Automatische Tests prüfen nur, dass das Skript rein lesend ist; der echte Lauf und die Fehlerfälle werden von Hand belegt.

## Kritische Anmerkungen

- Belegbilder aus dem Ticket fehlen; vorgesehen ist nur ein Textprotokoll.
- Statt Testkonto landet der Testartikel in Hennings echter Liste; er löscht ihn selbst.
- Lesen ist nur indirekt belegt; Ticket bleibt wegen Kimi offen.

## Freigabe-Frage

Genügt dir statt Belegbildern ein Textprotokoll, und ist dein echtes Konto mit Testartikel statt eines Testkontos in Ordnung?

## Ampel

Ampel: rot
