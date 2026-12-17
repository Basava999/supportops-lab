"""SupportOps Lab API.

A deliberately small FastAPI service used as the "customer workload" in every
scenario. It is boring on purpose: the point of the lab is the infrastructure
around it, and the signals it emits (health, logs, metrics) when things break.
"""

from __future__ import annotations

import json
import logging
import os
import socket
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import psycopg
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    Counter,
    Gauge,
    Histogram,
    generate_latest,
)
from pydantic import BaseModel, Field

from oidc import OIDCConfig, TokenError, validate_bearer


# ---------------------------------------------------------------- config
class Settings:
    """All config comes from the environment (12-factor), read once at startup."""

    def __init__(self) -> None:
        self.replica = os.getenv("REPLICA_NAME", socket.gethostname())
        self.db_host = os.getenv("DB_HOST", "db.lab.internal")
        self.db_port = int(os.getenv("DB_PORT", "5432"))
        self.db_name = os.getenv("DB_NAME", "supportops")
        self.db_user = os.getenv("DB_USER", "supportops")
        self.db_password = os.getenv("DB_PASSWORD", "")
        # Short timeout: a hung DB should make /health fail fast, not hang nginx.
        self.db_connect_timeout = int(os.getenv("DB_CONNECT_TIMEOUT", "2"))
        self.data_dir = Path(os.getenv("DATA_DIR", "/data"))
        self.fault_hooks = os.getenv("FAULT_HOOKS", "0") == "1"


settings = Settings()


# ---------------------------------------------------------------- logging
class JsonFormatter(logging.Formatter):
    """One JSON object per line: easy to grep, easy to ship to a log pipeline."""

    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "ts": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
            "level": record.levelname,
            "replica": settings.replica,
            "msg": record.getMessage(),
        }
        extra = getattr(record, "extra_fields", None)
        if extra:
            payload.update(extra)
        return json.dumps(payload)


def _build_logger() -> logging.Logger:
    logger = logging.getLogger("supportops")
    logger.setLevel(logging.INFO)
    if not logger.handlers:
        handler = logging.StreamHandler(sys.stdout)
        handler.setFormatter(JsonFormatter())
        logger.addHandler(handler)
    logger.propagate = False
    return logger


log = _build_logger()


def log_event(level: int, msg: str, **fields: object) -> None:
    log.log(level, msg, extra={"extra_fields": fields})


