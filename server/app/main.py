"""API Codziennika: wiadomości dla wybranych tematów."""
from __future__ import annotations

import asyncio
import hmac
import logging
import os
import time
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import JSONResponse

from .catalog import public_catalog, topic_index
from .news import NewsStore

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("codziennik")

API_KEY = os.environ.get("API_KEY", "")
REFRESH_MINUTES = int(os.environ.get("REFRESH_MINUTES", "15"))
DATA_DIR = Path(os.environ.get("DATA_DIR", "/data"))

store = NewsStore(DATA_DIR)
TOPICS = topic_index()


async def _refresher():
    while True:
        try:
            await store.refresh()
        except Exception:
            log.exception("Odświeżanie nie powiodło się")
        await asyncio.sleep(REFRESH_MINUTES * 60)


@asynccontextmanager
async def lifespan(_: FastAPI):
    if len(API_KEY) < 24:
        raise RuntimeError("Ustaw API_KEY (min. 24 znaki) w pliku .env")
    task = asyncio.create_task(_refresher())
    yield
    task.cancel()


app = FastAPI(title="Codziennik", docs_url=None, redoc_url=None, openapi_url=None, lifespan=lifespan)


def require_key(authorization: str = Header(default="")):
    token = authorization.removeprefix("Bearer ").strip()
    if not token or not hmac.compare_digest(token, API_KEY):
        raise HTTPException(status_code=401, detail="unauthorized")


@app.get("/healthz")
def healthz():
    # Tylko do kontroli w sieci lokalnej; Caddy nie wystawia tej ścieżki.
    return {"ok": store.updated_at > 0, "updated_at": int(store.updated_at)}


@app.get("/v1/topics", dependencies=[Depends(require_key)])
def topics():
    return public_catalog()


@app.get("/v1/news", dependencies=[Depends(require_key)])
def news(topics: str = Query(..., max_length=200), limit: int = Query(6, ge=1, le=8)):
    ids = [t for t in dict.fromkeys(x.strip() for x in topics.split(",")) if t][:5]
    unknown = [t for t in ids if t not in TOPICS]
    if unknown:
        raise HTTPException(status_code=400, detail=f"unknown topics: {','.join(unknown)}")
    body = {"updated_at": int(store.updated_at), "generated_at": int(time.time()),
            "topics": {t: store.topics.get(t, [])[:limit] for t in ids}}
    return JSONResponse(body, headers={"Cache-Control": "private, max-age=300"})


@app.get("/v1/status", dependencies=[Depends(require_key)])
def status():
    empty = sorted(t for t, items in store.topics.items() if not items)
    failed = {k: v for k, v in store.feed_status.items() if not v.get("ok")}
    counts = {t: len(v) for t, v in store.topics.items()}
    return {"updated_at": int(store.updated_at), "empty_topics": empty, "failed_feeds": failed, "counts": counts}
