"""Convierte la salida de `flutter analyze` en anotaciones de GitHub, para leer los errores sin abrir el log."""
import re
import sys

texto = open(sys.argv[1], encoding="utf-8", errors="replace").read()
print(texto)
errores = 0
for linea in texto.splitlines():
    m = re.match(r"\s*(error|warning|info)\s+•\s+(.*?)\s+•\s+(\S+?):(\d+):(\d+)\s+•\s+(\S+)", linea)
    if not m:
        continue
    nivel, msg, archivo, fila, col, codigo = m.groups()
    if nivel == "error":
        errores += 1
        print(f"::error file={archivo},line={fila},col={col}::{msg} ({codigo})")
    elif nivel == "warning":
        print(f"::warning file={archivo},line={fila},col={col}::{msg} ({codigo})")
sys.exit(1 if errores else 0)
