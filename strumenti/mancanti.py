"""Elenca i testi dell'app che non hanno ancora una riga in italiano."""
import glob
import json
import re

RIGA = re.compile(r'^"((?:[^"\\]|\\.)*)" = ', re.M)

with open("App/Prism/it.lproj/Localizable.strings", encoding="utf-8") as f:
    fatti = {chiave.replace('\\"', '"') for chiave in RIGA.findall(f.read())}

visti = {}
for percorso in glob.glob("build-prove/Build/Intermediates.noindex/**/*.stringsdata", recursive=True):
    with open(percorso, encoding="utf-8") as f:
        dati = json.load(f)
    sorgente = dati.get("source", percorso).split("/")[-1]
    for tabella in dati.get("tables", {}).values():
        for voce in tabella:
            chiave = voce["key"]
            if re.search("[A-Za-z]{2}", chiave) and chiave not in fatti:
                visti.setdefault(chiave, sorgente)

for chiave, sorgente in sorted(visti.items(), key=lambda x: (x[1], x[0])):
    print(sorgente, json.dumps(chiave, ensure_ascii=False), sep="|")
