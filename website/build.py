#!/usr/bin/env python3
"""Writes the static pages into public/. Run after changing copy: python3 website/build.py"""
import datetime
import json
import os
import pathlib

OUT = pathlib.Path(__file__).parent / "public"
SITE = "https://coincide.dev"
REPO = "https://github.com/apoorvdarshan/coincide"
DMG = REPO + "/releases/latest/download/Coincide.dmg"
# SITE_DATE previews the site as it will be on a later day.
TODAY = os.environ.get("SITE_DATE") or datetime.date.today().isoformat()
import hashlib
# Changes whenever the stylesheet or script does, so browsers never pair new pages with old styles.
ASSET = hashlib.sha256((OUT / "styles.css").read_bytes() + (OUT / "site.js").read_bytes()).hexdigest()[:10]
UPDATED = "December 5, 2026"
PRIVACY_UPDATED = "January 2, 2027"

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


SECTIONS = [
    ("features", "Features", "What Coincide does, one piece at a time."),
    ("models", "Models", "Every model Coincide can use, and how to set each one up."),
    ("accounts", "Mail accounts", "Using Coincide with the accounts you have in Apple Mail."),
    ("guides", "Guides", "Step-by-step help, from installing to fixing a wrong call."),
    ("spam", "Spam types", "The kinds of unwanted mail, how to spot each, and how Coincide handles it."),
    ("compare", "Compare", "How Coincide differs from other ways to filter mail on a Mac."),
    ("use-cases", "Use cases", "Who Coincide suits, and the settings that fit."),
    ("extras", "Extras", "A game, a bingo card and things to print."),
    ("blog", "Blog", "Notes from building Coincide."),
]


def published(section):
    """The section's page files that are out: a page with a "publish" date stays hidden until that day."""
    files = sorted((pathlib.Path(__file__).parent / "content" / section).glob("*.json"))
    return [f for f in files if json.loads(f.read_text()).get("publish", "") <= TODAY]


SECTIONS = [s for s in SECTIONS if published(s[0])]
SECTION_NAMES = {key: name for key, name, _ in SECTIONS}
PAGES = []  # (path, lastmod) for the sitemap


def esc(text):
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def page(path, title, description, body, schema="", crumbs=None):
    url = SITE + ("/" if path == "index" else f"/{path}")
    if path not in ("404",):
        PAGES.append("/" if path == "index" else f"/{path}")
    crumb_schema = ""
    if crumbs:
        items = ",".join('{"@type":"ListItem","position":%d,"name":"%s","item":"%s"}' % (i + 1, n.replace('"', ""), SITE + u)
                         for i, (n, u) in enumerate([("Home", "/")] + crumbs))
        crumb_schema = '<script type="application/ld+json">{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[%s]}</script>' % items
    nav_links = "".join(f'<a href="/{key}">{name}</a>' for key, name, _ in SECTIONS[:5])
    foot_cols = "".join(f'<a href="/{key}">{name}</a>' for key, name, _ in SECTIONS)
    html = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(title)}</title>
<meta name="description" content="{esc(description)}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Coincide">
<meta property="og:title" content="{esc(title)}">
<meta property="og:description" content="{esc(description)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/og.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Coincide: spam stops at the seal. A Mail window with messages marked Kept, Phishing, Cold pitch and Scam.">
<meta name="twitter:image" content="{SITE}/og.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:creator" content="@apoorvdarshan">
<meta name="theme-color" content="#060607">
<meta name="color-scheme" content="dark">
<link rel="preload" href="/fonts/geist.woff2" as="font" type="font/woff2" crossorigin>
<script>document.documentElement.classList.add("js")</script>
<link rel="icon" type="image/png" href="/icon.png">
<link rel="apple-touch-icon" href="/icon.png">
<link rel="alternate" type="application/rss+xml" title="Coincide blog" href="/feed.xml">
<link rel="stylesheet" href="/styles.css?v={ASSET}">
<script src="/site.js?v={ASSET}" defer></script>
{schema}{crumb_schema}
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header class="site"><div class="wrap">
  <a class="brand" href="/"><img src="/icon.png" alt="" width="34" height="34">Coincide</a>
  <nav class="main" aria-label="Main">{nav_links}<a href="{REPO}">GitHub</a></nav>
  <a class="btn primary small dl" href="{DMG}">Download</a>
  <details class="menu"><summary aria-label="Menu"><span></span><span></span><span></span></summary>
    <nav aria-label="All sections">{foot_cols}<a href="/security">Security</a><a href="/changelog">Changelog</a><a href="{REPO}">GitHub</a></nav>
  </details>
