"""Login automático: quem está no hub entra sozinho no Jellyfin, Seerr, Aurral, Playarr e Novelarr.

A senha do hub é a mesma de todos os serviços (ver provision.py) e fica cifrada na sessão.

- Seerr, Playarr e Novelarr guardam a sessão em cookie. Cookie vale para o host inteiro (qualquer porta),
  então o hub entra no serviço pelo servidor e devolve o cookie dele ao navegador, depois redireciona.
- Jellyfin e Aurral guardam o acesso no localStorage, que é separado por origem (host + porta). Por isso
  o Caddy serve /__hub/ também nas portas que embutem esses dois (18096 e 13001): a página daqui roda
  na origem do serviço, grava o acesso e segue para o serviço.
"""
from __future__ import annotations

import html
import json
import time
from urllib.parse import urlsplit

import httpx
from fastapi import HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response

from .auth import Me
from .config import LOCAL

JF = f"{LOCAL}:8096"

# serviço -> (porta direta, porta pela qual o hub o embute)
PORTS = {"jellyfin": (8096, 18096), "aurral": (3001, 13001), "seerr": (5055, 5055),
         "playarr": (8790, 8790), "novelarr": (8792, 8792)}

COOKIE_SVC = {
    # serviço: (cookie, rota que diz se a sessão vale, login, corpo do login)
    "seerr": ("connect.sid", "/api/v1/auth/me", "/api/v1/auth/jellyfin", lambda n, p: {"username": n, "password": p}),
    "playarr": ("playarr_session", "/api/auth/state", "/api/auth/login", lambda n, p: {"name": n, "password": p}),
    "novelarr": ("novelarr_session", "/api/auth/state", "/api/auth/login", lambda n, p: {"name": n, "password": p}),
}

_jf_web: dict[str, tuple[str, float]] = {}   # sid -> (token do Jellyfin para a página web, quando)
_aurral: dict[str, tuple[str, float]] = {}   # sid -> (token do Aurral, expira em)


def _safe_next(nxt: str | None) -> str:
    """Só caminhos locais: nada de mandar o navegador para outro site."""
    if not nxt or not nxt.startswith("/") or nxt.startswith("//"):
        return "/"
    return nxt


def _host(request: Request) -> str:
    return urlsplit(f"//{request.headers.get('host', '')}").hostname or "localhost"


def _pw(me: Me) -> str:
    pw = me.password()
    if not pw:
        raise HTTPException(409, "Saia e entre de novo no hub para ativar o login automático.")
    return pw


async def _logged_in(cl: httpx.AsyncClient, base: str, check: str, cookie: str, value: str | None) -> bool:
    if not value:
        return False
    r = await cl.get(base + check, cookies={cookie: value})
    if r.status_code != 200:
        return False
    try:
        d = r.json()
    except ValueError:
        return False
    return bool(d.get("user") if "user" in d else d.get("id"))


async def cookie_login(svc: str, me: Me, request: Request, nxt: str) -> Response:
    cookie, check, login, body = COOKIE_SVC[svc]
    port = PORTS[svc][0]
    base = f"{LOCAL}:{port}"
    dest = RedirectResponse(f"{request.url.scheme}://{_host(request)}:{port}{_safe_next(nxt)}", status_code=302)
    async with httpx.AsyncClient(timeout=15) as cl:
        if await _logged_in(cl, base, check, cookie, request.cookies.get(cookie)):
            return dest
        r = await cl.post(base + login, json=body(me.name, _pw(me)))
    value = r.cookies.get(cookie)
    if r.status_code >= 300 or not value:
        return _fail(svc, f"{svc} recusou o login ({r.status_code})", port, nxt, request)
    dest.set_cookie(cookie, value, max_age=60 * 60 * 24 * 30, httponly=True, samesite="lax", path="/")
    return dest


async def _jellyfin_token(me: Me) -> str:
    hit = _jf_web.get(me.sid)
    if hit and time.time() - hit[1] < 3600:
        return hit[0]
    client = f'MediaBrowser Client="Jellyfin Web", Device="CasacaHub", DeviceId="casacahub-web-{me.sid[:16]}", Version="1.0"'
    async with httpx.AsyncClient(timeout=15) as cl:
        r = await cl.post(f"{JF}/Users/AuthenticateByName", json={"Username": me.name, "Pw": _pw(me)},
                          headers={"Authorization": client})
    r.raise_for_status()
    token = r.json()["AccessToken"]
    _jf_web[me.sid] = (token, time.time())
    return token


