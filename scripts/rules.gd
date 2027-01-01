class_name RKRules
extends RefCounted

const DIFFICULTIES = [
	{"name":"Fácil", "population":20, "mutants":0.00, "speed":1.0},
	{"name":"Medio", "population":40, "mutants":0.05, "speed":1.08},
	{"name":"Difícil", "population":70, "mutants":0.15, "speed":1.16},
	{"name":"Extremo", "population":120, "mutants":0.30, "speed":1.25},
	{"name":"Infestación", "population":200, "mutants":0.50, "speed":1.35}
]
const MODES = ["Contrarreloj", "Contrato", "Exterminio total"]
## Uniformly smaller world-space bodies; gameplay health, speed and rewards stay unchanged.
const RODENT_SCALE_RATIO = 0.70
# All adult variants share the same body scale; only the mouse is smaller.
const ADULT_RODENT_SIZE = .72*RODENT_SCALE_RATIO
const SPECIES = {
	"mouse":{"name":"Ratón","reward":0.5,"hp":12,"speed":3.3,"size":0.37*RODENT_SCALE_RATIO,"color":Color(0.64,0.59,0.54),"damage":0},
	"common":{"name":"Común","reward":1,"hp":26,"speed":2.8,"size":ADULT_RODENT_SIZE,"color":Color(0.43,0.38,0.31),"damage":0},
	"fast":{"name":"Veloz","reward":2,"hp":20,"speed":4.4,"size":ADULT_RODENT_SIZE,"color":Color(0.19,0.20,0.25),"damage":0},
	"mutant":{"name":"Mutante","reward":5,"hp":110,"speed":2.5,"size":ADULT_RODENT_SIZE,"color":Color(0.46,0.23,0.37),"damage":9},
	"radio":{"name":"Radiactiva","reward":10,"hp":95,"speed":2.8,"size":ADULT_RODENT_SIZE,"color":Color(0.40,0.75,0.14),"damage":13},
	"tank":{"name":"Tanque","reward":20,"hp":210,"speed":1.7,"size":ADULT_RODENT_SIZE,"color":Color(0.22,0.32,0.36),"damage":18},
	"gold":{"name":"Dorada","reward":500,"hp":30,"speed":4.5,"size":ADULT_RODENT_SIZE,"color":Color(1.0,0.72,0.12),"damage":0}
}
# Only gold can grant a multiplier. The gold kill itself always pays its base 500.
const GOLD_CHANCE = 0.0005
const MOUSE_CHANCE = 0.25
const GOLD_MULTIPLIER = 2
const GOLD_DURATION = 30.0
const WEAPONS = {
	"broom":{"name":"Escoba","description":"Golpe enfocado; solo alcanza otras ratas pegadas al objetivo.","price":0,"rank":0,"damage":35,"range":2.4,"cooldown":0.70,"mag":0,"reload":0.0,"color":Color(0.80,0.48,0.18),"type":"melee","arc_cos":0.82,"max_targets":3,"cluster_radius":0.42},
	"bat":{"name":"Bate RK","description":"Golpe rápido y enfocado de proximidad.","price":60,"rank":0,"damage":45,"range":2.6,"cooldown":0.48,"mag":0,"reload":0.0,"color":Color(0.56,0.32,0.14),"type":"melee","arc_cos":0.84,"max_targets":1},
	"pistol":{"name":"Pistola RK-01","description":"Disparo preciso; munición de reserva ilimitada durante el prototipo.","price":200,"rank":1,"damage":48,"range":28.0,"cooldown":0.32,"mag":12,"reload":1.25,"color":Color(0.29,0.35,0.38),"type":"ranged"},
	"hammer":{"name":"Martillo RK","description":"Golpe pesado; alcanza hasta dos objetivos virtuales cercanos.","price":400,"rank":1,"damage":110,"range":2.2,"cooldown":1.10,"mag":0,"reload":0.0,"color":Color(0.46,0.49,0.52),"type":"melee","arc_cos":0.72,"max_targets":2},
	"shotgun":{"license":1,"name":"Escopeta RK-12","description":"Dispersión de cinco proyectiles virtuales.","price":700,"rank":2,"damage":27,"range":15.0,"cooldown":0.88,"mag":5,"reload":1.75,"color":Color(0.41,0.36,0.29),"type":"spread"},
	"carbine":{"license":2,"name":"Carabina RK","description":"Ataque virtual de energía cinética rápida y continua.","price":3000,"rank":3,"damage":62,"range":30.0,"cooldown":0.22,"mag":18,"reload":1.50,"color":Color(0.24,0.34,0.36),"type":"ranged"},
	"precision":{"license":2,"name":"Precisión RK","description":"Ataque virtual concentrado; alto daño y pausa prolongada entre impactos.","price":1500,"rank":3,"damage":185,"range":40.0,"cooldown":0.95,"mag":5,"reload":2.05,"color":Color(0.43,0.48,0.50),"type":"ranged"},
	"shock_baton":{"name":"Porra eléctrica RK","description":"Golpe cercano de contacto. Inmoviliza brevemente a un roedor que sobreviva.","price":130,"rank":0,"damage":30,"range":2.3,"cooldown":0.60,"mag":0,"reload":0.0,"color":Color(.3,.9,1),"type":"melee","arc_cos":.82,"max_targets":1,"hold":2.2},
	"net_launcher":{"name":"Lanzarred RK","description":"Red energética de captura: daño bajo, inmoviliza un objetivo durante varios segundos.","price":1100,"rank":2,"license":1,"damage":24,"range":12.0,"cooldown":1.0,"mag":6,"reload":1.6,"color":Color(.2,.85,.48),"type":"ranged","hold":5.0},
	"burst_repeater":{"name":"Repetidor RK-3","description":"Tres impactos virtuales concentrados por ráfaga; eficaz contra variantes resistentes.","price":2200,"rank":3,"license":2,"damage":34,"range":26.0,"cooldown":.48,"mag":15,"reload":1.6,"color":Color(.96,.69,.22),"type":"burst","pellets":3},
	"cryo_projector":{"name":"Proyector criogénico RK","description":"Pulso ficticio de frío que inmoviliza a varios roedores visibles.","price":4500,"rank":3,"license":3,"damage":55,"range":11.0,"cooldown":1.10,"mag":5,"reload":2.0,"color":Color(.47,.83,1),"type":"pulse","area_radius":2.6,"max_targets":5,"hold":4.0},
	"nova_launcher":{"name":"Lanzagranadas Nova RK","description":"Granada de energía ficticia con trayectoria visible y efecto en área al impactar; pocos usos antes de recargar.","price":9500,"rank":5,"license":4,"damage":180,"range":19.0,"cooldown":1.65,"mag":3,"reload":2.8,"color":Color(1,.47,.17),"type":"grenade","area_radius":3.4,"max_targets":8},
	"pulse_launcher":{"license":3,"name":"Lanzapulsos RK","description":"Equipo de ciencia ficción: pulso de área, hasta cuatro objetivos visibles por uso.","price":6000,"rank":4,"damage":110,"range":12.0,"cooldown":1.15,"mag":4,"reload":2.10,"color":Color(0.19,0.72,0.79),"type":"pulse","area_radius":2.3,"max_targets":4}
}
const WEAPON_ORDER = ["broom","bat","shock_baton","pistol","hammer","shotgun","net_launcher","precision","burst_repeater","carbine","cryo_projector","pulse_launcher","nova_launcher"]
const MAX_WEAPON_LEVEL = 10
# Price-only progression: the agreed rat payouts and the gold bonus are unchanged.
# Each level costs a share of the weapon itself and grows gently, so maxing a
# weapon is about four times its purchase price.
const UPGRADE_MIN_BASE = 100
const UPGRADE_PRICE_FACTOR = 0.15
const UPGRADE_LEVEL_GROWTH = 1.25

