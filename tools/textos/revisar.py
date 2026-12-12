"""Compara las claves que el compilador sacó del código (.stringsdata) con los catálogos.

Cada tabla se revisa contra el catálogo con su nombre (Localizable → Localizable.xcstrings,
AppShortcuts → AppShortcuts.xcstrings). Falla si alguna clave no tiene traducción al inglés,
para que ningún texto nuevo quede solo en español.
Uso: python3 tools/textos/revisar.py <carpeta de DerivedData> <carpeta de los catálogos>
"""
import glob
import json
import os
import re
import sys

derived, catalog_dir = sys.argv[1], sys.argv[2]
keys = {}  # tabla → {clave: archivo}
for path in glob.glob(os.path.join(derived, "**", "*.stringsdata"), recursive=True):
    data = json.load(open(path, encoding="utf-8"))
    for table, entries in data.get("tables", {}).items():
        for entry in entries:
            keys.setdefault(table, {}).setdefault(entry["key"], os.path.basename(data.get("source", path)))

if not keys:
    print("::error::El compilador no generó .stringsdata (¿SWIFT_EMIT_LOC_STRINGS?)")
    sys.exit(1)

failed = False
for table, found in sorted(keys.items()):
    catalog_path = os.path.join(catalog_dir, f"{table}.xcstrings")
    catalog = json.load(open(catalog_path, encoding="utf-8"))["strings"] if os.path.exists(catalog_path) else {}
    # Claves sin letras («%@», «%lld», «−%lld», «—») no necesitan traducción: los marcadores de
    # formato se quitan antes de buscar letras, porque «lld» o «@» no son texto
    PLACEHOLDER = r"%(?:\d+\$)?[-+#0 ]*\d*(?:\.\d+)?(?:ll|l|h|q|z|t|j)?[@dDiuUxXoOfFeEgGcCsSpaA%]"
    needed = {k: src for k, src in found.items() if re.search(r"[A-Za-zÁÉÍÓÚÑáéíóúñ]", re.sub(PLACEHOLDER, "", k))}
    missing = sorted(k for k in needed if not catalog.get(k, {}).get("localizations", {}).get("en"))
    print(f"{table}: {len(needed)} claves en el código · {len(catalog)} en el catálogo")
    # En AppShortcuts el compilador solo anota la primera frase de cada atajo: ahí no se avisa de sobrantes
    unused = [] if table == "AppShortcuts" else sorted(k for k in catalog if k not in found)
    for k in unused:
        print(f"::warning::{table}: texto del catálogo que ya no se usa: {k!r}")
    for k in missing:
        print(f"::error::{table}: falta la traducción al inglés: {k!r} ({needed[k]})")
    failed = failed or bool(missing)
sys.exit(1 if failed else 0)
