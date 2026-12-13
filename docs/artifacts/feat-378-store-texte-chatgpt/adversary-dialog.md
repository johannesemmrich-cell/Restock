# Adversary Dialog — feat-378-store-texte-chatgpt
Spec: docs/specs/fast/feat-378-store-texte-chatgpt.md
Datum: 2026-12-13 21:59

## Checkliste
- [x] **AC-1:** Given die Store-Texte de/en / When `scripts/test_asc_texts.py` läuft / Then sind Block vor „RESTOCK PRO“ und Werbetext wortgleich mit dieser Spec, alle übrigen Felder unverändert gegenüber `app-store-auftritt.md`, und der Test ist grün.
- [x] **AC-2:** Given „Was ist neu“ (`docs/appstore/neu-in-1.1.md`) / When der Test läuft / Then sind de und en wortgleich mit dieser Spec und je höchstens 4000 Zeichen.
- [x] **AC-3:** Given Beschreibung, Werbetext, „Was ist neu“ und Prüfnotizen / When der Test sie liest / Then nennt jeder Text sowohl „Claude“ als auch „ChatGPT“.
- [x] **AC-4:** Given alle Dateien `de.md`, `en.md`, `neu-in-1.1.md`, `review-notes.md` / When der Test sie durchsucht / Then kommen „Kimi“, „Connectors“, „Plugins“, „MCP server“/„MCP-Server“ und die Abo-Wörter „Business“, „Enterprise“, „Edu“ nicht vor.
- [x] **AC-5:** Given die Schlüsselwörter de/en / When der Test sie prüft / Then enthalten sie weder „claude“ noch „chatgpt“ (Richtlinie 2.3.7).
- [x] **AC-6:** Given die Prüfnotizen / When der Test sie prüft / Then sind sie höchstens 4000 Byte lang, enthalten die Punkte 1, 4 und 5 dieser Spec wörtlich, und die Connector-Adresse folgt weiter `RSServiceURL`.
- [x] **AC-7:** Given den Diff / When er geprüft wird / Then sind `docs/appstore/datenschutz.md`, `LegalView.swift`, `bildschirmaufnahme.md` und jeder Code in `SmartCart/` und `server/` unberührt, und nichts wurde in App Store Connect geschrieben.

## Dialog

### Runde 1
**Adversary:** `python3 -I scripts/test_asc_texts.py`: 16 Tests, OK. Diff origin/main...HEAD gelesen: nur de.md, en.md, neu-in-1.1.md, review-notes.md, test_asc_texts.py, claude-oeffnung.md (ein Satz), Spec, Briefing, Artefakte. Keine Treffer fuer datenschutz, LegalView, bildschirmaufnahme, SmartCart/, server/ (git diff --name-only | grep leer). Diff der Textdateien: nur Block, Werbetext, Was-ist-neu, Punkte 1/4/5 und Kopfzeile geaendert; Name, Untertitel, Schluesselwoerter, uebriger Beschreibungstext ohne Hunk.
**Implementierer:** (nicht beteiligt, Adversary-Lauf)

### Runde 2
**Adversary:** Gegenproben in Wegwerf-Kopie (Scratchpad), Basis dort OK, danach je eine Mutation, Test jeweils ROT: "eigene Verbindung" -> "Connectors" (2 Failures); Ueberschrift "MIT CLAUDE ODER CHATGPT" -> "MIT CLAUDE" (1); "chatgpt" in de-Schluesselwoerter (3); Punkt 5 ohne "and ChatGPT by OpenAI" (1); Notes + 4000 Zeichen (1); "Kimi" in en.md (3); "Enterprise" in review-notes (1); "MCP server" in neu-in-1.1 (2); "ChatGPT" aus Was-ist-neu-de/en (je 1); Dienstadresse in Notes geaendert (2). Urspruengliche Rueckfrage, ob ein Regex wie \bbusiness\b an "emmrich-business.com" scheitert: URLs werden vor der Pruefung entfernt, Basis gruen. Mutationen mit macOS-sed, die wirkungslos waren, wurden wiederholt und nicht gezaehlt.
**Implementierer:** (nicht beteiligt)

## Herkunft der Vorbedingungen

kein Sprachprofil konfiguriert (`precondition_origins.default_lang`). Reine Text-/Doku-Aenderung, keine Produktionsfelder.

## Verdict
VERDICT: VERIFIED

Checkliste:
Confirmation:
  AC: AC-1
  Code reference: docs/appstore/de.md:42
  Evidence: test_values_equal_spec_wording gruen, Mutation Block/Werbetext rot. Weitere Stellen: docs/appstore/de.md:15 ; docs/appstore/en.md:42 ; docs/appstore/en.md:15
  Status: CONFIRMED

