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

# Versión mínima de Android: 6.0 (API 23), la que piden el grabador de audio y la biometría.
for nombre in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    g = pathlib.Path(nombre)
    if not g.exists():
        continue
    texto = g.read_text(encoding="utf-8")
    texto = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", texto)
    texto = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23", texto)
    g.write_text(texto, encoding="utf-8")
    print(nombre, "minSdk 23" if "23" in texto else "sin cambios")

# ---------- Synapse 0.2: recordatorios y biometría ----------
manifiesto = pathlib.Path("android/app/src/main/AndroidManifest.xml")
xml = manifiesto.read_text(encoding="utf-8")
for p in [
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.SCHEDULE_EXACT_ALARM",
    "android.permission.VIBRATE",
    "android.permission.USE_BIOMETRIC",
    "android.permission.REQUEST_INSTALL_PACKAGES",
    "android.permission.USE_EXACT_ALARM",
    "android.permission.USE_FULL_SCREEN_INTENT",
    "android.permission.WAKE_LOCK",
]:
    linea = f'<uses-permission android:name="{p}"/>'
    if linea not in xml:
        xml = xml.replace("<application", f"{linea}\n    <application", 1)

receptores = """
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""
if "ScheduledNotificationReceiver" not in xml:
    xml = xml.replace("</application>", receptores + "    </application>", 1)
manifiesto.write_text(xml, encoding="utf-8")

# Gradle: desugaring (avisos programados) y AppCompat (ventana de biometría).
for nombre in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
    g = pathlib.Path(nombre)
    if not g.exists():
        continue
    texto = g.read_text(encoding="utf-8")
    if "desugar_jdk_libs" not in texto:
        if nombre.endswith(".kts"):
            texto += """
android {
    compileOptions {
        isCoreLibraryDesugaringEnabled = true
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.appcompat:appcompat:1.7.0")
}
"""
        else:
            texto += """
android {
    compileOptions {
        coreLibraryDesugaringEnabled true
    }
}

dependencies {
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
    implementation 'androidx.appcompat:appcompat:1.7.0'
}
"""
    g.write_text(texto, encoding="utf-8")
    print(nombre, "con desugaring y AppCompat")

# La biometría necesita FlutterFragmentActivity.
for actividad in pathlib.Path("android/app/src/main").rglob("MainActivity.*"):
    texto = actividad.read_text(encoding="utf-8")
    texto = texto.replace("io.flutter.embedding.android.FlutterActivity", "io.flutter.embedding.android.FlutterFragmentActivity")
    texto = re.sub(r"\bFlutterActivity\b", "FlutterFragmentActivity", texto)
    actividad.write_text(texto, encoding="utf-8")
    print(actividad, "→ FlutterFragmentActivity")

# Temas AppCompat para que la ventana de biometría se vea bien.
for estilos in pathlib.Path("android/app/src/main/res").rglob("styles.xml"):
    texto = estilos.read_text(encoding="utf-8")
    texto = texto.replace("@android:style/Theme.Light.NoTitleBar", "Theme.AppCompat.Light.NoActionBar")
    texto = texto.replace("@android:style/Theme.Black.NoTitleBar", "Theme.AppCompat.NoActionBar")
    estilos.write_text(texto, encoding="utf-8")
    print(estilos, "con temas AppCompat")

# ML Kit trae opciones para otros alfabetos (chino, japonés, etc.) que no usamos:
# se le dice a R8 que no las exija al compilar la versión final.
reglas = pathlib.Path("android/app/proguard-rules.pro")
extra = """
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.google.mlkit.** { *; }
"""
actual = reglas.read_text(encoding="utf-8") if reglas.exists() else ""
if "mlkit" not in actual:
    reglas.write_text(actual + extra, encoding="utf-8")
    print("proguard-rules.pro listo")

# Alarmas: la app puede mostrarse sobre la pantalla bloqueada y encenderla.
xml = manifiesto.read_text(encoding="utf-8")
if "android:showWhenLocked" not in xml:
    xml = xml.replace('android:name=".MainActivity"', 'android:name=".MainActivity"\n            android:showWhenLocked="true"\n            android:turnScreenOn="true"', 1)
    manifiesto.write_text(xml, encoding="utf-8")
    print("MainActivity sobre la pantalla bloqueada")

# Firma fija: así cada versión nueva se puede instalar encima de la anterior.
# La llave NO está en el repositorio: GitHub la entrega desde sus "secrets"
# (SYNAPSE_FIRMA en base64 y SYNAPSE_FIRMA_CLAVE). Sin ellos se firma con una
# llave temporal y las actualizaciones no se pueden instalar encima.
import base64
import os

firma = os.environ.get("SYNAPSE_FIRMA", "").strip()
clave = os.environ.get("SYNAPSE_FIRMA_CLAVE", "").strip()
if firma and clave:
    destino = pathlib.Path("android/app/synapse.p12")
    destino.write_bytes(base64.b64decode(firma))
    for nombre in ["android/app/build.gradle.kts", "android/app/build.gradle"]:
        g = pathlib.Path(nombre)
        if not g.exists():
            continue
        texto = g.read_text(encoding="utf-8")
        if "synapse.p12" in texto:
            continue
        if nombre.endswith(".kts"):
            texto += """
android {
    signingConfigs {
        create("synapse") {
            storeFile = file("synapse.p12")
            storePassword = System.getenv("SYNAPSE_FIRMA_CLAVE")
            keyAlias = "synapse"
            keyPassword = System.getenv("SYNAPSE_FIRMA_CLAVE")
            storeType = "pkcs12"
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("synapse")
        }
    }
}
"""
        else:
            texto += """
android {
    signingConfigs {
        synapse {
            storeFile file("synapse.p12")
            storePassword System.getenv("SYNAPSE_FIRMA_CLAVE")
            keyAlias "synapse"
            keyPassword System.getenv("SYNAPSE_FIRMA_CLAVE")
            storeType "pkcs12"
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.synapse
        }
    }
}
"""
        g.write_text(texto, encoding="utf-8")
        print(nombre, "firmado con la llave fija de Synapse")
else:
    # Sin llave fija no se publica: una versión con llave distinta no se puede instalar encima.
    print("::error::Faltan los secrets SYNAPSE_FIRMA y SYNAPSE_FIRMA_CLAVE en GitHub (Settings › Secrets and variables › Actions).")
    raise SystemExit(1)