</div></header>
<main id="main">
{body}
</main>
<footer class="site"><div class="wrap">
  <div class="foot-brand"><a class="brand" href="/"><img src="/icon.png" alt="" width="30" height="30">Coincide</a>
    <p>An open-source AI spam filter for Apple Mail.</p>
    <p>Made by <a href="https://apoorvdarshan.com">Apoorv Darshan</a></p>
    <p class="visits"></p></div>
  <nav aria-label="Product"><strong>Product</strong>{foot_cols}</nav>
  <nav aria-label="Project"><strong>Project</strong>
    <a href="{REPO}">Source on GitHub</a><a href="{REPO}/releases">Releases</a><a href="/changelog">Changelog</a>
    <a href="/security">Security</a><a href="{REPO}/issues/new">Report a bug</a></nav>
  <nav aria-label="More"><strong>More</strong>
    <a href="/privacy">Privacy</a><a href="/terms">Terms</a><a href="https://x.com/apoorvdarshan">X</a>
    <a href="https://www.producthunt.com/posts/coincide-2">Product Hunt</a><a href="https://www.instagram.com/apoorvxi">Instagram</a><a href="https://ko-fi.com/apoorvdarshan">Ko-fi</a></nav>
</div></footer>
</body>
</html>
"""
    target = OUT / f"{path}.html"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(html)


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

explore_cards = "".join(f'<a class="card link" href="/{k}"><h3>{n}</h3><p>{d}</p></a>' for k, n, d in SECTIONS)

def msg(sender, subject, why, verdict, junk, extra=""):
    kind = "junk" if junk else "kept"
    more = f' extra" data-sample="{extra}' if extra else ""
    return (f'<li class="msg {kind}{more}" data-kind="{kind}"><span class="from">{sender}</span>'
            f'<span class="tag" data-verdict="{verdict}">{verdict}</span><span class="subj">{subject}</span><span class="why">{why}</span></li>')


inbox = "".join([
    msg("Priya Sharma", "Re: lunch on Friday?", "A real reply in a thread you started.", "Kept", False),
    msg("Account Security Team", "Your account has been limited", "A known name on an unrelated address, and a sign-in link that leads elsewhere.", "Phishing", True),
    msg("GitHub", "Run failed: CI on main", "Sender checks pass and the links lead to its own site.", "Kept", False),
    msg("Mark from GrowthLeads", "Quick question about your app", "A stranger selling SEO backlinks and asking for a call.", "Cold pitch", True),
    msg("Accounts Dept", "Invoice #88213: $399.99 charged today", "A charge you never made, and a phone number to call.", "Scam", True),
    msg("Your bank", "OTP for your transaction", "Sender checks pass and it asks for nothing.", "Kept", False),
    msg("Prize Desk", "You have been selected", "Bulk mail promising a prize you never entered for.", "Spam", True, "spam"),
    msg("Courier Updates", "Your parcel is on hold: pay $2.99", "A small unpaid fee and a link to a site that is not the courier's.", "Phishing", True, "phishing"),
    msg("Dana at a startup", "Re: your application", "A reply to an application you sent.", "Kept", False, "kept"),
])


def col(slug, name, what, example):
    return f'<a href="/features/{slug}"><h3>{name}</h3><p>{what}</p><p class="eg">{example}</p></a>'


def model(slug, logo, name):
    mark = icon("lock") if logo is None else f'<img src="/{logo}.svg" alt="" width="20" height="20">'
    return f'<li><a href="/models/{slug}">{mark}{name}</a></li>'


def count(key):
    pages = len(published(key))
    return f"{pages} page" + ("" if pages == 1 else "s")


index_links = "".join(f'<a href="/{k}"><strong>{n}</strong><span>{d}</span><em>{count(k)}</em></a>' for k, n, d in SECTIONS)

home = f"""
<section class="hero"><div class="wrap">
  <h1>Spam stops at the seal.</h1>
  <p class="lede">Coincide is a spam filter for Apple Mail. An AI model you choose reads each new message and sends spam, scams, phishing and cold pitches to Junk. Free, open source, and it can run entirely on your Mac.</p>
  <div class="actions">
    <a class="btn primary" href="{DMG}">{icon("download")}Download for Mac</a>
    <a class="btn" href="{REPO}">{icon("github")}View source</a>
  </div>
  <p class="fine">Needs macOS 26 or later. Signed and notarized by Apple.</p>

  <div class="stage">
    <div class="mac" aria-label="A demonstration of Coincide sorting an Inbox">
      <div class="mac-bar"><i></i><i></i><i></i><strong>Mail</strong><span class="who"><img src="/icon.png" alt="" width="18" height="18">Coincide is on</span></div>
      <div class="mac-body">
        <div class="side">
          <div class="on inbox">Inbox <b>3</b></div>
          <div class="junk">Junk <b>3</b></div>
          <div class="hide-s">Sent</div>
          <div class="hide-s">Drafts</div>
          <div class="hide-s">Archive</div>
        </div>
        <ul class="list">{inbox}</ul>
      </div>
    </div>
    <div class="try">Send it one:
      <button type="button" data-send="spam">Spam</button>
      <button type="button" data-send="phishing">Phishing</button>
      <button type="button" data-send="kept">A real reply</button>
      <button type="button" data-replay>Replay</button>
    </div>
  </div>
