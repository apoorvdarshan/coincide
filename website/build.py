#!/usr/bin/env python3
"""Writes the static pages into public/. Run after changing copy: python3 website/build.py"""
import datetime
import pathlib

OUT = pathlib.Path(__file__).parent / "public"
SITE = "https://coincide.dev"
REPO = "https://github.com/apoorvdarshan/coincide"
DMG = REPO + "/releases/latest/download/Coincide.dmg"
TODAY = datetime.date.today().isoformat()
UPDATED = "December 5, 2026"

ICONS = {
    "bin": '<path d="M4 7h16M9 7V5h6v2m-8 0 1 12h8l1-12" />',
    "octagon": '<path d="M8.5 3h7L21 8.5v7L15.5 21h-7L3 15.5v-7zM12 8v5m0 3h.01" />',
    "shield": '<path d="M12 3 5 6v6c0 4 3 7 7 9 4-2 7-5 7-9V6zM12 9v4m0 3h.01" />',
    "megaphone": '<path d="M4 10v4h3l8 4V6l-8 4zm14-1a4 4 0 0 1 0 6" />',
    "branch": '<path d="M7 4v16M7 9c6 0 10 0 10 6m0 0-3-2m3 2 2-3" />',
    "pen": '<path d="M4 20h4L19 9l-4-4L4 16zM14 6l4 4" />',
    "flag": '<path d="M5 21V4h11l-2 4 2 4H5" />',
    "list": '<path d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01" />',
    "clock": '<path d="M12 7v5l3 2m6-2a9 9 0 1 1-18 0 9 9 0 0 1 18 0" />',
    "lock": '<path d="M7 11V8a5 5 0 0 1 10 0v3M5 11h14v9H5z" />',
    "download": '<path d="M12 4v11m0 0-4-4m4 4 4-4M5 20h14" />',
    "github": '<path d="M9 19c-4 1.5-4-2-6-2m12 5v-3.5c0-1 .1-1.4-.5-2 2.8-.3 5.5-1.4 5.5-6a4.6 4.6 0 0 0-1.3-3.2 4.2 4.2 0 0 0-.1-3.2s-1.1-.3-3.5 1.300a12 12 0 0 0-6 0C6.700 3.700 5.600 4 5.600 4a4.200 4.200 0 0 0-.1 3.200A4.600 4.600 0 0 0 4 10.500c0 4.600 2.700 5.700 5.500 6-.6.600-.6 1.200-.5 2V22" />',
}


def icon(name):
    return f'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{ICONS[name]}</svg>'


def page(path, title, description, body, schema=""):
    url = SITE + ("/" if path == "index" else f"/{path}")
    html = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Coincide">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/og.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:creator" content="@apoorvdarshan">
<meta name="theme-color" content="#8b1e2d">
<link rel="icon" type="image/png" href="/icon.png">
<link rel="apple-touch-icon" href="/icon.png">
<link rel="stylesheet" href="/styles.css">
{schema}
</head>
<body>
<header class="site"><div class="wrap">
  <a class="brand" href="/"><img src="/icon.png" alt="" width="34" height="34">Coincide</a>
  <nav class="main" aria-label="Main">
    <a href="/#catches">What it catches</a>
    <a href="/#models">Models</a>
    <a href="/#install">Install</a>
    <a href="/#faq">FAQ</a>
    <a href="{REPO}">GitHub</a>
  </nav>
  <a class="btn primary small" href="{DMG}">Download</a>
</div></header>
<main>
{body}
</main>
<footer class="site"><div class="wrap">
  <a class="brand" href="/" style="font-size:1.05rem"><img src="/icon.png" alt="" width="26" height="26" style="width:26px;height:26px">Coincide</a>
  <a href="/privacy">Privacy</a>
  <a href="/terms">Terms</a>
  <a href="{REPO}">GitHub</a>
  <a href="{REPO}/issues/new">Report a bug</a>
  <a href="https://x.com/apoorvdarshan">X</a>
  <a href="https://www.instagram.com/apoorvxi">Instagram</a>
  <a href="https://ko-fi.com/apoorvdarshan">Ko-fi</a>
  <span class="right">Made by <a href="https://apoorvdarshan.com">Apoorv Darshan</a></span>
