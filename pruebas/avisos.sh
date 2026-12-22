#!/bin/bash
# Corre dentro del Android virtual con la app compilada como la final. Comprueba
# que lo escrito no se pierda, que los avisos lleguen con la app cerrada a la
# fuerza y que la alarma aparezca con el teléfono bloqueado.
P=cl.nikalbazu.synapse
R=resultados; mkdir -p $R
D=420
foto() { adb exec-out screencap -p > $R/$1.png; }
toca() { adb shell input tap $(($1*D/160)) $(($2*D/160)); sleep "${3:-2}"; }
anota() { echo "$*" | tee -a $R/estado.txt; }
espera() { for _ in $(seq 1 "$2"); do adb shell dumpsys notification --noredact | grep -q "$1" && return 0; sleep 2; done; return 1; }

adb root; sleep 4; adb wait-for-device
D=$(adb shell wm density | grep -oE '[0-9]+' | tail -1)
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
adb shell settings put system screen_off_timeout 1800000
adb shell settings put secure show_ime_with_hard_keyboard 1
adb shell locksettings set-pin 1234
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure assistant ""
sleep 45; adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1
adb logcat -c
adb shell am start -n $P/.MainActivity
sleep 14; foto 01-inicio
adb logcat -d | grep -o "SYNAPSE_PRUEBA.*" | tee -a $R/estado.txt

# Escribir, salir con el teclado abierto y volver.
toca 102 185 4
adb shell input text "recuerdame%sregar%slas%splantas%sen%s40%sminutos"; sleep 3; foto 02-escribiendo
adb shell input keyevent 3; sleep 3
adb shell am start -n $P/.MainActivity; sleep 3; foto 03-de-vuelta
# Se cierra a la fuerza sin haber tocado "volver".
adb shell input keyevent 3; sleep 2
adb shell kill -9 "$(adb shell pidof $P)"; sleep 1
anota "proceso tras cerrarla a la fuerza: [$(adb shell pidof $P)]"
if adb shell cat /data/data/$P/app_flutter/synapse/indice.json | grep -q "regar las plantas"; then anota "nota sin cerrar: SE GUARDO"; else anota "nota sin cerrar: NO SE GUARDO"; fi

if adb shell cat /data/data/$P/app_flutter/synapse/indice.json | grep -o "regar las plantas.*" | grep -q '"recordatorio"'; then anota "su recordatorio: SE GUARDO"; else anota "su recordatorio: NO SE GUARDO"; fi

espera "Prueba tipo 1" 120
for i in 0 1; do adb shell dumpsys notification --noredact | grep -q "Prueba tipo $i" && anota "aviso tipo $i con la app cerrada: LLEGO" || anota "aviso tipo $i: NO LLEGO"; done
adb shell cmd statusbar expand-notifications; sleep 2; foto 04-avisos; adb shell cmd statusbar collapse; sleep 1

# Bloquear el teléfono y esperar la alarma.
adb shell input keyevent 223; sleep 2
espera "Prueba tipo 2" 70 && anota "alarma con el telefono bloqueado: LLEGO" || anota "alarma: NO LLEGO"
sleep 12; foto 05-alarma-bloqueado
adb shell dumpsys notification --noredact | grep -q "Prueba tipo 2" && anota "alarma 12 s despues: sigue sonando" || anota "alarma 12 s despues: NO LLEGO a mantenerse, se callo sola"
W=$(adb shell wm size | grep -oE '[0-9]+x' | tail -1 | tr -d x); W=$((W*160/D))
adb shell dumpsys window | grep -E "mShowWhenLocked|isKeyguardShowing|mCurrentFocus" > $R/bloqueo.txt
H=$(adb shell wm size | grep -oE 'x[0-9]+' | tail -1 | tr -d x); H=$((H*160/D))
toca $((W*3/4)) $((H-130)) 3; foto 06-apagada
adb shell dumpsys notification --noredact | grep -q "Prueba tipo 2" && anota "alarma apagada: SIGUE SONANDO" || anota "alarma apagada: si"

adb shell input keyevent 224; adb shell input keyevent 82; sleep 2
adb shell input text 1234; adb shell input keyevent 66; sleep 3
adb shell am start -n $P/.MainActivity; sleep 8; foto 07-reabierta
toca $((W-92)) 110 3; foto 08-recordatorios
adb shell input keyevent 4; sleep 2
toca $((W-44)) 110 3
for _ in 1 2; do adb shell input swipe $((W*D/320)) $((H*D/160*3/4)) $((W*D/320)) $((H*D/160/4)) 600; sleep 1; done
sleep 1; foto 09-panel-avisos
adb logcat -d | grep -A25 "FATAL EXCEPTION" > $R/caidas.txt
adb logcat -d | grep -E "flutter *:" > $R/log.txt
anota "caidas: $(grep -c "Process: $P" $R/caidas.txt)"
grep -qE "NO LLEGO|NO SE GUARDO|SIGUE SONANDO" $R/estado.txt && exit 1
exit 0
