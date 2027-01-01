# RAT KILLER | RK

Juego original 3D en primera persona de acción y progresión. Comienza como exterminador con una escoba y gana monedas para ampliar y mejorar tu equipo.

**v0.2 en desarrollo — carrera de exterminador, flota, equipo de combate y logística.**

## Abrir el juego

1. Descarga o clona el repositorio.
2. Abre `project.godot` en Godot **4.4.1** (edición estándar, no requiere .NET), renderizador Compatibility. Usa la misma versión que GitHub Actions para validar cambios; una prueba con una versión más nueva no garantiza la compatibilidad.
3. Pulsa **F6** para la escena principal o **F5** para ejecutar el proyecto.
4. Desde el lobby elige Jugar, dificultad y modo.

El proyecto no requiere paquetes externos, modelos descargados, conexión a Internet ni servicios de terceros.

## Qué incluye

- Lobby 3D en tiempo real con avatar, traje, arma equipada y fachada de La casa.
- Casa de una planta con cocina, sala, dormitorio, cuarto de servicio y jardín; puertas abiertas, interiores transitables, mobiliario detallado, cinco circuitos de iluminación interactiva, ventanas acristaladas y colisiones. Exterior al atardecer con neblina, avenida, farolas, viviendas vecinas y vehículos decorativos. La verja delimita la zona jugable: la avenida todavía no es un mapa explorable.
- Movimiento, cámara en primera persona, puntería, golpes de escoba, disparos, recarga y salud.
- IA provisional de seis especies: huida, deriva, esquiva de obstáculos y agresión de los mutantes. Modelos 3D originales GLB con patas, cabeza y dos segmentos de cola articulados, variantes ligeras para calidad baja.
- Cinco dificultades y tres modos.
- Monedas, tienda de armas y trajes, niveles de arma, armería, estadísticas y guardado local automático.
- Teclado/ratón, mando y controles táctiles. Pantalla horizontal y escalado de resolución; perfil bajo simplifica geometría y desactiva sombras.

## Reglas económicas acordadas

| Especie | Monedas |
| --- | ---: |
| Ratón | 0,5 |
| Común | 1 |
| Veloz | 2 |
| Mutante | 5 |
| Radiactiva | 10 |
| Tanque | 20 |
| Dorada | 500 |

**Únicamente las ratas doradas activan multiplicadores de monedas.** En v0.1, una dorada otorga 500 monedas base y activa ×2 durante 30 s sobre las siguientes bajas no doradas. Una dorada posterior reinicia la duración; no se apilan. Su probabilidad inicial es 0,05% por aparición, ajustable. No hay multiplicadores por dificultad, traje, arma o modo. El ratón ocupa el 25 % de las tiradas restantes tras descartar doradas, mutantes y veloces; las ratas son aproximadamente un 25–28 % más pequeñas.

### Progresión más exigente (v0.2)

| Equipo | Antes | Ahora |
| --- | ---: | ---: |
| Escoba inicial | 0 | 0 |
| Pistola RK-01 | 55 | 250 |
| Escopeta RK-12 | 240 | 1.500 |
| Traje reforzado | 180 | 900 |
| Traje élite | 650 | 5.000 |

Las mejoras cuestan ahora `redondear((50 + 0,20 × precio del arma) × 1,65^(nivel actual - 1))`. La primera cuesta 50 para la escoba, 100 para la pistola y 350 para la escopeta. Cada aumento de nivel cuesta aproximadamente un 65 % más que el anterior; máximo nivel 10, sin cambios a las estadísticas de combate. Los precios solamente afectan compras/mejoras futuras: saldo, niveles y equipos ya adquiridos se conservan. Las recompensas anteriores se han actualizado según el nuevo balance, sin cambiar el bono exclusivo de la dorada. Los saldos admiten medias monedas en el esquema 3 (migra perfiles anteriores). Balance provisional sujeto a pruebas de partidas reales.

## Trampas (RK-009)

| Trampa | Desbloqueo | Efecto |
| --- | ---: | --- |
| Cepo de resorte | gratis | Elimina ratones y ratas pequeñas; hiere y frena a las grandes |
| Bandeja de pegamento | 90 | Inmoviliza hasta 3 ratas |
| Jaula de captura | 260 | Retira una rata (no la tanque) |
| Placa eléctrica | 520 | 6 descargas en área |

