"""CasacaHub - backend do hub. Uma API só para o frontend, falando com cada serviço por trás."""
from __future__ import annotations

import asyncio
import json
from pathlib import Path
from typing import Any
from urllib.parse import quote

import httpx
from fastapi import Body, Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles

from . import auth, config, provision, sso
from .auth import Me, current_user, require_admin
from .config import BY_ID, LOCAL, SERVICES, UPDATES_FILE

app = FastAPI(title="CasacaHub", docs_url=None, redoc_url=None)
http = httpx.AsyncClient(timeout=httpx.Timeout(10, connect=3))

JF = f"{LOCAL}:8096"
SEERR = f"{LOCAL}:5055/api/v1"


async def get_json(url: str, headers: dict | None = None, params: dict | None = None) -> Any:
    r = await http.get(url, headers=headers, params=params)
    r.raise_for_status()
    return r.json()


def jf_headers(me: Me) -> dict:
    return {"Authorization": f'{auth.jf_client(me.sid)}, Token="{me.jf_token}"'}


def seerr_headers(as_user: int | None = None) -> dict:
    h = {"X-Api-Key": config.seerr_key()}
    if as_user:
        h["X-API-User"] = str(as_user)
    return h


# ------------------------------------------------------------------ sessão
@app.post("/api/auth/login")
async def api_login(response: Response, body: dict = Body(...)):
    me = await auth.login(body.get("username", ""), body.get("password", ""), response)
    return {"name": me.name, "isAdmin": me.is_admin}


@app.post("/api/auth/logout")
def api_logout(request: Request, response: Response):
    auth.logout(request, response)
    return {"ok": True}


@app.get("/api/auth/me")
async def api_me(me: Me = Depends(current_user)):
    try:
        su = await seerr_user(me)
    except httpx.HTTPError:
        su = None
    can = bool(su and su.get("permissions", 0) & provision.SEERR_REQUEST_ANY)
    return {"name": me.name, "isAdmin": me.is_admin, "userId": me.user_id, "canRequest": can,
            "ownSeerr": auth.get_pref(me.user_id, "ownSeerr")}


@app.put("/api/auth/prefs")
def api_prefs(body: dict = Body(...), me: Me = Depends(current_user)):
    """Preferências da pessoa. ownSeerr: endereço do Seerr/Overseerr/Jellyseerr da casa dela (ou vazio)."""
    if "ownSeerr" in body:
        url = (body.get("ownSeerr") or "").strip().rstrip("/")
        if url and not url.lower().startswith(("http://", "https://")):
            url = "http://" + url
        if url and (" " in url or len(url) > 200):
            raise HTTPException(400, "Endereço inválido")
        auth.set_pref(me.user_id, "ownSeerr", url or None)
    return {"ownSeerr": auth.get_pref(me.user_id, "ownSeerr")}


# ------------------------------------------------------------------ serviços
def _updates() -> dict:
    try:
        return json.loads(UPDATES_FILE.read_text("utf-8-sig"))
    except Exception:
        return {}


@app.get("/api/services")
async def api_services(me: Me = Depends(current_user)):
    ups = _updates()
    names = {s.id: s.name for s in SERVICES}

    async def probe(s):
        try:
            r = await http.get(s.url + "/", timeout=3, follow_redirects=False)
            return r.status_code < 500
        except Exception:
            return False

    visible = [s for s in SERVICES if me.is_admin or not s.admin_only]
    states = await asyncio.gather(*(probe(s) for s in visible))
    out = []
    for s, up in zip(visible, states):
        u = ups.get(names[s.id]) or {}
        out.append({
            "id": s.id, "name": s.name, "desc": s.desc, "group": s.group, "up": up,
            "path": f"{s.base}/" if s.proxied else None, "port": s.port,
            "latest": u.get("latest") if me.is_admin else None,
            "updateAvailable": bool(u.get("updateAvailable")) if me.is_admin else False,
        })
    return out


@app.get("/api/updates")
def api_updates(_: Me = Depends(require_admin)):
    ups = _updates()
    return [{"name": k, **{x: v.get(x) for x in ("latest", "checked", "updateAvailable")}} for k, v in ups.items()]