# ---------------------------------------------------------------- metrics
REQUESTS = Counter(
    "http_requests_total", "HTTP requests", ["method", "path", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency",
    ["path"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10),
)
DB_UP = Gauge("app_db_up", "1 if the last DB check succeeded")
DATA_USED = Gauge("app_data_dir_used_ratio", "Fraction of DATA_DIR blocks used")
DATA_INODES = Gauge("app_data_dir_inodes_used_ratio", "Fraction of DATA_DIR inodes used")
MEM_LIMIT = Gauge("app_memory_limit_bytes", "cgroup memory limit (0 = unlimited)")
MEM_USED = Gauge("app_memory_usage_bytes", "cgroup memory usage")


def _read_int(path: str) -> int | None:
    try:
        raw = Path(path).read_text().strip()
    except OSError:
        return None
    if raw == "max":
        return 0
    try:
        return int(raw)
    except ValueError:
        return None


def refresh_resource_gauges() -> None:
    """Computed at scrape time so Prometheus always sees current values."""
    try:
        st = os.statvfs(settings.data_dir)
        if st.f_blocks:
            DATA_USED.set(1 - st.f_bavail / st.f_blocks)
        if st.f_files:
            DATA_INODES.set(1 - st.f_favail / st.f_files)
    except OSError:
        pass
    # cgroup v2 first, then v1.
    limit = _read_int("/sys/fs/cgroup/memory.max")
    if limit is None:
        limit = _read_int("/sys/fs/cgroup/memory/memory.limit_in_bytes")
    usage = _read_int("/sys/fs/cgroup/memory.current")
    if usage is None:
        usage = _read_int("/sys/fs/cgroup/memory/memory.usage_in_bytes")
    if limit is not None:
        MEM_LIMIT.set(limit)
    if usage is not None:
        MEM_USED.set(usage)


# ---------------------------------------------------------------- db
def db_connect() -> psycopg.Connection:
    # A new connection per request is slower than a pool, but it means every
    # request re-resolves DNS and re-authenticates. That makes DNS and
    # credential faults visible immediately, which is what a lab wants.
    return psycopg.connect(
        host=settings.db_host,
        port=settings.db_port,
        dbname=settings.db_name,
        user=settings.db_user,
        password=settings.db_password,
        connect_timeout=settings.db_connect_timeout,
    )


# ---------------------------------------------------------------- app
app = FastAPI(title="SupportOps Lab API", version="1.0.0")
oidc_config = OIDCConfig.from_env()


@app.middleware("http")
async def access_log_and_metrics(request: Request, call_next):
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        elapsed = time.perf_counter() - start
        route = request.scope.get("route")
        path = getattr(route, "path", "unmatched")
        if path != "/metrics":
            REQUESTS.labels(request.method, path, str(status)).inc()
            LATENCY.labels(path).observe(elapsed)
        log_event(
            logging.INFO,
            "request",
            method=request.method,
            path=request.url.path,
            status=status,
            duration_ms=round(elapsed * 1000, 1),
            client=request.client.host if request.client else None,
        )


class ItemIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    note: str = Field(default="", max_length=500)


@app.get("/health")
def health() -> JSONResponse:
    try:
        with db_connect() as conn:
            conn.execute("SELECT 1")
        DB_UP.set(1)
        return JSONResponse({"status": "ok", "db": "ok", "replica": settings.replica})
    except Exception as exc:  # noqa: BLE001 - we want every failure reported
        DB_UP.set(0)
        log_event(logging.ERROR, "health check failed", error=str(exc), db_host=settings.db_host)
        return JSONResponse(
            {"status": "degraded", "db": "error", "error": str(exc), "replica": settings.replica},
            status_code=503,
        )


@app.get("/whoami")
def whoami() -> dict:
    return {
        "replica": settings.replica,
        "hostname": socket.gethostname(),
        "time_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }


@app.get("/items")
def list_items() -> dict:
    try:
        with db_connect() as conn:
            rows = conn.execute(
                "SELECT id, name, note, created_at FROM items ORDER BY id DESC LIMIT 50"
            ).fetchall()
    except Exception as exc:  # noqa: BLE001
        log_event(logging.ERROR, "list_items failed", error=str(exc))
        raise HTTPException(status_code=500, detail="database error") from exc
    return {
        "replica": settings.replica,
        "items": [
            {"id": r[0], "name": r[1], "note": r[2], "created_at": r[3].isoformat()} for r in rows
        ],
    }


@app.post("/items", status_code=201)
def create_item(item: ItemIn) -> dict:
    try:
        conn = db_connect()
    except Exception as exc:  # noqa: BLE001
        log_event(logging.ERROR, "create_item db connect failed", error=str(exc))
        raise HTTPException(status_code=500, detail="database error") from exc
    with conn:
        row = conn.execute(
            "INSERT INTO items (name, note) VALUES (%s, %s) RETURNING id",
            (item.name, item.note),
        ).fetchone()
        # Every write is also appended to a local audit file. If the data volume
        # is full, the write fails and the DB transaction is rolled back.
        try:
            settings.data_dir.mkdir(parents=True, exist_ok=True)
            with open(settings.data_dir / "audit.log", "a", encoding="utf-8") as fh:
                fh.write(json.dumps({"id": row[0], "name": item.name, "ts": time.time()}) + "\n")
                fh.flush()
                os.fsync(fh.fileno())
        except OSError as exc:
            conn.rollback()
            log_event(logging.ERROR, "audit write failed", error=str(exc), data_dir=str(settings.data_dir))
            raise HTTPException(status_code=507, detail=f"audit write failed: {exc.strerror}") from exc
    return {"id": row[0], "replica": settings.replica}


@app.get("/me")
def me(request: Request) -> dict:
    """Validate an OIDC bearer token (scenario 12)."""
    if not oidc_config.enabled:
        raise HTTPException(status_code=503, detail="OIDC not configured")
    try:
        claims = validate_bearer(request.headers.get("authorization", ""), oidc_config)
    except TokenError as exc:
        log_event(
            logging.WARNING,
            "token rejected",
            reason=exc.reason,
            server_time=int(time.time()),
            token_iat=exc.claims.get("iat"),
            token_exp=exc.claims.get("exp"),
        )
        raise HTTPException(status_code=401, detail=f"token rejected: {exc.reason}") from exc
    return {"replica": settings.replica, "sub": claims.get("sub"), "user": claims.get("preferred_username")}


@app.get("/metrics")
def metrics() -> Response:
    refresh_resource_gauges()
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


# ---------------------------------------------------------------- fault hooks
# Lab-only hooks used by scenario inject scripts. Disabled unless FAULT_HOOKS=1.
_leak: list[bytes] = []


@app.post("/debug/leak")
def debug_leak(mb: int = 10) -> dict:
    """Simulate a memory leak: allocate `mb` MiB and never free it."""
    if not settings.fault_hooks:
        raise HTTPException(status_code=404)
    mb = max(1, min(mb, 512))
    _leak.append(b"\x01" * (mb * 1024 * 1024))  # filled bytes, so RSS really grows
    held = sum(len(b) for b in _leak) // (1024 * 1024)
    log_event(logging.WARNING, "debug leak", added_mb=mb, held_mb=held)
    return {"replica": settings.replica, "held_mb": held}
