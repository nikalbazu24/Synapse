"""Ajusta el proyecto Android que genera `flutter create` para Synapse.

- Nombre visible "Synapse".
- Permiso de micrófono para el dictado.
- Permiso de internet (descarga de letras la primera vez).
- Consulta del servicio de reconocimiento de voz (necesario en Android 11+).
"""
import pathlib
import re

manifiesto = pathlib.Path("android/app/src/main/AndroidManifest.xml")
xml = manifiesto.read_text(encoding="utf-8")

xml = re.sub(r'android:label="[^"]*"', 'android:label="Synapse"', xml, count=1)

permisos = [
    '<uses-permission android:name="android.permission.RECORD_AUDIO"/>',
    '<uses-permission android:name="android.permission.INTERNET"/>',
]
for p in permisos:
    if p not in xml:
        xml = xml.replace("<application", f"{p}\n    <application", 1)

consulta = """
    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
    </queries>"""
if "android.speech.RecognitionService" not in xml:
    if "<queries>" in xml:
        xml = xml.replace("<queries>", consulta.strip().replace("</queries>", ""), 1)
    else:
        xml = xml.replace("</manifest>", consulta + "\n</manifest>", 1)

manifiesto.write_text(xml, encoding="utf-8")
print(xml)
