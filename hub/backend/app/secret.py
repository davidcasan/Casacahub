"""Cifra senhas com a proteção nativa do Windows (DPAPI), presa à conta que roda o hub.

Só essa conta, nesta máquina, consegue decifrar. Nada de chave em arquivo.
"""
from __future__ import annotations

import base64
import ctypes
from ctypes import wintypes

_ENTROPY = b"CasacaHub-v1"


class _Blob(ctypes.Structure):
    _fields_ = [("cbData", wintypes.DWORD), ("pbData", ctypes.POINTER(ctypes.c_char))]


def _blob(data: bytes) -> tuple[_Blob, object]:
    # devolve também o buffer, para ele não ser liberado enquanto a API do Windows o lê
    buf = ctypes.create_string_buffer(data, len(data))
    return _Blob(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char))), buf


def _take(b: _Blob) -> bytes:
    try:
        return ctypes.string_at(b.pbData, b.cbData)
    finally:
        ctypes.windll.kernel32.LocalFree(b.pbData)


def protect(text: str) -> str:
    out = _Blob()
    ent, _k1 = _blob(_ENTROPY)
    src, _k2 = _blob(text.encode())
    if not ctypes.windll.crypt32.CryptProtectData(ctypes.byref(src), None, ctypes.byref(ent),
                                                  None, None, 0x1, ctypes.byref(out)):
        raise OSError("CryptProtectData falhou")
    return base64.b64encode(_take(out)).decode()


def unprotect(token: str) -> str:
    out = _Blob()
    ent, _k1 = _blob(_ENTROPY)
    src, _k2 = _blob(base64.b64decode(token))
    if not ctypes.windll.crypt32.CryptUnprotectData(ctypes.byref(src), None,
                                                    ctypes.byref(ent), None, None, 0x1, ctypes.byref(out)):
        raise OSError("CryptUnprotectData falhou")
    return _take(out).decode()
