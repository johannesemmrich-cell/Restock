# Anleitung Apple-Portal: Claude-Verbindung für Restock (Issue #296)

Für Henning. Dauer etwa 15 Minuten. Alles passiert auf **developer.apple.com** im Team **XK87E2B3VR**, auf dem
MacBook Pro im Browser. Du brauchst nichts zu programmieren und nichts zu kopieren außer den Namen, die hier stehen.

**Wichtig vorab:**

- Schritt A ändert die App „Restock“ bei Apple. Die Version 1.0.1, die gerade in Prüfung ist, bleibt davon unberührt:
  Das eingereichte Paket ändert sich nicht. Bitte Schritt A erst machen, wenn du mir dafür ausdrücklich dein Okay gegeben hast.
- Die beiden Schlüssel-Dateien (Schritte C und D) kannst du bei Apple **nur ein einziges Mal** herunterladen.
- Schick die Dateien **niemandem**, nicht im Chat, nicht per Mail. Sie bleiben im Ordner „Downloads“ auf dem MacBook Pro;
  ich hole sie von dort selbst ab.
- Im Chat nennst du mir am Ende nur **zwei kurze Kennungen** (Key-IDs, je 10 Zeichen). Das sind keine Geheimnisse.

Einstieg: developer.apple.com → oben rechts **Account** → anmelden → links **Certificates, IDs & Profiles**.
Falls oben rechts ein Team-Name steht: Team mit der Nummer XK87E2B3VR wählen.

## A. „Sign in with Apple“ an der App einschalten

1. Links **Identifiers** anklicken.
2. In der Liste **Restock** (`com.johannesemmrich.Restock`) anklicken.
3. Unter **Capabilities** bei **Sign in with Apple** das Häkchen setzen.
4. Falls daneben **Edit** oder **Configure** erscheint: **Enable as a primary App ID** auswählen, **Save**.
5. Oben rechts **Save** klicken und mit **Confirm** bestätigen.

## B. Zugang für die Anmeldung über Claude anlegen (Services ID)

1. Links **Identifiers**, dann oben das blaue **+**.
2. **Services IDs** auswählen, **Continue**.
3. Eintragen:
   - **Description:** `Restock Claude`
   - **Identifier:** `com.johannesemmrich.Restock.claude`
4. **Continue**, dann **Register**.
5. In der Liste oben rechts den Filter von „App IDs“ auf **Services IDs** umstellen und **Restock Claude** anklicken.
6. Bei **Sign in with Apple** das Häkchen setzen, daneben **Configure** klicken.
7. Im Fenster:
   - **Primary App ID:** **Restock** (`com.johannesemmrich.Restock`) auswählen
   - **Domains and Subdomains:** `restock.henemm.com`
   - **Return URLs:** `https://restock.henemm.com/oauth/apple/return`
8. **Next**, **Done**, dann oben rechts **Continue** und **Save**.

Meldet Apple beim Speichern einen Fehler (zum Beispiel „501“), einfach ein paar Minuten später nochmal speichern.

## C. Schlüssel für „Sign in with Apple“ anlegen

1. Links **Keys**, dann oben das blaue **+**.
2. **Key Name:** `Restock Claude Anmeldung`
3. **Nur** bei **Sign in with Apple** das Häkchen setzen, daneben **Configure** klicken.
4. **Primary App ID:** **Restock** (`com.johannesemmrich.Restock`) auswählen, **Save**.
   Das muss **dieselbe** App sein wie in Schritt B, sonst klappt die Anmeldung später nicht.
5. **Continue**, dann **Register**.
6. **Download** klicken. Die Datei heißt `AuthKey_` gefolgt von 10 Zeichen und endet auf `.p8`; der Browser legt sie in
   „Downloads“ ab. Nichts weiter damit tun.
7. Die **Key ID** auf dieser Seite notieren (10 Zeichen, steht auch im Dateinamen). Dann **Done**.

## D. Schlüssel für Mitteilungen an die App anlegen (Push)

1. Links **Keys**, dann oben das blaue **+**.
2. **Key Name:** `Restock Claude Push`
3. **Nur** bei **Apple Push Notifications service (APNs)** das Häkchen setzen, daneben **Configure** klicken.
4. **Environment:** **Sandbox & Production** auswählen (falls gefragt, **Key Restriction:** **Team Scoped (All Topics)**), **Save**.
5. **Continue**, dann **Register**.
6. **Download** klicken. Auch diese Datei landet in „Downloads“. Nichts weiter damit tun.
7. Die **Key ID** notieren, dann **Done**.

## Was du mir danach schreibst

Nur diese zwei Zeilen, sonst nichts:

- Anmeldung: Key-ID aus Schritt C
- Push: Key-ID aus Schritt D

Den Rest (Dateien abholen, Dienst einrichten und starten) erledige ich.
