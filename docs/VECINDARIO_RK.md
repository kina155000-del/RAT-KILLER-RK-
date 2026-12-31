# Vecindario de La casa — RK

La ambientación urbana independiente se construye mediante `scripts/neighborhood.gd`. La integración en `house_decor.gd` conserva la abertura del sótano y no modifica las habitaciones, sus muebles ni las colisiones del mapa.

- Avenida de dos carriles conectada a calles laterales y una calle trasera, señalización horizontal interrumpida en cruces, pasos peatonales, zonas de aparcamiento y bordillos.
- 22 viviendas cerradas de una o dos plantas, tejados con frontones cerrados, ventanas, porches, accesos, garajes, jardines y vallas.
- Farolas con cabezas emisivas; dos focos de luz reales en calidad baja, cuatro en calidad media/alta. Los focos no proyectan sombras ni iluminan la capa del sótano.
- Coches estacionados, marquesina de autobús, bancos, papeleras, buzones, plantas, arbolado, postes y cables, alcantarillas, señales y cajas de servicios. Sin NPC, interiores ni colisiones nuevas.
- La ruta de la camioneta de extracción permanece libre; el vecindario es escenario exterior y no amplía el área jugable.
- Superficies de pavimento con grano repetido, 14 pasos peatonales en las intersecciones; geometría instanciada por manzana, forma y material, con detalle reducido en calidad baja.

QA: `tests/neighborhood.tscn` comprueba trazado, parcelas, obstáculos visuales, luces, agrupación de mallas e integración con la casa de la versión actual. También se ejecuta en GitHub Actions. Queda por medir rendimiento en dispositivos físicos.