# Provisional balance. Each type is unlocked once. How many traps can be carried
# (and therefore placed) is shared by all types and bought one at a time.
# Kills made by traps pay the same base reward: traps never multiply coins.
const TRAPS = {
	"snap":{"name":"Cepo de resorte","description":"Elimina un ratón o una rata común, veloz o dorada. A las grandes las hiere y frena.","price":0,"radius":0.34,"lure":3.2,"damage":60,"hold":1.2,"uses":1,"cooldown":0.0},
	"glue":{"name":"Bandeja de pegamento","description":"Inmoviliza hasta 3 ratas durante 8 s para rematarlas. La tanque se libera antes.","price":90,"radius":0.44,"lure":3.8,"damage":0,"hold":8.0,"uses":3,"cooldown":0.0},
	"cage":{"name":"Jaula de captura","description":"Captura y retira una rata de cualquier especie, salvo la tanque.","price":260,"radius":0.40,"lure":4.5,"damage":0,"hold":0.0,"uses":1,"cooldown":0.0},
	"shock":{"name":"Placa eléctrica","description":"6 descargas a todas las ratas cercanas, con 2,5 s de recarga.","price":520,"radius":0.85,"lure":4.0,"damage":70,"hold":0.6,"uses":6,"cooldown":2.5},
	"arcade_bomb":{"name":"Bomba de pulso RK","description":"Dispositivo ficticio de pulso arcade. Estallido luminoso de eliminación en grupo.","price":880,"radius":1.3,"lure":0.0,"damage":160,"hold":0.0,"uses":1,"cooldown":0.0},
	"toxic_bait":{"name":"Cebo arcano RK","description":"Cebo virtual que atrae a las ratas y aplica un estado de desgaste temporal.","price":390,"radius":0.45,"lure":3.5,"damage":40,"hold":0.0,"uses":1,"cooldown":0.0},
	"toxic_cloud":{"name":"Nube espectral RK","description":"Nube de fantasía con un estado temporal de desgaste en su área de juego.","price":740,"radius":1.4,"lure":0.0,"damage":65,"hold":0.0,"uses":1,"cooldown":0.0}
}
const TRAP_ORDER = ["snap", "glue", "cage", "shock", "arcade_bomb", "toxic_bait", "toxic_cloud"]
const MAX_ACTIVE_TRAPS = 3
# One upgrade table for every permanent improvement; level 1 is free.
# Independent helper instances use the same tier costs and virtual roles.
const HELPER_ROLES=["collector","assistant","combat_assistant"]
const HELPER_SLOT_COUNT=3
const HELPER_SLOT_PRICE_PERCENT=[100,160,240]

