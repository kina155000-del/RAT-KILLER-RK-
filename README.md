# RAT KILLER | RK

Juego original 3D en primera persona de acción y progresión. Comienza como exterminador con una escoba y gana monedas para ampliar y mejorar tu equipo.

**v0.2 en desarrollo — personajes 3D (RK-007), ambientación y luces de La casa (RK-015 parcial).**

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

## Controles

| Acción | PC | Mando | Táctil |
| --- | --- | --- | --- |
| Mover | WASD / flechas | Stick izquierdo | Arrastre lado izquierdo |
| Mirar | Ratón | Stick derecho | Arrastre lado derecho |
| Atacar | Clic izquierdo / F | RT / RB | Atacar |
| Recargar | R | X | Recargar |
| Correr | Shift | LT | — |
| Colocar o retirar trampa | G | LB | Trampa |
| Cambiar trampa | Q | Back/Select | Cambiar |
| Pausa | Esc | Start/B | Pausa |
| Interactuar con puerta o interruptor cercano | E | Y | Botón contextual |

La casa tiene seis puertas funcionales y un vestíbulo separado por una pared transversal: la entrada empieza cerrada y el resto abiertas. Mira una puerta a corta distancia y usa el control contextual para abrirla/cerrarla.

## Estructura modular

- `scripts/rules.gd`: especies, dificultad, economía y armas.
- `scripts/profile.gd`: perfil persistente, compras y mejoras.
- `scripts/house.gd`: geometría y colisiones del mapa, circuitos de luz, interruptores, vestíbulo con pared central y neblina de distancia.
- `scripts/door.gd`: seis puertas con bisagras, colisión y detención temporal si hay un personaje en el recorrido.
- `scripts/house_decor.gd`: mobiliario y exterior originales, geometría estática agrupada por área/material (MultiMesh), sin colisiones adicionales.
- `scripts/visuals.gd`: instanciación de los modelos GLB y color del traje equipado; armas de prototipo procedurales.
- `assets/characters/`: modelos GLB originales de RK (1 exterminador, 7 especies, 7 variantes ligeras).
- `tools/art/build_rk_characters.py`: fuente reproducible en Blender 4.3.2, solo necesaria para regenerar el arte, no para ejecutar ni exportar el juego.
- `scripts/rat.gd`: IA y animación de ratas.
- `scripts/player.gd`: movimiento, puntería y combate.
- `scripts/main.gd`: lobby, pantallas, reglas de misión y coordinación.
- `tests/smoke.tscn`: prueba integrada.

## Validación

Ejecutar una importación inicial y las pruebas integradas con un perfil de prueba aislado en Linux/macOS. Confirmar primero que el ejecutable corresponde a Godot 4.4.1:

```sh
godot --version # debe indicar 4.4.1.stable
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
