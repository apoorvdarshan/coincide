#!/usr/bin/env python3
"""Checks the built site in public/ before it is deployed: python3 website/check.py [slug that must be there ...]"""
import json
import pathlib
import re
import sys

OUT = pathlib.Path(__file__).parent / "public"
problems = []


def exists(path):
    path = path.split("#")[0].split("?")[0].strip("/")
    return not path or (OUT / path).is_file() or (OUT / f"{path}.html").is_file()


pages = sorted(OUT.rglob("*.html"))
for file in pages:
    html, name = file.read_text(), file.relative_to(OUT)
    for link in set(re.findall(r'(?:href|src)="(/[^/"][^"]*)"', html)):
        if not exists(link):
            problems.append(f"{name}: {link} does not exist")
    for block in re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S):
        try:
            json.loads(block)
        except ValueError as error:
            problems.append(f"{name}: broken structured data ({error})")
    if html.count("<h1") != 1:
        problems.append(f"{name}: {html.count('<h1')} main headings")
listed = [u.removeprefix("https://coincide.dev") for u in re.findall(r"<loc>(.*?)</loc>", (OUT / "sitemap.xml").read_text())]
problems += [f"sitemap: {u} does not exist" for u in listed if not exists(u)]
missing = {f"/{f.relative_to(OUT).with_suffix('')}" for f in pages} - set(listed) - {"/index", "/404"}
problems += [f"sitemap: {u} is not listed" for u in sorted(missing)]
problems += [f"{slug} is not built" for slug in sys.argv[1:] if not (OUT / f"{slug}.html").is_file()]
json.loads((OUT / "latest.json").read_text())
print("\n".join(problems) or f"{len(pages)} pages checked, no problems")
sys.exit(bool(problems))