Confirmation:
  AC: AC-2
  Code reference: docs/appstore/neu-in-1.1.md:8
  Evidence: test_whats_new_equals_spec (scripts/test_asc_texts.py:138, <=4000), Mutationen rot. Weitere Stellen: docs/appstore/neu-in-1.1.md:12
  Status: CONFIRMED

Confirmation:
  AC: AC-3
  Code reference: scripts/test_asc_texts.py:148
  Evidence: Alle 7 Texte nennen beide Namen; Mutation rot. Weitere Stellen: -
  Status: CONFIRMED

Confirmation:
  AC: AC-4
  Code reference: scripts/test_asc_texts.py:159
  Evidence: Kimi/Connectors/MCP server/Enterprise-Mutationen rot, Basis gruen. Weitere Stellen: -
  Status: CONFIRMED

Confirmation:
  AC: AC-5
  Code reference: scripts/test_asc_texts.py:13
  Evidence: "chatgpt" in Keywords rot. Weitere Stellen: -
  Status: CONFIRMED

Confirmation:
  AC: AC-6
  Code reference: docs/appstore/review-notes.md:11
  Evidence: Notes 3433 Byte, Punkte wortgleich, Adresse folgt RSServiceURL (Mutation rot). Weitere Stellen: docs/appstore/review-notes.md:26 ; docs/appstore/review-notes.md:33 ; scripts/test_asc_texts.py:164 ; scripts/test_asc_texts.py:142
  Status: CONFIRMED

Confirmation:
  AC: AC-7
  Code reference: docs/specs/services/claude-oeffnung.md:97 (einziger Eingriff ausserhalb Scope-Tabelle, vorgesehen)
  Evidence: Keine Aenderung an datenschutz.md, LegalView.swift, bildschirmaufnahme.md, SmartCart/, server/; nichts in App Store Connect. Weitere Stellen: -
  Status: CONFIRMED


Confirmation:
  AC: AC-3
  Code reference: scripts/test_asc_texts.py:164
  Evidence: required-files leer; Test-Datei zitiert.
  Status: CONFIRMED

- required-files: leer (nur Doku/Test), Dateien dennoch zitiert.

Hinweis (nicht blockierend, LOW): AC-7 hat keinen automatischen Test, nur Diff-Pruefung.

## Geprüfte Dateien

- sha256:981399e239a155f46002fe9ec1c90afe65cb9cc3f373785d0bb91521c05f147f  docs/appstore/de.md
- sha256:f8b24aa60f789beb740b322af2ef1810aab187881adee321b21ddfbfbe700070  docs/appstore/neu-in-1.1.md
- sha256:348087d06bcb6b7b80acbcc73c1b235e83a2aae31a101d7379310a77ffe617e4  docs/appstore/review-notes.md
- sha256:f021aa384a502e38f90fb7b97d641385de0d28dd160ff18e7b6dc666192026c2  docs/specs/services/claude-oeffnung.md
- sha256:a5c68e9a1b6b39a2f50c2403db641bc96844f7a644bb0b7218ab41c7a7d244d1  scripts/test_asc_texts.py

## Prüfbasis

- base: 6d536b26173345d11c9d4a8465a5c92502d392ce
- blob:1bf47545ec94503f037bf6f7c7b9d335a80f5b1c  docs/appstore/de.md
- blob:5d97ad29a22513b6fdd4680eba096e62d7c8ef9f  docs/appstore/neu-in-1.1.md
- blob:fa495c4d693b424bb3c5b2b6068659e239d192c4  docs/appstore/review-notes.md
- blob:09202f578ca5c97145ebd5ae71fea3679042584e  docs/specs/services/claude-oeffnung.md
- blob:cd2f95126c6ad85f0a82ed0e96f580f43ca46ffa  scripts/test_asc_texts.py
- fp:0113cffc8981fefdc56a36debd6f7c839e559b97ad2e8355f0bffb9db4cafffd  docs/appstore/de.md
- fp:61f9baf85d2bf6f7a33c3e65764c58328456530c425f63c52bd86cba400c89d4  docs/appstore/neu-in-1.1.md
- fp:edd89188d3139e0ff405c189d93d28407290d8d4029521317ca9f0a7775bee38  docs/appstore/review-notes.md
- fp:2147f95cc2a8a991d84dcd0c55c0680bd7423332f6dbadb3d2e92a1c48d860a1  docs/specs/services/claude-oeffnung.md
- fp:482b9e50506aad73e91eee31ff2a70e8ce5341c1e495ae4a76671a988fbe39e5  scripts/test_asc_texts.py

