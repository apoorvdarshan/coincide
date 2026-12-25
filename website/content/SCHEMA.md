# Page file format

One JSON file per page at `website/content/<section>/<name>.json`. The URL becomes `/<section>/<name>`.

```json
{
  "title": "Under 60 characters, unique, ends with ' - Coincide' only if it fits",
  "description": "Under 155 characters, a plain summary",
  "h1": "The page heading",
  "lede": "One or two sentences under the heading.",
  "sections": [
    { "h2": "A heading", "html": "<p>Body.</p><ul><li>Point</li></ul>" }
  ],
  "faq": [ { "q": "A question?", "a": "A plain-text answer." } ],
  "related": ["features/watch-only", "guides/install"]
}
```

- 3 to 6 sections per page, 350 to 700 words in total. Every page must say something the others do not.
- Allowed HTML in `html`: p, ul, ol, li, strong, em, code, pre, a, table, thead, tbody, tr, th, td. Internal links are root-relative (`/guides/install`).
- `faq` is optional: 2 to 4 entries, plain text answers.
- `related`: 3 or 4 slugs of other pages that exist in the plan.
- Valid JSON, UTF-8, straight quotes inside strings escaped.
- `publish` is optional: a date (YYYY-MM-DD). Until that day the page is not built and nothing lists it. Preview with
  `SITE_DATE=2027-01-21 python3 website/build.py`. `website/publish.sh` builds, checks and deploys from a clean clone.
- `widget: true` is optional: shows `<name>.html` (its own markup, style and script) between the lede and the text.