</div></footer>
</body>
</html>
"""
    (OUT / f"{path}.html").write_text(html)


def card(glyph, title, text):
    return f'<div class="card"><div class="glyph">{icon(glyph)}</div><h3>{title}</h3><p>{text}</p></div>'


def tile(logo, name):
    return f'<li><span class="tile"><img src="/{logo}.svg" alt="" width="20" height="20"></span>{name}</li>'


FAQ = [
    ("Is it really free?", "Yes. Coincide is free and open source. With Apple Intelligence or a local model there is nothing to pay at all. With a hosted service you pay that service for what your own key uses."),
    ("Does my mail leave my Mac?", "Only if you choose a model that runs somewhere else. Apple Intelligence, Ollama and LM Studio keep every message on your Mac or your network. A hosted service or a command-line tool receives each new message's sender, subject, a few headers and, unless you turn it off, its text."),
    ("Which mail accounts does it work with?", "Every account you have in Apple Mail: iCloud, Gmail, Outlook, Exchange, Fastmail or your own server. Mail itself does the moving, so Coincide never needs your account password."),
    ("Does it work on iPhone?", "Mail on iPhone has no extensions, so the filtering happens on your Mac. Once the Mac moves a message to Junk, your iPhone shows it in Junk too, because the move happens on the mail server."),
    ("What if it gets one wrong?", "Open Activity to see why it decided what it did, then add the sender to Never Spam with one click. You can also start in Watch Only, which flags unwanted mail and moves nothing, until you trust it."),
    ("What happens when the model is down?", "The message stays in your Inbox. Nothing is ever moved on a failed or unreadable answer. You can also set a fallback model that is asked when the first one fails."),
    ("Why is the app not sandboxed?", "So it can ask macOS whether the extension is switched on in Mail and run command-line tools for you. The Mail extension, which is the only part that reads your mail, is sandboxed."),
    ("Which Macs does it run on?", "Any Mac on macOS 26 or later. Apple Intelligence needs Apple silicon and has to be turned on in System Settings. The other models work without it."),
]

faq_html = "\n".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in FAQ)
faq_schema = ",".join(
    '{"@type":"Question","name":"%s","acceptedAnswer":{"@type":"Answer","text":"%s"}}' % (q.replace('"', '\\"'), a.replace('"', '\\"'))
    for q, a in FAQ
)

home = f"""
<section class="hero"><div class="wrap">
  <img class="seal" src="/icon.png" alt="Coincide" width="112" height="112">
  <h1>Spam stops at the seal.</h1>
  <p class="lede">Coincide is an open-source spam filter for Apple Mail. An AI model reads each new message and moves spam, scams, phishing and cold pitches to Junk. You choose the model, including one that never leaves your Mac.</p>
  <div class="cta">
    <a class="btn primary" href="{DMG}">{icon("download")}Download for Mac</a>
    <a class="btn" href="{REPO}">{icon("github")}View on GitHub</a>
  </div>
  <p class="fine">Free and open source. Requires macOS 26 or later.</p>
  <picture>
    <img class="shot" src="/shots/overview-dark.png" alt="The Coincide app showing that mail is being filtered, linked to Mail, with counts for the last seven days" width="1600" height="1128">
  </picture>
</div></section>

<section id="catches" class="tint"><div class="wrap">
  <div class="head"><span class="eyebrow">What it catches</span><h2>The mail a normal junk filter lets through.</h2>
  <p>Old filters count words. Coincide reads the message the way you would, and checks the facts a scammer can't easily fake.</p></div>
  <div class="grid four">
    {card("bin", "Spam", "Bulk junk, pills, gambling, fake giveaways and newsletters you never signed up for.")}
    {card("octagon", "Scams", "Fake invoices, job offers that want your bank details, blackmail, lottery wins and crypto schemes.")}
    {card("shield", "Phishing", "Fake sign-in, delivery and payment notices pretending to be a company you know.")}
    {card("megaphone", "Cold pitches", "Sales, SEO, guest-post and outreach mail from strangers, even the polite ones. Turn this off if you want them.")}
  </div>
