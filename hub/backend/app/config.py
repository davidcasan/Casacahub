"""Onde estão os serviços e suas chaves.

As chaves de API não são copiadas para lugar nenhum: são lidas, a cada uso (com cache curto),
dos próprios arquivos de configuração de cada app no servidor. Trocar uma chave num app
passa a valer aqui sozinho.
"""
from __future__ import annotations

import json
import os
import re
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

U = Path(os.environ.get("CASACAHUB_USER_HOME", r"C:\Users\Casaca Server"))
APPS = U / "Apps"
DATA = Path(os.environ.get("CASACAHUB_DATA", str(APPS / "CasacaHub" / "data")))
UPDATES_FILE = DATA / "updates.json"
PORT = int(os.environ.get("CASACAHUB_PORT", "8794"))

LOCAL = "http://127.0.0.1"


@dataclass(frozen=True)
class Service:
    id: str
    name: str
    desc: str
    port: int
    group: str            # media | play | admin
    base: str = ""        # URL Base configurada no app (também é o caminho no proxy)
    proxied: bool = False # acessível em http://servidor/<base>/ pelo Caddy
    admin_only: bool = False

    @property
    def url(self) -> str:
        return f"{LOCAL}:{self.port}{self.base}"


SERVICES: list[Service] = [
    Service("jellyfin", "Jellyfin", "Filmes, séries e música", 8096, "media"),
    Service("seerr", "Seerr", "Pedir filmes e séries", 5055, "media"),
    Service("aurral", "Aurral", "Música", 3001, "media"),
    Service("playarr", "Playarr", "Jogos e emuladores", 8790, "play"),
    Service("novelarr", "Novelarr", "Livros e HQ", 8792, "play"),
    Service("radarr", "Radarr", "Filmes", 7878, "admin", "/radarr", True, True),
    Service("sonarr", "Sonarr", "Séries", 8989, "admin", "/sonarr", True, True),
    Service("prowlarr", "Prowlarr", "Indexadores", 9696, "admin", "/prowlarr", True, True),
    Service("bazarr", "Bazarr", "Legendas", 6767, "admin", "/bazarr", True, True),
    Service("qbit", "qBittorrent", "Downloads", 8080, "admin", "/qbit", True, True),
    Service("mylar", "Mylar3", "Quadrinhos", 8090, "admin", admin_only=True),
    Service("slskd", "slskd", "Soulseek", 5030, "admin", admin_only=True),
]
BY_ID = {s.id: s for s in SERVICES}

# ------------------------------------------------------------------ leitura de chaves (cache 60 s)
_cache: dict[str, tuple[float, object]] = {}


def _cached(key: str, fn, ttl: float = 60.0):
    now = time.monotonic()
    hit = _cache.get(key)
    if hit and now - hit[0] < ttl:
        return hit[1]
    val = fn()
    _cache[key] = (now, val)
    return val


def _arr_key(app: str) -> str:
    def read():
        root = ET.parse(Path(r"C:\ProgramData") / app / "config.xml").getroot()
        return root.findtext("ApiKey") or ""
    return _cached(f"arr:{app}", read)


def radarr_key() -> str: return _arr_key("Radarr")
def sonarr_key() -> str: return _arr_key("Sonarr")
def prowlarr_key() -> str: return _arr_key("Prowlarr")


def _seerr_settings() -> dict:
    return _cached("seerr", lambda: json.loads((APPS / "Seerr" / "config" / "settings.json").read_text("utf-8")))


def seerr_key() -> str: return _seerr_settings().get("main", {}).get("apiKey", "")
def jellyfin_admin_key() -> str: return _seerr_settings().get("jellyfin", {}).get("apiKey", "")


def _sqlite_setting(db: Path, key: str) -> str:
    import sqlite3
    # immutable: só leitura, sem criar -wal/-shm; a chave de API não muda com o app rodando
    c = sqlite3.connect(f"file:{db}?mode=ro&immutable=1", uri=True)
    try:
        row = c.execute("select value from settings where key = ?", (key,)).fetchone()
        return row[0] if row else ""
    finally:
        c.close()


def playarr_key() -> str:
    return _cached("playarr", lambda: _sqlite_setting(APPS / "Playarr" / "data" / "playarr.db", "api.key"), 600)


def novelarr_key() -> str:
    return _cached("novelarr", lambda: _sqlite_setting(Path(r"C:\CASACASERVER\Novelarr\data\novelarr.db"), "api.key"), 600)


def bazarr_key() -> str:
    def read():
        y = Path(r"C:\ProgramData\Bazarr\config\config.yaml").read_text("utf-8")
        m = re.search(r"(?ms)^auth:\r?\n(.*?)(?=^\S)", y)
        k = re.search(r"apikey:\s*'?([0-9a-f]+)", m.group(1)) if m else None
        return k.group(1) if k else ""
    return _cached("bazarr", read)
