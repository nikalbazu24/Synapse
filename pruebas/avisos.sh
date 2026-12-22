#!/bin/bash
# Corre dentro del Android virtual: instala la app compilada como la final,
# cierra la app y comprueba que los tres avisos lleguen igual.
P=cl.nikalbazu.synapse
R=resultados; mkdir -p $R
foto() { adb exec-out screencap -p > $R/$1.png; }
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
adb shell settings put system screen_off_timeout 1800000
adb logcat -c
adb shell am start -n $P/.MainActivity
sleep 14; foto 1-inicio
adb logcat -d | grep SYNAPSE_PRUEBA | tee $R/estado.txt
adb shell dumpsys alarm | grep -A3 "$P" | head -40 > $R/alarmas.txt

# Escribir una nota y salir con el teclado abierto (la pantalla no debe quedar cortada).
T=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${T%x*}; H=${T#*x}
D=$(adb shell wm density | grep -oE '[0-9]+' | tail -1)
adb shell input tap $((W/4)) $((D*165/160 + 24*D/160))
sleep 4; adb shell input text "recuerdame%sregar%slas%splantas%sen%s40%sminutos"
sleep 3; foto 2-escribiendo
adb shell input keyevent 3; sleep 2
adb shell am kill $P; sleep 1
echo "proceso tras cerrar: $(adb shell pidof $P)" | tee -a $R/estado.txt
sleep 100
adb shell dumpsys notification --noredact > $R/notif.txt
adb shell cmd statusbar expand-notifications; sleep 2; foto 3-avisos
adb shell cmd statusbar collapse
adb logcat -d | grep -E "FATAL EXCEPTION|Missing type|SYNAPSE_PRUEBA|flutter *:" > $R/log.txt
adb logcat -d | grep -A25 "FATAL EXCEPTION" > $R/caidas.txt
adb shell am start -n $P/.MainActivity; sleep 9; foto 4-reabierta
OK=0
for i in 0 1 2; do
  if grep -q "Prueba tipo $i" $R/notif.txt; then echo "aviso tipo $i: LLEGO"; OK=$((OK+1)); else echo "aviso tipo $i: NO LLEGO"; fi
done | tee -a $R/estado.txt
grep -c "$P" $R/caidas.txt | sed 's/^/caidas de Synapse: /' | tee -a $R/estado.txt
grep -q "NO LLEGO" $R/estado.txt && exit 1
exit 0
