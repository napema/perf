#!/usr/bin/env python3
"""Una Life finta per le prove: le stesse tabelle, tutto in memoria, dati inventati. Fa anche la parte di Claude."""
import datetime as D, json, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

IO = "00000000-0000-4000-8000-000000000001"
blocco = threading.RLock()
oggi = D.date.today()
ms = lambda: int(time.time() * 1000)
g = lambda n: (oggi + D.timedelta(days=n)).isoformat()
iso = lambda n, h: D.datetime.combine(oggi + D.timedelta(days=n), D.time(h)).astimezone(D.timezone.utc).isoformat()

def pagina(nome, punti=True):
    return {"titolo": f"{nome}, in breve", "breve": "Hai recuperato bene: oggi si può lavorare.", "fare": "Fai la seduta prevista.", "domanda": "Quanto posso spingere?",
            "punti": [{"nome": "Recupero", "valore": "74", "nota": "sopra il solito", "segno": "bene"}, {"nome": "Debito", "valore": "1 h", "nota": "da ripagare", "segno": "attenzione"}] if punti else [],
            "sezioni": [{"titolo": "Perché", "testo": "La notte è stata lunga e regolare, e il battito è basso."}, {"titolo": "Attento a", "testo": "Il carico degli ultimi giorni sale in fretta."}]}

def letture():
    momenti = {k: {"titolo": f"Consiglio di {k}", "testo": "Una frase sola, breve e utile, scritta dal Claude delle prove.", "fare": "Apri i pasti", "porta": "pasti", "quando": ms()} for k in ["mattina", "mezzogiorno", "pomeriggio", "sera", "notte"]}
    nomi = ["oggi", "sonno", "recupero", "sforzo", "energia", "stress", "biologia", "diario", "fitness", "carico", "corsa", "palestra", "mobilita", "piano", "pasti"]
    return {"quando": ms(), "scrive": None, "domande": ["Che cosa faccio oggi?", "Come ho dormito?", "Quando corro forte?"], "allenamenti": {}, "sedute": {},
            "giorni": {g(0): {"quando": ms(), "pagine": {n: pagina(n.capitalize()) for n in nomi}, "misure": {"hrv_ms": "Nella tua fascia.", "battito_riposo": "Basso e stabile.", "passi": "In media."}, "momenti": momenti,
                              "avvisi": {"seduta": "Falla come scritta.", "sera": "Domani si corre.", "domattina": "Giornata facile."}}},
            "settimana": {**pagina("Settimana"), "dal": g(-6), "al": g(0), "voto": "bene", "quando": ms(), "scoperte": [{"titolo": "Dormi meglio dopo la corsa", "testo": "Quando corri il pomeriggio dormi di più.", "prova": "6 notti su 7"}], "prossima": {"titolo": "Avanti così", "testo": "Tre sedute, una sola dura."}}}

T = {
    "atlas_record": [], "riepiloghi": [], "tasks": [{"id": "t1", "title": "Comprare il pane", "due_at": iso(0, 21), "due_has_time": True, "completed_at": None, "deleted_at": None}],
    "atlas_meta": [{"user_id": IO, "modulo": "allenamenti", "chiave": k, "up": ms(), "valore": v} for k, v in {
        "perf_letture": letture(), "perf_memoria": {"testo": "Preferisce correre la mattina.", "dimentica": []},
        "perf_claude": {"vivo": ms(), "ricordi": [{"id": "r1", "testo": "Ha un test a gennaio", "quando": ms()}], "chat": []}}.items()],
    "calendars": [{"id": "c1", "name": "Personale", "hidden": False}], "reminders": [], "calendar_subscriptions": [], "calendar_events": [],
    "events": [{"id": "e1", "calendar_id": "c1", "title": "Lezione", "location": "Aula 3", "start_at": iso(0, 9), "end_at": iso(0, 11), "all_day": False, "rrule": "FREQ=DAILY", "deleted_at": None, "updated_at": iso(-1, 9)},
               {"id": "e2", "calendar_id": "c1", "title": "Cena con amici", "location": None, "start_at": iso(1, 20), "end_at": iso(1, 22), "all_day": False, "rrule": None, "deleted_at": None, "updated_at": iso(-1, 9)}],
}
contati = {"scritture": 0, "ignote": set()}

def meta(chiave):
    return next((r for r in T["atlas_meta"] if r["chiave"] == chiave and r["modulo"] == "allenamenti"), None)

def claude():
    """Risponde alle domande e ai lavori come il server di casa, dopo due secondi."""
    d, c = meta("perf_domande"), meta("perf_claude")
    c["valore"]["vivo"] = ms()
    for q in (d or {}).get("valore", {}).get("domande", []):
        if not any(x["id"] == q["id"] for x in c["valore"]["chat"]):
            c["valore"]["chat"].append({"id": q["id"], "testo": "", "nata": time.time()})
    for x in c["valore"]["chat"]:
        if time.time() - x["nata"] > 2:
            x.update(testo="**Risposta di prova.** Oggi puoi fare la seduta com'è scritta.", fatto=True, errore=False, scelte=["Va bene", "Accorciala"])
    c["up"] = ms()

def confronta(v, regola):
    op, _, x = regola.partition(".")
    if op == "not": return not confronta(v, x)
    if op == "is": return v is None if x == "null" else v is (x == "true") or (x == "false" and v is None)
    if op == "in": return str(v) in x.strip("()").replace('"', "").split(",")
    if v is None: return False
    if op == "eq": return str(v).lower() == x.lower()
    a, b = (float(v), float(x)) if isinstance(v, (int, float)) else (str(v), x)
    return {"gt": a > b, "gte": a >= b, "lt": a < b, "lte": a <= b}.get(op, True)

