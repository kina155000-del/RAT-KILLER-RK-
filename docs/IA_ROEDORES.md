# RK — IA táctica de roedores y revisión visual
## Comportamiento
- Los ratones, comunes, veloces y doradas detectan proximidad, movimiento, visión o el ruido de un ataque real en su propia planta. Memorizan brevemente el último peligro y su dirección; no siguen telepáticamente al exterminador a través del suelo.
- Buscan refugio bajo muebles, aberturas reales del tamaño apropiado o una ruta alternativa por el terreno. Se puntúan distancia al peligro, coste de recorrido, exposición, cobertura y visitas recientes. Se recalcula si el jugador intercepta el trayecto o el roedor queda atascado. Nunca se elimina un roedor al esconderse.
- El pánico aumenta temporalmente su velocidad hasta 23 % (17 % para doradas); vuelve a la velocidad normal cuando olvida el peligro. Las trampas, cebos, daño, recompensas, tamaños físicos y rareza conservan su función.
- Se mantiene el sistema de saltos de Navi, incluyendo sus barridos de colisión y límites por tamaño. El descenso prioriza el lado menos peligroso si hay una amenaza.
- Las mutantes siguen siendo hostiles. Si perciben a un jugador cercano tras una pared, pueden calcular una ruta de aproximación en vez de golpear el obstáculo.
- Dos planificaciones tácticas por frame físico y una de salto como máximo por casa; percepción escalonada, rutas cacheadas y materiales compartidos. Los perfiles lite conservan mallas ligeras.
## Arte
Se regeneraron los 14 GLB (7 especies, normal/lite) desde el generador original. Ojos menos grandes, orejas menores, motas de suciedad, colores apagados, incisivos y garras amarillentos. Dos texturas pequeñas tileables y compartidas (pelaje y cola), con mipmaps y proyección triplanar. El dorado y los emisivos de las especies especiales conservan su identidad. No se modificó el exterminador ni la geometría de la casa.
Los archivos reproducibles están en `tools/art/build_rk_characters.py -- --rats-only` (Blender) y `tools/art/build_rat_surfaces.py` (Python con numpy/Pillow).
## QA
- `tests/rat_escape.tscn`: 20 verificaciones de percepción, ruido, memoria, huidas reales, refugios, intercepción, presupuesto, plantas y materiales.
- `tests/rat_escape_density.tscn`: contrato real en Infestación con 200 roedores, presupuesto y reacciones.
- Pruebas de regresión: saltos, colonia de 20/40, refugios, sótano y trampas. La simulación headless no sustituye mediciones de FPS en Android/TV ni inspección gráfica en dispositivos reales.