static func helper_price(role:String,slot:int,tier:int)->int:
	if role not in HELPER_ROLES or slot<0 or slot>=HELPER_SLOT_COUNT or tier<0 or tier>=3:return 0
	var base:int=EQUIPMENT_UPGRADES[role].costs[tier]
	return ceili(float(base*HELPER_SLOT_PRICE_PERCENT[slot])/100.0)

const EQUIPMENT_UPGRADES = {
	"bounty":{"name":"Tarifa por rata","values":[0.0,0.5,1.0,1.5,2.0,3.0],"costs":[100,250,500,900,1600]},
	"contract":{"name":"Prima de contrato","values":[0,10,25,50,90,150],"costs":[80,200,450,900,1700]},
	"trap_slots":{"name":"Trampas en la mochila","values":[3,4,5,6,7,8,9,10],"costs":[5,10,10,10,15,20,25]},
	"trap_power":{"name":"Calidad de trampas","values":[0,1,2,3],"costs":[120,300,700]},
	"bag":{"name":"Capacidad por bolsa","values":[12,16,20,26,32,40,48],"costs":[40,90,190,400,850,1700]},
	"carry":{"name":"Arnés de múltiples bolsas","values":[1,2,3,4,5],"costs":[75,180,450,950]},
	"collector":{"name":"Robot recolector de roedores","values":[0,1,2,3],"costs":[850,1850,4100]},
	"assistant":{"name":"Asistente de logística","values":[0,1,2,3],"costs":[350,1100,3200]},
	"truck":{"name":"Capacidad de camioneta","values":[8,12,18,26,38,55],"costs":[150,420,1050,2500,5400],"licenses":[0,1,2,3,4]},
	"combat_assistant":{"name":"Robot exterminador","values":[0,1,2,3],"costs":[450,1600,5400],"licenses":[1,2,3]},
	"handling":{"name":"Soporte ergonómico de carga","values":[0.07,0.055,0.04,0.025,0.01],"costs":[100,250,550,1200]},
	"reach":{"name":"Pinza telescópica de recogida","values":[2.5,2.75,3.0,3.25,3.5],"costs":[85,210,480,1000]},
	"throw":{"name":"Fuerza de lanzamiento","values":[6.8,7.6,8.5,9.4,10.2],"costs":[60,140,320,750]},
	"mobility":{"name":"Movilidad del exterminador","values":[1.0,1.035,1.07,1.11,1.15],"costs":[80,180,400,900]},
	# Academy training: medals are credentials, not spendable money.
	"armor_padding":{"name":"Refuerzo de protección","values":[0,8,16,26,40],"costs":[180,420,950,2200],"licenses":[0,1,2,3],"stars":[1,5,12,24],"academy":true},
	"bite_resistance":{"name":"Protección contra mordidas","values":[0.0,.08,.15,.23,.32],"costs":[280,650,1500,3500],"licenses":[0,1,3,4],"stars":[3,9,18,33],"academy":true},
	"reload_training":{"name":"Recarga táctica","values":[1.0,.94,.87,.80,.72],"costs":[220,520,1250,2900],"licenses":[0,1,2,3],"stars":[1,5,12,24],"academy":true},
	"melee_training":{"name":"Técnica de combate cercano","values":[1.0,.95,.90,.84,.78],"costs":[200,480,1100,2700],"licenses":[0,1,2,4],"stars":[2,6,14,30],"academy":true},
	"crouch_training":{"name":"Desplazamiento sigiloso","values":[1.0,1.08,1.16,1.25,1.32],"costs":[150,360,850,1900],"licenses":[0,1,2,3],"stars":[1,5,12,24],"academy":true},
	"lure_training":{"name":"Atracción de trampas","values":[1.0,1.08,1.16,1.24,1.35],"costs":[200,480,1100,2500],"licenses":[0,1,2,4],"stars":[2,6,14,30],"academy":true}
}

