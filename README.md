<p align="center">
  <a href="https://coincide.dev"><img src="website/public/icon.png" width="128" height="128" alt="Coincide logo: a burgundy wax seal with an envelope pressed into it"></a>
</p>

<h1 align="center">Coincide</h1>

<p align="center">
  <a href="https://coincide.dev">Website</a> ·
  <a href="https://github.com/apoorvdarshan/coincide/releases/latest/download/Coincide.dmg">Download</a> ·
  <a href="https://www.producthunt.com/posts/coincide-2">Product Hunt</a>
</p>

Coincide filters spam, scams, phishing and optional cold sales pitches across your Apple Mail accounts. It runs on **macOS 26 or later** and can use Apple Intelligence entirely on your Mac. Each decision comes with a short reason you can review in **Activity**.

> **Early release:** The app, extension and classifiers build and have unit test coverage. Apple Intelligence has been checked against sample messages, but the extension has had limited long-term use inside Mail. Start with **Watch Only** and check Junk regularly once you turn on automatic moves.

## Install

[Download Coincide.dmg](https://github.com/apoorvdarshan/coincide/releases/latest/download/Coincide.dmg) and drag Coincide to Applications, or install with Homebrew:

```sh
brew install --cask apoorvdarshan/tap/coincide
```

You can also use [npm](npm/README.md): `npm install -g coincide-mail`. All three methods install the same Developer ID–signed, Apple-notarized app.

## Try it before moving mail

1. Open Coincide and choose a model under **Model**. For Apple Intelligence, you need an Apple silicon Mac with Apple Intelligence enabled in System Settings.
2. Open **Test**, select **Phishing**, then press **⌘ Return**. Compare the verdict and reason with **A friend**. You can also open an `.eml` file or paste **View → Message → Raw Source** from Mail. Tests use your selected model and never move messages.
3. In **Rules**, switch from the default **Move to Junk** to **Watch Only**. Coincide will flag unwanted messages orange and leave them in your Inbox.
4. In Apple Mail, choose **Mail → Settings → Extensions** and select **Coincide**. Keep Mail running. Review the results in **Activity** before switching back to **Move to Junk**.

![Coincide Overview showing filtering status and recent decisions in dark mode](website/public/shots/overview-dark.png)

## Choose a model

| Option | What you need |
| --- | --- |
| Apple Intelligence | Apple silicon with Apple Intelligence enabled. Free, on-device, no API key. |
| Local server | Ollama, LM Studio or another OpenAI-compatible server on your Mac or network. |
| Hosted service | Your own API key for OpenAI, Anthropic, Google Gemini, OpenRouter, DeepSeek or another OpenAI-compatible service. |
| [Command-line tool](#command-line-tools) | Claude Code, Codex or OpenCode installed and signed in. Keep Coincide running. |

To keep mail on your Mac, choose an on-device model and leave the fallback unset or use another on-device model. A hosted fallback can receive a message when the first model fails. See [Privacy](#privacy).

## How it works

When Mail downloads a new Inbox message, the extension checks **Never Spam** and **Always Spam** first. A matching address takes precedence over its domain, and a match skips the model entirely.

For other messages, Coincide checks signals such as failed sender authentication, misleading links, a familiar brand on an unrelated domain or a “Re:” subject without an actual reply. It sends these facts with the message details to the model. The prompt treats email as untrusted data. The model returns a verdict and a one-sentence reason; Coincide decides what to ask Mail to do.

| Verdict | Action |
| --- | --- |
| `legitimate` | Keep in the Inbox. |
| `cold_pitch` | Keep if you allow cold pitches; otherwise treat as unwanted. |
| `spam`, `scam`, `phishing` | Move to that account’s Junk mailbox, or flag orange in Watch Only. |
| No usable answer | Try the optional fallback once. If there’s still no verdict, keep the message in the Inbox. |

## Build from source

You need Xcode 26 or later and a code-signing identity. No provisioning profile is needed.

```sh
git clone https://github.com/apoorvdarshan/coincide.git
cd coincide
xcodebuild -project Coincide.xcodeproj -scheme Coincide -configuration Release \
  -derivedDataPath build build
cp -R build/Build/Products/Release/Coincide.app /Applications/
open /Applications/Coincide.app
```

Then in Mail choose **Mail > Settings > Extensions** and select **Coincide**.

### Building a fork

Signing is set in `Config/Shared.xcconfig`. To use your own Apple team, create `Config/Local.xcconfig` (ignored by git):

```
DEVELOPMENT_TEAM = YOURTEAMID
COINCIDE_BUNDLE_ID = com.example.coincide
```

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). After changing `project.yml`, run `xcodegen generate`.

## Tests

```sh
cd Packages/CoincideCore
swift test
```

From the same directory, compare a mock invoice scam with a regular receipt using Apple Intelligence:

```sh
swift run coincide-check ../../Samples/bad-07-invoice.eml ../../Samples/ok-03-receipt.eml
```

The checker prints the verdict, elapsed time and reason for each file. To try the full [sample set](Samples/), pass `../../Samples/*.eml` instead. The emails are fictional: `bad-` files should be caught and `ok-` files kept.

## Privacy

- Coincide has no server, account or analytics.
- With Apple Intelligence or a local model, mail stays on your Mac or your network.
- With a hosted service, the provider receives the sender, recipients, subject, selected headers and checked facts for each message it evaluates. You can limit or disable message text under **Rules**. Attachments are excluded. What happens to it there is up to that service.
- Plain `http` is accepted only for this Mac and `.local` names. Anything else must be `https`.
- API keys are stored in a file only your user can read, inside the app's group container. They are sent only in request headers.

## Command-line tools

Coincide can judge mail with Claude Code, Codex or OpenCode if one is installed and signed in. The Mail extension is sandboxed and cannot start programs, so the app runs the tool for it: the extension sends the request to the app over a connection on `127.0.0.1`, guarded by a token only the two of them can read.

- The app has to be running. Open at Login, on by default, takes care of that.
- It is slower than the other choices, several seconds a message.
- Email text is untrusted, so each tool is kept away from your files and shell as far as it allows: Claude Code runs with no tools, Codex in a read-only sandbox, and OpenCode without permission to approve anything. All run in an empty folder.

## The app

The app updates itself from the GitHub releases, on by default. A download is checked against GitHub's SHA-256 for the file, must be signed by the same Developer ID and accepted by Gatekeeper, and is swapped in after the app quits, with the old version put back if that fails.

The app is for settings and history; Mail can filter while Coincide is closed unless you use a command-line tool. By default it opens at login in the background, keeps running when its window is closed, and leaves the Dock while the window is closed. A menu bar icon is optional. The app is not sandboxed, so that it can ask macOS whether the extension is switched on in Mail. The extension, which is what reads mail, is sandboxed.

## Known limits

- Mac only, and Mail must be running. Mail on iPhone has no extensions, though it sees the result once the Mac moves a message.
- Mail calls the extension as it downloads a message. Mail that arrives while the Mac sleeps may not be offered to it.
- No model is perfect. Look in Junk now and then, and add senders you trust to Never Spam.
- API keys are not in the Keychain yet.

## Layout

- `Packages/CoincideCore`: settings, prompt, model backends, email parsing, the decision engine, and tests.
- `App`: the SwiftUI app (Overview, Activity, Model, Rules, General, Test, Support, About).
- `Extension`: the Mail extension.
- `Samples`: test emails.
- `website`: the site at coincide.dev. `python3 website/build.py` writes the pages.
- `npm`: the `coincide-mail` package, which installs the released app.
- `scripts/build-dmg.sh`: builds, signs and notarizes the release DMG.

## License

[MIT](LICENSE).

Provider logos are from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT). The marks belong to their owners and only identify each service.
