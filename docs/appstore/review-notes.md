# App Review Notes – nächste Version mit Claude- und ChatGPT-Verbindung (Issues #299, #378)

Der Block unter `## notes` geht wortgleich ins Feld „Notes“ der App Review Information (höchstens 4000 Byte), zusammen mit der
Bildschirmaufnahme nach `bildschirmaufnahme.md`. Eingetragen wird nur auf Hennings ausdrückliches Wort, und erst, wenn die Aufnahme
vorliegt (Punkt 1 verweist auf sie). Vorher prüfen: Tür des Dienstes offen und Tagesgrenze nicht erreicht, sonst wird auch der
Prüfer abgewiesen. Vorgänger: Notizen zu 1.0 (Antwort auf Guideline 2.1, 2026-10-31), im Verlauf dieser Datei.
Die Punkte 1, 4 und 5 stammen wortgleich aus `docs/specs/fast/feat-378-store-texte-chatgpt.md`.

## notes

1. SCREEN RECORDING
Attached: recorded on a physical iPhone with the TestFlight build. It shows the optional connection with Claude: Sign in with Apple under Settings > Claude and ChatGPT, copying the address, adding Restock in Claude, Claude adding an item, the item appearing in the app, and "Delete account". ChatGPT is connected the same way with the same address.

2. PURPOSE AND AUDIENCE
Restock is a shopping list for households that shop at several stores. You type what you need ("500 g minced meat") and Restock puts it on the list of the store where you usually buy it, sorted along your route. Scanned receipts teach it real prices.

3. HOW TO USE
The app is fully usable without an account.
- First launch: choose a country; Restock suggests stores.
- Type an item at the top of the home screen and tap Add. Open a store tile to see its list; tap a row to check it off.
- Receipt: check off an item, then the store's ··· menu > "Kassenbon scannen" (scan receipt), or share a receipt image from Photos.
- Barcode: tap + (top right), then the barcode icon.
- Shared store: the share button in a list shows a code; others enter it via Settings > Join Shared List.
- Restock Pro: the Recipe Plan and Spending Analysis icons on the home screen open the paywall (monthly and yearly subscription, Lifetime purchase, Restore Purchases).

4. CONNECTING TO CLAUDE OR CHATGPT (optional, free, no Restock Pro needed)
- In Settings > Claude and ChatGPT tap "Sign in with Apple". Please use your own Apple Account; there are no demo credentials.
- The same section then shows the address https://restock.henemm.com/mcp with a "Copy" button.
- In Claude or ChatGPT (needs an account there), add Restock as a custom connection with this address, sign in with Apple once more and choose "Zulassen" (Allow).
- Ask Claude or ChatGPT, for example, "Put milk on my shopping list". The app makes the change on the iPhone; opening Restock picks it up.
- Account deletion (Guideline 5.1.1(v)): Settings > Claude and ChatGPT > "Delete account ..." removes the account and everything our service keeps for it (backups expire within 30 days). The lists in the app stay.

5. EXTERNAL SERVICES
- Our own service on a server in Germany, used only after Sign in with Apple. It keeps the account (Apple's account identifier, hashed sessions, Apple's token encrypted), a copy of the lists (stores, items with note, quantity and category, items completed in the last 7 days, items due again), the changes requested through Claude or ChatGPT and a push token. Never prices, receipts, photos or purchase history.
- Claude by Anthropic and ChatGPT by OpenAI: read that copy and request changes, only if the user adds the connection.
- Apple Push Notification service: silent notification so the app picks up a change.
- iCloud / CloudKit: sync, shared store lists, anonymous community prices. StoreKit: Restock Pro.
- Apple Vision and, if available, Apple Intelligence, both on device: reading receipts and recipe photos.
- Open Food Facts: product name for a scanned barcode; only the number is sent.
No ads, analytics, tracking or third-party SDKs.

6. REGIONS
Same in all regions. Store suggestions are prepared for ten countries; the UI is German and English.

7. REGULATED INDUSTRY / THIRD-PARTY MATERIAL
Not applicable. Store names are editable labels; no retailer logos are used. Open Food Facts data is under the Open Database License.