Se llevan 3 trampas a la casa, de los tipos desbloqueados. El mismo botón coloca o retira; al retirarla vuelve armada a la mochila y se puede cambiar de tipo. Cada trampa adicional cuesta 5, 10, 10, 10, 15, 20 y 25 monedas (máximo 10). Las bajas pagan la recompensa base, sin multiplicadores propios. Valores provisionales. Modelos originales: `tools/art/build_rk_traps.py`.

## Mejoras permanentes de equipo

Disponibles en Armería → Mejoras de equipo (también desde el catálogo o antes de iniciar la misión). El esquema 8 conserva las compras y saldos anteriores; el equipo nuevo empieza en nivel 1.

| Mejora | Niveles disponibles | Precios sucesivos (monedas) |
| --- | --- | --- |
| Capacidad por bolsa | 6 / 8 / 10 / 13 / 16 / 20 / 24 unidades | 40 / 90 / 190 / 400 / 850 / 1700 |
| Arnés de múltiples bolsas | 1 / 2 / 3 / 4 / 5 bolsas simultáneas | 75 / 180 / 450 / 950 |
| Asistente logístico | Sin asistente / Humano / Experto / Robot | 350 / 1100 / 3200 |
| Ayudante exterminador | Sin ayudante / Humano / Experto / Robot | 450 / 1600 / 5400 |
| Capacidad de camioneta | 8 / 12 / 18 / 26 / 38 / 55 bolsas | 150 / 420 / 1050 / 2500 / 5400 |
| Soporte ergonómico de carga | Penalización de velocidad por bolsa adicional: 7% / 5,5% / 4% / 2,5% / 1% | 100 / 250 / 550 / 1200 |
| Pinza telescópica | 2,5 / 2,75 / 3 / 3,25 / 3,5 m de alcance apuntado | 85 / 210 / 480 / 1000 |
| Trampas en la mochila | 3 a 10 | 5 / 10 / 10 / 10 / 15 / 20 / 25 |
| Tarifa extra por rata | +0 / +0,5 / +1 / +1,5 / +2 / +3 | 100 / 250 / 500 / 900 / 1600 |
| Prima al ganar (× dificultad 1–5) | 0 / 10 / 25 / 50 / 90 / 150 | 80 / 200 / 450 / 900 / 1700 |
| Calidad de trampas (usos extra de pegamento y placa) | +0 a +3 | 120 / 300 / 700 |
| Fuerza de lanzamiento | 100–150% inicial, 5 niveles | 60 / 140 / 320 / 750 |
| Movilidad | 100–115% inicial, 5 niveles | 80 / 180 / 400 / 900 |

El ratón ocupa media unidad, común/veloz/dorada una, mutante/radiactiva dos, tanque tres. E/Y o el botón contextual interactúa exclusivamente con el objeto apuntado y visible. Las bolsas se llenan automáticamente según espacio disponible, hasta el límite del arnés, y se dejan de una en una con T o se lanzan en arco de una en una con V. E/Y apuntando a la caja descarga todas las bolsas que lleva el jugador en una transacción; un lanzamiento acertado a la caja de la camioneta registra la carga sin pagar hasta la extracción. Si la bolsa sale de la zona recuperable, reaparece cerca del lanzamiento para no perder su contenido. La escoba prioriza un objetivo, con hasta dos adicionales únicamente si están a 0,42 m o menos del primario y en alcance visible. No cambian las recompensas acordadas.

Rangos por bajas totales, cada uno paga una vez: Ayudante 50 (40), Exterminador 150 (100), Cazador experto 400 (250), Jefe de plagas 1000 (600), Leyenda RK 2500 (1500).

### Asistente de logística y transporte múltiple

El máximo combinado es 5 bolsas × 24 unidades = 120 unidades (cada bolsa respeta sus propios límites de volumen). El jugador lleva una bolsa inicialmente y desbloquea las restantes. El HUD muestra la cantidad y las unidades de la bolsa activa. El soporte ergonómico reduce la pérdida de movilidad al cargar varias, y la pinza amplía solamente la distancia de interacción apuntada: nunca recoge por detrás ni atraviesa paredes.

