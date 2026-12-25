# Photo3D

Pick or take a photo, turn the item into a 3D model, then rotate, move and zoom it. The iPhone app uses Meshy and needs iOS 16 or later.
There is also a web page version, which uses a free service instead of Meshy.

## Web page

Open https://luoenzhen.github.io/photo3d/, or download `web/Photo3D.html` and double-click it. There is nothing to install.

To make models from your own photos:

1. Sign in to a free [Hugging Face](https://huggingface.co) account and create a token of type **Read** on its [tokens page](https://huggingface.co/settings/tokens).
2. On the page, select **Hugging Face token**, paste it and save.
3. Choose a photo and select **Make 3D model**. Download the result before you close the page.

Models are made by Microsoft's public [TRELLIS.2 page](https://huggingface.co/spaces/microsoft/TRELLIS.2) on Hugging Face, so your photo is sent there.
In December 2026 a free account had 5 minutes of GPU time a day and each model reserved 4, so expect about one model a day.

To change the page, edit `web/src`, then run `npm install` and `npm run build` in `web`. Pushing the new `Photo3D.html` to `main` updates the live page.

# iPhone app

## 1. Build the IPA (no Mac needed)

Push to `main`, or run **Build IPA** from the Actions tab.

GitHub Actions builds the app on a Mac. If the build passes, `Photo3D.ipa` appears under **Releases**.
Private repos use your monthly macOS build allowance; public ones build free.

## 2. Install with AltStore

1. Install AltServer on your PC and use it to put AltStore on the iPhone (https://altstore.io).
2. On the iPhone, sign in to GitHub in Safari and download `Photo3D.ipa` from Releases.
3. In AltStore, open **My Apps**, tap **+** and choose the file.
4. If iOS asks, turn on Developer Mode under Settings > Privacy & Security.

With a free Apple ID the app expires after 7 days. AltStore refreshes it when it can reach AltServer on the same Wi-Fi.

## 3. Use it

Tap **Try the 3D viewer with a sample** to test without an account. To convert photos, get a Meshy API key (needs a paid plan) and paste it in the app's Settings. Never commit the key.

Draft uses 15 credits per model and Best uses 30, going by Meshy's price list in December 2026.

## Code

- `MeshyClient.swift`: the API calls. Replace this file to use another 3D service.
- `Generator.swift`: upload, progress, and resuming a job after the app closes.
- `ModelView.swift`: the 3D viewer.
- `web/src/main.js`: the web page's code. `web/Photo3D.html` is built from `web/src`.
