"""Unit tests that run without a database or Keycloak.

DB-dependent paths are tested for their failure behaviour (which is what the
lab cares about); the happy path is covered by the live verify scripts.
"""

import os
import sys
import time
from pathlib import Path

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

# Point the app at a port where nothing listens so DB calls fail fast.
os.environ.setdefault("DB_HOST", "127.0.0.1")
os.environ.setdefault("DB_PORT", "1")
os.environ.setdefault("DB_CONNECT_TIMEOUT", "1")
os.environ.setdefault("REPLICA_NAME", "test-replica")

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402
from oidc import OIDCConfig, TokenError, validate_bearer  # noqa: E402

client = TestClient(main.app)


def test_whoami_reports_replica():
    r = client.get("/whoami")
    assert r.status_code == 200
    assert r.json()["replica"] == "test-replica"


def test_health_returns_503_when_db_unreachable():
    r = client.get("/health")
    assert r.status_code == 503
    body = r.json()
    assert body["status"] == "degraded"
    assert body["db"] == "error"


def test_items_returns_500_when_db_unreachable():
    assert client.get("/items").status_code == 500


def test_post_items_validates_input():
    assert client.post("/items", json={"name": ""}).status_code == 422


def test_metrics_exposes_request_counter():
    client.get("/whoami")
    r = client.get("/metrics")
    assert r.status_code == 200
    assert 'http_requests_total{method="GET",path="/whoami",status="200"}' in r.text
    assert "app_memory_limit_bytes" in r.text


def test_fault_hooks_disabled_by_default():
    main.settings.fault_hooks = False
    assert client.post("/debug/leak?mb=1").status_code == 404


def test_me_without_oidc_config_is_503():
    assert client.get("/me").status_code == 503


# ---------------- OIDC validation ----------------
class _FakeKey:
    def __init__(self, key):
        self.key = key


class _FakeJWKS:
    def __init__(self, public_key):
        self._k = _FakeKey(public_key)

    def get_signing_key_from_jwt(self, _token):
        return self._k


@pytest.fixture()
def keypair():
    private = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    return private, private.public_key()


def _cfg(public_key):
    cfg = OIDCConfig(issuer="http://issuer.test/realms/lab", jwks_url="http://unused", audience="")
    cfg._jwks = _FakeJWKS(public_key)
    return cfg


def _token(private, **overrides):
    now = int(time.time())
    claims = {"iss": "http://issuer.test/realms/lab", "sub": "u1", "iat": now, "exp": now + 300}
    claims.update(overrides)
    return jwt.encode(claims, private, algorithm="RS256")


def test_valid_token_accepted(keypair):
    private, public = keypair
    claims = validate_bearer("Bearer " + _token(private), _cfg(public))
    assert claims["sub"] == "u1"


def test_expired_token_rejected(keypair):
    private, public = keypair
    now = int(time.time())
    with pytest.raises(TokenError, match="expired"):
        validate_bearer("Bearer " + _token(private, iat=now - 600, exp=now - 300), _cfg(public))


def test_future_iat_rejected_as_clock_skew(keypair):
    private, public = keypair
    now = int(time.time())
    with pytest.raises(TokenError, match="not yet valid"):
        validate_bearer("Bearer " + _token(private, iat=now + 600, exp=now + 900), _cfg(public))


def test_wrong_issuer_rejected(keypair):
    private, public = keypair
    with pytest.raises(TokenError, match="issuer"):
        validate_bearer("Bearer " + _token(private, iss="http://evil"), _cfg(public))