</div></section>

<section id="how"><div class="wrap"><div class="grid two">
  <div>
    <div class="head" style="margin-bottom:28px"><span class="eyebrow">How it works</span><h2>It works inside Mail, the moment mail arrives.</h2></div>
    <ol class="steps">
      <li><div><strong>Mail hands over the message</strong><span>Coincide is a Mail extension, so Mail calls it as each message downloads.</span></div></li>
      <li><div><strong>Coincide checks the facts</strong><span>A famous name on an unrelated address, failed sender checks, links that lead somewhere else, a faked "Re:".</span></div></li>
      <li><div><strong>The model decides</strong><span>It answers legitimate, cold pitch, spam, scam or phishing, with a one-sentence reason.</span></div></li>
      <li><div><strong>Unwanted mail goes to Junk</strong><span>On every device, because the move happens on your mail server. Anything uncertain stays put.</span></div></li>
    </ol>
  </div>
  <img class="shot" style="margin:0" src="/shots/rules-dark.png" alt="The Rules page: move to Junk or watch only, and what to catch" width="1600" height="1128" loading="lazy">
</div></div></section>

<section id="models" class="tint"><div class="wrap">
  <div class="head"><span class="eyebrow">Models</span><h2>Your mail, your choice of model.</h2>
  <p>Start free with the model already on your Mac. Switch whenever you like, and set a fallback for when the first one is down.</p></div>
  <div class="models">
    <div class="card"><h3>On your Mac</h3><p>Free and private. No email leaves your Mac or network.</p><ul>
      <li><span class="tile">{icon("lock")}</span>Apple Intelligence</li>
      {tile("logo-ollama", "Ollama")}
      {tile("logo-lmstudio", "LM Studio")}
    </ul></div>
    <div class="card"><h3>With your own key</h3><p>Bring a key for any of these, or any OpenAI-compatible server.</p><ul>
      {tile("logo-openai", "OpenAI")}
      {tile("logo-anthropic", "Anthropic")}
      {tile("logo-gemini", "Google Gemini")}
      {tile("logo-openrouter", "OpenRouter")}
      {tile("logo-deepseek", "DeepSeek")}
    </ul></div>
    <div class="card"><h3>Command-line tools</h3><p>Already signed in to one of these? Coincide can use it, with no key to enter.</p><ul>
      {tile("logo-claude", "Claude Code")}
      {tile("logo-codex", "Codex")}
      {tile("logo-opencode", "OpenCode")}
    </ul></div>
  </div>
  <img class="shot" src="/shots/model-dark.png" alt="The Model page listing Apple Intelligence, Ollama, LM Studio, OpenAI, Anthropic and Google Gemini" width="1600" height="1155" loading="lazy">
</div></section>

<section id="features"><div class="wrap">
  <div class="head"><span class="eyebrow">In control</span><h2>It tells you why, and you can overrule it.</h2></div>
  <div class="grid three">
    {card("clock", "A reason for every message", "Activity lists every decision with the model's one-line reason. It stays on your Mac.")}
    {card("pen", "Rules in plain words", "Write what you count as unwanted: “Recruiter outreach is unwanted. Anything from my bank is fine.”")}
    {card("list", "Never and Always lists", "Senders and whole domains that skip the model. Add one from Activity with a click.")}
    {card("flag", "Watch Only", "Flags what it would move and moves nothing, so you can check its work first.")}
    {card("branch", "A fallback model", "A second model is asked when the first one fails, is over its limit or takes too long.")}
    {card("lock", "Nothing collected", "No account, no server of ours, no analytics. Your settings, keys and history stay on your Mac.")}
  </div>
</div></section>

