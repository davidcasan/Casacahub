"""Contas iguais em todos os serviços.

Cada pessoa tem o mesmo nome e a mesma senha no Jellyfin, Seerr, Aurral, Playarr e Novelarr.
Quem já tem conta num serviço continua com ela (só a senha é alinhada); o que falta é criado,
sempre como usuário comum. O admin que está usando o hub é quem autoriza as mudanças.
"""
from __future__ import annotations

import httpx

from . import config
from .config import LOCAL

JF = f"{LOCAL}:8096"
SEERR = f"{LOCAL}:5055/api/v1"
AURRAL = f"{LOCAL}:3001/api"
PLAYARR = f"{LOCAL}:8790/api"
NOVELARR = f"{LOCAL}:8792/api"

SERVICES = ["jellyfin", "seerr", "aurral", "playarr", "novelarr"]

# Bits de permissão do Seerr
SEERR_ADMIN, SEERR_REQUEST, SEERR_AUTO_APPROVE = 2, 32, 128
SEERR_REQUEST_ANY = SEERR_ADMIN | SEERR_REQUEST | (1 << 18) | (1 << 19)  # pedir, pedir filme, pedir série


def _err(e: Exception) -> str:
    """Mensagem curta: a que o serviço devolveu, se houver."""
    if isinstance(e, httpx.HTTPStatusError):
        try:
            d = e.response.json()
            msg = d.get("error") or d.get("message") or d.get("detail") if isinstance(d, dict) else None
        except ValueError:
            msg = None
        return f"erro: {msg or e.response.status_code}"
    return f"erro: {e}"


def _same(a: str | None, b: str) -> bool:
    return (a or "").strip().lower() == b.strip().lower()


class Admin:
    """Credenciais de quem está administrando (para os serviços que não têm chave de API de admin)."""

    def __init__(self, name: str, password: str, jf_headers: dict):
        self.name, self.password, self.jf = name, password, jf_headers
        self._aurral: str | None = None

    async def aurral(self, cl: httpx.AsyncClient) -> dict:
        if not self._aurral:
            r = await cl.post(f"{AURRAL}/auth/login", json={"username": self.name, "password": self.password})
            r.raise_for_status()
            self._aurral = r.json()["token"]
        return {"Authorization": f"Bearer {self._aurral}"}


# ------------------------------------------------------------------ quem tem conta onde
async def inventory(adm: Admin) -> list[dict]:
    """Uma linha por pessoa (a partir do Jellyfin), dizendo em quais serviços ela tem conta."""
    async with httpx.AsyncClient(timeout=15) as cl:
        jf = (await cl.get(f"{JF}/Users", headers=adm.jf)).json()
        seerr = (await cl.get(f"{SEERR}/user", params={"take": 500},
                              headers={"X-Api-Key": config.seerr_key()})).json().get("results", [])
        aurral = (await cl.get(f"{AURRAL}/users", headers=await adm.aurral(cl))).json()
        if isinstance(aurral, dict):
            aurral = aurral.get("users", [])
        playarr = (await cl.get(f"{PLAYARR}/users", headers={"X-Api-Key": config.playarr_key()})).json()
        novelarr = (await cl.get(f"{NOVELARR}/users", headers={"X-Api-Key": config.novelarr_key()})).json()

    out = []
    for u in jf:
        name = u["Name"]
        su = next((x for x in seerr if _same(x.get("jellyfinUsername"), name)), None)
        out.append({
            "name": name,
            "isAdmin": bool(u["Policy"]["IsAdministrator"]),
            "canRequest": bool(su and su.get("permissions", 0) & SEERR_REQUEST_ANY),
            "services": {
                "jellyfin": True,
                "seerr": su is not None,
                "aurral": any(_same(x.get("username"), name) for x in aurral),
                "playarr": any(_same(x.get("name"), name) for x in playarr),
                "novelarr": any(_same(x.get("name"), name) for x in novelarr),
            },
        })
    return out


