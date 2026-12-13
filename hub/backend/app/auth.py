"""Login único: a conta do Jellyfin é a conta do hub.

O login é validado no próprio Jellyfin. A sessão guarda o token do Jellyfin daquele usuário
(para ver só a biblioteca dele) e se ele é administrador.
"""
from __future__ import annotations

import secrets
import sqlite3
import time
from dataclasses import dataclass

import httpx
from fastapi import Depends, HTTPException, Request, Response

from . import secret
from .config import DATA, LOCAL

COOKIE = "casacahub_session"
TTL = 60 * 60 * 24 * 90  # 90 dias
JF = f"{LOCAL}:8096"


def jf_client(sid: str) -> str:
    # DeviceId único por sessão: o Jellyfin revoga o token anterior quando o mesmo aparelho loga de novo.
    return f'MediaBrowser Client="CasacaHub", Device="CasacaHub", DeviceId="casacahub-{sid[:16]}", Version="1.0"'


@dataclass
class Me:
    sid: str
    user_id: str      # id do usuário no Jellyfin
    name: str
    is_admin: bool
    jf_token: str

    def password(self) -> str | None:
        """Senha do hub (a mesma de todos os serviços), decifrada. None em sessões antigas."""
        with _db() as c:
            row = c.execute("select pw_enc from sessions where sid = ?", (self.sid,)).fetchone()
        return secret.unprotect(row[0]) if row and row[0] else None


def _db() -> sqlite3.Connection:
    DATA.mkdir(parents=True, exist_ok=True)
    c = sqlite3.connect(DATA / "hub.db")
    c.execute("create table if not exists sessions (sid text primary key, user_id text, name text, is_admin int, jf_token text, expires int)")
    c.execute("create table if not exists prefs (user_id text, key text, value text, primary key (user_id, key))")
    if "pw_enc" not in {r[1] for r in c.execute("pragma table_info(sessions)")}:
        c.execute("alter table sessions add column pw_enc text")
    return c


async def login(username: str, password: str, response: Response) -> Me:
    sid = secrets.token_urlsafe(32)
    async with httpx.AsyncClient(timeout=15) as cl:
        r = await cl.post(f"{JF}/Users/AuthenticateByName", json={"Username": username, "Pw": password},
                          headers={"Authorization": jf_client(sid)})
    if r.status_code != 200:
        raise HTTPException(401, "Usuário ou senha inválidos")
    d = r.json()
    u = d["User"]
    me = Me(sid, u["Id"], u["Name"], bool(u.get("Policy", {}).get("IsAdministrator")), d["AccessToken"])
    with _db() as c:
        c.execute("delete from sessions where expires < ?", (int(time.time()),))
        c.execute("insert into sessions (sid, user_id, name, is_admin, jf_token, expires, pw_enc) values (?,?,?,?,?,?,?)",
                  (me.sid, me.user_id, me.name, int(me.is_admin), me.jf_token, int(time.time()) + TTL,
                   secret.protect(password)))
    response.set_cookie(COOKIE, me.sid, max_age=TTL, httponly=True, samesite="lax")
    return me


def logout(request: Request, response: Response) -> None:
    sid = request.cookies.get(COOKIE)
    if sid:
        with _db() as c:
            c.execute("delete from sessions where sid = ?", (sid,))
        from . import sso
        sso.forget(sid)
    response.delete_cookie(COOKIE)
    # sai também dos serviços em que o hub fez o login
    for name in ("connect.sid", "playarr_session", "novelarr_session"):
        response.delete_cookie(name, path="/")


def drop(sid: str) -> None:
    with _db() as c:
        c.execute("delete from sessions where sid = ?", (sid,))


def current_user(request: Request) -> Me:
    sid = request.cookies.get(COOKIE)
    if sid:
        with _db() as c:
            row = c.execute("select sid, user_id, name, is_admin, jf_token from sessions where sid = ? and expires > ?",
                            (sid, int(time.time()))).fetchone()
        if row:
            return Me(row[0], row[1], row[2], bool(row[3]), row[4])
    raise HTTPException(401, "Faça login")


def require_admin(me: Me = Depends(current_user)) -> Me:
    if not me.is_admin:
        raise HTTPException(403, "Só administradores")
    return me


def get_pref(user_id: str, key: str) -> str | None:
    with _db() as c:
        row = c.execute("select value from prefs where user_id = ? and key = ?", (user_id, key)).fetchone()
    return row[0] if row else None


def set_pref(user_id: str, key: str, value: str | None) -> None:
    with _db() as c:
        if value is None:
            c.execute("delete from prefs where user_id = ? and key = ?", (user_id, key))
        else:
            c.execute("insert or replace into prefs values (?,?,?)", (user_id, key, value))