</div></section>

<section id="catches"><div class="wrap">
  <div class="head"><h2>Four kinds of mail it sends to Junk.</h2>
  <p>An ordinary junk filter counts words. Coincide reads the message the way you would, and checks the things a scammer can't easily fake.</p></div>
  <div class="cols">
    {col("spam-filter", "Spam", "Bulk junk, pills, gambling, fake giveaways and newsletters you never signed up for.", "You have been selected for a free prize")}
    {col("scam-detection", "Scams", "Fake invoices, job offers that want your bank details, blackmail and crypto schemes.", "Your subscription renewed for $399.99")}
    {col("phishing-protection", "Phishing", "Fake sign-in, delivery and payment notices pretending to be a company you know.", "Your password expires in 2 hours")}
    {col("cold-pitch-blocker", "Cold pitches", "Sales, SEO and outreach mail from strangers, even the polite ones. Turn this one off if you want them.", "Quick question about your app")}
  </div>
</div></section>

<section id="how"><div class="wrap">
  <div class="head"><h2>What happens to one message.</h2>
  <p>Before the model sees anything, Coincide checks the facts in code. Here is one message, and what it finds.</p></div>
  <div class="inspect">
    <div class="mail-view" aria-label="An example phishing message">
      <dl>
        <dt>From</dt><dd><mark data-n="1">PayPal Support</mark> &lt;help@<mark data-n="1">secure-verify-center.co</mark>&gt;</dd>
        <dt>Reply-To</dt><dd><mark data-n="2">recovery.desk@gmail.com</mark></dd>
        <dt>Subject</dt><dd><mark data-n="3">Re:</mark> Your account has been limited</dd>
      </dl>
      <p>We noticed unusual activity on your account. Confirm your details within 24 hours or it will be closed.</p>
      <p><span class="fake-link">paypal.com/signin</span> <span class="leads">leads to <mark data-n="4">185.203.11.7/login</mark></span></p>
    </div>
    <ol class="facts">
      <li>A well-known name on an address from an unrelated domain.</li>
      <li>Replies go to a different domain, a free personal address.</li>
      <li>Starts with &ldquo;Re:&rdquo; but is not a reply to anything.</li>
      <li>The link leads to a raw-number address, not the sender's site.</li>
      <li>The sender checks (SPF, DKIM, DMARC) failed.</li>
    </ol>
    <div class="ruling"><span class="tag">Phishing</span><p>&ldquo;Pretends to be PayPal to get you to sign in on a site that isn't theirs.&rdquo;</p><span class="to">Moved to Junk</span></div>
  </div>
  <ol class="steps">
    <li><h3>Mail hands it over</h3><p>Coincide is a Mail extension, so Mail calls it as each message downloads.</p></li>
    <li><h3>Coincide checks the facts</h3><p>The sender, the links, the sender checks and whether it is a real reply.</p></li>
    <li><h3>The model decides</h3><p>Legitimate, cold pitch, spam, scam or phishing, with one sentence saying why.</p></li>
    <li><h3>Junk goes to Junk</h3><p>On every device, because the move happens on your mail server. Anything uncertain stays in your Inbox.</p></li>
  </ol>
