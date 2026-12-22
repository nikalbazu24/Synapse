#!/bin/bash
# Compila el APK y, si falla, muestra las líneas importantes como anotaciones.
flutter build apk --release ${SYNAPSE_OPCIONES:---target-platform android-arm,android-arm64} --build-name="$1" --build-number="$2" 2>&1 | tee compilacion.txt
estado=${PIPESTATUS[0]}
if [ "$estado" -ne 0 ]; then
  grep -E "What went wrong|error:|Error:|Missing class|e: |Could not|FAILURE|Execution failed" compilacion.txt | head -15 | while read -r linea; do
    echo "::error::${linea:0:400}"
  done
fi
exit $estado