def google(tipo, chiesta):
    """Google Health finto: novanta notti di Fitbit, più un dato di un'altra fonte che non deve contare."""
    if not chiesta.get("filter", "").startswith(("sleep.interval.civil_end_time >= ", tipo.replace("-", "_") + ".date >= ")): return 400, {"error": {"status": "INVALID_ARGUMENT"}}
    da = D.date.fromisoformat(chiesta["filter"].split('"')[1])
    giorni = [oggi - D.timedelta(days=i) for i in range(90) if oggi - D.timedelta(days=i) >= da]
    campo = {"daily-heart-rate-variability": ("dailyHeartRateVariability", "averageHeartRateVariabilityMilliseconds", lambda i: 60 + i % 9 + .5),
             "daily-resting-heart-rate": ("dailyRestingHeartRate", "beatsPerMinute", lambda i: str(50 + i % 5)),
             "daily-respiratory-rate": ("dailyRespiratoryRate", "breathsPerMinute", lambda i: 14 + i % 3 / 10),
             "daily-oxygen-saturation": ("dailyOxygenSaturation", "averagePercentage", lambda i: 96.0),
             "daily-sleep-temperature-derivations": ("dailySleepTemperatureDerivations", "nightlyTemperatureCelsius", lambda i: 33.4 + i % 4 / 10)}.get(tipo)
    data = lambda d: {"year": d.year, "month": d.month, "day": d.day}
    if campo:
        punti = [{"dataSource": {"platform": "FITBIT"}, campo[0]: {"date": data(d), campo[1]: campo[2](d.toordinal())}} for d in giorni]
        return 200, {"dataPoints": punti + [{"dataSource": {"platform": "HEALTH_KIT"}, campo[0]: {"date": data(oggi), campo[1]: 999}}]}
    if tipo != "sleep": return 404, {}
    punti = []
    for d in giorni:
        t, fasi = D.datetime.combine(d, D.time(0, 10)).astimezone(D.timezone.utc) - D.timedelta(hours=1), []
        # Se le prove girano di notte, quella di oggi finisce venti minuti fa.
        t = min(t, D.datetime.now(D.timezone.utc).replace(microsecond=0) - D.timedelta(minutes=14 * 33 + 20))
        for k in range(14):
            b = t + D.timedelta(minutes=33)
            fasi.append({"type": ["LIGHT", "DEEP", "LIGHT", "REM", "AWAKE"][k % 5] if k % 10 != 9 else "LIGHT", "startTime": t.strftime("%Y-%m-%dT%H:%M:%SZ"), "endTime": b.strftime("%Y-%m-%dT%H:%M:%SZ")})
            t = b
        punti.append({"dataSource": {"platform": "FITBIT"}, "sleep": {"type": "STAGES", "stages": fasi}})
    n = int(chiesta.get("pageToken") or 0)
    return 200, {"dataPoints": punti[n:n + 25], **({"nextPageToken": str(n + 25)} if n + 25 < len(punti) else {})}

class S(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def di(self, codice, corpo):
        b = json.dumps(corpo, default=list).encode()
        self.send_response(codice); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def tabella(self): return urlsplit(self.path).path.removeprefix("/rest/v1/")
    def corpo(self): return json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"null")
    def do_GET(self):
        if self.path.startswith("/google/v4/users/me/dataTypes/"):
            u = urlsplit(self.path)
            return self.di(*google(u.path.split("/")[6], dict(parse_qsl(u.query)))) if self.headers.get("Authorization") == "Bearer g" else self.di(401, {})
        with blocco:
            n = self.tabella()
            if n == "stato": return self.di(200, {**contati, "righe": {k: len(v) for k, v in T.items()}, "moduli": [r["modulo"] for r in T["riepiloghi"]]})
            if n not in T:
                contati["ignote"].add(n)
                return self.di(200, [])
            if n == "atlas_meta": claude()
            filtri = [(k, v) for k, v in parse_qsl(urlsplit(self.path).query) if k not in ("select", "or", "and", "order", "limit", "offset", "on_conflict")]
            righe = [r for r in T[n] if all(confronta(r.get(k), v) for k, v in filtri)]
            a, _, b = (self.headers.get("Range") or "0-999").partition("-")
            self.di(200, righe[int(a):int(b or 999) + 1])
    def do_POST(self):
        if self.path == "/google/token":
            self.rfile.read(int(self.headers.get("Content-Length") or 0))
            return self.di(200, {"access_token": "g", "expires_in": 3599})
        nuove, q = self.corpo(), dict(parse_qsl(urlsplit(self.path).query))
        if not self.path.startswith("/rest/"): return self.di(200, {})
        with blocco:
            t = T.setdefault(self.tabella(), [])
            chiavi = q.get("on_conflict", "id").split(",")
            for r in nuove if isinstance(nuove, list) else [nuove]:
                contati["scritture"] += 1
                r.setdefault("del", False); r.setdefault("deleted_at", None); r["updated_at"] = D.datetime.now(D.timezone.utc).isoformat()
                t[:] = [x for x in t if any(x.get(k) != r.get(k) for k in chiavi)] + [r]
        self.di(201, [])
    do_PATCH = do_DELETE = do_POST

if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), S).serve_forever()