# ------------------------------------------------------------------ login automático
@app.get("/__hub/sso/{svc}")
async def hub_sso(svc: str, request: Request, next: str = "/"):
    if svc not in sso.PORTS:
        raise HTTPException(404)
    try:
        me = current_user(request)
    except HTTPException:
        me = None
    if me is None:  # sem sessão no hub: vai direto ao serviço, que pede a senha
        port = sso.PORTS[svc][1] if svc in ("jellyfin", "aurral") else sso.PORTS[svc][0]
        return RedirectResponse(f"{request.url.scheme}://{sso._host(request)}:{port}{sso._safe_next(next)}")
    if svc in sso.COOKIE_SVC:
        return await sso.cookie_login(svc, me, request, next)
    return await sso.storage_login(svc, me, request, next)


# ------------------------------------------------------------------ usuários (admin)
def _admin_creds(me: Me) -> provision.Admin:
    pw = me.password()
    if not pw:
        raise HTTPException(409, "Saia e entre de novo no hub para liberar a gestão de usuários.")
    return provision.Admin(me.name, pw, jf_headers(me))


@app.get("/api/admin/users")
async def admin_users(me: Me = Depends(require_admin)):
    return await provision.inventory(_admin_creds(me))


@app.post("/api/admin/users")
async def admin_ensure_user(body: dict = Body(...), me: Me = Depends(require_admin)):
    """Cria a pessoa (ou completa/alinha as contas dela) em todos os serviços, com o mesmo nome e senha."""
    name = (body.get("name") or "").strip()
    pw = body.get("password") or ""
    if not name or len(pw) < 8:
        raise HTTPException(400, "Informe o nome e uma senha com pelo menos 8 caracteres (exigência do Aurral).")
    can_request = body.get("canRequest")
    return await provision.ensure(_admin_creds(me), name, pw, None if can_request is None else bool(can_request))


# ------------------------------------------------------------------ Jellyfin
def _jf_item(i: dict) -> dict:
    return {
        "id": i["Id"], "name": i.get("Name"), "type": i.get("Type"),
        "series": i.get("SeriesName"), "year": i.get("ProductionYear"),
        "progress": (i.get("UserData") or {}).get("PlayedPercentage"),
        "image": f"/api/jellyfin/image/{i.get('SeriesId') if i.get('Type') == 'Episode' and i.get('SeriesId') else i['Id']}",
    }


@app.get("/api/jellyfin/recent")
async def jf_recent(me: Me = Depends(current_user)):
    h = jf_headers(me)
    latest, resume = await asyncio.gather(
        get_json(f"{JF}/Users/{me.user_id}/Items/Latest", h, {"Limit": 18, "Fields": "ProductionYear", "IncludeItemTypes": "Movie,Series,Episode"}),
        get_json(f"{JF}/Users/{me.user_id}/Items/Resume", h, {"Limit": 12, "MediaTypes": "Video"}),
    )
    return {"latest": [_jf_item(i) for i in latest], "resume": [_jf_item(i) for i in resume.get("Items", [])]}


@app.get("/api/jellyfin/music")
async def jf_music(me: Me = Depends(current_user)):
    h = jf_headers(me)
    albums, playlists = await asyncio.gather(
        get_json(f"{JF}/Users/{me.user_id}/Items/Latest", h, {"Limit": 18, "IncludeItemTypes": "MusicAlbum", "Fields": "ProductionYear"}),
        get_json(f"{JF}/Users/{me.user_id}/Items", h, {"IncludeItemTypes": "Playlist", "Recursive": "true",
                                                        "SortBy": "DateCreated", "SortOrder": "Descending", "Limit": 18,
                                                        "Fields": "ChildCount"}),
    )
    def it(i, sub):
        return {"id": i["Id"], "name": i.get("Name"), "type": i.get("Type"), "series": None,
                "year": sub, "progress": None, "image": f"/api/jellyfin/image/{i['Id']}"}
    return {
        "albums": [it(a, a.get("AlbumArtist") or a.get("ProductionYear")) for a in albums],
        "playlists": [it(p, f"{p.get('ChildCount') or 0} faixas") for p in playlists.get("Items", [])],
    }


