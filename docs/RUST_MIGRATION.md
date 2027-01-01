# Rat Killer — reconstrucción experimental en Rust

**Rama:** `rust-rebuild`. **Referencia de paridad:** Build 51.1 de `main` (commit
`c9fd546e6fce43d5c918a86187bbb10781f51f21`). La rama estable no recibe este cambio.

## Decisión de arquitectura

Rust se ejecuta de forma nativa por GDExtension, sobre Godot 4.4.1 como motor
de renderizado, colisiones, edición de escenarios, sonido y exportación.
Así se conservan todos los GLB, texturas, mapas, controles, iluminación y
la experiencia existente mientras se reemplazan los sistemas en GDScript.
No se trata de un juego 2D de demostración ni de un cambio de extensión de
archivo. La rama es **una migración parcial y verificable**, no una versión
final escrita enteramente en Rust.

- `rust/src/catalog.rs`: parámetros de progresión de la referencia, sin
  dependencia del motor. Los registros visuales en GDScript son la vista de
  compatibilidad hasta migrar los consumidores restantes.
- `rust/src/domain.rs`: objetivos, RNG, monedas, rangos, licencias, costes,
  maestría y mejoras.
- `rust/src/profile.rs`: compras, selección de equipo, tres ayudantes de cada
  rol, códigos secretos, checkpoint de carga y liquidación exactamente una
  vez. La escritura atómica y la recuperación física se ejecutan en Rust.
- `rust/src/cargo.rs`: elección de bolsa, capacidad, manifiesto único y
  validación de entrega. La escena sigue siendo responsable de colisiones,
  animaciones y de confirmar el guardado.
- `rust/src/spatial.rs`: índice espacial conservador en Rust. Pruebas exactas
  de ocupación y altura en el puente nativo. Las puertas móviles, escaleras,
  física y A* del motor conservan su comportamiento original.
- `rust/src/nav.rs`: A* nativo de cuadrícula (roedores) y grafo 3D (ayudantes), pruebas de misma alcanzabilidad/coste y de esquinas bloqueadas.
- `rust/src/brain.rs`: puntuación de huida/exploración, memoria de lugares y velocidad de patrulla. Los controladores completos y el cuerpo de los roedores son también nativos. Las reservas y estados de los ayudantes siguen por migrar.
- `rust/src/collector.rs`, `transport.rs` y `combat.rs`: los tres ayudantes de escena nativos, reservas de trabajo, locomoción y espera física, estados, carga y recogida con manifiestos reales. Mantienen el grafo de navegación y las vistas de arte del motor.
- `rust/src/vehicle_scene.rs`: camioneta de extracción nativa, carga física, cámara, llegada, embarque y salida con señales. Las reglas del ciclo siguen en vehicle.rs.
- `rust/src/traps_native.rs`: trampas virtuales y mochila nativas; selección/colocación/retirada, alcance de la escena, activación, estados y efectos estilizados, audio original preservado. Se retiraron trap.gd y trap_kit.gd.
- `rust/src/curtain.rs`: cortinas nativas con malla plegada, textura tejida, animación de apertura ajustada a la original, puntero y caché compartida de recursos del escenario.
- `rust/src/scene_helpers.rs`: puertas físicas animadas, índice de rectángulos del escenario, barra de salud y botones del HUD, icono común de moneda y su integración visual nativos. Se retiraron sus cinco scripts de runtime.
- `rust/src/rat_body.rs`: clase RKRat nativa de CharacterBody3D; configuración del cuerpo, movimiento físico, animación, refugios, LOD, estado de efectos virtuales y ciclo de retirada. Se eliminó rat.gd. Mantiene los modelos originales del catálogo visual. Las llamadas a los cuatro controladores Rust son directas y el índice usa AnyArray sin reconstrucción por consulta.
- `rust/src/rat_vertical.rs`: controlador completo de salto y descenso de muebles, selección de apoyos, arco físico con barridos, pose, caída y soporte de recogida. Se retiró GDScript.
- `rust/src/rat_escape.rs`: controlador táctico completo con percepción localizada, memoria temporal, consultas físicas del entorno, rutas limitadas por fotograma y selección de refugios. Se retiró GDScript.
- `rust/src/rat_explore.rs`: exploración completa de roedores, selección de destinos, memoria, límite de planificación compartido, pausas naturales y reacción de interrupción. Se retiró el controlador GDScript.
- `rust/src/rat_stairs.rs`: controlador completo de transición de planta de roedores, incluyendo elección de entrada y salida, soporte, movimiento y reversión por bloqueo. Godot ejecuta la misma física barrida; el script anterior fue retirado.
- `rust/src/mission.rs`: estado de contrato en Rust (contador, objetivos, reloj, reaparición por piso y bonificación dorada). El controlador de escena confirma las eliminaciones y escenifica llegada/salida.
- `rust/src/player.rs`: postura, salto, desplazamiento y salud virtual; Godot mantiene la cápsula, barridos y cámara real.
- `rust/src/vehicle.rs`: ciclo de llegada, embarque, salida, carga y cruce de bolsa por la caja física.
- `rust/src/save_normalize.rs`: normalización/validación estricta de schema 1–11, credenciales, sensibilidad, monedas y journal. La normalización trabaja junto al codec JSON nativo y la selección de recuperación.
- `rust/src/controls.rs` y `controls_bridge.rs`: identidad, validez, normalización, conflictos y filtrado de asignaciones de teclado/mando; Rust construye, instala y captura los eventos reales en InputMap del motor, sin alterar la navegación fija de menús.
- `rust/src/storage.rs` y `storage_bridge.rs`: rotación, recuperación de temporal, escritura síncrona y verificación exacta del perfil mediante Rust; conserva copias dañadas/futuras sin sobrescribir. `profile_json.rs` serializa/parsea los perfiles en Rust con números de precisión completa; Rust selecciona la copia primaria, temporal o de respaldo y conserva las futuras/dañadas.
- `rust/src/lib.rs`: frontera de integración tipada. No existe una ruta
  silenciosa que vuelva a GDScript si falla la biblioteca; el juego debe
  cargar `rk_native` para arrancar.