| Asistente | Bolsas por viaje | Velocidad | Coste de contratar/evolucionar |
| --- | --- | --- | --- |
| Ayudante humano | 1 | 2,65 m/s | 350 |
| Operario experto | 2 | 3,85 m/s | 1100 |
| Robot logístico RK | 5 | 5,75 m/s | 3200 |

Se contrata uno y se sustituye por su evolución. Aparece tras la llegada al contrato, recoge exclusivamente bolsas del suelo, busca rutas físicas por la casa, abre puertas cercanas y usa la escalera. No elimina ratas ni recoge cadáveres. La navegación se construye por lotes al aparecer la primera bolsa, sin cargar el grafo en el lobby. Las bolsas inaccesibles quedan recuperables; si se bloquea el transporte busca una salida o deja la carga en un lugar válido. Cuando lleva bolsas y aún hay espacio en la camioneta, no se permite iniciar la salida hasta que las entregue o suelte; si la camioneta está llena, se permite salir sin acreditar excedentes. El pago se registra en el mismo diario que la carga manual; la entrega simultánea es atómica y un fallo de guardado mantiene la carga. No cambia el precio de ninguna rata. Las mejoras se guardan en el esquema 8. Pruebas: `tests/logistics.tscn` (32), `tests/logistics_tiers.tscn` (23).

## Carrera profesional, camioneta y arsenal ampliado (esquema 8)

Las cinco dificultades se desbloquean en orden. Fácil y los tres modos están disponibles desde el inicio. No basta acumular bajas, poseer monedas o dejar pasar el reloj. Cada certificación requiere terminar con éxito, satisfacer el objetivo de bajas y entregar al menos la mitad de la población inicial. El contrarreloj también exige ese mínimo de bajas para ganar. Al menos una certificación por dificultad debe ser Contrato o Exterminio total.

| Licencia nueva | Certificaciones en la dificultad anterior | Entregas mínimas por certificación |
| --- | ---: | ---: |
| Medio | 2 en Fácil | 10 |
| Difícil | 3 en Medio | 20 |
| Extremo | 3 en Difícil | 35 |
| Infestación | 4 en Extremo | 60 |

Las licencias se guardan en la misma transacción que el resultado. No se otorgan en cierre abrupto, derrota, abandono, resultado sin entregas suficientes ni fallo de guardado. Los perfiles anteriores no registraban victorias por dificultad: conservan monedas, armas, niveles, trajes y mejoras, y deben certificar desde Fácil. Los artículos ya adquiridos siguen equipables; nuevas armas avanzadas requieren también licencia. La tienda muestra los bloqueos.

**Camioneta:** el límite se mide en bolsas completas o parciales, no en volumen de roedores. Empieza con 8; se mejora hasta 55. Los cinco precios y las licencias requeridas (Fácil a Infestación respectivamente) aparecen en la armería. Todos los depósitos manuales, lanzados y de asistentes comparten el límite y el diario. Cuando solo queda una plaza, se acepta una bolsa y se mantiene la restante en mano/ayudante. La carga que no cabe puede dejarse, recuperarse o abandonarse sin recompensa. El HUD señala ocupación y vehículo lleno; los niveles superiores incorporan refuerzos visuales en la caja. No existen multiplicadores nuevos.

**Ayudante de combate** (independiente del logístico, uno a la vez):

| Evolución | Licencia | Coste | Daño virtual | Velocidad | Alcance | Intervalo |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Humano con escoba | Medio | 450 | 30 | 2,8 | 2,2 | 1,30 s |
| Humano experto | Difícil | 1600 | 55 | 3,9 | 7 | 0,84 s |
| Robot exterminador | Extremo | 5400 | 90 | 5,4 | 10 | 0,58 s |

Busca roedores vivos, usa soportes transitables, abre puertas cercanas, se orienta y ataca solo dentro del alcance y con línea de visión; no atraviesa paredes ni ataca otros pisos. Comparte el grafo de navegación de logística cuando existe. Sus bajas se registran por la misma señal y sus restos deben recogerse y entregarse como los del jugador; no genera monedas automáticamente. Se detiene en pausa, recogida y salida.

