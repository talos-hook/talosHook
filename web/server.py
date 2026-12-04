#!/usr/bin/env python3
"""Serve the Talos site and the wallet-locked admin API.

Only the address in ADMIN_ADDRESS (project .env) can sign in.
The signature is a personal_sign. It does not send a transaction.
"""

from __future__ import annotations

import json
import secrets
import time
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

from eth_account import Account
from eth_account.messages import encode_defunct

ROOT = Path(__file__).resolve().parent
PROJECT = ROOT.parent
SITE_PATH = ROOT / "data" / "site.json"
POSTS_PATH = ROOT / "data" / "posts.json"
PROGRESS_PATH = ROOT / "data" / "progress.json"

sessions: dict[str, float] = {}
nonces: dict[str, float] = {}
SESSION_SECONDS = 60 * 60 * 12
NONCE_SECONDS = 60 * 5


def admin_address() -> str:
    env = PROJECT / ".env"
    if not env.exists():
        return ""
    for line in env.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        if key.strip() == "ADMIN_ADDRESS":
            return value.strip().lower()
    return ""


def read_json(path: Path, fallback):
    if not path.exists():
        return fallback
    return json.loads(path.read_text())


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n")
    tmp.replace(path)


def sign_in_message(nonce: str) -> str:
    return (
        "Sign in to Talos admin\n"
        f"Nonce: {nonce}\n"
        "This signature does not spend funds or approve a token."
    )


def clean(store: dict[str, float]) -> None:
    now = time.time()
    for key, expiry in list(store.items()):
        if expiry < now:
            store.pop(key, None)


def valid_url(value: str) -> bool:
    if value == "":
        return True
    lowered = value.lower()
    if not (lowered.startswith("https://") or lowered.startswith("http://")):
        return False
    return len(value) <= 300 and " " not in value