</div></section>

<section id="app"><div class="wrap">
  <div class="head"><h2>It tells you why, and you can overrule it.</h2></div>
  <div class="showcase">
    <div class="tabs" role="tablist">
      <button role="tab" aria-selected="true" data-shot="overview">Overview</button>
      <button role="tab" aria-selected="false" data-shot="model">Model</button>
      <button role="tab" aria-selected="false" data-shot="rules">Rules</button>
    </div>
    <div class="frame">
      <img data-name="overview" src="/shots/overview-dark.png" alt="The Overview page: mail is being filtered, linked to Mail, with counts for the last seven days" width="1600" height="1128">
      <img data-name="model" hidden src="/shots/model-dark.png" alt="The Model page listing Apple Intelligence, Ollama, LM Studio, OpenAI, Anthropic and Google Gemini" width="1600" height="1155" loading="lazy">
      <img data-name="rules" hidden src="/shots/rules-dark.png" alt="The Rules page: move to Junk or watch only, and what to catch" width="1600" height="1128" loading="lazy">
    </div>
  </div>
  <div class="points">
    <div><h3>A reason for every message</h3><p>Activity lists every decision with the model's one-line reason. It stays on your Mac.</p></div>
    <div><h3>Rules in your own words</h3><p>Write what you count as unwanted: &ldquo;Recruiter outreach is unwanted. Anything from my bank is fine.&rdquo;</p></div>
    <div><h3>Never and Always lists</h3><p>Senders and whole domains that skip the model. Add one from Activity with a click.</p></div>
    <div><h3>Watch Only</h3><p>Flags what it would move and moves nothing, so you can check its work first.</p></div>
    <div><h3>A fallback model</h3><p>A second model is asked when the first one fails, is over its limit or takes too long.</p></div>
    <div><h3>It updates itself</h3><p>New versions are checked against a checksum and Apple's signature before they are installed.</p></div>
  </div>
</div></section>

<section id="models"><div class="wrap">
  <div class="head"><h2>You pick what reads your mail.</h2>
  <p>Start free with the model already on your Mac. Change it whenever you like.</p></div>
  <div class="roster">
    <div><h3>On your Mac</h3><p>Free and private. No email leaves your Mac or network.</p><ul>
      {model("apple-intelligence", None, "Apple Intelligence")}{model("ollama", "logo-ollama", "Ollama")}{model("lm-studio", "logo-lmstudio", "LM Studio")}</ul></div>
    <div><h3>With your own key</h3><p>Or any OpenAI-compatible server.</p><ul>
      {model("openai", "logo-openai", "OpenAI")}{model("anthropic", "logo-anthropic", "Anthropic")}{model("google-gemini", "logo-gemini", "Google Gemini")}{model("openrouter", "logo-openrouter", "OpenRouter")}{model("deepseek", "logo-deepseek", "DeepSeek")}</ul></div>
    <div><h3>A tool you already use</h3><p>Signed in to one of these? No key to enter.</p><ul>
      {model("claude-code", "logo-claude", "Claude Code")}{model("codex", "logo-codex", "Codex")}{model("opencode", "logo-opencode", "OpenCode")}</ul></div>
  </div>
</div></section>

<section class="statement"><div class="wrap">
  <img class="seal" src="/icon.png" alt="" width="132" height="132">
  <h2>No account. No server of ours. No analytics.</h2>
  <p class="lede">That's the app: your settings, keys and history stay on your Mac, and your mail goes only to the model you pick. The code is public, so you don't have to take that on trust.</p>
  <div class="actions"><a class="textlink" href="/privacy">Privacy policy</a><a class="textlink" href="/security">How it's built to be safe</a></div>
</div></section>