# Transport staff tiers; one assistant is replaced by the next evolution.
const ASSISTANTS=[
	{"name":"Sin asistente","speed":0.0,"bags":0,"delay":0.0},
	{"name":"Ayudante humano","speed":2.65,"bags":1,"delay":0.68},
	{"name":"Operario experto","speed":3.85,"bags":2,"delay":0.38},
	{"name":"Robot logístico RK","speed":7.2,"bags":5,"delay":0.06,"reach":2.2}
]

# Independent collector only packages already defeated rodents. It leaves bags
# for the player or the logistics worker; it never grants rewards by itself.
const COLLECTORS=[
	{"name":"Sin recolector","speed":0.0,"reach":0.0,"delay":0.0},
	{"name":"Recolector RK-C1","speed":2.95,"reach":1.0,"delay":.55},
	{"name":"Recolector RK-C2","speed":4.25,"reach":1.25,"delay":.32},
	{"name":"Recolector RK-C3","speed":5.65,"reach":1.5,"delay":.15}
]

# A separate career licence is earned by delivering work, not merely farming kills.
# Each counted contract must return at least half of its initial population.
const CAREER_REQUIRED=[2,3,3,4,0]
const COMBAT_ASSISTANTS=[
	{"name":"Sin ayudante de combate","speed":0.0,"damage":0,"range":0.0,"interval":0.0,"source":"broom"},
	{"name":"Robot de combate RK-T1","speed":2.8,"damage":30,"range":2.2,"interval":1.30,"source":"broom"},
	{"name":"Robot de combate RK-T2","speed":3.9,"damage":55,"range":7.0,"interval":.84,"source":"pistol"},
	{"name":"Robot de combate RK-T3","speed":5.4,"damage":90,"range":10.0,"interval":.58,"source":"pulse_launcher"}
]

static func career_empty()->Array:
	return [[0,0,0],[0,0,0],[0,0,0],[0,0,0],[0,0,0]]