**13 armas en el catálogo**: se conservan las ocho originales y se añaden cinco herramientas originales con modelos modulares, punto de agarre, animación de primera persona, compra/equipo/mejora y mecánica diferenciada:

| Nueva arma | Precio | Licencia | Función |
| --- | ---: | --- | --- |
| Porra eléctrica | 130 | Fácil | Golpe que inmoviliza al superviviente |
| Lanzarred | 1100 | Medio | Captura temporal de un objetivo |
| Repetidor RK-3 | 2200 | Difícil | Tres impactos virtuales concentrados |
| Proyector criogénico | 4500 | Extremo | Área ficticia que inmoviliza hasta cinco objetivos visibles |
| Lanzagranadas Nova | 9500 | Infestación | Orbe ficticio con trayectoria visible e impacto en área, hasta ocho objetivos |

Se conservan niveles 1–10 y rangos previos. Los precios, daño y requisitos nuevos son balance inicial; no son especificaciones de herramientas reales. Las pruebas de carrera y combate usan perfiles temporales. La calidad visual y el rendimiento en hardware físico están pendientes.

## La casa — balance de v0.1

| Dificultad | Población inicial | Probabilidad de variante mutante tras la tirada dorada |
| --- | ---: | ---: |
| Fácil | 20 | 0% |
| Medio | 40 | 5% |
| Difícil | 70 | 15% |
| Extremo | 120 | 30% |
| Infestación | 200 | 50% |

- **Contrarreloj**: 3, 5 o 10 minutos; las bajas se reponen.
- **Contrato**: alcanza el 75% de la población inicial; sin reapariciones.
- **Exterminio total**: elimina toda la población; sin reapariciones.
- Doradas, cantidades, daño, precios, tiempos y probabilidades (salvo recompensas base acordadas) constituyen balance provisional.

## Inicio rápido y carga del escenario

El ejecutable abre una pantalla RK ligera que utiliza la carga en segundo plano del modelo de exterminador y su arma equipada. El lobby conserva al exterminador con el arma equipada y una representación exterior 3D de La Casa; no construye el mapa completo ni sus colisiones, muebles, luces interactivas, navegación o sótano hasta iniciar un contrato. La vista previa usa las proporciones y materiales de la fachada y deberá mantenerse coherente si cambia su diseño. En el menú no se generan mapas de sombras; las misiones conservan la calidad gráfica elegida. El modelo de la camioneta se carga únicamente al entrar en partida. La preparación de misión muestra una breve pantalla de carga antes de construir el mundo, sin alterar la economía ni la población.

La prueba `tests/startup.tscn` comprueba que el arranque no carga recursos de habitaciones o NPC, que se mantiene el equipo visible y que una misión real conserva la geometría, física y dificultad. Una medición local headless con Godot 4.8 comparó 1.382 frente a 131 nodos de fondo y 375 frente a 90 ms de construcción del lobby. No equivale a una medición de FPS ni tiempos de APK en hardware real; los tiempos dependen del dispositivo.

## Controles

| Acción | PC | Mando | Táctil |
| --- | --- | --- | --- |
| Mover | WASD / flechas | Stick izquierdo | Arrastre lado izquierdo |
| Mirar | Ratón | Stick derecho | Arrastre lado derecho |
| Saltar | Espacio | A | Salto |
| Agacharse | C / Ctrl | R3 | Agacharse |
| Atacar | Clic izquierdo / F | RT / RB | Atacar |
| Recargar | R | X | Recargar |
| Correr | Shift | LT | — |
| Colocar o retirar trampa | G | LB | Trampa |
| Cambiar trampa | Q | Back/Select | Cambiar |
| Pausa | Esc | Start/B | Pausa |
| Interactuar con objeto apuntado (bolsa/rata/puerta/luz/camioneta) | E | Y | Botón contextual |
| Dejar una bolsa | T | Pulsar L3 | DEJAR |
| Lanzar una bolsa | V | Mantener L3 ≥ 0,35 s y soltar | LANZAR |

La casa tiene seis puertas funcionales y un vestíbulo separado por una pared transversal: la entrada empieza cerrada y el resto abiertas. Mira una puerta a corta distancia y usa el control contextual para abrirla/cerrarla.

### Personalización y rendimiento