# ------------------------------------------------------------------ criar / alinhar
async def ensure(adm: Admin, name: str, password: str, can_request: bool | None) -> dict[str, str]:
    """Garante a conta `name` com `password` em todos os serviços. Devolve o que aconteceu em cada um.

    can_request: True/False ajusta a permissão de pedir no Seerr; None mantém a atual
    (contas novas no Seerr ficam com o padrão do Seerr).
    """
    res: dict[str, str] = {}
    async with httpx.AsyncClient(timeout=20) as cl:
        # Jellyfin primeiro: o Seerr importa a conta de lá.
        jf_id = None
        try:
            users = (await cl.get(f"{JF}/Users", headers=adm.jf)).json()
            u = next((x for x in users if _same(x["Name"], name)), None)
            if u and u["Policy"]["IsAdministrator"] and not _same(name, adm.name):
                raise ValueError("é administrador; altere pelo próprio Jellyfin")
            if u:
                jf_id = u["Id"]
                r = await cl.post(f"{JF}/Users/{jf_id}/Password", headers=adm.jf,
                                  json={"CurrentPw": adm.password if _same(name, adm.name) else "",
                                        "NewPw": password, "ResetPassword": False})
                r.raise_for_status()
                res["jellyfin"] = "senha alinhada"
            else:
                r = await cl.post(f"{JF}/Users/New", headers=adm.jf, json={"Name": name, "Password": password})
                r.raise_for_status()
                jf_id = r.json()["Id"]
                res["jellyfin"] = "conta criada"
        except Exception as e:  # noqa: BLE001
            res["jellyfin"] = _err(e)

        # Seerr: entra com a senha do Jellyfin, então só precisa existir e ter a permissão certa.
        try:
            h = {"X-Api-Key": config.seerr_key()}
            us = (await cl.get(f"{SEERR}/user", params={"take": 500}, headers=h)).json().get("results", [])
            su = next((x for x in us if _same(x.get("jellyfinUsername"), name)), None)
            msg = "já tinha conta (senha vem do Jellyfin)"
            if not su:
                if not jf_id:
                    raise ValueError("sem conta no Jellyfin para importar")
                r = await cl.post(f"{SEERR}/user/import-from-jellyfin", headers=h, json={"jellyfinUserIds": [jf_id]})
                r.raise_for_status()
                su = r.json()[0]
                msg = "conta criada"
            if can_request is not None and not su.get("permissions", 0) & SEERR_ADMIN:
                perms = su.get("permissions", 0)
                want = (perms | SEERR_REQUEST) if can_request else (perms & ~SEERR_REQUEST_ANY & ~SEERR_AUTO_APPROVE)
                if want != perms:
                    r = await cl.post(f"{SEERR}/user/{su['id']}/settings/permissions", headers=h, json={"permissions": want})
                    r.raise_for_status()
                msg += ", pode pedir" if can_request else ", sem pedir"
            res["seerr"] = msg
        except Exception as e:  # noqa: BLE001
            res["seerr"] = _err(e)

        # Aurral (só tem login de admin, não chave): usa a conta do admin que está no hub.
        try:
            h = await adm.aurral(cl)
            us = (await cl.get(f"{AURRAL}/users", headers=h)).json()
            if isinstance(us, dict):
                us = us.get("users", [])
            u = next((x for x in us if _same(x.get("username"), name)), None)
            if u and u.get("role") == "admin" and not _same(name, adm.name):
                raise ValueError("é administrador; altere pelo próprio Aurral")
            if u:
                r = await cl.patch(f"{AURRAL}/users/{u['id']}", headers=h, json={"password": password, **({"currentPassword": adm.password} if _same(name, adm.name) else {})})
                r.raise_for_status()
                res["aurral"] = "senha alinhada"
            else:
                r = await cl.post(f"{AURRAL}/users", headers=h,
                                  json={"username": name.lower(), "password": password, "role": "user"})
                r.raise_for_status()
                res["aurral"] = "conta criada"
        except Exception as e:  # noqa: BLE001
            res["aurral"] = _err(e)

        # Playarr e Novelarr: a chave de API age como o admin.
        for svc, base, key in (("playarr", PLAYARR, config.playarr_key), ("novelarr", NOVELARR, config.novelarr_key)):
            try:
                h = {"X-Api-Key": key()}
                us = (await cl.get(f"{base}/users", headers=h)).json()
                u = next((x for x in us if _same(x.get("name"), name)), None)
                if u and u.get("is_admin") and not _same(name, adm.name):
                    raise ValueError("é administrador; altere pelo próprio serviço")
                if u:
                    r = await cl.put(f"{base}/users/{u['id']}", headers=h, json={"password": password})
                    r.raise_for_status()
                    res[svc] = "senha alinhada"
                else:
                    r = await cl.post(f"{base}/users", headers=h, json={"name": name, "password": password, "is_admin": False})
                    r.raise_for_status()
                    res[svc] = "conta criada"
            except Exception as e:  # noqa: BLE001
                res[svc] = _err(e)
    return res
