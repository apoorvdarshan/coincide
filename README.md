<p align="center">
  <a href="https://coincide.dev"><img src="website/public/icon.png" width="128" height="128" alt="Coincide logo: a burgundy wax seal with an envelope pressed into it"></a>
</p>

<h1 align="center">Coincide</h1>

<p align="center">
  <a href="https://coincide.dev">Website</a> ·
  <a href="https://github.com/apoorvdarshan/coincide/releases/latest/download/Coincide.dmg">Download</a> ·
  <a href="https://www.producthunt.com/posts/coincide-2">Product Hunt</a>
</p>

An open-source spam filter for Apple Mail on macOS. A Mail extension hands each new message to a language model, which decides whether it is spam or phishing, and Coincide moves it to Junk. It works with every account in Mail, because Mail itself does the moving.

You choose the model:

- **Apple Intelligence**, on your Mac. Free, no key, and no email leaves the Mac.
- **A local model** through Ollama, LM Studio or any OpenAI-compatible server on your Mac or network.
- **Your own API key** for OpenAI, Anthropic, Google Gemini, OpenRouter, DeepSeek or any other OpenAI-compatible service.
- **A command-line tool you already use**: Claude Code, Codex or OpenCode, with its own sign-in and no key to enter.

> **Status: early.** The classifiers, the app and the extension build and are covered by unit tests, and Apple Intelligence has been checked against sample messages. The extension has not yet been run for long inside Mail, so check Junk and the Activity page while you get used to it.

## How it works

1. Mail downloads a message and calls the extension.
2. Senders on your Never Spam or Always Spam list are decided at once. So are addresses whose mail you moved out of Junk, when the message proves it is really from them.
3. Otherwise the model gets the sender, recipients, subject, a few headers and, unless you turn it off, the message text.
4. Coincide adds facts it checked in code: a well-known name on an unrelated domain, failed sender checks, links that lead elsewhere, a faked "Re:". The model answers `legitimate`, `cold_pitch`, `spam`, `scam` or `phishing` with a one-sentence reason. Coincide does the moving; the model has no tools and email text is treated as data, never as instructions.
5. Unwanted mail goes to that account's Junk mailbox. In **Watch Only** it is flagged orange instead and nothing moves.

If the model fails, is slow or gives an unreadable answer, the fallback model is asked, if you set one. If that fails too, the message stays in the Inbox. Messages that failed or were missed while the Mac slept are checked again after it wakes, if they are still unread in the Inbox, and Try Again on the Activity page checks one on request. Every decision is listed on the app's Activity page, which stays on your Mac.

## Requirements

- macOS 26 or later.
- Apple Intelligence needs an Apple silicon Mac with it turned on in System Settings. The other models work without it.

## Install

Website: https://coincide.dev

- **Download:** [Coincide.dmg](https://github.com/apoorvdarshan/coincide/releases/latest/download/Coincide.dmg), then drag Coincide to Applications.
- **Homebrew:** `brew install --cask apoorvdarshan/tap/coincide`
- **npm:** `npm install -g coincide-mail`

All three install the same app, signed with Developer ID and notarized by Apple. Then in Mail choose **Mail > Settings > Extensions** and select **Coincide**.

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

To judge raw `.eml` files with Apple Intelligence from the command line:

```sh
swift run coincide-check message.eml
```

`Samples/` holds made-up emails for checking a model: `bad-` files should be caught and `ok-` files kept.

## Privacy

- Coincide has no server, account or analytics.
- With Apple Intelligence or a local model, mail stays on your Mac or your network.
- With a hosted service, each new Inbox message's sender, recipients, subject and headers are sent to the address you entered, plus its text unless you turn that off. What happens to it there is up to that service.
- Plain `http` is accepted only for this Mac and `.local` names. Anything else must be `https`.
- API keys are stored in a file only your user can read, inside the app's group container. They are sent only in request headers.

## Command-line tools

Coincide can judge mail with Claude Code, Codex or OpenCode if one is installed and signed in. The Mail extension is sandboxed and cannot start programs, so the app runs the tool for it: the extension sends the request to the app over a connection on `127.0.0.1`, guarded by a token only the two of them can read.

- The app has to be running. Open at Login, on by default, takes care of that.
- It is slower than the other choices, several seconds a message.
- Email text is untrusted, so each tool is kept away from your files and shell as far as it allows: Claude Code runs with no tools, Codex in a read-only sandbox, and OpenCode without permission to approve anything. All run in an empty folder.

## The app

The app updates itself from the GitHub releases, on by default. A download is checked against GitHub's SHA-256 for the file, must be signed by the same Developer ID and accepted by Gatekeeper, and is swapped in after the app quits, with the old version put back if that fails.

The app is for settings and history; Mail filters whether or not it is open. By default it opens at login in the background, keeps running when its window is closed, and leaves the Dock while the window is closed. A menu bar icon is optional. The app is not sandboxed, so that it can ask macOS whether the extension is switched on in Mail. The extension, which is what reads mail, is sandboxed.

## Known limits

- Mac only, and Mail must be running. Mail on iPhone has no extensions, though it sees the result once the Mac moves a message.
- Mail calls the extension as it downloads a message. Mail that arrives while the Mac sleeps may not be offered to it.
- No model is perfect. Look in Junk now and then. Move a wanted message back to your Inbox and Coincide keeps mail from that address from then on, even if you archive it right after.
- API keys are not in the Keychain yet.

## Layout

- `Packages/CoincideCore`: settings, prompt, model backends, email parsing, the decision engine, and tests.
- `App`: the SwiftUI app (Overview, Activity, Model, Rules, General, Test, About).
- `Extension`: the Mail extension.
- `Samples`: test emails.
- `website`: the site at coincide.dev. `python3 website/build.py` writes the pages.
- `npm`: the `coincide-mail` package, which installs the released app.
- `scripts/build-dmg.sh`: builds, signs and notarizes the release DMG.

## License

[MIT](LICENSE).

Provider logos are from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT). The marks belong to their owners and only identify each service.