En Configuración → Personalizar controles (también desde pausa), elige teclado/ratón o mando. Cada acción admite reemplazo, hasta cuatro entradas alternativas, borrado por dispositivo y restauración. Se guardan junto al perfil. La navegación de menús sigue disponible con sus controles fijos. Escape cancela la captura; esta caduca a los 15 segundos. El salto aplica gravedad y colisiones reales: no hay salto doble ni salto agachado.

La opción **Optimización de hordas y escenario** reduce las consultas geométricas repetidas con un índice de celdas conservador (sin retirar obstáculos ni cambiar las recompensas), escalona los atajos de rutas y las animaciones lejanas, y limita sombras locales al área relevante. Con ella desactivada se recupera el presupuesto de sombras original. La calidad gráfica y el límite de 30/60/90/120/144 FPS o sin límite se configuran por separado; los FPS reales dependen del dispositivo. El test de rendimiento ejecuta las mismas 20.000 consultas con y sin índice y verifica equivalencia, no mide la GPU ni promete FPS.

## Estructura modular (rama Rust)

La lógica del juego en ejecución vive en la biblioteca nativa `rk_native` (Rust).
Godot 4.4.1 sigue siendo el motor 3D, la API de física, audio y exportación.
Los GLB, PNG, escenas declarativas y configuraciones conservan sus formatos.
Los scripts GDScript restantes pertenecen exclusivamente a las pruebas y capturas.

- `rust/src/main_native.rs`: controlador de lobby, pantallas, misiones, resultados y coordinación.
- `rust/src/rules_native.rs`, `domain.rs`, `catalog.rs`: especies, dificultad, economía, armas y progresión.
- `rust/src/profile_native.rs`, `profile.rs`, `storage.rs`: perfil aislado, compras, mejoras y guardado recuperable.
- `rust/src/house_native.rs`, `house_layout_native.rs`, `basement_native.rs`: casa, geometría y colisiones, luces, sótano y escaleras.
- `rust/src/house_decor_native.rs`, `neighborhood_native.rs`, `render_batches.rs`: decoración original y lotes de renderizado.
- `rust/src/scene_helpers.rs`, `curtain.rs`: puertas, cortinas, interacción e iconos.
- `rust/src/visuals_native.rs`, `expanded_arsenal_native.rs`, `robot_art_native.rs`: modelos y variantes originales.
- `rust/src/rat_body.rs`, `rat_navigation_native.rs`, `rat_vertical.rs`, `rat_stairs.rs`, `rat_explore.rs`, `rat_escape.rs`: IA, navegación física y animación de roedores.
- `rust/src/player_scene.rs`, `traps_native.rs`, `damage_fx_native.rs`: controles, juego y efectos virtuales.
- `rust/src/cleanup_native.rs`, `collector.rs`, `transport.rs`, `combat.rs`, `vehicle_scene.rs`: logística y extracción.
- `rust/src/hud_native.rs`, `shop_native.rs`, `startup_native.rs`: HUD, catálogo 3D y arranque.
- `assets/characters/`: GLB originales de RK.
- `tools/art/build_rk_characters.py`: arte regenerable en Blender 4.3.2.
- `tests/`: pruebas de paridad, regresión y escenas de captura.

## Validación

Ejecutar una importación inicial y las pruebas integradas con un perfil de prueba aislado en Linux/macOS. Confirmar primero que el ejecutable corresponde a Godot 4.4.1:

```sh
godot --version # debe indicar 4.4.1.stable
bash tools/build_rust_native.sh verify
godot --headless --editor --path . --import --quit
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . res://tests/smoke.tscn
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . res://tests/atmosphere.tscn
RK_ISOLATED_TEST=1 XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . res://tests/traps.tscn
```

No ejecutar la escena de pruebas sobre un perfil real: crea compras y monedas de prueba.

## Plataformas y límites actuales

La arquitectura usa Godot 4 Compatibility para facilitar Windows, Linux, Android y dispositivos Android TV/Google TV/Fire TV. Los controles están implementados en el código, pero todavía no se han probado los controles ni los instaladores/APK en dispositivos físicos.