<section id="install"><div class="wrap">
  <div class="head"><h2>Three ways to install it.</h2>
  <p>All three give you the same signed app. Afterwards, open Mail, choose Mail &rsaquo; Settings &rsaquo; Extensions and select Coincide.</p></div>
  <div class="ways">
    <div><h3>Download</h3><p>Open the disk image and drag Coincide to Applications.</p>
      <a class="btn primary" href="{DMG}">{icon("download")}Coincide.dmg</a></div>
    <div><h3>Homebrew</h3><p>Installs it alongside your other apps.</p>
      <div class="copy"><pre>brew install --cask apoorvdarshan/tap/coincide</pre><button type="button" data-copy="brew install --cask apoorvdarshan/tap/coincide">Copy</button></div></div>
    <div><h3>npm</h3><p>Downloads the same app and puts it in Applications.</p>
      <div class="copy"><pre>npm install -g coincide-mail</pre><button type="button" data-copy="npm install -g coincide-mail">Copy</button></div></div>
  </div>
</div></section>

<section id="explore"><div class="wrap">
  <div class="head"><h2>Read more.</h2></div>
  <div class="index-links">{index_links}</div>
</div></section>

<section id="faq"><div class="wrap split">
  <div class="head"><h2>Questions people ask.</h2></div>
  <div>{faq_html}</div>
</div></section>

<section class="closing"><div class="wrap"><div class="box">
  <h2>Take your Inbox back.</h2>
  <div class="actions"><a class="btn primary" href="{DMG}">{icon("download")}Download for Mac</a><a class="btn" href="{REPO}">{icon("github")}Star it on GitHub</a><a class="btn" href="https://www.producthunt.com/posts/coincide-2">Upvote on Product Hunt</a></div>
</div></div></section>
"""

schema = f"""<script type="application/ld+json">{{"@context":"https://schema.org","@graph":[
{{"@type":"SoftwareApplication","name":"Coincide","operatingSystem":"macOS 26 or later","applicationCategory":"UtilitiesApplication","description":"Open-source AI spam filter for Apple Mail.","url":"{SITE}/","downloadUrl":"{DMG}","offers":{{"@type":"Offer","price":"0","priceCurrency":"USD"}},"author":{{"@type":"Person","name":"Apoorv Darshan","url":"https://apoorvdarshan.com"}}}},
{{"@type":"FAQPage","mainEntity":[{faq_schema}]}}]}}</script>"""

page("index", "Coincide: an open-source AI spam filter for Apple Mail",
     "Coincide reads each new message in Apple Mail with an AI model you choose and moves spam, scams, phishing and cold pitches to Junk. Free and open source.", home, schema)

privacy = f"""
<div class="doc"><div class="wrap narrow">
<h1>Privacy Policy</h1>
<p class="updated">Last updated {PRIVACY_UPDATED}</p>
<p>Coincide is a spam filter for Apple Mail that runs on your Mac. This page says exactly what happens to your mail and your data.</p>

<h2>The short version</h2>
<ul>
<li><strong>The app collects nothing.</strong> Coincide has no account, no server of ours and no analytics. We never see your mail, your settings or your keys.</li>
<li><strong>Your mail goes only where you send it.</strong> You choose where the model runs. Coincide only contacts mailing lists when you approve an unsubscribe request.</li>
</ul>

<h2>What the model sees</h2>
<p>For new Inbox mail and messages you choose to scan for junk, Coincide gives the chosen model the sender, the recipients, the subject, a few delivery headers and, unless you turn it off under Rules, the first part of the message text. Attachments are never sent.</p>
<ul>
<li><strong>Apple Intelligence:</strong> the message is judged on your Mac. Nothing leaves it.</li>
<li><strong>Ollama, LM Studio or another server on your Mac or network:</strong> the message goes to that server and no further.</li>
<li><strong>A hosted service with your own key</strong> (OpenAI, Anthropic, Google Gemini, OpenRouter, DeepSeek or another address you enter): the message is sent to that service. What it does with the message is governed by its own privacy policy, not this one.</li>
<li><strong>A command-line tool</strong> (Claude Code, Codex or OpenCode): the message is passed to that tool on your Mac, which sends it wherever that tool normally sends its work.</li>
</ul>

