"""Pobieranie kanałów RSS i dobieranie wiadomości do tematów."""
from __future__ import annotations

import asyncio
import calendar
import json
import logging
import unicodedata
import re
import time
from dataclasses import asdict, dataclass
from pathlib import Path
from urllib.parse import urlparse

import feedparser
import httpx

from .catalog import FEEDS, TOPICS, source_name
from .text import clean, clean_title, first_sentence, is_redundant, normalize_title

log = logging.getLogger("codziennik.news")

FRESH_H = 72            # preferowany wiek wpisów
MAX_AGE_H = 24 * 7      # starsze wpisy pomijamy całkowicie
MAX_PER_SOURCE = 2      # różnorodność: najwyżej tyle wpisów z jednego serwisu na temat
ITEMS_PER_TOPIC = 8     # ile wpisów trzymamy na temat
USER_AGENT = "Mozilla/5.0 (compatible; CodziennikBot/1.0; czytnik RSS)"
ENRICH_PER_RUN = 120    # ile brakujących opisów uzupełniamy w jednym odświeżeniu
_META_DESC = re.compile(
    r'<meta\s+[^>]*(?:property|name)=["\'](?:og:description|description|twitter:description)["\'][^>]*>', re.I)
_CONTENT = re.compile(r'content=["\']([^"\']*)["\']', re.I)


@dataclass
class Item:
    title: str
    summary: str
    source: str
    url: str
    published: float  # unix
    feed: str


def _compile(keyword: str) -> re.Pattern:
    if keyword.startswith("="):
        return re.compile(r"(?<!\w)" + re.escape(keyword[1:]) + r"(?!\w)")
    if keyword.startswith("~"):
        return re.compile(r"(?<!\w)" + re.escape(keyword[1:]) + r"(?!\w)", re.I)
    words = keyword.split()
    body = r"\s+".join(re.escape(w) + r"\w*" for w in words)
    return re.compile(r"(?<!\w)" + body, re.I)


class TopicMatcher:
    def __init__(self, topic: dict):
        self.id = topic["id"]
        self.feeds = set(topic["feeds"])
        self.patterns = [_compile(k) for k in topic["keywords"]]
        self.scope = set(topic["scope"]) if topic.get("scope") else None

    def score(self, item: Item) -> int:
        """2 = kanał dedykowany lub słowo w tytule, 1 = słowo tylko w opisie, 0 = brak."""
        if item.feed in self.feeds:
            return 2
        if self.scope is not None and item.feed not in self.scope:
            return 0
        if any(p.search(item.title) for p in self.patterns):
            return 2
        if any(p.search(item.summary) for p in self.patterns):
            return 1
        return 0


_DEAL_HEAD = re.compile(r"^\s*<strong>(.*?)</strong>", re.S | re.I)
_DEAL_HEAT = re.compile(r"^-?\d+°\s*[-–]\s*")
_PRICE = re.compile(r"(\d)\s*zł", re.I)


def _bullets_to_commas(text: str) -> str:
    """Zamienia punktory i symbole emoji (✔️, ⭐️, •) na przecinki, bez podwójnych separatorów."""
    mark = "\x00"
    out = "".join(mark if ((unicodedata.category(ch) == "So" and ord(ch) >= 0x2000) or ch in "•▪●\ufe0f\u200d") else ch
                  for ch in text)
    out = re.sub(r"<[a-zA-Z/][^>]*(>|$)", "", out)      # resztki znaczników HTML (także urwane)
    out = re.sub(r"\s*\x00[\s\x00]*", mark, out)      # ciąg punktorów = jeden separator
    out = re.sub(r"([:,;.!?])\x00", r"\1 ", out)       # po dwukropku/przecinku bez dodatkowego przecinka
    out = out.replace(mark, ", ")
    return out.strip(" ,;-–·")