<section id="install" class="tint"><div class="wrap">
  <div class="head"><span class="eyebrow">Install</span><h2>Three ways to get it.</h2>
  <p>Every build is signed and checked by Apple. After installing, open Mail, choose <strong>Mail &rsaquo; Settings &rsaquo; Extensions</strong> and select <strong>Coincide</strong>.</p></div>
  <div class="install">
    <div class="card"><h3>Download</h3><p>Open the disk image and drag Coincide to Applications.</p>
      <a class="btn primary" href="{DMG}">{icon("download")}Coincide.dmg</a></div>
    <div class="card"><h3>Homebrew</h3><p>Installs it and keeps it up to date with your other apps.</p>
      <pre>brew install --cask apoorvdarshan/tap/coincide</pre></div>
    <div class="card"><h3>npm</h3><p>Downloads the same signed app and puts it in Applications.</p>
      <pre>npm install -g coincide-mail</pre></div>
  </div>
</div></section>

<section id="faq"><div class="wrap narrow">
  <div class="head"><span class="eyebrow">Questions</span><h2>Good to know.</h2></div>
  {faq_html}
</div></section>

<section class="closing tint"><div class="wrap">
  <img class="seal" src="/icon.png" alt="" width="84" height="84">
  <h2>Take your Inbox back.</h2>
  <p class="lede" style="margin:14px auto 0">Free, open source, and yours to read line by line.</p>
  <div class="cta"><a class="btn primary" href="{DMG}">{icon("download")}Download for Mac</a><a class="btn" href="{REPO}">{icon("github")}Star on GitHub</a></div>
</div></section>
"""

schema = f"""<script type="application/ld+json">{{"@context":"https://schema.org","@graph":[
{{"@type":"SoftwareApplication","name":"Coincide","operatingSystem":"macOS 26 or later","applicationCategory":"UtilitiesApplication","description":"Open-source AI spam filter for Apple Mail.","url":"{SITE}/","downloadUrl":"{DMG}","offers":{{"@type":"Offer","price":"0","priceCurrency":"USD"}},"author":{{"@type":"Person","name":"Apoorv Darshan","url":"https://apoorvdarshan.com"}}}},
{{"@type":"FAQPage","mainEntity":[{faq_schema}]}}]}}</script>"""

page("index", "Coincide: an open-source AI spam filter for Apple Mail",
     "Coincide reads each new message in Apple Mail with an AI model you choose and moves spam, scams, phishing and cold pitches to Junk. Free and open source.", home, schema)

privacy = f"""
<div class="doc"><div class="wrap narrow">
<h1>Privacy Policy</h1>
<p class="updated">Last updated {UPDATED}</p>
<p>Coincide is a spam filter for Apple Mail that runs on your Mac. This page says exactly what happens to your mail and your data.</p>

<h2>The short version</h2>
<ul>
<li><strong>We collect nothing.</strong> Coincide has no account, no server of ours and no analytics. We never see your mail, your settings or your keys.</li>
<li><strong>Your mail goes only where you send it.</strong> The model you pick is the only thing that reads a message, and you choose whether that model runs on your Mac or somewhere else.</li>
</ul>

<h2>What the model sees</h2>
<p>For each new message in your Inbox, Coincide gives the chosen model the sender, the recipients, the subject, a few delivery headers and, unless you turn it off under Rules, the first part of the message text. Attachments are never sent.</p>
<ul>
<li><strong>Apple Intelligence:</strong> the message is judged on your Mac. Nothing leaves it.</li>
<li><strong>Ollama, LM Studio or another server on your Mac or network:</strong> the message goes to that server and no further.</li>
<li><strong>A hosted service with your own key</strong> (OpenAI, Anthropic, Google Gemini, OpenRouter, DeepSeek or another address you enter): the message is sent to that service. What it does with the message is governed by its own privacy policy, not this one.</li>
<li><strong>A command-line tool</strong> (Claude Code, Codex or OpenCode): the message is passed to that tool on your Mac, which sends it wherever that tool normally sends its work.</li>
</ul>

<h2>What stays on your Mac</h2>
<ul>
<li><strong>Settings and your own rules.</strong></li>
<li><strong>API keys</strong>, in a file only your user account can read. They are sent only to the service they belong to.</li>
<li><strong>Activity:</strong> the sender, subject, verdict and reason for the most recent messages checked. You can clear it at any time.</li>
</ul>
<p>All of this lives in the app's own folder on your Mac. Deleting the app's data removes it.</p>