@app.get("/api/jellyfin/image/{item_id}")
async def jf_image(item_id: str, w: int = 300, me: Me = Depends(current_user)):
    r = await http.get(f"{JF}/Items/{item_id}/Images/Primary", params={"maxWidth": w, "quality": 85})
    if r.status_code != 200:
        raise HTTPException(404)
    return Response(r.content, media_type=r.headers.get("content-type", "image/jpeg"),
                    headers={"Cache-Control": "public, max-age=86400"})


@app.get("/api/jellyfin/search")
async def jf_search(q: str, me: Me = Depends(current_user)):
    d = await get_json(f"{JF}/Users/{me.user_id}/Items", jf_headers(me),
                       {"searchTerm": q, "Recursive": "true", "Limit": 12,
                        "IncludeItemTypes": "Movie,Series,MusicAlbum,Book", "Fields": "ProductionYear"})
    return [_jf_item(i) for i in d.get("Items", [])]


# ------------------------------------------------------------------ Seerr
async def seerr_user(me: Me) -> dict | None:
    """Usuário do Seerr ligado a esta conta do Jellyfin (None se não tiver conta lá)."""
    d = await get_json(f"{SEERR}/user", seerr_headers(), {"take": 500})
    want = me.user_id.replace("-", "").lower()
    for u in d.get("results", []):
        if (u.get("jellyfinUserId") or "").replace("-", "").lower() == want or \
           (u.get("jellyfinUsername") or "").lower() == me.name.lower():
            return u
    return None


async def seerr_user_id(me: Me) -> int | None:
    u = await seerr_user(me)
    if u:
        return u["id"]
    return None  # sem conta no Seerr: não cria sozinho (contas são criadas na tela Usuários)


_titles: dict[str, dict] = {}


async def seerr_media(kind: str, tmdb_id: int) -> dict:
    key = f"{kind}:{tmdb_id}"
    if key not in _titles:
        try:
            d = await get_json(f"{SEERR}/{'movie' if kind == 'movie' else 'tv'}/{tmdb_id}", seerr_headers())
            _titles[key] = {"title": d.get("title") or d.get("name"), "poster": d.get("posterPath"),
                            "year": (d.get("releaseDate") or d.get("firstAirDate") or "")[:4]}
        except Exception:
            _titles[key] = {"title": f"TMDB {tmdb_id}", "poster": None, "year": ""}
    return _titles[key]


REQ_STATUS = {1: "pendente", 2: "aprovado", 3: "recusado", 4: "falhou", 5: "concluído"}
MEDIA_STATUS = {1: "desconhecido", 2: "pedido", 3: "baixando", 4: "parcial", 5: "disponível", 6: "excluído"}


@app.get("/api/requests")
async def api_requests(me: Me = Depends(current_user)):
    params: dict[str, Any] = {"take": 20, "sort": "added", "filter": "all"}
    if not me.is_admin:
        uid = await seerr_user_id(me)
        if not uid:
            return []
        params["requestedBy"] = uid
    d = await get_json(f"{SEERR}/request", seerr_headers(), params)
    reqs = d.get("results", [])
    infos = await asyncio.gather(*(seerr_media(r["type"], r["media"]["tmdbId"]) for r in reqs))
    return [{
        "id": r["id"], "type": r["type"], **info,
        "status": REQ_STATUS.get(r["status"], str(r["status"])),
        "mediaStatus": MEDIA_STATUS.get(r["media"].get("status"), ""),
        "by": (r.get("requestedBy") or {}).get("displayName"),
        "createdAt": r.get("createdAt"),
    } for r, info in zip(reqs, infos)]


@app.post("/api/requests/{req_id}/{action}")
async def api_request_action(req_id: int, action: str, _: Me = Depends(require_admin)):
    if action not in ("approve", "decline"):
        raise HTTPException(400)
    r = await http.post(f"{SEERR}/request/{req_id}/{action}", headers=seerr_headers())
    r.raise_for_status()
    return {"ok": True}


@app.get("/api/search")
async def api_search(q: str, me: Me = Depends(current_user)):
    # o Seerr recusa espaço codificado como "+": precisa ser %20
    d = await get_json(f"{SEERR}/search?query={quote(q, safe='')}&page=1&language=pt-BR", seerr_headers())
    out = []
    for x in d.get("results", []):
        if x.get("mediaType") not in ("movie", "tv"):
            continue
        out.append({
            "tmdbId": x["id"], "type": x["mediaType"], "title": x.get("title") or x.get("name"),
            "year": (x.get("releaseDate") or x.get("firstAirDate") or "")[:4], "poster": x.get("posterPath"),
            "overview": x.get("overview"),
            "status": MEDIA_STATUS.get((x.get("mediaInfo") or {}).get("status"), ""),
        })
    return out