static func career_total(career:Array,difficulty:int)->int:
	if difficulty<0 or difficulty>=career.size():return 0
	var row:Array=career[difficulty]
	return int(row[0])+int(row[1])+int(row[2])

static func career_goal(difficulty:int)->int:
	return ceili(float(DIFFICULTIES[difficulty].population)*.5)

static func unlocked_difficulty(career:Array)->int:
	var highest:=0
	for d in 4:
		if career_total(career,d)<CAREER_REQUIRED[d] or int(career[d][1])+int(career[d][2])==0:break
		highest=d+1
	return highest

static func difficulty_requirement(career:Array,difficulty:int)->String:
	if difficulty<=unlocked_difficulty(career):return ""
	var previous:=unlocked_difficulty(career)
	return "%s: %d/%d misiones certificadas (al menos un contrato o exterminio total). Entrega como mínimo %d roedores por misión." % [DIFFICULTIES[previous].name,mini(career_total(career,previous),CAREER_REQUIRED[previous]),CAREER_REQUIRED[previous],career_goal(previous)]

static func equipment_license(id:String,level:int)->int:
	var row:Dictionary=EQUIPMENT_UPGRADES.get(id,{})
	var licenses:Array=row.get("licenses",[])
	return int(licenses[level-1]) if level>0 and level<=licenses.size() else 0

# Career ranks by total kills. Each one pays once, when the match that reaches it settles.
const RANKS = [
	{"name":"Novato","kills":0,"reward":0},
	{"name":"Ayudante","kills":50,"reward":40},
	{"name":"Exterminador","kills":150,"reward":100},
	{"name":"Cazador experto","kills":400,"reward":250},
	{"name":"Jefe de plagas","kills":1000,"reward":600},
	{"name":"Leyenda RK","kills":2500,"reward":1500}
]

static func rank_index(total_kills: int) -> int:
	var index := 0
	for i in RANKS.size():
		if total_kills >= RANKS[i].kills:
			index = i
	return index

static func rank_bonus(before: int, after: int) -> int:
	var bonus := 0
	for i in range(rank_index(before)+1,rank_index(after)+1):
		bonus += int(RANKS[i].reward)
	return bonus

static func contract_bonus(level_value: int, difficulty: int) -> int:
	return CONTRACT_PAY[difficulty] + level_value * (difficulty + 1)

static func equipment_value(id: String, level: int) -> Variant:
	var values: Array=EQUIPMENT_UPGRADES[id].values
	return values[clampi(level,1,values.size())-1]

static func equipment_description(id: String, level: int) -> String:
	var value: float=equipment_value(id,level)
	match id:
		"bounty":return "+%s monedas por rata" % money(value)
		"contract":return "+%d monedas × dificultad al ganar" % int(value)
		"trap_slots":return "%d trampas" % int(value)
		"trap_power":return "+%d usos en pegamento y placa" % int(value)
		"bag":return "%s unidades por bolsa" % money(value*.5)
		"carry":return "%d bolsas simultáneas" % int(value)
		"truck":return "%d bolsas por viaje" % int(value)
		"combat_assistant":
			var fighter:Dictionary=COMBAT_ASSISTANTS[int(value)]
			if value==0:return fighter.name
			return "%s · %d daño · %.1f m alcance · %.2f s/ataque" % [fighter.name,fighter.damage,fighter.range,fighter.interval]
		"collector":
			var worker:Dictionary=COLLECTORS[int(value)]
			if value==0:return worker.name
			return "%s · %.2f m/s · %.2f s/recogida · llena y lanza bolsas al suelo" % [worker.name,worker.speed,worker.delay]
		"assistant":
			var worker:Dictionary=ASSISTANTS[int(value)]
			if value==0:return worker.name
			return "%s · %d bolsa(s)/viaje · %.2f m/s%s" % [worker.name,worker.bags,worker.speed," · pinza de carga y faro" if worker.has("reach") else ""]
		"handling":return "-%s%% velocidad por bolsa adicional" % money(value*100)
		"reach":return "%.2f m de alcance apuntado" % value
		"throw":return "%d%% fuerza de lanzamiento" % roundi(value/6.8*100.0)
		"mobility":return "%d%% velocidad de movimiento" % roundi(value*100.0)
		"armor_padding":return "+%d puntos de salud máxima" % int(value)
		"bite_resistance":return "%d%% menos daño de mordida" % roundi(value*100)
		"reload_training":return "%d%% menos tiempo de recarga" % roundi((1-value)*100)
		"melee_training":return "%d%% menos espera entre golpes" % roundi((1-value)*100)
		"crouch_training":return "+%d%% velocidad agachado" % roundi((value-1)*100)
		"lure_training":return "+%d%% radio de atracción (no daño ni alcance de captura)" % roundi((value-1)*100)
	return ""
