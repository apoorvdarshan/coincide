# Coincide: facts for website copy

Everything on the site must be true to this sheet. If a fact is not here, do not claim it.

## What it is
- Coincide is a free, open-source spam filter for Apple Mail on the Mac. Site: https://coincide.dev. Source: https://github.com/apoorvdarshan/coincide. Made by Apoorv Darshan.
- It is a Mac app that contains a Mail extension. Mail calls the extension as each new Inbox message downloads. A language model you choose decides what the message is, and Coincide tells Mail to move unwanted mail to that account's Junk mailbox.
- Requires macOS 26 or later. Universal (Apple silicon and Intel). Signed with Developer ID and notarized by Apple.
- Works with every account set up in Apple Mail, because Mail does the moving. It never needs the account password. Because the move happens on the mail server (for IMAP, iCloud, Gmail, Exchange accounts), other devices show the message in Junk too.
- Mail on iPhone and iPad has no extensions. Filtering happens on the Mac, and Mail must be running there.
- Mail offers a message to the extension when it downloads it. Mail that arrives while the Mac is asleep may not be offered. This is a Mail limit, not specific to Coincide.

## Verdicts
- Five verdicts: legitimate, cold pitch, spam, scam, phishing. Each comes with a one-sentence reason.
- spam: bulk junk, pills, gambling, adult, crypto promotions, fake giveaways, newsletters never signed up for.
- scam: advance-fee and inheritance stories, fake invoices and payment requests, fake job offers, investment and crypto schemes, romance, lottery wins, gift-card requests, fake support numbers, blackmail ("I recorded you").
- phishing: pretends to be a real company, colleague or service to steal a password, code or card details, or to get a link or attachment opened. Fake sign-in, account-suspended, payment-failed, delivery-failed, document-shared notices.
- cold pitch: unsolicited sales and outreach from strangers: lead generation, SEO, web design, app development, outsourcing, backlink and guest-post requests, sponsorship pitches, investor or partnership feelers, mass recruiter mail, and directories or launch sites that list a person's project without asking and then ask them to claim it, add a badge or pay for placement (notices from platforms the person chose to use stay legitimate). Catching cold pitches can be switched off; the other three are always caught.
- legitimate includes: personal mail, replies in a conversation, receipts, account and security notices from services you use, newsletters and promotions you plausibly signed up for, an employer replying to your own job application, and users of your own product writing with a bug or question.

## Facts checked in code (given to the model)
- A well-known brand name in the sender's display name while the address is on an unrelated domain.
- Sent from a free personal mail address.
- Reply-To on a different domain than the sender.
- SPF, DKIM, DMARC results: failures, or all three passing. Bulk mail that fails SPF or DKIM and passes no check is pointed out as likely spam.
- Where links lead, and whether that differs from the sender's site; raw-number addresses and look-alike characters.
- A real reply inside an existing thread, versus a subject that starts with "Re:" but is not a reply to anything.
- An unsubscribe header, meaning bulk mail.

## Safety behaviour
- If the model fails, times out or gives an unreadable answer, the message stays in the Inbox. Nothing is moved on a failed answer.
- A failed message shows as Not Checked in Activity. Try Again there finds it in the Inbox (Mail must be open), asks the model again and acts on the answer. Messages that failed in the last 24 hours are also tried again on their own after the Mac wakes fully, if they are still unread in the Inbox: one try per wake, up to three. Unread Inbox messages that arrived while the Mac slept and have no decision are found a few minutes after it wakes and checked the same way. That needs the Coincide app running and permission to control Mail.
- Email text is treated as untrusted data. The model only returns a verdict; Coincide's code does the moving. The model has no tools.
- Default is Move to Junk. Watch Only mode flags unwanted mail orange and moves nothing.
- No model is perfect. People should look in Junk now and then.

