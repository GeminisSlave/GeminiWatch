# GeminiWatch (Apple Watch aplikacija za Gemini)

Samostalna (standalone) nativna **watchOS 10+ / SwiftUI** aplikacija za Apple Watch koja se povezuje na službeni **Google Gemini API**.

## Što aplikacija može

- **Lista svih chatova** direktno na Apple Watchu (naslov, kratki pregled zadnje poruke, broj poruka i datum/vrijeme).
- **Ulazak u svaki chat** i čitanje cijele povijesti razgovora (tvoje poruke i odgovori Geminija, prilagođeno OLED ekranu sata i Digital Crown scrollanju).
- **Nastavak razgovora ili novi chat** sa sata putem diktiranja (glasom), Scribblea ili tipkovnice — uz pamćenje cijelog konteksta chata.
- **Otpornost na gubitak veze:** ako sat izgubi signal dok šalje poruku, tvoja poruka ostaje spremljena i možeš jednim dodirom kliknuti **Pokušaj ponovo**.
- **Sigurna pohrana API ključa:** Gemini API ključ sprema se kriptirano u Apple **Keychain** (nikad u kodu niti u običnom tekstu) i šalje se kroz HTTP header `x-goog-api-key`.
- **Odabir modela:** `Gemini 2.5 Flash`, `Gemini 2.5 Flash-Lite` i `Gemini 2.5 Pro`, plus opcija za kratke odgovore prilagođene ekranu sata.

## Struktura projekta

```text
GeminiWatch/
├── project.yml                         # XcodeGen konfiguracija za watchOS projekt
├── .github/workflows/build-watchos.yml # Automatski CI test + macOS build na GitHubu
├── Packages/GeminiWatchCore/           # Core Swift biblioteka + unit testovi
│   ├── Sources/GeminiWatchCore/
│   │   ├── Models/                     # ChatMessage, ChatSession, GeminiModel
│   │   ├── Networking/                 # GeminiAPIClient, HTTPClient, GeminiError
│   │   ├── Storage/                    # FileChatRepository (actor), KeychainAPIKeyStore
│   │   └── Store/                      # @Observable ChatStore
│   └── Tests/GeminiWatchCoreTests/     # XCTest unit testovi
└── WatchApp/                           # watchOS SwiftUI aplikacija
    ├── GeminiWatchApp.swift
    ├── Info.plist
    ├── Assets.xcassets/
    └── Views/                          # RootNavigationView, ChatListView, ChatDetailView, SettingsView
```

## Kako dobiti Gemini API ključ

1. Otvori [Google AI Studio](https://aistudio.google.com/apikey).
2. Klikni **Create API key** i kopiraj ključ.
3. U aplikaciji na Apple Watchu otvori **Postavke** (ikona ključa/zupčanika gore desno) i dodirni polje **Zalijepi API ključ**.
4. Na uparenom iPhoneu pojavit će se obavijest **Apple Watch Keyboard** — tamo jednostavno zalijepi (Paste) API ključ da ga ne moraš tipkati na satu!

## Kako buildati i instalirati na Apple Watch

### Opcija 1: Automatski build bez Maca (GitHub Actions)
1. Kreiraj novi repozitorij na GitHubu i pushaj ovaj folder.
2. Otvori karticu **Actions** na GitHubu — workflow `Build GeminiWatch (watchOS)` automatski će na besplatnom `macos-15` serveru:
   - pokrenuti sve unit testove (`swift test`),
   - generirati `GeminiWatch.xcodeproj`,
   - kompajlirati aplikaciju za watchOS Simulator i Apple Watch,
   - pripremiti gotov `GeminiWatch-watchOS-unsigned` artefakt za preuzimanje.
3. Ako imaš **Apple Developer račun (\$99/god)**, u workflow se može dodati potpisivanje + upload na **TestFlight** za instalaciju jednim klikom bez Maca.

### Opcija 2: Na bilo kojem Macu (posuđeni Mac ili cloud Mac npr. MacinCloud)
```bash
brew install xcodegen
xcodegen generate
open GeminiWatch.xcodeproj
```
1. U Xcodeu odaberi target **GeminiWatch** -> **Signing & Capabilities** -> prijavi svoj Apple ID (radi i besplatni Apple ID) i promijeni Bundle Identifier u npr. `com.tvojeime.geminiwatch`.
2. Spoji iPhone (uparen s Apple Watchom), odaberi svoj Apple Watch kao odredište i klikni **Run (▶)**.

### Pokretanje unit testova (macOS)
```bash
swift test --package-path Packages/GeminiWatchCore
```
