"""Katalog dla aplikacji: tematy + kanały RSS + słowa kluczowe (aplikacja pobiera RSS sama).

Użycie (w `server/`):
    python3 -m app.app_catalog SNAPSHOT.json ../Shared/Topics.json ../docs/catalog.json

SNAPSHOT.json to zrzut pobranych wpisów (format `NewsStore`, np. `docker exec codziennik-api cat /data/snapshot.json`).
Na jego podstawie dla tematów ze słowami kluczowymi wybieramy kanały, w których te słowa
faktycznie występują (najwyżej 8), oprócz ogólnych serwisów informacyjnych. Dzięki temu telefon
pobiera ok. 20 kanałów na temat zamiast wszystkich 150.
Bez snapshotu zostają kanały słów kluczowych z poprzedniego pliku wyjściowego.
"""
from __future__ import annotations

import collections
import datetime
import json
import re
import sys
import time

from .catalog import ALIASES, CATEGORIES, FEEDS, GENERAL_FEEDS, SOURCE_NAMES, TOPICS

EXTRA_KEYWORD_FEEDS = 8
MAX_AGE_S = 7 * 86400


def _compile(keyword: str) -> re.Pattern:
    # Ta sama reguła co w news.py i w aplikacji (NewsEngine.swift).
    if keyword.startswith("="):
        return re.compile(r"(?<!\w)" + re.escape(keyword[1:]) + r"(?!\w)")
    if keyword.startswith("~"):
        return re.compile(r"(?<!\w)" + re.escape(keyword[1:]) + r"(?!\w)", re.I)
    body = r"\s+".join(re.escape(w) + r"\w*" for w in keyword.split())
    return re.compile(r"(?<!\w)" + body, re.I)


def keyword_feeds(snapshot: dict) -> dict[str, list[str]]:
    now = snapshot.get("updated_at") or time.time()
    items = {f: [i for i in v if now - i["published"] <= MAX_AGE_S] for f, v in snapshot["items"].items()}
    out = {}
    for t in TOPICS:
        if not t["keywords"]:
            out[t["id"]] = []
            continue
        own = set(t["feeds"])
        scope = set(t["scope"]) if t["scope"] else set(FEEDS)
        pats = [_compile(k) for k in t["keywords"]]
        hits = collections.Counter()
        for f in scope - own:
            for i in items.get(f, []):
                if any(p.search(i["title"]) or p.search(i["summary"]) for p in pats):
                    hits[f] += 1
        chosen = set(t["scope"]) if t["scope"] else set(GENERAL_FEEDS)
        chosen |= {f for f, _ in hits.most_common(EXTRA_KEYWORD_FEEDS)}
        out[t["id"]] = sorted(chosen - own)
    return out


def app_catalog(kw_feeds: dict[str, list[str]]) -> dict:
    used = set()
    topics = []
    for t in TOPICS:
        kf = kw_feeds.get(t["id"]) or ([] if not t["keywords"] else sorted(set(t["scope"] or GENERAL_FEEDS) - set(t["feeds"])))
        used |= set(t["feeds"]) | set(kf)
        topics.append({"id": t["id"], "category": t["category"], "name": t["name"],
                       "aliases": ALIASES.get(t["id"], []),
                       "feeds": t["feeds"], "keywords": t["keywords"], "keywordFeeds": kf})
    return {
        "version": int(datetime.date.today().strftime("%Y%m%d")),
        "categories": CATEGORIES,
        "feeds": {f: FEEDS[f] for f in sorted(used)},
        "sources": SOURCE_NAMES,
        "topics": topics,
    }


if __name__ == "__main__":
    snap_path, *outputs = sys.argv[1:]
    if snap_path != "-":
        kw = keyword_feeds(json.load(open(snap_path, encoding="utf-8")))
    else:
        old = json.load(open(outputs[0], encoding="utf-8"))
        kw = {t["id"]: t.get("keywordFeeds", []) for t in old["topics"]}
    data = app_catalog(kw)
    for path in outputs:
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, indent=1)
    sizes = [len(set(t["feeds"]) | set(t["keywordFeeds"])) for t in data["topics"]]
    print(f"{len(data['topics'])} tematów, {len(data['feeds'])} kanałów, "
          f"kanałów na temat: śr. {sum(sizes) / len(sizes):.1f}, maks. {max(sizes)}", file=sys.stderr)