## Geprüfte Dateien

- sha256:981399e239a155f46002fe9ec1c90afe65cb9cc3f373785d0bb91521c05f147f  docs/appstore/de.md
- sha256:f8b24aa60f789beb740b322af2ef1810aab187881adee321b21ddfbfbe700070  docs/appstore/neu-in-1.1.md
- sha256:348087d06bcb6b7b80acbcc73c1b235e83a2aae31a101d7379310a77ffe617e4  docs/appstore/review-notes.md
- sha256:f021aa384a502e38f90fb7b97d641385de0d28dd160ff18e7b6dc666192026c2  docs/specs/services/claude-oeffnung.md
- sha256:a5c68e9a1b6b39a2f50c2403db641bc96844f7a644bb0b7218ab41c7a7d244d1  scripts/test_asc_texts.py

## Prüfbasis

- base: 6d536b26173345d11c9d4a8465a5c92502d392ce
- blob:1bf47545ec94503f037bf6f7c7b9d335a80f5b1c  docs/appstore/de.md
- blob:5d97ad29a22513b6fdd4680eba096e62d7c8ef9f  docs/appstore/neu-in-1.1.md
- blob:fa495c4d693b424bb3c5b2b6068659e239d192c4  docs/appstore/review-notes.md
- blob:09202f578ca5c97145ebd5ae71fea3679042584e  docs/specs/services/claude-oeffnung.md
- blob:cd2f95126c6ad85f0a82ed0e96f580f43ca46ffa  scripts/test_asc_texts.py
- fp:0113cffc8981fefdc56a36debd6f7c839e559b97ad2e8355f0bffb9db4cafffd  docs/appstore/de.md
- fp:61f9baf85d2bf6f7a33c3e65764c58328456530c425f63c52bd86cba400c89d4  docs/appstore/neu-in-1.1.md
- fp:edd89188d3139e0ff405c189d93d28407290d8d4029521317ca9f0a7775bee38  docs/appstore/review-notes.md
- fp:2147f95cc2a8a991d84dcd0c55c0680bd7423332f6dbadb3d2e92a1c48d860a1  docs/specs/services/claude-oeffnung.md
- fp:482b9e50506aad73e91eee31ff2a70e8ce5341c1e495ae4a76671a988fbe39e5  scripts/test_asc_texts.py

## Geprüfte Dateien

- sha256:981399e239a155f46002fe9ec1c90afe65cb9cc3f373785d0bb91521c05f147f  docs/appstore/de.md
- sha256:f8b24aa60f789beb740b322af2ef1810aab187881adee321b21ddfbfbe700070  docs/appstore/neu-in-1.1.md
- sha256:348087d06bcb6b7b80acbcc73c1b235e83a2aae31a101d7379310a77ffe617e4  docs/appstore/review-notes.md
- sha256:33538d283e682d845fd8dadca04be2e7ac00119d8dce16b642f8cea1a16ee666  docs/specs/services/claude-oeffnung.md
- sha256:a5c68e9a1b6b39a2f50c2403db641bc96844f7a644bb0b7218ab41c7a7d244d1  scripts/test_asc_texts.py

## Prüfbasis

- base: 6d536b26173345d11c9d4a8465a5c92502d392ce
- blob:1bf47545ec94503f037bf6f7c7b9d335a80f5b1c  docs/appstore/de.md
- blob:5d97ad29a22513b6fdd4680eba096e62d7c8ef9f  docs/appstore/neu-in-1.1.md
- blob:fa495c4d693b424bb3c5b2b6068659e239d192c4  docs/appstore/review-notes.md
- blob:805ce35afe0c5a3cca5133c927576a2e32df8d4f  docs/specs/services/claude-oeffnung.md
- blob:cd2f95126c6ad85f0a82ed0e96f580f43ca46ffa  scripts/test_asc_texts.py
- fp:0113cffc8981fefdc56a36debd6f7c839e559b97ad2e8355f0bffb9db4cafffd  docs/appstore/de.md
- fp:61f9baf85d2bf6f7a33c3e65764c58328456530c425f63c52bd86cba400c89d4  docs/appstore/neu-in-1.1.md
- fp:edd89188d3139e0ff405c189d93d28407290d8d4029521317ca9f0a7775bee38  docs/appstore/review-notes.md
- fp:f644ac7f14e6129c2204f3da9c06c675a7c1708f6e705888b708a410ea4089bc  docs/specs/services/claude-oeffnung.md
- fp:482b9e50506aad73e91eee31ff2a70e8ce5341c1e495ae4a76671a988fbe39e5  scripts/test_asc_texts.py
