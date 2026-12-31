# Compilaciones automáticas de RAT KILLER

El flujo **Compilar RAT KILLER** se ejecuta al hacer push a `main` o pulsar **Run workflow** en GitHub Actions. Las pruebas de juego deben pasar antes de exportar. Cada nueva ejecución cancela las compilaciones anteriores de la misma rama. Todos los paquetes provienen del mismo commit. Si todos los paquetes pasan sus verificaciones, se publica una prerelease en GitHub Releases.

| Archivo | Plataforma |
|---|---|
| RK-Win.zip | Windows x86-64 |
| RK-Lin.tar.gz | Linux x86-64 (con permiso de ejecución conservado) |
| RK-Android.apk | Android ARMv7, ARM64 y x86-64 |
| RK-TV.apk | Android TV y Google TV ARMv7/ARM64 |
| RK-Frt.apk | Fire TV / Fire OS Android ARMv7/ARM64 |
| SHA256SUMS.txt | Integridad de los cinco paquetes |
| RK-SIGNING.txt | Tipo y huella de la firma Android |

GitHub Actions usa Godot 4.4.1 y las mismas herramientas de compilación que Motor de Peleas. El APK de TV incluye banner, lanzador Leanback y soporte para dispositivos sin pantalla táctil. Se recomienda mando de videojuegos para jugar en TV. Fire TV con sistemas operativos que no sean Android/Fire OS no admite estos APK.

## Firma Android persistente

Para permitir la primera compilación sin intervención, si no existen secretos, el flujo crea una clave temporal en cada ejecución y añade `.preview` al identificador de las tres APK. Son APK de prueba firmadas, no aptas para actualizar una versión anterior con otra firma (normalmente habrá que desinstalar la anterior, perdiendo su progreso local). Se identifican en las notas de release.

Para que las futuras versiones puedan instalarse encima de las anteriores, crea y conserva una clave privada propia de RK, fuera del repositorio. No utilices una clave de producción de otro proyecto ni subas la clave al Git.

En GitHub, en **Settings > Secrets and variables > Actions > New repository secret**, crea:
- `ANDROID_KEYSTORE_B64`: almacén de claves del juego codificado en Base64.
- `ANDROID_KEYSTORE_PASSWORD`: contraseña del almacén y de la clave.
- `ANDROID_KEYSTORE_ALIAS`: alias (opcional; por defecto `rk`).

Ejemplo para generar una clave en tu equipo con Java instalado:

```sh
keytool -genkeypair -v -keystore rk-release.keystore -alias rk -keyalg RSA -keysize 2048 -validity 10000
base64 -w 0 rk-release.keystore
```

Usa una contraseña fuerte y la misma para el almacén y la clave. Copia la salida Base64 directamente al formulario de secretos; no la compartas en el chat. Guarda una copia de seguridad privada de la clave y su contraseña. El flujo validará la firma de las APK y usará identificadores de producción sin `.preview`. Las preview y versiones con firma persistente se instalan por separado.

## Descargas y diagnóstico

- **Actions**: ejecuciones, registros de pruebas y paquetes individuales.
- **Releases**: compilaciones completas que pasaron todas las comprobaciones.
- Una compilación fallida no se publica como completa.
- Las verificaciones de escritorio incluyen el arranque headless del ejecutable Linux. Se comprueban las firmas, arquitecturas y manifiestos Android. No sustituyen pruebas visuales y de controles en cada dispositivo real.