def deal_summary(raw: str) -> str:
    """Pepper: opis zaczyna się od <strong>cena - sklep</strong>; robimy z tego „cena · sklep · pierwsze zdanie”."""
    head = ""
    m = _DEAL_HEAD.match(raw or "")
    if m:
        head = clean(m.group(1))
        raw = raw[m.end():]
        parts = [p.strip() for p in head.split(" - ", 1)]
        parts[0] = _PRICE.sub(r"\1 zł", parts[0])
        head = " · ".join(p for p in parts if p)
    # Opisy Pepper bywają listami punktowanymi: „• Woda perfumowana • Zapach …”.
    body = _bullets_to_commas(clean(raw))
    rest = first_sentence(body, limit=120)
    head = head.strip(" ·-–")
    if head and rest:
        return f"{head} · {rest}"
    return head or rest


def parse_feed(feed_id: str, body: bytes, now: float) -> list[Item]:
    parsed = feedparser.parse(body)
    items: list[Item] = []
    for e in parsed.entries:
        title = clean_title(e.get("title"))
        if feed_id.startswith("pepper"):
            title = clean_title(_DEAL_HEAT.sub("", title))
        url = e.get("link") or ""
        if not title or not url:
            continue
        ts = e.get("published_parsed") or e.get("updated_parsed")
        published = calendar.timegm(ts) if ts else now
        if published > now + 3600:
            published = now
        if now - published > MAX_AGE_H * 3600:
            continue
        raw = e.get("summary") or ""
        if not raw and e.get("content"):
            raw = e["content"][0].get("value", "")
        summary = deal_summary(raw) if feed_id.startswith("pepper") else first_sentence(clean(raw))
        if is_redundant(summary, title):
            summary = ""
        items.append(Item(title=title, summary=summary, source=source_name(url) or source_name(FEEDS[feed_id]),
                          url=url, published=published, feed=feed_id))
    return items