## Models
- Apple Intelligence: on the Mac, free, no key, nothing leaves the Mac. Needs Apple silicon and Apple Intelligence turned on in System Settings. Reads about the first 3,000 characters of a message (less if that does not fit in the model) and declines some kinds of mail; those stay in the Inbox and show as Not Checked.
- Ollama (default address http://localhost:11434/v1) and LM Studio (http://localhost:1234/v1): local models through their OpenAI-compatible servers. No key needed. Mail stays on the Mac or local network.
- Your own API key: OpenAI, Anthropic, Google Gemini, OpenRouter, DeepSeek, or any OpenAI-compatible server address. The person types or picks the model name; a Connect button loads the service's model list. Coincide does not recommend specific model names.
- Command-line tools: Claude Code, Codex, OpenCode, if installed and signed in. No key to enter; they use their own sign-in and plan. The app runs the tool for the extension through a token-guarded connection on 127.0.0.1. They take several seconds a message and need the Coincide app running. Claude Code runs with no tools, Codex in a read-only sandbox, OpenCode without permission to approve anything; all run in an empty folder.
- Fallback model: a second model asked when the first fails, is over its limit, or times out.
- Plain http is accepted only for this Mac and .local names; everything else must be https.
- Measured: Apple Intelligence took about 1 to 5 seconds a message on an M4 Mac. Command-line tools took 4 to 8 seconds in one test. Do not quote other speeds.
- A 20-email made-up test set (11 unwanted, 9 wanted) was sorted correctly by Apple Intelligence. This is a small test; do not present it as an accuracy rate.

## What the model receives
- Sender, recipients, subject, a few delivery headers, the code-checked facts, and (unless switched off under Rules) the first part of the message text, up to a length the person sets (default 4,000 characters). Attachments are never sent.

## The app
- Pages: Overview (on/off switch, linked-to-Mail status, counts for the last 7 days, recent decisions), Activity (every decision with its reason; search and filters; add a sender to Never Spam or Always Spam), Scan Mail, Subscriptions, Model, Rules, General, Test, Support, About.
- Rules: Move to Junk or Watch Only; cold pitches on or off; your own rules in plain sentences, kept as a list where each rule is added on its own and has an on/off switch (a rule switched off is not sent to the model); Never Spam and Always Spam lists of addresses or domains (an address wins over its domain); whether to send message text.
- Test page: paste a message's raw source or open an .eml file and see the verdict. Nothing is moved.
- General: appearance (System, Light, Dark); open at login (on by default, starts in the background); optional menu bar icon; Dock icon shows while the window is open; automatic updates (on by default).
- Updates: the app updates itself from its GitHub releases. It learns of a new version from a small file on coincide.dev (falling back to GitHub), and the download always comes from the GitHub release. A download is checked against a SHA-256 checksum, must be signed by the same Developer ID and accepted by Gatekeeper, and is swapped in after the app quits.
- Activity history is kept on the Mac only (most recent 500 decisions).

## Privacy
- No account, no server of Coincide's, no analytics. Settings, API keys and history stay on the Mac. API keys are stored in a file only the person's user account can read.
- That is the app. The website, coincide.dev, uses Cloudflare Web Analytics (no cookies, nothing stored on the device, totals only) and a footer visitor counter. Never say the website has no analytics.
- With a hosted service, what happens to the mail there is governed by that service.
- The app is not sandboxed, so it can ask macOS whether the extension is on and run command-line tools. The incoming Mail extension is sandboxed.
- Scan Mail runs only on request. Select folders, dates, sender and unread status. Review and confirm changes. Watch Only suggests orange flags. Subscriptions only uses headers locally.
- Subscriptions detects list headers in incoming and manually scanned mail. Users can protect lists and confirm single or bulk one-click unsubscribe requests. Only eligible first-party HTTPS endpoints are contacted. Clear Records removes subscription and scan records.

## Install
- Download: https://github.com/apoorvdarshan/coincide/releases/latest/download/Coincide.dmg, drag to Applications.
- Homebrew: `brew install --cask apoorvdarshan/tap/coincide`
- npm: `npm install -g coincide-mail` (downloads the same signed app, checks its checksum, copies it to Applications). Commands: `coincide-mail`, `coincide-mail update`, `coincide-mail uninstall`.
- Then: open Mail, choose Mail > Settings > Extensions, select Coincide. The app's Overview shows "Linked to Mail" once it is on.
- Build from source: Xcode 26 or later, no provisioning profile needed; see the README.

## Not true / do not claim
- No iPhone or iPad app. No Windows or Linux. No Outlook-app or Gmail-web support (only Apple Mail on the Mac).
- No accuracy percentage, no "blocks 99%". No claim of being the best or fastest.
- It never unsubscribes automatically, deletes mail or replies to senders.
- It learns from your corrections without being retrained. On a message in Activity, choose Should Be Spam or Should Be Kept. The newest corrections (up to 25) are shown to the model as examples each time it judges mail, so it judges similar mail your way. A correction does not move the message itself; move it in Mail yourself. Corrections are listed on the Rules page under "Learning from your corrections" and can be removed one by one.
- On by default: "Learn from what I do in Mail" on the Rules page. When you move a message Coincide junked back to your Inbox, that exact address goes on the "Moved out of Junk" list (Rules page, each removable) and its mail is kept from then on, but only when the message proves it is really from there: a DMARC pass, or a DKIM pass for the sender's own domain. Otherwise the model decides. Always Spam wins over it. Moving a message Coincide kept into Junk counts as a correction and takes the address off that list. Both also become corrections shown to the model. Only messages Coincide saw in Junk count. It looks in Junk every few minutes, at the last 3 days of mail, while Coincide and Mail are open. When a message has left Junk, it looks for just that message, in the Inbox of the same account and then in its archive (All Mail on Gmail), and waits up to an hour if the Mac is busy. Mail asks once for permission. If Mail's own junk filter is on, its moves count too. People who used 0.1.8 or 0.2.0 keep the setting they had saved.
- API keys are not in the Keychain.
- Coincide is not affiliated with Apple or any model provider.
- The license is not yet chosen; say "open source" and link the repository, do not name a license.

## Writing rules
- Plain, direct, second person. Short sentences. No hype words (revolutionary, seamless, powerful, cutting-edge, game-changing, unleash). No em dashes. No emoji. No invented statistics, testimonials or user counts.
- Never invent menu names, settings or steps. Only use what is on this sheet.
- UK/US spelling: US.
- Product Hunt: https://www.producthunt.com/posts/coincide-2 (launch day 5 December 2026).
- After Coincide is updated while Mail is open, Mail keeps using the old copy of the extension and checks no mail until Mail is restarted. From 0.1.4 the app notices this and offers to restart Mail. Versions 0.1.1 to 0.1.3 did not, so anyone updated by them must restart Mail once.