<h2>Network connections Coincide makes</h2>
<ul>
<li>To the model you chose, to judge mail and to list its models when you click Connect.</li>
<li>Nothing else. The app does not check in with us.</li>
</ul>

<h2>This website</h2>
<p>coincide.dev is a static site served by Cloudflare. It sets no cookies and runs no analytics or tracking scripts. Cloudflare, like any host, processes your IP address to deliver the page. Downloads are served by GitHub.</p>

<h2>Children</h2>
<p>Coincide is a general-purpose tool and is not directed at children.</p>

<h2>Changes</h2>
<p>If this policy changes, the new version will be posted here with a new date. The app is open source, so you can check any of this against the <a href="{REPO}">code</a>.</p>

<h2>Contact</h2>
<p>Questions: <a href="mailto:apoorvdarshan@gmail.com">apoorvdarshan@gmail.com</a>, or open an issue on <a href="{REPO}/issues">GitHub</a>.</p>
</div></div>
"""
page("privacy", "Privacy Policy - Coincide",
     "Coincide collects nothing. Your mail goes only to the model you choose, and your settings, keys and history stay on your Mac.", privacy)

terms = f"""
<div class="doc"><div class="wrap narrow">
<h1>Terms</h1>
<p class="updated">Last updated {UPDATED}</p>
<p>These terms cover your use of the Coincide app and this website. By using either, you agree to them.</p>

<h2>The app</h2>
<p>Coincide is free software. Its source code is public on <a href="{REPO}">GitHub</a>, and your rights to use, copy and change that code are set by the license in that repository.</p>

<h2>What Coincide does, and its limits</h2>
<p>Coincide asks an AI model whether each new message is unwanted and, depending on your settings, moves it to Junk. No model is perfect. It will sometimes miss unwanted mail and will sometimes move mail you wanted.</p>
<ul>
<li><strong>Check your Junk mailbox</strong> now and then, especially when you are expecting something important.</li>
<li><strong>You are responsible</strong> for the settings you choose, including which model reads your mail.</li>
</ul>

<h2>Other services</h2>
<p>If you connect a hosted AI service or a command-line tool, your use of it is covered by that provider's terms and pricing. You are responsible for any charges on your own keys and plans.</p>

<h2>No warranty</h2>
<p>Coincide is provided as is, without warranty of any kind. To the extent the law allows, the author is not liable for lost or misfiled mail, missed messages, charges from other services, or any other damage arising from its use.</p>

<h2>Trademarks</h2>
<p>Apple, Mail and Apple Intelligence are trademarks of Apple Inc. Other product names and logos belong to their owners and are shown only to identify the services Coincide can connect to. Coincide is not affiliated with or endorsed by any of them.</p>

<h2>Changes</h2>
<p>These terms may be updated. The current version is always on this page.</p>

<h2>Contact</h2>
<p><a href="mailto:apoorvdarshan@gmail.com">apoorvdarshan@gmail.com</a></p>
</div></div>
"""
page("terms", "Terms - Coincide", "The terms for using the Coincide app and website.", terms)

page("404", "Page not found - Coincide", "That page does not exist.",
     '<div class="doc"><div class="wrap narrow"><h1>Page not found</h1><p>That page does not exist. <a href="/">Go to the home page.</a></p></div></div>')

# The app's updater reads this file. scripts/release notes: update website/latest.json at each release.
(OUT / "latest.json").write_text((pathlib.Path(__file__).parent / "latest.json").read_text())
(OUT / "robots.txt").write_text(f"User-agent: *\nAllow: /\n\nSitemap: {SITE}/sitemap.xml\n")
urls = "".join(f"<url><loc>{SITE}{p}</loc><lastmod>{TODAY}</lastmod></url>" for p in ("/", "/privacy", "/terms"))
(OUT / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>\n')
print("built", sorted(p.name for p in OUT.glob("*.html")))
