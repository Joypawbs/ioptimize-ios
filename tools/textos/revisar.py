"""Compara las claves que el compilador sacó del código (.stringsdata) con el catálogo.

Falla si alguna clave no tiene traducción al inglés, para que ningún texto nuevo quede solo
en español. Uso: python3 tools/textos/revisar.py <carpeta de DerivedData> iOptimize/Localizable.xcstrings
"""
import glob
import json
import os
import re
import sys

derived, catalog_path = sys.argv[1], sys.argv[2]
catalog = json.load(open(catalog_path, encoding="utf-8"))["strings"]
keys = {}
for path in glob.glob(os.path.join(derived, "**", "*.stringsdata"), recursive=True):
    data = json.load(open(path, encoding="utf-8"))
    for table, entries in data.get("tables", {}).items():
        if table != "Localizable":
            continue
        for entry in entries:
            keys.setdefault(entry["key"], os.path.basename(data.get("source", path)))

# Claves sin letras ("%@", "—") no necesitan traducción
needed = {k: src for k, src in keys.items() if re.search(r"[A-Za-zÁÉÍÓÚÑáéíóúñ]", k)}
missing = sorted(k for k in needed if not catalog.get(k, {}).get("localizations", {}).get("en"))
unused = sorted(k for k in catalog if k not in keys)
print(f"Claves en el código: {len(needed)} · en el catálogo: {len(catalog)}")
for k in unused:
    print(f"::warning::Texto del catálogo que ya no se usa: {k!r}")
for k in missing:
    print(f"::error::Falta la traducción al inglés: {k!r} ({needed[k]})")
if not keys:
    print("::error::El compilador no generó .stringsdata (¿SWIFT_EMIT_LOC_STRINGS?)")
    sys.exit(1)
sys.exit(1 if missing else 0)