El prototipo ya incluye modelos 3D originales creados en Blender para el exterminador y los siete roedores, con mallas ligeras y articulaciones por pivotes; todavía falta aprobación artística final, rig esquelético avanzado y validación visual en dispositivos. Aún faltan explosivos, francotiradores, efectos de audio, navegación IA avanzada, destructibilidad, más mapas, calidad gráfica final y pruebas multiplataforma en hardware real. No se ha medido el rendimiento gráfico en hardware real; las pruebas realizadas son headless.

## Compilación automática

GitHub Actions prueba y compila cada actualización de main para Windows, Linux, Android, Android TV/Google TV y Fire TV. Consulta [Compilaciones y firma Android](docs/COMPILACIONES.md). Los resultados con todas las verificaciones superadas se publican en Releases.

### Vista previa RK-007

[Modelos originales renderizados en Blender](docs/RK007_modelos.jpg). La vista previa presenta los recursos, no una captura dentro del juego. Las colisiones, recompensas y estadísticas de las especies siguen siendo las anteriores.

### Ambiente e interruptores (RK-015 parcial)

Al acercarse y mirar un interruptor, aparece la acción contextual. Sala, cocina, dormitorio, servicio y porche se encienden y apagan por separado; las luminarias y el piloto del interruptor responden. Todos comienzan encendidos por misión. La niebla es de distancia (sin volumetría), más ligera en interiores, y la luz ambiental se atenúa dentro. La avenida y viviendas vecinas aportan contexto, pero permanecen fuera de la zona jugable. Los circuitos no afectan monedas ni IA. La calidad baja reduce detalles secundarios y se mantienen las colisiones originales. Pendiente: revisar el aspecto y rendimiento en pantalla y dispositivos físicos, añadir sonido ambiental y validar las 15 variantes de misión.

## Economía y rangos

Ganar un contrato paga 15 / 35 / 80 / 180 / 400 según la dificultad, más las ratas entregadas. Las armas y trajes piden rango (bajas totales): los ya comprados se conservan.

| Artículo | Precio | Bajas necesarias |
| --- | --- | --- |
| Bate | 60 | 0 |
| Pistola | 200 | 50 |
| Martillo | 400 | 50 |
| Escopeta / Traje reforzado | 700 / 600 | 150 |
| Precisión / Carabina / Traje élite | 1500 / 3000 / 3500 | 400 |
| Lanzapulsos | 6000 | 1000 |

Cada mejora de arma cuesta el 15 % del arma (mínimo 15 monedas) y sube un 25 % por nivel. Valores provisionales.


### Modelos y efectos de impacto (RK-007/010/011)
Siete roedores, cada uno con GLB detallado y ligero: hocico, ojos, garras, pelo y piel renovados. El detalle completo usa mapas normales compartidos. En Configuración se puede elegir Sin sangre, Reducidos o Completos (solo apariencia). Escoba/cepo tienen marcas discretas; jaula/placa no las generan. Los disparos y el lanzapulsos separan piezas articuladas del propio modelo en modo completo, con física de escenario, partículas, caída breve y marcas irregulares. Las piezas no tienen colisión jugable ni recompensa; recoger el ejemplar retira sus efectos. Límites por calidad para piezas, manchas, partículas, animaciones y cadáveres detallados. El lanzapulsos es ficticio; todavía no hay bombas convencionales ni ragdoll integral. Prueba dedicada: `tests/damage_fx.tscn`.

## Optimización avanzada de PC (sin reducir la población)

Activada por defecto mediante **Optimización avanzada de hordas y escenario**. Cada roedor conserva su IA, posición, daño, tamaño, hitbox, recompensa y cadencia física. Se usan tres niveles visuales: rig original cerca, articulación ligera a media distancia y una malla ligera consolidada lejana por especie. Se conservan las texturas, los materiales y todos los triángulos del modelo ligero. La transición tiene histéresis y un máximo de cinco cambios por tick; el cuerpo articulado se recupera antes de aplicar los efectos de derrota. Los roedores distantes siguen siendo visibles, vulnerables y activos; no se ocultan por planta.

La decoración opaca estática se agrupa por zona y primitiva con colores por instancia, sin modificar colisiones, emisivos, texturas especiales ni objetos interactivos. Las bolsas en vuelo cambian sus capas de luz solo al cruzar de planta, no recorriendo sus nodos a cada tick.