async def _aurral_token(me: Me) -> str:
    hit = _aurral.get(me.sid)
    if hit and hit[1] - time.time() > 3600:
        return hit[0]
    async with httpx.AsyncClient(timeout=15) as cl:
        r = await cl.post(f"{LOCAL}:3001/api/auth/login", json={"username": me.name.lower(), "password": _pw(me)})
    r.raise_for_status()
    d = r.json()
    _aurral[me.sid] = (d["token"], (d.get("expiresAt") or 0) / 1000 or time.time() + 86400)
    return d["token"]


def _page(title: str, script: str) -> HTMLResponse:
    return HTMLResponse(
        f"<!doctype html><meta charset=utf-8><title>{html.escape(title)}</title>"
        f"<body style='background:#0b0e14;color:#94a3b8;font:14px system-ui;display:grid;place-items:center;height:100vh'>"
        f"Entrando no {html.escape(title)}…<script>{script}</script>",
        headers={"Cache-Control": "no-store"})


def _fail(svc: str, why: str, port: int, nxt: str, request: Request) -> HTMLResponse:
    # Se não der para entrar sozinho, segue para o serviço mesmo assim (a pessoa entra com a senha dela).
    url = f"{request.url.scheme}://{_host(request)}:{port}{_safe_next(nxt)}"
    return _page(svc, f"console.warn({json.dumps(why)});location.replace({json.dumps(url)})")


# Qualidade padrão do Jellyfin neste aparelho: Full HD (10 Mbps é o menor bitrate que o Jellyfin ainda
# entrega em 1080p; arquivos mais leves tocam direto). Gravado uma vez só por aparelho (marca
# casacahub-qualidade), para que a escolha que a pessoa fizer depois no player continue valendo.
# Chaves do jellyfin-web (appSettings): maxbitrate-Video-<na rede?> e enableautobitratebitrate-Video-<na rede?>.
JF_QUALITY_BPS = 10_000_000
JF_QUALITY_JS = (
    "if(!localStorage.getItem('casacahub-qualidade')){"
    "['true','false'].forEach(function(n){"
    f"localStorage.setItem('maxbitrate-Video-'+n,'{JF_QUALITY_BPS}');"
    "localStorage.setItem('enableautobitratebitrate-Video-'+n,'false')});"
    f"localStorage.setItem('casacahub-qualidade','{JF_QUALITY_BPS}')}}"
)


async def storage_login(svc: str, me: Me, request: Request, nxt: str) -> Response:
    """Roda na origem do serviço (porta de embutir): grava o acesso no localStorage e segue."""
    nxt = _safe_next(nxt)
    try:
        if svc == "jellyfin":
            token = await _jellyfin_token(me)
            async with httpx.AsyncClient(timeout=5) as cl:
                info = (await cl.get(f"{JF}/System/Info/Public")).json()
            server = {"Id": info["Id"], "Name": info.get("ServerName"), "UserId": me.user_id, "AccessToken": token,
                      "DateLastAccessed": int(time.time() * 1000), "LastConnectionMode": 2}
            script = (
                "var s=" + json.dumps(server) + ";s.ManualAddress=location.origin;"
                "var c={};try{c=JSON.parse(localStorage.getItem('jellyfin_credentials'))||{}}catch(e){}"
                "c.Servers=(c.Servers||[]).filter(function(x){return x.Id!==s.Id});c.Servers.unshift(s);"
                "localStorage.setItem('jellyfin_credentials',JSON.stringify(c));"
                + JF_QUALITY_JS +
                f"location.replace({json.dumps(nxt if nxt != '/' else '/web/')})")
        else:
            token = await _aurral_token(me)
            script = (f"localStorage.setItem('auth_token',{json.dumps(token)});"
                      f"location.replace({json.dumps(nxt)})")
    except Exception as e:  # noqa: BLE001
        return _fail(svc, f"login automático falhou: {e.__class__.__name__}", PORTS[svc][1], nxt, request)
    return _page(svc.capitalize(), script)


def forget(sid: str) -> None:
    _jf_web.pop(sid, None)
    _aurral.pop(sid, None)