<h2>Scanning older mail</h2>
<p>Scanning starts only when you ask. Choose folders and dates in Scan Mail. With your permission, Coincide asks Apple Mail for matching messages. The Subscriptions only option reads headers locally without using a model. A junk scan uses your current model and fallback settings and can incur provider charges. Coincide shows a preview before applying any moves or flags.</p>
<p>Your rules and up to 25 recent corrections (sender, subject and your choice) also guide the model. Learn from what I do in Mail is on by default. With your permission, Coincide asks Apple Mail every few minutes for the IDs and dates of recent messages in Junk. When a message has left Junk, it looks for that message in the Inbox and the archive of the same account, to notice what you moved. After your Mac wakes, it looks for unread Inbox messages that arrived while it slept and were not checked. When a message was missed or could not be checked and is tried again, it reads that message from your Inbox and sends the model the same things as the first time. Looking in Mail happens on your Mac. Addresses you moved out of Junk are saved on your Mac, and you can remove them or turn this off on the Rules page.</p>

<h2>What stays on your Mac</h2>
<ul>
<li><strong>Settings and your own rules.</strong></li>
<li><strong>API keys</strong>, in a file only your user account can read. They are sent only to the service they belong to.</li>
<li><strong>Activity:</strong> the sender, subject, message ID, verdict and reason for recent incoming messages. You can clear this history separately.</li>
<li><strong>Scan and subscription records:</strong> hashed message identifiers for duplicate checks, delivery dates, sender, recipient, list and message identifiers, eligible unsubscribe links, protection choices and request history. These stay until you choose Clear Records under Subscriptions. Scan previews last until a new scan or app restart. The scan database does not store message bodies.</li>
</ul>
<p>All of this lives in the app's own folder on your Mac. Deleting the app's data removes it.</p>

<h2>Network connections Coincide makes</h2>
<ul>
<li>To the model you chose, to judge mail and to list its models when you click Connect.</li>
<li>After your confirmation, to each selected mailing list over HTTPS. The unsubscribe link can identify your subscription and the sender can see your IP address. An accepted request does not guarantee delivery has stopped.</li>
<li>To coincide.dev and GitHub for app updates.</li>
</ul>

<h2>This website</h2>
<p>coincide.dev is a static site served by Cloudflare. It sets no cookies. Cloudflare, like any host, processes your IP address to deliver the page.</p>
<p>This website uses Cloudflare Web Analytics to see how many people visit and which pages they view. Cloudflare Web Analytics sets no cookies, stores nothing on your device and doesn't follow you to other sites. We only see totals, such as page views, referring sites, countries, browser and device types, and page load times.</p>
<p>The visitor count in the footer uses no cookies: your browser keeps only the date of its last counted visit, and the counter keeps a running total plus a salted hash of your IP address and browser, used only to avoid counting the same visitor twice within six hours. Downloads are served by GitHub.</p>

<h2>Children</h2>
<p>Coincide is a general-purpose tool and is not directed at children.</p>

<h2>Changes</h2>
<p>If this policy changes, the new version will be posted here with a new date. The app is open source, so you can check any of this against the <a href="{REPO}">code</a>.</p>

