"""Minimal OIDC bearer-token validation for scenario 12.

The API acts as a resource server: it trusts tokens signed by the Keycloak
realm, checks issuer, audience and time claims (exp / iat / nbf) and rejects
everything else with a clear reason, so support can see *why* a token failed.
"""

from __future__ import annotations

import os
from dataclasses import dataclass, field

import jwt


@dataclass
class OIDCConfig:
    issuer: str = ""
    jwks_url: str = ""
    audience: str = ""
    # Allowed clock difference in seconds. 0 = strict, which is what makes
    # clock skew visible in the lab. Real services usually allow 30-60s.
    leeway: int = 0
    _jwks: jwt.PyJWKClient | None = field(default=None, repr=False)

    @property
    def enabled(self) -> bool:
        return bool(self.issuer and self.jwks_url)

    @classmethod
    def from_env(cls) -> "OIDCConfig":
        return cls(
            issuer=os.getenv("OIDC_ISSUER", ""),
            jwks_url=os.getenv("OIDC_JWKS_URL", ""),
            audience=os.getenv("OIDC_AUDIENCE", ""),
            leeway=int(os.getenv("OIDC_LEEWAY_SECONDS", "0")),
        )

    def jwks(self) -> jwt.PyJWKClient:
        if self._jwks is None:
            self._jwks = jwt.PyJWKClient(self.jwks_url, cache_keys=True)
        return self._jwks


class TokenError(Exception):
    def __init__(self, reason: str, claims: dict | None = None) -> None:
        super().__init__(reason)
        self.reason = reason
        self.claims = claims or {}


def validate_bearer(header: str, cfg: OIDCConfig) -> dict:
    if not header.lower().startswith("bearer "):
        raise TokenError("missing bearer token")
    token = header.split(" ", 1)[1].strip()
    try:
        unverified = jwt.decode(token, options={"verify_signature": False})
    except jwt.PyJWTError as exc:
        raise TokenError(f"malformed token: {exc}") from exc
    try:
        key = cfg.jwks().get_signing_key_from_jwt(token)
        return jwt.decode(
            token,
            key.key,
            algorithms=["RS256"],
            issuer=cfg.issuer,
            audience=cfg.audience or None,
            leeway=cfg.leeway,
            options={"verify_aud": bool(cfg.audience), "require": ["exp", "iat"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise TokenError("token expired (exp is in the past for this server's clock)", unverified) from exc
    except jwt.ImmatureSignatureError as exc:
        raise TokenError(f"token not yet valid (iat/nbf in the future for this server's clock): {exc}", unverified) from exc
    except jwt.InvalidIssuerError as exc:
        raise TokenError("wrong issuer", unverified) from exc
    except jwt.InvalidAudienceError as exc:
        raise TokenError("wrong audience", unverified) from exc
    except jwt.PyJWTError as exc:
        raise TokenError(f"invalid token: {exc}", unverified) from exc