const SUITS = {
	"basic":{"name":"Traje básico","price":0,"rank":0,"health":100,"color":Color(0.92,0.65,0.13)},
	"reinforced":{"name":"Traje reforzado","price":600,"rank":2,"health":145,"color":Color(0.34,0.54,0.52)},
	"elite":{"name":"Traje élite","price":3500,"rank":3,"health":190,"color":Color(0.19,0.23,0.29)}
}
const SUIT_ORDER = ["basic","reinforced","elite"]

static func weapon_stats(id: String, level: int) -> Dictionary:
	var w: Dictionary = WEAPONS[id].duplicate()
	var n := clampi(level, 1, MAX_WEAPON_LEVEL) - 1
	w.damage = roundi(w.damage * (1.0 + n * 0.12))
	w.cooldown *= pow(0.965, n)
	if w.mag > 0:
		w.mag += floori(n / 3.0)
	return w

static func upgrade_price(id: String, level: int) -> int:
	var base := maxf(float(WEAPONS[id].price), UPGRADE_MIN_BASE) * UPGRADE_PRICE_FACTOR
	return roundi(base * pow(UPGRADE_LEVEL_GROWTH, clampi(level,1,MAX_WEAPON_LEVEL)-1))

# Guaranteed pay for winning, by difficulty, before rats and upgrades.
const CONTRACT_PAY = [15, 35, 80, 180, 400]

# Rank still missing for an item, or empty when it can be bought.
static func locked_by(item: Dictionary, total_kills: int, license:int=-1) -> String:
	var needed := int(item.get("rank",0))
	if rank_index(total_kills) >= needed:
		var required:int=item.get("license",0)
		if license>=0 and license<required:return "Requiere licencia "+DIFFICULTIES[required].name
		return ""
	return "Rango %s: faltan %d bajas" % [RANKS[needed].name, RANKS[needed].kills - total_kills]

static func next_rank_text(total_kills: int) -> String:
	var index := rank_index(total_kills)
	if index >= RANKS.size()-1:
		return "Rango máximo"
	var next: Dictionary = RANKS[index+1]
	return "%s en %d bajas (+%d monedas)" % [next.name, next.kills - total_kills, next.reward]

static func roll_species(difficulty: int, rng: RandomNumberGenerator) -> String:
	if rng.randf() < GOLD_CHANCE:
		return "gold"
	if rng.randf() < DIFFICULTIES[difficulty].mutants:
		var n := rng.randf()
		if difficulty >= 3 and n < 0.24:
			return "tank"
		if difficulty >= 2 and n < 0.48:
			return "radio"
		return "mutant"
	if rng.randf() < 0.12 + difficulty * 0.035:
		return "fast"
	return "mouse" if rng.randf() < MOUSE_CHANCE else "common"

static func target(difficulty: int, mode: int) -> int:
	var count: int = DIFFICULTIES[difficulty].population
	return roundi(count * 0.75) if mode == 1 else count

static func reward_for(id: String, multiplier_active: bool) -> float:
	var base: float = SPECIES[id].reward
	return base * GOLD_MULTIPLIER if multiplier_active and id != "gold" else base

# Price of the next trap when already carrying "slots"; 0 once at the limit.
static func money(amount: float) -> String:
	return ("%.1f" % amount).trim_suffix(".0").replace(".",",")