<h2>Contact</h2>
<p>Questions: <a href="mailto:apoorvdarshan@gmail.com">apoorvdarshan@gmail.com</a>, or open an issue on <a href="{REPO}/issues">GitHub</a>.</p>
</div></div>
"""
page("privacy", "Privacy Policy - Coincide",
     "The Coincide app collects nothing. Your mail goes only to the model you choose, and your settings, keys and history stay on your Mac.", privacy)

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

# ---- Content pages, one JSON file each (see content/SCHEMA.md) ----
CONTENT = pathlib.Path(__file__).parent / "content"
docs = {}
for file in sorted(CONTENT.rglob("*.json")):
    slug = str(file.relative_to(CONTENT).with_suffix(""))
    doc = json.loads(file.read_text())
    if doc.get("publish", "") > TODAY:
        (OUT / f"{slug}.html").unlink(missing_ok=True)
        continue
    if doc.get("widget"):  # hand-written HTML shown above the text, in a file of the same name
        doc["widget"] = file.with_suffix(".html").read_text()
    docs[slug] = doc


def crumbs_for(slug):
    parts = slug.split("/")
    if len(parts) == 1:
        return [(docs[slug]["h1"], "/" + slug)]
    return [(SECTION_NAMES[parts[0]], "/" + parts[0]), (docs[slug]["h1"], "/" + slug)]


def render_doc(slug, doc):
    crumbs = crumbs_for(slug)
    trail = '<a href="/">Home</a>' + "".join(f'<span>/</span><a href="{u}">{esc(n)}</a>' for n, u in crumbs[:-1])
    meta = ""
    if doc.get("date"):
        when = datetime.date.fromisoformat(doc["date"]).strftime("%B %-d, %Y")
        meta = f'<p class="updated">{when} · {esc(doc.get("author", ""))}</p>'
    body = "".join(f'<h2>{esc(sec["h2"])}</h2>{sec["html"]}' for sec in doc["sections"])
    faq = doc.get("faq") or []
    faq_block = ""
    schema = ""
    if faq:
        faq_block = "<h2>Questions</h2>" + "".join(f'<details><summary>{esc(f["q"])}</summary><p>{esc(f["a"])}</p></details>' for f in faq)
        schema = '<script type="application/ld+json">' + json.dumps({"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": [
            {"@type": "Question", "name": f["q"], "acceptedAnswer": {"@type": "Answer", "text": f["a"]}} for f in faq]}) + "</script>"
    if slug.startswith("blog/"):
        schema += '<script type="application/ld+json">' + json.dumps({"@context": "https://schema.org", "@type": "BlogPosting", "headline": doc["h1"],
            "datePublished": doc.get("date"), "author": {"@type": "Person", "name": "Apoorv Darshan", "url": "https://apoorvdarshan.com"},
            "mainEntityOfPage": SITE + "/" + slug}) + "</script>"
    related = [r for r in doc.get("related", []) if r in docs and r != slug][:4]
    related_block = ""
    if related:
        rows = "".join(f'<a href="/{r}"><strong>{esc(docs[r]["h1"])}</strong><span>{esc(docs[r]["description"])}</span></a>' for r in related)
        related_block = f'<section class="related"><div class="wrap"><h2>Keep reading</h2><div class="listing">{rows}</div></div></section>'
    html = f"""
<article class="doc"><div class="wrap narrow">
<nav class="crumbs" aria-label="Breadcrumb">{trail}</nav>
<h1>{esc(doc["h1"])}</h1>
{meta}
<p class="lede">{esc(doc["lede"])}</p>
{doc.get("widget", "")}{body}
{faq_block}
<div class="cta-box"><div><h3>Try Coincide</h3><p>Free and open source. Requires macOS 26 or later.</p></div>
<a class="btn primary" href="{DMG}">{icon("download")}Download for Mac</a></div>
</div></article>
{related_block}
"""
    page(slug, doc["title"], doc["description"], html, schema, crumbs)


for slug, doc in docs.items():
    render_doc(slug, doc)

if not published("extras"):
    (OUT / "extras.html").unlink(missing_ok=True)
for key, name, blurb in SECTIONS:
    items = [(slug, d) for slug, d in docs.items() if slug.startswith(key + "/")]
    if not items:
        continue
    if key == "blog":
        items.sort(key=lambda it: it[1].get("date", ""), reverse=True)
    rows = "".join(f'<a href="/{slug}"><strong>{esc(d["h1"])}</strong><span>{esc(d["description"])}</span></a>' for slug, d in items)
    page(key, f"{name} - Coincide", blurb,
         f'<section class="index"><div class="wrap"><nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a></nav>'
         f'<div class="head"><h1>{name}</h1><p class="lede">{blurb}</p></div><div class="listing">{rows}</div></div></section>',
         crumbs=[(name, "/" + key)])

# The app's updater reads this file. Update website/latest.json at each release.
(OUT / "latest.json").write_text((pathlib.Path(__file__).parent / "latest.json").read_text())
(OUT / "robots.txt").write_text(f"User-agent: *\nAllow: /\n\nSitemap: {SITE}/sitemap.xml\n")
urls = "".join(f"<url><loc>{SITE}{p}</loc><lastmod>{TODAY}</lastmod></url>" for p in sorted(set(PAGES)))
(OUT / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>\n')
posts = sorted(((s_, d) for s_, d in docs.items() if s_.startswith("blog/")), key=lambda it: it[1].get("date", ""), reverse=True)
feed_items = "".join(f"<item><title>{esc(d['h1'])}</title><link>{SITE}/{s_}</link><guid>{SITE}/{s_}</guid><description>{esc(d['description'])}</description></item>" for s_, d in posts)
(OUT / "feed.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<rss version="2.0"><channel><title>Coincide blog</title><link>{SITE}/blog</link><description>Notes from building Coincide.</description>{feed_items}</channel></rss>\n')
print("built", len(set(PAGES)), "pages")
