"""Czyszczenie tekstu z RSS: nagłówek i jedno krótkie zdanie."""
from __future__ import annotations
import html
import re

_TAG = re.compile(r"<[^>]+>")
_WS = re.compile(r"\s+")
# Koniec zdania: kropka/!/? po co najmniej 3 literach, potem spacja i wielka litera lub cudzysłów.
_SENTENCE_END = re.compile(r"(?<=[\w\)\"”»%][.!?])\s+(?=[\"„«(A-ZĄĆĘŁŃÓŚŹŻ0-9])")
_ABBREV = ("ok.", "m.in.", "tzw.", "np.", "godz.", "proc.", "tys.", "mln.", "mld.", "ul.", "al.", "dr.", "prof.",
           "św.", "gen.", "płk.", "ks.", "r.", "w.", "tj.", "itd.", "itp.", "nr.", "pt.", "zł.", "min.", "max.", "ds.", "im.", "wg.", "tel.", "zob.", "dot.", "ang.",
           "red.", "pkt.", "art.", "ust.", "poz.", "sp.", "o.o.", "s.a.", "mies.", "woj.", "pow.", "gm.")
_INITIAL = re.compile(r"(?<!\w)\w\.$")
_PREFIX_TAG = re.compile(r"^\s*\[[^\]]{1,30}\]\s*")
_JUNK = re.compile(r"(Czytaj (więcej|dalej)|Zobacz (też|także|wideo)|Więcej informacji|Artykuł .* pochodzi z|"
                   r"The post .* appeared first on|Wpis .* pojawił się po raz pierwszy).*$", re.I)


def clean(raw: str | None) -> str:
    if not raw:
        return ""
    text = _TAG.sub(" ", raw)
    text = html.unescape(html.unescape(text))
    text = text.replace(" ", " ").replace("​", "")
    text = _JUNK.sub("", text)
    return _WS.sub(" ", text).strip(" -–|")


def first_sentence(text: str, limit: int = 170) -> str:
    """Pierwsze pełne zdanie (min. 40 znaków), przycięte do `limit` na granicy słowa."""
    if not text:
        return ""
    parts = _SENTENCE_END.split(text)
    sentence = ""
    for part in parts:
        sentence = f"{sentence} {part}".strip() if sentence else part
        if len(sentence) >= 40 and not sentence.lower().endswith(_ABBREV) \
                and not _INITIAL.search(sentence):
            break
    if len(sentence) > limit:
        cut = sentence[: limit - 1]
        cut = cut[: cut.rfind(" ")] if " " in cut else cut
        sentence = cut.rstrip(",;:–-… ") + "…"
    return sentence


def clean_title(raw: str | None) -> str:
    return _PREFIX_TAG.sub("", clean(raw))


def is_redundant(summary: str, title: str) -> bool:
    """Opis, który tylko powtarza tytuł, pomijamy."""
    a, b = normalize_title(summary), normalize_title(title)
    return not a or a.startswith(b[:60]) or b.startswith(a[:60])


def normalize_title(title: str) -> str:
    return re.sub(r"[^\w]+", " ", title.lower()).strip()