En PC, **Configuración** ofrece resolución interna 3D independiente (automática o 50–100%, con HUD a resolución normal), VSync, límite de FPS y monitor opcional de FPS, tiempo de proceso/física y llamadas de dibujo. Los ajustes se guardan; la optimización puede desactivarse. Recomendación inicial: Equilibrada, 80–90%, VSync y límite de 60 FPS. Para comprobar el margen, usar 100% y desactivar temporalmente VSync/límite.

Mediciones de estructura en Godot 4.8 headless (no son FPS ni tiempos de GPU):
- Siete especies: 138 superficies del rig original frente a 31 de la malla lejana (-77,5%); 36.544 frente a 11.424 triángulos (-68,7%).
- En la casa y sótano completos, 35 frente a 8 lotes de decoración agrupada (-77,1%). Esta cifra incluye solo dichos lotes, no todo el escenario.
- Prueba `tests/pc_performance.tscn` (13 comprobaciones), más la regresión de infestación con 200 roedores. Pendiente medición de FPS y frame pacing sobre Windows con GPU real.

## Carrera avanzada: maestría, academia y dominio de armas (esquema 9)

- Las cinco licencias mantienen su desbloqueo secuencial; las licencias ya obtenidas no se revocan. El expediente de carrera añade 15 desafíos (cada combinación de dificultad y modo), con Bronce/Plata/Oro por récord acreditado de entregas; hasta 45 estrellas y seis títulos. No basta eliminar roedores: la misión debe tener éxito, cumplir su objetivo y guardar la entrega antes de salir.
- Bronce requiere la entrega mínima de certificación (50% de la población inicial); Oro exige toda la población inicial en Contrarreloj/Exterminio, o el objetivo de Contrato (75%). Plata está al 60% del tramo entre Bronce y Oro, redondeado hacia arriba. Ejemplo Fácil Contrato: 10/13/15; Fácil Exterminio: 10/16/20. Una medalla mejor añade solo la diferencia de estrellas; una repetición igual no otorga más.
- Academia: seis especializaciones, cuatro mejoras comprables por especialización (24 en total): refuerzo de protección (+40 salud), resistencia a mordidas (hasta 32%), recarga (hasta 28% menos tiempo), técnica cuerpo a cuerpo (22% menos intervalo), movilidad agachado (+32%) y atracción de trampas (+35% de radio de atracción, no de daño/captura). Los niveles requieren licencia, estrellas y monedas; las estrellas no se gastan ni se compran.
- Cada arma tiene hasta 15 sellos de campo, uno por combinación de dificultad/modo. Se requiere que haya sido equipada durante la misión y que el jugador elimine personalmente al menos 35% del objetivo de bajas (redondeado hacia arriba); exterminaciones de asistentes y trampas no cuentan para ese requisito. Una misión exitosa con carga certificada concede el sello único. Los rangos de campo se alcanzan con 1/3/6/10/15 sellos, con bonificaciones acumuladas máximas de +10% daño, -12,5% intervalo y -10% recarga. La armería y catálogo muestran estadísticas efectivas y dominio. En total, 195 sellos para las 13 armas actuales.
- La academia y el dominio son independientes de los precios y las diez mejoras de cada arma. Los pagos por especies y el multiplicador exclusivo de la rata dorada permanecen iguales. Medallas/sellos no generan dinero ni multiplicadores.
- Migración de esquema 8: conservar compras, monedas, rangos y licencias; únicamente se acredita el Bronce mínimo garantizado por una certificación previa (no se inventan Plata, Oro ni sellos). El guardado y la recuperación de carga siguen siendo transaccionales; un cierre, una derrota o un fallo de guardado no fabrican credenciales. RKMAX maximiza equipo y entrenamiento, no medallas ni sellos.
- QA: `tests/mastery.tscn` (40 comprobaciones), incluida una partida con bajas personales, recogida, camioneta y resultado reales. Los umbrales, costes y porcentajes son balance inicial, pendiente de partidas humanas prolongadas.

### Rama experimental Rust
La rama `rust-rebuild` utiliza una biblioteca nativa Rust sobre Godot 4.4.1.
Consulta [estado, aislamiento y compilación](docs/RUST_MIGRATION.md).
Es una migración por etapas y no sustituye las versiones estables de main.
