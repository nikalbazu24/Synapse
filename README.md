# Synapse

Tu cuaderno de notas, a tu manera. App Android (Flutter) de Nicolás.

- Notas de texto, listas y voz, guardadas solo en el teléfono (sin nube). Cada nota se copia además como archivo Markdown.
- **Sinapsis**, IA local (`lib/ia/clasificador.dart`): identifica de qué trata cada nota y la guarda en su espacio; si no hay uno que encaje, pregunta si crear un espacio con ese tema.
- Espacios anidados, colecciones automáticas y apariencia personalizable.

## Cómo se publica

Cada cambio en `main` hace que GitHub Actions genere el APK y lo publique en **Releases** (`.github/workflows/release.yml`).

## Reportes de errores

Cuando la app falla, ofrece enviar un reporte, que llega como *issue* a este repositorio.
