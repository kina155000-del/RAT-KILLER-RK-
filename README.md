# RAT KILLER | RK

Juego original 3D en primera persona de acción y progresión. Comienza como exterminador con una escoba y gana monedas para ampliar y mejorar tu equipo.

**v0.2 en desarrollo — primera revisión de personajes 3D (RK-007).**

## Abrir el juego

1. Descarga o clona el repositorio.
2. Abre `project.godot` en Godot 4 (edición estándar, no requiere .NET). Probado con Godot 4.8, renderizador Compatibility.
3. Pulsa **F6** para la escena principal o **F5** para ejecutar el proyecto.
4. Desde el lobby elige Jugar, dificultad y modo.

El proyecto no requiere paquetes externos, modelos descargados, conexión a Internet ni servicios de terceros.

## Qué incluye

- Lobby 3D en tiempo real con avatar, traje, arma equipada y fachada de La casa.
- Casa de una planta con cocina, sala, dormitorio, cuarto de servicio y jardín; puertas abiertas, interiores transitables, muebles y colisiones.
- Movimiento, cámara en primera persona, puntería, golpes de escoba, disparos, recarga y salud.
- IA provisional de seis especies: huida, deriva, esquiva de obstáculos y agresión de los mutantes. Modelos 3D originales GLB con patas, cabeza y dos segmentos de cola articulados, variantes ligeras para calidad baja.
- Cinco dificultades y tres modos.
- Monedas, tienda de armas y trajes, niveles de arma, armería, estadísticas y guardado local automático.
- Teclado/ratón, mando y controles táctiles. Pantalla horizontal y escalado de resolución; perfil bajo simplifica geometría y desactiva sombras.

## Reglas económicas acordadas

| Especie | Monedas |
| --- | ---: |
| Común | 1 |
| Veloz | 5 |
| Mutante | 30 |
| Radiactiva | 50 |
| Tanque | 75 |
| Dorada | 500 |

**Únicamente las ratas doradas activan multiplicadores de monedas.** En v0.1, una dorada otorga 500 monedas base y activa ×2 durante 30 s sobre las siguientes bajas no doradas. Una dorada posterior reinicia la duración; no se apilan. Su probabilidad inicial es 0,2% por aparición, ajustable. No hay multiplicadores por dificultad, traje, arma o modo.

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
| Pausa | Esc | Start | Pausa |

## Estructura modular

- `scripts/rules.gd`: especies, dificultad, economía y armas.
- `scripts/profile.gd`: perfil persistente, compras y mejoras.
- `scripts/house.gd`: geometría y colisiones del mapa.
- `scripts/visuals.gd`: instanciación de los modelos GLB y color del traje equipado; armas de prototipo procedurales.
- `assets/characters/`: modelos GLB originales de RK (1 exterminador, 6 especies, 6 variantes ligeras).
- `tools/art/build_rk_characters.py`: fuente reproducible en Blender 4.3.2, solo necesaria para regenerar el arte, no para ejecutar ni exportar el juego.
- `scripts/rat.gd`: IA y animación de ratas.
- `scripts/player.gd`: movimiento, puntería y combate.
- `scripts/main.gd`: lobby, pantallas, reglas de misión y coordinación.
- `tests/smoke.tscn`: prueba integrada.

## Validación

Ejecutar una importación inicial y la prueba integrada con un perfil de prueba aislado en Linux/macOS:

```sh
godot --headless --editor --path . --import --quit
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . res://tests/smoke.tscn
```

No ejecutar la escena de pruebas sobre un perfil real: crea compras y monedas de prueba.

## Plataformas y límites actuales

La arquitectura usa Godot 4 Compatibility para facilitar Windows, Linux, Android y dispositivos Android TV/Google TV/Fire TV. Los controles están implementados en el código, pero todavía no se han probado los controles ni los instaladores/APK en dispositivos físicos.

El prototipo ya incluye modelos 3D originales creados en Blender para el exterminador y las seis ratas, con mallas ligeras y articulaciones por pivotes; todavía falta aprobación artística final, rig esquelético avanzado y validación visual en dispositivos. Aún faltan explosivos, francotiradores, efectos de audio, navegación IA avanzada, destructibilidad, más mapas, calidad gráfica final y pruebas multiplataforma en hardware real. No se ha medido el rendimiento gráfico en hardware real; las pruebas realizadas son headless.

## Compilación automática

GitHub Actions prueba y compila cada actualización de main para Windows, Linux, Android, Android TV/Google TV y Fire TV. Consulta [Compilaciones y firma Android](docs/COMPILACIONES.md). Los resultados con todas las verificaciones superadas se publican en Releases.

### Vista previa RK-007

[Modelos originales renderizados en Blender](docs/RK007_modelos.jpg). La vista previa presenta los recursos, no una captura dentro del juego. Las colisiones, recompensas y estadísticas de las especies siguen siendo las anteriores.