@app.get("/api/tv/{tmdb_id}")
async def api_tv(tmdb_id: int, me: Me = Depends(current_user)):
    """Temporadas de uma série e o que já existe/foi pedido de cada uma."""
    d = await get_json(f"{SEERR}/tv/{tmdb_id}", seerr_headers(), {"language": "pt-BR"})
    info = d.get("mediaInfo") or {}
    have = {s["seasonNumber"]: MEDIA_STATUS.get(s.get("status"), "") for s in info.get("seasons", [])}
    for r in info.get("requests", []):
        if r.get("status") in (1, 2):
            for s in r.get("seasons", []):
                have.setdefault(s["seasonNumber"], "pedido")
    return [{"number": s["seasonNumber"], "name": s.get("name") or f"Temporada {s['seasonNumber']}",
             "episodes": s.get("episodeCount"), "status": have.get(s["seasonNumber"], "")}
            for s in d.get("seasons", []) if s.get("seasonNumber", 0) > 0]


@app.post("/api/request")
async def api_make_request(body: dict = Body(...), me: Me = Depends(current_user)):
    su = await seerr_user(me)
    if not su:
        raise HTTPException(400, "Sua conta ainda não existe no Seerr")
    if not su.get("permissions", 0) & provision.SEERR_REQUEST_ANY:
        raise HTTPException(403, "Sua conta não pode pedir filmes e séries aqui")
    uid = su["id"]
    payload: dict[str, Any] = {"mediaType": body["type"], "mediaId": int(body["tmdbId"])}
    if body["type"] == "tv":
        seasons = body.get("seasons")
        payload["seasons"] = [int(s) for s in seasons] if seasons else "all"
    r = await http.post(f"{SEERR}/request", headers=seerr_headers(uid), json=payload)
    if r.status_code >= 300:
        raise HTTPException(r.status_code, (r.json() or {}).get("message", "Seerr recusou o pedido"))
    return {"ok": True}


# ------------------------------------------------------------------ admin: downloads e legendas
@app.get("/api/queue")
async def api_queue(_: Me = Depends(require_admin)):
    rad, son = BY_ID["radarr"], BY_ID["sonarr"]

    async def arr(s, key, extra):
        try:
            d = await get_json(f"{s.url}/api/v3/queue", {"X-Api-Key": key}, {"pageSize": 50, **extra})
        except Exception:
            return []
        out = []
        for r in d.get("records", []):
            size, left = r.get("size") or 0, r.get("sizeleft") or 0
            title = (r.get("movie") or {}).get("title") or (r.get("series") or {}).get("title") or r.get("title")
            ep = r.get("episode") or {}
            if ep:
                title = f"{title} T{ep.get('seasonNumber', 0):02d}E{ep.get('episodeNumber', 0):02d}"
            out.append({"source": s.name, "title": title, "progress": round(100 * (size - left) / size, 1) if size else 0,
                        "status": r.get("trackedDownloadState") or r.get("status"), "timeleft": r.get("timeleft"),
                        "warning": bool(r.get("statusMessages"))})
        return out

    async def qbit():
        try:
            d = await get_json(f"{LOCAL}:8080/api/v2/torrents/info", params={"filter": "downloading"})
        except Exception:
            return []
        return [{"source": "qBittorrent", "title": t["name"], "progress": round(100 * t.get("progress", 0), 1),
                 "status": t.get("state"), "eta": t.get("eta"), "speed": t.get("dlspeed")} for t in d]

    r, s, q = await asyncio.gather(
        arr(rad, config.radarr_key(), {"includeMovie": "true"}),
        arr(son, config.sonarr_key(), {"includeSeries": "true", "includeEpisode": "true"}),
        qbit())
    return {"arr": r + s, "torrents": q}


@app.get("/api/subtitles")
async def api_subtitles(_: Me = Depends(require_admin)):
    b = BY_ID["bazarr"]
    try:
        d = await get_json(f"{b.url}/api/badges", {"X-API-KEY": config.bazarr_key()})
    except Exception:
        return {"movies": None, "episodes": None}
    return {"movies": d.get("movies"), "episodes": d.get("episodes")}


