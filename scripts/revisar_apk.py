"""Revisa que el APK final conserve lo que necesitan los recordatorios.

R8 (el compresor de Android) puede borrar los tipos genéricos que usa Gson. Cuando
pasa, la app compila y abre bien, pero ningún aviso se programa.
"""
import re
import sys
import zipfile

from androguard.core.dex import DEX
from loguru import logger

logger.remove()
z = zipfile.ZipFile(sys.argv[1])
clases = [c for n in z.namelist() if re.fullmatch(r"classes\d*\.dex", n) for c in DEX(z.read(n)).get_classes()]
base = set()
for c in clases:
    for m in c.get_methods():
        if m.get_code() and any("Missing type parameter" in i.get_output() or "TypeToken must be created" in i.get_output()
                                for i in m.get_instructions() if i.get_name().startswith("const-string")):
            base.add(c.get_name())
hijas = [c for c in clases if c.get_superclassname() in base]
malas = [c.get_name() for c in hijas if not any("Signature" in str(a) for a in c.get_annotations())]
print("TypeToken:", base, "· subclases:", len(hijas), "· sin tipo:", malas)
if malas or not hijas:
    print("::error::Los recordatorios no funcionarían: R8 borró los tipos de Gson", malas)
    sys.exit(1)
print("Recordatorios: tipos conservados")
