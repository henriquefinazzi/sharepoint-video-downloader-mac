<div align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="App icon">
  <h1>SharePoint Video Downloader for Mac</h1>
  <p>Download view-only SharePoint and Microsoft Stream videos from Safari with one click.</p>
  <p>
    <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/henriquefinazzi/sharepoint-video-downloader-mac" alt="Latest release"></a>
    <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-green" alt="GPLv3"></a>
  </p>
</div>

> 🇧🇷 [Leia em português](#português)

## How it works

1. Open a SharePoint or Stream video in Safari. The toolbar button turns **blue** when a video is detected
   (it's greyed out everywhere else).
2. Click it. The Mac app opens and downloads the video with `yt-dlp` and `ffmpeg`, merging video and audio
   into an `.mp4`.
3. Files go to `~/Downloads/SharePoint Videos` by default. You can pick another folder in the app.

You can also paste a video link straight into the app.

**Requirements:** macOS 14 or later, Safari, and [Homebrew](https://brew.sh). The app installs `yt-dlp` and
`ffmpeg` for you with one click if they're missing.

## Install

### Option A: download the DMG (recommended)

The app is signed with an Apple Developer ID and notarized by Apple, so it installs like any other Mac app.

1. Download the latest `SharePointVideoDownloader-x.y.dmg` from [Releases](../../releases) and drag the app
   to **Applications**.
2. Open the app once. If `yt-dlp` or `ffmpeg` is missing, click **Install** in the app.
3. Safari → **Settings → Extensions →** enable **SharePoint Video Downloader** and allow it on `sharepoint.com`.

### Option B: build it yourself

Requires Xcode (from the App Store). Add any Apple ID in **Xcode → Settings → Accounts** — a free account is
enough. Then:

```bash
git clone https://github.com/henriquefinazzi/sharepoint-video-downloader-mac.git
cd sharepoint-video-downloader-mac
./scripts/install.sh
```

The script signs the app with your own Apple Development certificate and installs it to `~/Applications`, so
Safari keeps the extension enabled across restarts. Without a certificate it falls back to unsigned, like the DMG.
Then open the app once and enable the extension in **Safari → Settings → Extensions**.

> Install only one of the two options. Having both makes Safari list the extension twice.

## Troubleshooting

| Problem | Fix |
|---|---|
| Button stays grey on a video page | Wait for the player to load. Pages are re-checked for ~20 s after loading. |
| "Couldn't find the video on this page" | Reload the page and try again once the video starts playing. |
| Download fails with 401/403 | The page's access link expired. Reload the video page and click again. |
| Extension disappeared from Safari (unsigned build) | Re-enable **Developer → Allow unsigned extensions** (only needed for builds without a certificate). |
| Extension listed twice | Remove one copy of the app (see the note above). |

## How it works under the hood

- **Safari extension** (`WebExtension/`) reads SharePoint's own `g_fileInfo` metadata on the page, turns the
  `transformUrl` into a DASH `videomanifest` URL, and sends it to the app via native messaging.
- **Extension handler** (`Extension/`) forwards it to the app through the `spvd://` URL scheme.
- **App** (`App/`, SwiftUI) runs `yt-dlp` with `ffmpeg` and shows progress.

The manifest URL carries a short-lived access token from your own logged-in session. Nothing is sent anywhere
except to Microsoft's servers, and links are kept only in memory while the app is open.

### For maintainers

- The Xcode project is generated from `project.yml`: `brew install xcodegen && xcodegen generate`.
- Icons are drawn by `swift scripts/make-icons.swift .`
- Release DMG (universal): `./scripts/make-dmg.sh` → `dist/`. With a "Developer ID Application" certificate
  in the keychain and a `notarytool` profile named `spvd-notary`, it signs, notarizes and staples automatically;
  otherwise (or with `SPVD_UNSIGNED=1`) it builds an unsigned DMG.

## Disclaimer

Only download videos you're allowed to keep. Respect your organisation's policies and the rights of whoever
published the video. This project is not affiliated with or endorsed by Microsoft; SharePoint and Microsoft Stream
are trademarks of Microsoft.

## Credits & license

Based on the approach of [Sherif-Moheep/SharePointVideoDownloader](https://github.com/Sherif-Moheep/SharePointVideoDownloader)
(Windows + Chrome), which in turn credits
[brendangooden/ms-teams-sharepoint-downloader](https://github.com/brendangooden/ms-teams-sharepoint-downloader).
Downloads are powered by [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org).

Licensed under the [GNU GPL v3](LICENSE).

---

## Português

Baixe vídeos "somente visualização" do SharePoint e do Microsoft Stream pelo Safari com um clique.

**Como usar:** abra o vídeo no Safari. Quando o botão da barra ficar **azul**, clique nele. O app baixa o vídeo
para `~/Downloads/SharePoint Videos` (dá para trocar a pasta no app).

**Requisitos:** macOS 14+, Safari e [Homebrew](https://brew.sh). O app instala o `yt-dlp` e o `ffmpeg` com um
clique, se faltarem.

### Opção A: DMG (recomendado)
O app é assinado com Developer ID e notarizado pela Apple: instala como qualquer outro app do Mac.

1. Baixe o `.dmg` em [Releases](../../releases) e arraste o app para **Aplicativos**.
2. Abra o app uma vez. Se faltar o `yt-dlp` ou o `ffmpeg`, clique em **Install** no app.
3. Safari → **Ajustes → Extensões →** ative **SharePoint Video Downloader** e permita o acesso a `sharepoint.com`.

### Opção B: compilar
Precisa do Xcode e de um Apple ID adicionado em **Xcode → Ajustes → Contas** (conta gratuita serve):

```bash
git clone https://github.com/henriquefinazzi/sharepoint-video-downloader-mac.git
cd sharepoint-video-downloader-mac
./scripts/install.sh
```

Use só uma das opções; com as duas, a extensão aparece duplicada no Safari.

Baixe só vídeos que você tem permissão para guardar. Projeto sem ligação com a Microsoft.
