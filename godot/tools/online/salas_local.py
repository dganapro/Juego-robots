#!/usr/bin/env python3
"""Doble local de las funciones de salas.sql, para pruebas sin Supabase:
  python3 tools/online/salas_local.py 8099
  EscuadronGaviota -- --salas=http://127.0.0.1:8099 --sala-crear"""
import json, random, sys, threading, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

lock = threading.Lock()
rooms, next_id = {}, [0]


def crear(p):
    code = "%06d" % random.randrange(10 ** 6)
    s = str(uuid.uuid4())
    rooms[code] = {"v": p["p_version"], "m": {1: s}, "s": []}
    return {"ok": True, "code": code, "secret": s, "peer": 1}


def push(r, to, frm, d):
    next_id[0] += 1
    r["s"].append({"id": next_id[0], "to": to, "from": frm, "d": d})


def entrar(p):
    r = rooms.get(p["p_code"])
    if r is None:
        return {"ok": False, "error": "no_existe"}
    if r["v"] != p["p_version"]:
        return {"ok": False, "error": "version"}
    peer, s = random.randrange(2, 2 * 10 ** 9), str(uuid.uuid4())
    r["m"][peer] = s
    push(r, 1, peer, {"k": "join"})
    return {"ok": True, "secret": s, "peer": peer}


def sync(p):
    r = rooms.get(p["p_code"])
    me = next((k for k, s in (r["m"] if r else {}).items() if s == p["p_secret"]), None)
    if me is None:
        return {"ok": False, "error": "no_existe"}
    r["s"] = [x for x in r["s"] if not (x["to"] == me and x["id"] <= p["p_after"])]
    for o in p["p_out"] or []:
        if int(o["to"]) in r["m"] and (me == 1) != (int(o["to"]) == 1):
            push(r, int(o["to"]), me, o["d"])
    return {"ok": True, "in": [{"id": x["id"], "from": x["from"], "d": x["d"]} for x in r["s"] if x["to"] == me and x["id"] > p["p_after"]]}


def cerrar(p):
    r = rooms.get(p["p_code"])
    ok = r is not None and r["m"][1] == p["p_secret"]
    if ok:
        del rooms[p["p_code"]]
    return {"ok": ok}


FN = {"sala_crear": crear, "sala_entrar": entrar, "sala_sync": sync, "sala_cerrar": cerrar}


class H(BaseHTTPRequestHandler):
    def _head(self, n):
        self.send_response(200)
        for k, v in {"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*", "Content-Type": "application/json", "Content-Length": str(n)}.items():
            self.send_header(k, v)
        self.end_headers()

    def do_OPTIONS(self):
        self._head(0)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        with lock:
            out = json.dumps(FN[self.path.rsplit("/", 1)[1]](body)).encode()
        self._head(len(out))
        self.wfile.write(out)

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8099), H).serve_forever()