## Aislamiento

El proyecto experimental se llama **RAT KILLER | RK Rust**. Usa
`user://` en su propio directorio `Rat Killer Rust`; no lee ni sobrescribe
la partida de la versión estable. Los identificadores Android son
`com.kina.ratkiller.rust`, `com.kina.ratkiller.rust.tv` y
`com.kina.ratkiller.rust.firetv`. Las compilaciones experimentales son
artefactos de GitHub Actions y no alteran las Releases oficiales de main.
En el futuro, la importación de una copia de partida será una acción explícita.

## Compilar

Requisito: Rust 1.101.0 (Cargo.lock fijado), Godot 4.4.1. La API Godot completa se activa para clases de escena nativas; la compilación inicial es más pesada que la API mínima.

En Linux:

```bash
bash tools/build_rust_native.sh verify
godot --headless --editor --path . --import --quit
RK_ISOLATED_TEST=1 XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . res://tests/rust_smoke.tscn
godot --path .
```

En Windows, con Rust instalado:

```powershell
cargo build --locked --release --manifest-path rust/Cargo.toml
Copy-Item rust/target/release/rk_native.dll native/rk_native.dll
godot --headless --editor --path . --import --quit
godot --path .
```

CI genera el DLL de Windows con MSVC en un runner Windows nativo, comprueba la carga del DLL y el arranque real del EXE exportado con PCK separado. Android se prepara con `tools/build_rust_native.sh android <NDK>`; el destino GNU de Windows es sólo una opción local.
Las bibliotecas compiladas no se guardan en Git. El arranque correcto imprime
`RK NATIVE ACTIVE rk-native 0.1.0` y `RK LOBBY READY`.

## Hoja de ruta y criterio de cierre

| Etapa | Sistemas | Estado |
| --- | --- | --- |
| 1 | Motor nativo, reglas, economía/progresión, carga/journal, índice espacial | Implementados; regresión y builds experimentales |
| 2 | AI roedores, navegación de ayudantes, control de estados, movimiento y animación | En curso: A* y grafos de rutas, scoring y dirección local nativos; cuerpo RKRat y controladores completos de escaleras, exploración, percepción/huida y saltos nativos; los tres ayudantes, su estado y locomoción físicos también nativos; navegación compartida y generadores de arte por migrar |
| 3 | Controlador de misiones, jugador y vehículo, trampas virtuales, interacción y lógica del HUD | En curso: sesión, locomoción/postura/saltos, camioneta física, ciclo de carga y trampas con mochila nativos; controlador principal, recogida, jugador e interfaz restantes |
| 4 | Guardado/recuperación, controles, tienda/catálogo, selección, menús | En curso: normalización schemas, codec JSON, selección/recuperación, transacciones/IO/rotación atómica, instalación/captura y validación de controles nativas; tienda y menús pendientes |
| 5 | Construcción de mapa y recursos de render, efectos estilizados y lobby | Migrar los generadores y mantener los activos |
| 6 | Eliminar GDScript de runtime restante, pruebas de paridad, builds nativos de todas las plataformas | Pendiente |

Cada etapa conserva los tests originales. Las pruebas de paridad comparan
25.000 selecciones de especie con semilla idéntica, curvas de progresión,
20.000 decisiones de obstáculos y manifiestos de carga. Adicionalmente 1.600 rutas de cuadrícula y 300 consultas del grafo de servicio se contrastan con AStarGrid2D/AStar3D del motor. La suite original
verifica las 15 misiones, 200 roedores, 9 ayudantes, escaleras, decoración,
luces, cortinas, controles, guardado y economía. Una compilación exitosa no
demuestra FPS en un dispositivo físico; comparar ambas versiones con la
misma escena, perfil y resolución. El requisito de cierre de la reconstrucción
es que no quede lógica de runtime en GDScript, no simplemente que una
extensión nativa esté presente.