class NewsStore:
    def __init__(self, data_dir: Path):
        self.data_dir = data_dir
        self.items: dict[str, list[Item]] = {}       # feed_id -> wpisy
        self.topics: dict[str, list[dict]] = {}      # topic_id -> gotowe wpisy
        self.feed_status: dict[str, dict] = {}
        self.updated_at: float = 0
        self._etags: dict[str, dict] = {}
        # opisy pobrane ze stron artykułów (gdy RSS ich nie ma): url -> [opis, czas]
        self.extra: dict[str, list] = {}
        self._matchers = [TopicMatcher(t) for t in TOPICS]
        self._load()

    # ---- trwałość między restartami
    def _load(self):
        path = self.data_dir / "snapshot.json"
        if not path.exists():
            return
        try:
            data = json.loads(path.read_text("utf-8"))
            self.items = {k: [Item(**i) for i in v] for k, v in data["items"].items() if k in FEEDS}
            self.updated_at = data.get("updated_at", 0)
            self.extra = data.get("extra", {})
            self._rebuild(time.time())
            log.info("Wczytano snapshot z %s", time.ctime(self.updated_at))
        except Exception:
            log.exception("Nie udało się wczytać snapshotu")

    def _save(self):
        self.data_dir.mkdir(parents=True, exist_ok=True)
        tmp = self.data_dir / "snapshot.json.tmp"
        tmp.write_text(json.dumps({"updated_at": self.updated_at, "extra": self.extra,
                                   "items": {k: [asdict(i) for i in v] for k, v in self.items.items()}},
                                  ensure_ascii=False), "utf-8")
        tmp.replace(self.data_dir / "snapshot.json")

    # ---- pobieranie
    async def _enrich(self, client: httpx.AsyncClient, now: float) -> bool:
        """Uzupełnia opisy wiadomości wybranych do tematów, którym RSS nie dał opisu."""
        self.extra = {u: v for u, v in self.extra.items() if now - v[1] < MAX_AGE_H * 3600}
        missing = []
        for items in self.topics.values():
            for it in items:
                if not it["summary"] and it["url"] not in self.extra and it["url"] not in missing:
                    missing.append(it["url"])
        missing = missing[:ENRICH_PER_RUN]
        if not missing:
            return False
        sem = asyncio.Semaphore(4)

        async def one(url: str):
            async with sem:
                desc = ""
                try:
                    async with client.stream("GET", url) as r:
                        body = b""
                        async for chunk in r.aiter_bytes():
                            body += chunk
                            if len(body) > 300_000 or b"</head>" in body:
                                break
                    html_head = body.decode("utf-8", "ignore")
                    for tag in _META_DESC.findall(html_head):
                        m = _CONTENT.search(tag)
                        if m and len(clean(m.group(1))) > 30:
                            desc = first_sentence(clean(m.group(1)))
                            break
                except Exception as exc:
                    log.debug("Opis %s: %s", url, exc)
                self.extra[url] = [desc, now]

        await asyncio.gather(*(one(u) for u in missing))
        log.info("Uzupełniono opisy: %d", sum(1 for u in missing if self.extra[u][0]))
        return True

    async def _fetch_one(self, client: httpx.AsyncClient, feed_id: str, url: str, now: float):
        headers = {}
        cache = self._etags.get(feed_id, {})
        if cache.get("etag"):
            headers["If-None-Match"] = cache["etag"]
        if cache.get("modified"):
            headers["If-Modified-Since"] = cache["modified"]
        try:
            r = await client.get(url, headers=headers)
            if r.status_code == 304:
                self.feed_status[feed_id] = {"ok": True, "status": 304, "items": len(self.items.get(feed_id, []))}
                return
            r.raise_for_status()
            items = parse_feed(feed_id, r.content, now)
            self.items[feed_id] = items
            self._etags[feed_id] = {"etag": r.headers.get("etag"), "modified": r.headers.get("last-modified")}
            self.feed_status[feed_id] = {"ok": True, "status": r.status_code, "items": len(items)}
        except Exception as exc:  # kanał chwilowo niedostępny: zostawiamy poprzednie wpisy
            self.feed_status[feed_id] = {"ok": False, "error": str(exc)[:120]}
            log.warning("Kanał %s: %s", feed_id, exc)

    async def refresh(self):
        now = time.time()
        limits = httpx.Limits(max_connections=12)
        async with httpx.AsyncClient(timeout=20, follow_redirects=True, limits=limits,
                                     headers={"User-Agent": USER_AGENT}) as client:
            await asyncio.gather(*(self._fetch_one(client, fid, url, now) for fid, url in FEEDS.items()))
            self.updated_at = now
            self._rebuild(now)
            if await self._enrich(client, now):
                self._rebuild(now)
        self._save()
        ok = sum(1 for s in self.feed_status.values() if s.get("ok"))
        log.info("Odświeżono %d/%d kanałów", ok, len(FEEDS))

    def _rebuild(self, now: float):
        pool = [i for items in self.items.values() for i in items if now - i.published <= MAX_AGE_H * 3600]
        pool.sort(key=lambda i: i.published, reverse=True)
        self.topics = {m.id: self._select(m, pool, now) for m in self._matchers}
        for items in self.topics.values():
            for it in items:
                if not it["summary"]:
                    extra = self.extra.get(it["url"])
                    if extra and extra[0] and not is_redundant(extra[0], it["title"]):
                        it["summary"] = extra[0]

    @staticmethod
    def _select(m: TopicMatcher, pool: list[Item], now: float) -> list[dict]:
        scored = [(m.score(i), i) for i in pool]
        fresh = [(s, i) for s, i in scored if s and now - i.published <= FRESH_H * 3600]
        strong = [i for s, i in fresh if s == 2]
        if len(strong) >= 3:
            chosen = strong
        else:
            chosen = strong + [i for s, i in fresh if s == 1]
            if len(chosen) < 3:  # spokojny temat: sięgamy do starszych wpisów
                chosen += [i for s, i in scored if s == 2 and now - i.published > FRESH_H * 3600]
        # najpierw z limitem na serwis (różnorodność), potem dopełniamy resztą
        seen, per_source, out = set(), {}, []
        for capped in (True, False):
            for item in chosen:
                key = normalize_title(item.title)[:70]
                if key in seen or (capped and per_source.get(item.source, 0) >= MAX_PER_SOURCE):
                    continue
                seen.add(key)
                per_source[item.source] = per_source.get(item.source, 0) + 1
                out.append(item)
                if len(out) >= ITEMS_PER_TOPIC:
                    break
            if len(out) >= ITEMS_PER_TOPIC:
                break
        out.sort(key=lambda i: i.published, reverse=True)
        return [{"title": i.title, "summary": i.summary, "source": i.source, "url": i.url,
                 "published": int(i.published)} for i in out]