# ------------------------------------------------------------------ Playarr e Novelarr
PLAYARR = f"{LOCAL}:8790"
NOVELARR = f"{LOCAL}:8792"


@app.get("/api/games/recent")
async def games_recent(me: Me = Depends(current_user)):
    d = await get_json(f"{PLAYARR}/api/library", {"X-Api-Key": config.playarr_key()})
    games = sorted((g for g in d.get("games", []) if g.get("game")), key=lambda g: g["id"], reverse=True)
    seen, out = set(), []
    for g in games:
        gm = g["game"]
        if gm["id"] in seen:
            continue
        seen.add(gm["id"])
        out.append({"id": gm["id"], "name": gm.get("name") or g.get("folder"), "cover": gm.get("cover"),
                    "year": (gm.get("release_date") or "")[:4], "status": gm.get("status")})
    return out[:18]


@app.get("/api/books/recent")
async def books_recent(me: Me = Depends(current_user)):
    h = {"X-Api-Key": config.novelarr_key()}
    books, comics = await asyncio.gather(get_json(f"{NOVELARR}/api/books", h), get_json(f"{NOVELARR}/api/library", h))
    bl = sorted(books.get("books", []), key=lambda b: b.get("added") or 0, reverse=True)[:12]
    out = [{"kind": "livro", "title": b["title"], "author": b.get("author"),
            "href": f"/livro?path={quote(b['path'], safe='')}",
            "cover": f"/api/novelarr/cover?path={quote(b['path'])}&v={b.get('cover_v', 0)}" if b.get("cover") else None}
           for b in bl]
    for c in [c for c in comics if c.get("in_library")][:8]:
        cov = c.get("cover")
        out.append({"kind": "HQ", "title": c["name"], "author": c.get("publisher"),
                    "href": f"/serie/{quote(str(c['id']), safe='')}",
                    "cover": cov if cov and cov.startswith("http") else f"/api/novelarr/series/{c['id']}/cover"})
    return out


@app.get("/api/novelarr/cover")
async def novelarr_cover(path: str, me: Me = Depends(current_user)):
    r = await http.get(f"{NOVELARR}/api/books/cover", params={"path": path}, headers={"X-Api-Key": config.novelarr_key()})
    if r.status_code != 200:
        raise HTTPException(404)
    return Response(r.content, media_type=r.headers.get("content-type", "image/jpeg"), headers={"Cache-Control": "public, max-age=86400"})


@app.get("/api/novelarr/series/{series_id}/cover")
async def novelarr_series_cover(series_id: str, me: Me = Depends(current_user)):
    r = await http.get(f"{NOVELARR}/api/series/{series_id}/cover", headers={"X-Api-Key": config.novelarr_key()})
    if r.status_code != 200:
        raise HTTPException(404)
    return Response(r.content, media_type=r.headers.get("content-type", "image/jpeg"), headers={"Cache-Control": "public, max-age=86400"})


# ------------------------------------------------------------------ frontend
@app.exception_handler(httpx.HTTPError)
async def upstream_error(req: Request, exc):
    # Token do Jellyfin revogado/expirado: derruba a sessão do hub para pedir login de novo.
    if isinstance(exc, httpx.HTTPStatusError) and exc.response.status_code == 401 and ":8096" in str(exc.request.url):
        sid = req.cookies.get(auth.COOKIE)
        if sid:
            auth.drop(sid)
        r = JSONResponse({"detail": "Sessão expirada, entre de novo"}, status_code=401)
        r.delete_cookie(auth.COOKIE)
        return r
    return JSONResponse({"detail": f"Serviço indisponível: {exc.__class__.__name__}"}, status_code=502)


DIST = Path(__file__).resolve().parents[2] / "frontend" / "dist"
if DIST.exists():
    app.mount("/assets", StaticFiles(directory=DIST / "assets"), name="assets")

    @app.get("/{path:path}")
    def spa(path: str):
        f = DIST / path
        if path and f.is_file() and DIST in f.resolve().parents:
            return FileResponse(f)
        return FileResponse(DIST / "index.html", headers={"Cache-Control": "no-cache"})