def valid_token(value: str) -> bool:
    if value == "":
        return True
    if len(value) != 42 or not value.startswith("0x"):
        return False
    try:
        int(value[2:], 16)
    except ValueError:
        return False
    return True


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        if path == "/api/me":
            self._json({"ok": self._session_ok()})
            return
        if path == "/api/posts":
            if not self._session_ok():
                self._json({"error": "Sign in required."}, 401)
                return
            library = read_json(POSTS_PATH, [])
            progress = read_json(PROGRESS_PATH, {"done": []})
            self._json({"posts": library, "done": progress.get("done", [])})
            return
        if path == "/admin":
            self.path = "/admin/index.html"
        super().do_GET()

    def do_POST(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        if path == "/api/nonce":
            self._nonce()
            return
        if path == "/api/login":
            self._login()
            return
        if path == "/api/logout":
            self._logout()
            return
        if path == "/api/site":
            self._save_site()
            return
        if path == "/api/posts":
            self._mark_post()
            return
        self._json({"error": "Unknown route."}, 404)

    def _body(self) -> dict:
        try:
            length = int(self.headers.get("Content-Length", "0") or 0)
        except ValueError:
            return {}
        if length < 0 or length > 100_000:
            return {}
        raw = self.rfile.read(length) if length else b"{}"
        try:
            data = json.loads(raw.decode() or "{}")
        except json.JSONDecodeError:
            return {}
        return data if isinstance(data, dict) else {}

    def _json(self, data: dict, status: int = 200, cookie: str | None = None) -> None:
        raw = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        if cookie is not None:
            self.send_header("Set-Cookie", cookie)
        self.end_headers()
        self.wfile.write(raw)

    def _cookie(self) -> str:
        header = self.headers.get("Cookie", "")
        for part in header.split(";"):
            name, _, value = part.strip().partition("=")
            if name == "talos_admin":
                return value
        return ""

    def _session_ok(self) -> bool:
        clean(sessions)
        token = self._cookie()
        return bool(token) and token in sessions

    def _require(self) -> bool:
        if self._session_ok():
            return True
        self._json({"error": "Sign in required."}, 401)
        return False

    def _nonce(self) -> None:
        clean(nonces)
        if not admin_address():
            self._json({"error": "Set ADMIN_ADDRESS in the project .env and restart the server."}, 503)
            return
        nonce = secrets.token_hex(16)
        nonces[nonce] = time.time() + NONCE_SECONDS
        self._json({"message": sign_in_message(nonce)})

    def _login(self) -> None:
        expected = admin_address()
        if not expected:
            self._json({"error": "Set ADMIN_ADDRESS in the project .env and restart the server."}, 503)
            return
        data = self._body()
        message = ""
        # The nonce is inside the signed message. Recover it from there.
        signature = str(data.get("signature", ""))
        address = str(data.get("address", "")).lower()
        # Client sends the message back so we can match a live nonce.
        # Accept either an explicit message or rebuild is not possible, so require message.
        message = str(data.get("message", ""))
        nonce = ""
        for line in message.splitlines():
            if line.startswith("Nonce: "):
                nonce = line.split(" ", 1)[1].strip()
        clean(nonces)
        if nonce not in nonces or message != sign_in_message(nonce):
            nonces.pop(nonce, None)
            self._json({"error": "That sign-in expired. Try again."}, 401)
            return
        nonces.pop(nonce, None)
        try:
            recovered = Account.recover_message(encode_defunct(text=message), signature=signature).lower()
        except Exception:
            self._json({"error": "The signature could not be checked."}, 401)
            return
        if recovered != expected or address != expected:
            self._json({"error": "This wallet is not the admin."}, 403)
            return
        token = secrets.token_hex(32)
        sessions[token] = time.time() + SESSION_SECONDS
        cookie = f"talos_admin={token}; HttpOnly; SameSite=Strict; Path=/; Max-Age={SESSION_SECONDS}"
        self._json({"ok": True}, cookie=cookie)

    def _logout(self) -> None:
        sessions.pop(self._cookie(), None)
        self._json({"ok": True}, cookie="talos_admin=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0")

    def _save_site(self) -> None:
        if not self._require():
            return
        data = self._body()
        symbol = str(data.get("symbol", "")).strip()
        token = str(data.get("token", "")).strip()
        links = data.get("links") if isinstance(data.get("links"), dict) else {}
        clean_links = {}
        for key in ("x", "github", "discord", "telegram"):
            value = str(links.get(key, "")).strip()
            if not valid_url(value):
                self._json({"error": f"{key} needs an http or https link."}, 400)
                return
            clean_links[key] = value
        if not valid_token(token):
            self._json({"error": "The token address should be a 0x address, or blank."}, 400)
            return
        if len(symbol) > 16:
            self._json({"error": "Keep the symbol to 16 characters."}, 400)
            return
        write_json(SITE_PATH, {"token": token, "symbol": symbol, "links": clean_links})
        self._json({"ok": True})

    def _mark_post(self) -> None:
        if not self._require():
            return
        data = self._body()
        post_id = str(data.get("id", "")).strip()
        library = read_json(POSTS_PATH, [])
        known = {item.get("id") for item in library if isinstance(item, dict)}
        if post_id not in known:
            self._json({"error": "Unknown post."}, 404)
            return
        progress = read_json(PROGRESS_PATH, {"done": []})
        done = [item for item in progress.get("done", []) if isinstance(item, str)]
        if data.get("complete") is True and post_id not in done:
            done.append(post_id)
        if data.get("complete") is False:
            done = [item for item in done if item != post_id]
        write_json(PROGRESS_PATH, {"done": done})
        self._json({"ok": True, "done": done})


def main() -> None:
    import sys
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 4173
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"Talos site on http://127.0.0.1:{port}")
    print("Admin wallet:", admin_address() or "(set ADMIN_ADDRESS in .env)")
    server.serve_forever()


if __name__ == "__main__":
    main()
