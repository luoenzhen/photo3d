# Photo3D

Pick or take a photo, turn the item into a 3D model with Meshy, then rotate, move and zoom it. iOS 16 or later.
There is also a web page version for Windows, which needs no installation.

## Web page (Windows)

1. Download this repo with **Code > Download ZIP**, right-click the ZIP and choose **Extract All**.
2. Open the `web` folder and double-click **Start Photo3D**. If Windows warns about it, choose **More info > Run anyway**.
3. Your browser opens the page. Try the sample, or add your Meshy API key, choose a photo and select **Make 3D model**.

Keep the small black window open while you use the page. It passes requests on to Meshy, which refuses calls made directly from a web page.
The key is saved in your browser and sent only to Meshy. API keys need Meshy's Pro plan or higher.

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
- `web/index.html`: the web page.
- `web/server.ps1`: the helper that runs the page and talks to Meshy.
