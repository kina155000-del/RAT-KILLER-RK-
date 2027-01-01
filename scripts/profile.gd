extends Node

const SAVE_PATH = "user://rk_profile_v1.json"
const SCHEMA_VERSION = 11
const MAX_COUNTER = 9007199254740991 # Exact JSON integer range.
var coins: float = 0.0
var total_kills: int = 0
var matches: int = 0
var wins: int = 0
var career:Array=RKRules.career_empty()
# Owner-requested mission access override; not a certification or shop licence.
var all_missions_unlocked:=false
var mastery:Array=RKMastery.empty() # best certified deliveries per difficulty/mode
var weapon_seals:Dictionary={} # 15 distinct field endorsements per owned weapon
var equipment: Dictionary = {}
# Slot zero retains legacy equipment[role]. Only extra slot tiers are stored here.
var helper_slots:Dictionary={}
var weapons: Dictionary = {"broom":1}
var suits: Array = ["basic"]
var equipped_weapon: String = "broom"
var equipped_suit: String = "basic"
var traps: Array = ["snap"]
var equipped_trap: String = "snap"
var sensitivity: float = 1.0
var quality: int = 1
var controls:Dictionary={}
var performance_mode:=true
var fps_limit:=60
var render_percent:=0 # 0 follows the chosen quality preset.
var performance_overlay:=false
var vsync_enabled:=true
var violence: int = 2
var touch: bool = false
var last_settled_session: int = 0
var active_session: int = 0
var cargo_session: int = 0
var cargo_reward: float = 0.0
var cargo_delivered: int = 0
var profile_warning := ""
var save_error := ""
var write_blocked := false

func _ready() -> void:
	load_profile()

func _defaults() -> Dictionary:
	return {"schema_version":SCHEMA_VERSION,"coins":0.0,"total_kills":0,"matches":0,"wins":0,"career":RKRules.career_empty(),"all_missions_unlocked":false,"mastery":RKMastery.empty(),"weapon_seals":{},
		"weapons":{"broom":1},"suits":["basic"],"equipped_weapon":"broom","equipped_suit":"basic",
		"traps":["snap"],"equipped_trap":"snap","equipment":{},"helper_slots":{},
		"controls":{},"performance_mode":true,"fps_limit":60,"render_percent":0,"performance_overlay":false,"vsync_enabled":true,"violence":2,"sensitivity":1.0,"quality":0 if OS.has_feature("mobile") else 1,
		"touch":DisplayServer.is_touchscreen_available() and not OS.has_feature("android_tv"),"last_settled_session":0,"cargo_session":0,"cargo_reward":0.0,"cargo_delivered":0}

func _whole(value: Variant, fallback: int, lower: int = 0, upper: int = MAX_COUNTER) -> int:
	if not (value is float or value is int) or not is_finite(float(value)):
		return fallback
	return int(clampf(float(value),float(lower),float(upper)))

# Monetary units are exact halves (binary floating point represents 0.5 exactly).
func _half(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return floorf(clampf(value,0.0,float(MAX_COUNTER))*2.0)*0.5

func _snapshot() -> Dictionary:
	return {"schema_version":SCHEMA_VERSION,"coins":coins,"total_kills":total_kills,"matches":matches,"wins":wins,"career":career.duplicate(true),"all_missions_unlocked":all_missions_unlocked,"mastery":mastery.duplicate(true),"weapon_seals":weapon_seals.duplicate(true),
		"weapons":weapons.duplicate(true),"suits":suits.duplicate(true),"equipped_weapon":equipped_weapon,"equipped_suit":equipped_suit,
		"traps":traps.duplicate(),"equipped_trap":equipped_trap,"equipment":equipment.duplicate(),"helper_slots":helper_slots.duplicate(true),
		"controls":controls.duplicate(true),"performance_mode":performance_mode,"fps_limit":fps_limit,"render_percent":render_percent,"performance_overlay":performance_overlay,"vsync_enabled":vsync_enabled,"violence":violence,"sensitivity":sensitivity,"quality":quality,"touch":touch,"last_settled_session":last_settled_session,"cargo_session":cargo_session,"cargo_reward":cargo_reward,"cargo_delivered":cargo_delivered}

func _apply(data: Dictionary) -> void:
	coins=data.coins
	total_kills=data.total_kills
	matches=data.matches
	wins=data.wins
	career=data.get("career",RKRules.career_empty()).duplicate(true)
	all_missions_unlocked=data.get("all_missions_unlocked",false)
	mastery=data.get("mastery",RKMastery.empty()).duplicate(true)
	weapon_seals=data.get("weapon_seals",{}).duplicate(true)
	weapons=data.weapons.duplicate(true)
	suits=data.suits.duplicate(true)
	equipped_weapon=data.equipped_weapon
	equipped_suit=data.equipped_suit
	traps=data.traps.duplicate()
	equipment=data.get("equipment",{}).duplicate()
	helper_slots=data.get("helper_slots",{}).duplicate(true)
	equipped_trap=data.equipped_trap
	sensitivity=data.sensitivity
	quality=data.quality
	controls=data.get("controls",{}).duplicate(true)
	performance_mode=data.get("performance_mode",true)
	fps_limit=data.get("fps_limit",60)
	render_percent=data.get("render_percent",0)
	performance_overlay=data.get("performance_overlay",false)
	vsync_enabled=data.get("vsync_enabled",true)
	violence=data.get("violence",2)
	touch=data.touch
	last_settled_session=data.last_settled_session
	cargo_session=data.cargo_session
	cargo_reward=data.cargo_reward
	cargo_delivered=data.cargo_delivered

# Reject unreadable/future profiles without overwriting their bytes. V1 was the
# original unversioned format; normalize fields independently and retain valid data.
func _read_candidate(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status":"missing"}
	var reader:=JSON.new()
	if reader.parse(FileAccess.get_file_as_string(path))!=OK:
		return {"status":"invalid"}
	var parsed: Variant=reader.data
	if not parsed is Dictionary:
		return {"status":"invalid"}
	var raw: Dictionary=parsed
	var raw_version: Variant=raw.get("schema_version",1)
	if not (raw_version is float or raw_version is int) or not is_finite(float(raw_version)):
		return {"status":"invalid"}
	if float(raw_version)>SCHEMA_VERSION:
		return {"status":"future"}
	if floorf(float(raw_version))!=float(raw_version):
		return {"status":"invalid"}
	var version := _whole(raw_version,-1,-1,MAX_COUNTER)
	if version>SCHEMA_VERSION:
		return {"status":"future"}
	if version<1 or not raw.has("coins") or not raw.has("weapons") or not raw.has("suits"):
		return {"status":"invalid"}
	if not (raw.coins is int or raw.coins is float) or not is_finite(float(raw.coins)) or not raw.weapons is Dictionary or not raw.suits is Array:
		return {"status":"invalid"}
	var data:=_defaults()
	data.coins=_half(float(raw.coins))
	for name in ["total_kills","matches","wins"]:
		data[name]=_whole(raw.get(name,0),0)
	data.wins=mini(data.wins,data.matches)
	# Prior saves never stored wins by difficulty; retain every purchase and
	# rank, but require genuine new certifications rather than guessing them.
	var saved_career:Variant=raw.get("career",[])
	if saved_career is Array:
		for d in mini(5,saved_career.size()):
			if not saved_career[d] is Array:continue
			for m in mini(3,saved_career[d].size()):
				data.career[d][m]=_whole(saved_career[d][m],0,0,1000000)
	var mission_override:Variant=raw.get("all_missions_unlocked",false)
	if version>=10 and mission_override is bool:
		data.all_missions_unlocked=mission_override
	var saved_mastery:Variant=raw.get("mastery",[])
	if version>=9 and saved_mastery is Array:
		for d in mini(5,saved_mastery.size()):
			if not saved_mastery[d] is Array:continue
			for m in mini(3,saved_mastery[d].size()):
				data.mastery[d][m]=_whole(saved_mastery[d][m],0,0,MAX_COUNTER)
	elif version<9:
		for d in 5:
			for m in 3:
				if data.career[d][m]>0:data.mastery[d][m]=RKRules.career_goal(d)
	var loaded: Variant=raw.get("weapons",{})
	if loaded is Dictionary:
		for id in RKRules.WEAPON_ORDER:
			if loaded.has(id) and (loaded[id] is int or loaded[id] is float) and is_finite(float(loaded[id])):
				data.weapons[id]=_whole(loaded[id],1,1,RKRules.MAX_WEAPON_LEVEL)
	var saved_seals:Variant=raw.get("weapon_seals",{})
	if version>=9 and saved_seals is Dictionary:
		for id in data.weapons:
			if saved_seals.has(id):
				var saved_mask:Variant=saved_seals[id]
				if (saved_mask is int or saved_mask is float) and is_finite(float(saved_mask)) and floorf(float(saved_mask))==float(saved_mask) and float(saved_mask)>0 and float(saved_mask)<=RKMastery.MAX_FIELD_MASK:
					data.weapon_seals[id]=int(saved_mask)
	var saved_equipment: Variant=raw.get("equipment",{})
	if saved_equipment is Dictionary:
		for id in RKRules.EQUIPMENT_UPGRADES:
			if saved_equipment.has(id):
				data.equipment[id]=_whole(saved_equipment[id],1,1,RKRules.EQUIPMENT_UPGRADES[id].values.size())
	# Schema 10 and earlier only owned the legacy slot zero. Never fabricate extra helpers.
	var saved_helpers:Variant=raw.get("helper_slots",{})
	if version>=11 and saved_helpers is Dictionary:
		for role in RKRules.HELPER_ROLES:
			if int(data.equipment.get(role,1))<=1:continue
			var raw_slots:Variant=saved_helpers.get(role,[])
			if not raw_slots is Array:continue
			var extra:Array[int]=[0,0]
			for i in mini(2,raw_slots.size()):
				if i>0 and extra[i-1]==0:break
				extra[i]=_whole(raw_slots[i],0,0,3)
			if extra[0]>0:data.helper_slots[role]=extra
	var loaded_suits: Variant=raw.get("suits",[])
	if loaded_suits is Array:
		for id in RKRules.SUIT_ORDER:
			if id in loaded_suits and id not in data.suits:
				data.suits.append(id)
	var loaded_traps: Variant=raw.get("traps",[])
	if loaded_traps is Array:
		data.traps=RKRules.TRAP_ORDER.filter(func(id): return id=="snap" or id in loaded_traps)
	var trap: Variant=raw.get("equipped_trap","snap")
	data.equipped_trap=trap if trap is String and trap in data.traps else "snap"
	var weapon: Variant=raw.get("equipped_weapon","broom")
	var suit: Variant=raw.get("equipped_suit","basic")
	data.equipped_weapon=weapon if weapon is String and data.weapons.has(weapon) else "broom"
	data.equipped_suit=suit if suit is String and suit in data.suits else "basic"
	var sens: Variant=raw.get("sensitivity",1.0)
	if (sens is int or sens is float) and is_finite(float(sens)):
		data.sensitivity=clampf(float(sens),0.3,2.5)
	data.quality=_whole(raw.get("quality",data.quality),data.quality,0,2)
	data.controls=RKInputBindings.sanitize(raw.get("controls",{}))
	data.performance_mode=raw.get("performance_mode",true) if raw.get("performance_mode",true) is bool else true
	var cap:=_whole(raw.get("fps_limit",60),60,0,240)
	data.fps_limit=cap if cap in [0,30,60,90,120,144] else 60
	var render:=_whole(raw.get("render_percent",0),0,0,100)
	data.render_percent=render if render in [0,50,60,70,80,90,100] else 0
	data.performance_overlay=raw.get("performance_overlay",false) if raw.get("performance_overlay",false) is bool else false
	data.vsync_enabled=raw.get("vsync_enabled",true) if raw.get("vsync_enabled",true) is bool else true
	data.violence=_whole(raw.get("violence",2),2,0,2)
	var tactile: Variant=raw.get("touch",data.touch)
	data.touch=tactile if tactile is bool else data.touch
	data.last_settled_session=_whole(raw.get("last_settled_session",0),0)
	if version>=5:
		var cs:=_whole(raw.get("cargo_session",0),0)
		if cs==data.last_settled_session+1:
			data.cargo_session=cs
			data.cargo_reward=_half(float(raw.get("cargo_reward",0.0))) if raw.get("cargo_reward",0.0) is float or raw.get("cargo_reward",0.0) is int else 0.0
			data.cargo_delivered=_whole(raw.get("cargo_delivered",0),0)
	return {"status":"valid","data":data}

func load_profile() -> bool:
	var primary:=_read_candidate(SAVE_PATH)
	var temporary:=_read_candidate(SAVE_PATH+".tmp")
	var backup:=_read_candidate(SAVE_PATH+".bak")
	profile_warning=""
	save_error=""
	write_blocked=false
	active_session=0
	if primary.status=="future" or temporary.status=="future" or backup.status=="future":
		write_blocked=true
		profile_warning="Perfil de una versión más reciente. No se sobrescribirá."
		push_warning(profile_warning)
		return false
	var selected:=primary
	if selected.status!="valid":
		# The temp is a fully written transaction if primary was rotated away.
		selected=temporary if temporary.status=="valid" else backup
		if selected.status=="valid":
			profile_warning="Perfil recuperado de una copia local."
		elif primary.status!="missing" or temporary.status!="missing" or backup.status!="missing":
			write_blocked=true
			profile_warning="Perfil dañado. Archivos conservados; guardado desactivado."
			push_warning(profile_warning)
			return false
	if selected.status=="valid":
		_apply(selected.data)
	else:
		_apply(_defaults())
	# A commit-protected cargo journal survives an app kill. Recovery never pays
	# uncollected rodents, and clears the journal in the same settlement write.
	if cargo_session>last_settled_session:
		active_session=cargo_session
		if not settle(cargo_reward,cargo_delivered,false,active_session):
			write_blocked=true
			profile_warning="Carga recuperada pendiente: vuelve a abrir tras liberar almacenamiento."
			return false
	if not profile_warning.is_empty():
		push_warning(profile_warning)
	RKInputBindings.install(controls)
	return true

func _fail(message: String) -> bool:
	save_error=message
	push_warning(message)
	return false

func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from),ProjectSettings.globalize_path(to))

func _remove(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# Read back exactly the bytes we attempted to persist, then validate the schema
# and compare every semantic field. Godot 4.4.1 JSON conversion can alter the
# final binary digit of the HSlider's floating point value (e.g. 0.900...013
# -> 0.900...002), which previously rejected any transaction after that change.
# Only that sub-picounit camera sensitivity difference is normalized; currency,
# inventory, controls, career, journal and all other fields remain exact.
func _verify_written_snapshot(path:String,encoded:String,data:Dictionary,write_error:Error) -> Dictionary:
	if write_error!=OK or FileAccess.get_file_as_string(path)!=encoded:
		return {}
	var verified:=_read_candidate(path)
	if verified.status!="valid":
		return {}
	var candidate:Dictionary=verified.data
	var restored_sensitivity:float=candidate.sensitivity
	var expected_sensitivity:float=data.sensitivity
	if not is_finite(expected_sensitivity) or absf(restored_sensitivity-expected_sensitivity)>0.000000000001:
		return {}
	candidate.sensitivity=expected_sensitivity
	if candidate!=data:
		return {}
	return {"sensitivity":restored_sensitivity}

func save_profile() -> bool:
	if write_blocked:
		return _fail(profile_warning)
	var data:=_snapshot()
	var primary:=_read_candidate(SAVE_PATH)
	var backup:=_read_candidate(SAVE_PATH+".bak")
	var pending:=_read_candidate(SAVE_PATH+".tmp")
	if primary.status=="future" or backup.status=="future" or pending.status=="future":
		write_blocked=true
		return _fail("Perfil de una versión más reciente. No se sobrescribirá.")
	# Preserve a recovered temp as the last good copy before reusing its path.
	if primary.status!="valid" and pending.status=="valid":
		if _remove(SAVE_PATH+".bak")!=OK or _rename(SAVE_PATH+".tmp",SAVE_PATH+".bak")!=OK:
			return _fail("No se pudo conservar la copia recuperada.")
	var temporary:=SAVE_PATH+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		return _fail("No se pudo escribir el perfil temporal.")
	var encoded:=JSON.stringify(data,"",true,true)
	file.store_string(encoded)
	file.flush()
	var error:=file.get_error()
	file.close()
	var verified:=_verify_written_snapshot(temporary,encoded,data,error)
	if verified.is_empty():
		_remove(temporary)
		return _fail("No se pudo verificar el perfil temporal.")
	# Keep the previous valid profile until its replacement is safely written.
	if primary.status=="valid":
		if _remove(SAVE_PATH+".bak")!=OK or _rename(SAVE_PATH,SAVE_PATH+".bak")!=OK:
			_remove(temporary)
			return _fail("No se pudo conservar la copia del perfil.")
	elif primary.status=="invalid":
		# Retain corrupt bytes separately; don't replace a usable backup with them.
		var damaged:=SAVE_PATH+".damaged"
		var suffix:=0
		while FileAccess.file_exists(damaged):
			suffix+=1
			damaged=SAVE_PATH+".damaged."+str(suffix)
		if _rename(SAVE_PATH,damaged)!=OK:
			_remove(temporary)
			return _fail("No se pudo conservar el archivo de perfil dañado.")
	if _rename(temporary,SAVE_PATH)!=OK:
		_remove(temporary)
		if not FileAccess.file_exists(SAVE_PATH) and _read_candidate(SAVE_PATH+".bak").status=="valid":
			_rename(SAVE_PATH+".bak",SAVE_PATH)
		return _fail("No se pudo confirmar el guardado. Inténtalo de nuevo.")
	# Keep memory in sync with the confirmed on-disk representation.
	sensitivity=verified.sensitivity
	save_error=""
	profile_warning=""
	return true

func _commit(before: Dictionary) -> bool:
	if save_profile():
		return true
	_apply(before)
	return false

func change_control(id:String,family:String,spec:Dictionary,append:bool=false)->String:
	if RKInputBindings.row_for(id).is_empty() or not RKInputBindings.valid_spec(spec,family):return "Entrada no válida."
	var other:=RKInputBindings.conflict(controls,id,family,spec)
	if not other.is_empty():return "Ya asignado a: "+other+"."
	var before:=_snapshot()
	if not controls.has(id):controls[id]={}
	var list:Array=RKInputBindings.bindings(controls,id,family).duplicate(true) if append else []
	if list.size()>=4:return "Máximo cuatro entradas por dispositivo."
	if not spec in list:list.append(RKInputBindings.normalize(spec))
	controls[id][family]=list
	if not _commit(before):return "No se pudo guardar."
	RKInputBindings.install(controls)
	return ""

func clear_control(id:String,family:String)->bool:
	if RKInputBindings.row_for(id).is_empty() or family not in ["keyboard","gamepad"]:return false
	var before:=_snapshot()
	if not controls.has(id):controls[id]={}
	controls[id][family]=[]
	if not _commit(before):return false
	RKInputBindings.install(controls)
	return true

func reset_controls()->bool:
	var before:=_snapshot()
	controls.clear()
	if not _commit(before):return false
	RKInputBindings.install(controls)
	return true

func unlocked_difficulty()->int:
	return RKRules.unlocked_difficulty(career)

func available_difficulty()->int:
	return RKRules.DIFFICULTIES.size()-1 if all_missions_unlocked else unlocked_difficulty()

func can_play(difficulty:int,mode:int)->bool:
	return difficulty>=0 and difficulty<=available_difficulty() and mode>=0 and mode<RKRules.MODES.size()

func equipment_lock(id:String,level:int)->String:
	var target:=RKRules.equipment_license(id,level)
	if unlocked_difficulty()<target:return "Requiere licencia "+RKRules.DIFFICULTIES[target].name
	var requirements:Array=RKRules.EQUIPMENT_UPGRADES.get(id,{}).get("stars",[])
	if level>0 and level<=requirements.size() and mastery_stars()<int(requirements[level-1]):
		return "Requiere %d estrellas de maestría (%d/%d)" % [requirements[level-1],mastery_stars(),requirements[level-1]]
	return ""

func mastery_stars()->int:
	return RKMastery.stars(mastery)

func field_mask(id:String)->int:
	return int(weapon_seals.get(id,0))

func effective_weapon_stats(id:String,level:int)->Dictionary:
	var stats:=RKMastery.apply_field(RKRules.weapon_stats(id,level),field_mask(id))
	if stats.type=="melee":stats.cooldown*=float(equipment_value("melee_training"))
	elif stats.mag>0:stats.reload*=float(equipment_value("reload_training"))
	return stats

func effective_health(id:String)->int:
	return int(RKRules.SUITS[id].health)+int(equipment_value("armor_padding"))

func equipment_level(id: String) -> int:
	return int(equipment.get(id,1))

func equipment_value(id: String) -> Variant:
	return RKRules.equipment_value(id,equipment_level(id))

func helper_level(role:String,slot:int)->int:
	if role not in RKRules.HELPER_ROLES or slot<0 or slot>=RKRules.HELPER_SLOT_COUNT:return 0
	if slot==0:return clampi(equipment_level(role)-1,0,3)
	var extra:Array=helper_slots.get(role,[0,0])
	return clampi(int(extra[slot-1]),0,3) if extra.size()>=slot else 0

func helper_levels(role:String)->Array[int]:
	var levels:Array[int]=[]
	for slot in RKRules.HELPER_SLOT_COUNT:levels.append(helper_level(role,slot))
	return levels

func helper_upgrade_price(role:String,slot:int)->int:
	return RKRules.helper_price(role,slot,helper_level(role,slot))

func helper_lock(role:String,slot:int)->String:
	if role not in RKRules.HELPER_ROLES or slot<0 or slot>=RKRules.HELPER_SLOT_COUNT:return "Ayudante no válido."
	var tier:=helper_level(role,slot)
	if tier>=3:return ""
	if slot>0 and helper_level(role,slot-1)==0:return "Adquiere primero el ayudante #%d." % slot
	var license:=maxi(slot,RKRules.equipment_license(role,tier+1))
	if unlocked_difficulty()<license:return "Requiere licencia "+RKRules.DIFFICULTIES[license].name
	return equipment_lock(role,tier+1)

func upgrade_helper(role:String,slot:int,expected_tier:int=-1)->bool:
	if role not in RKRules.HELPER_ROLES or slot<0 or slot>=RKRules.HELPER_SLOT_COUNT or active_session!=0:return false
	var tier:=helper_level(role,slot)
	if tier>=3 or (expected_tier!=-1 and expected_tier!=tier) or not helper_lock(role,slot).is_empty():return false
	var cost:=helper_upgrade_price(role,slot)
	if cost<=0 or coins<cost:return false
	if slot==0:return upgrade_equipment(role,tier+1)
	var before:=_snapshot()
	var extra:Array[int]=[helper_level(role,1),helper_level(role,2)]
	extra[slot-1]=tier+1
	helper_slots[role]=extra
	coins-=cost
	return _commit(before)

func upgrade_equipment(id: String, expected_level: int=-1) -> bool:
	if not RKRules.EQUIPMENT_UPGRADES.has(id):return false
	var level:=equipment_level(id)
	var costs: Array=RKRules.EQUIPMENT_UPGRADES[id].costs
	if level>costs.size() or (expected_level!=-1 and level!=expected_level) or not equipment_lock(id,level).is_empty():return false
	var cost: int=costs[level-1]
	if coins<cost:return false
	var before:=_snapshot()
	coins-=cost
	equipment[id]=level+1
	return _commit(before)

func buy_weapon(id: String) -> bool:
	if not RKRules.WEAPONS.has(id) or weapons.has(id):
		return false
	var cost: int = RKRules.WEAPONS[id].price
	if not RKRules.locked_by(RKRules.WEAPONS[id],total_kills,unlocked_difficulty()).is_empty():
		return false
	if coins < cost:
		return false
	var before:=_snapshot()
	coins -= cost
	weapons[id] = 1
	equipped_weapon = id
	return _commit(before)

func upgrade_weapon(id: String, expected_level: int = -1) -> bool:
	if not RKRules.WEAPONS.has(id) or not weapons.has(id) or weapons[id] >= RKRules.MAX_WEAPON_LEVEL:
		return false
	if expected_level!=-1 and weapons[id]!=expected_level:
		return false # A queued duplicate press cannot purchase the next level.
	var cost := RKRules.upgrade_price(id,weapons[id])
	if coins < cost:
		return false
	var before:=_snapshot()
	coins -= cost
	weapons[id] += 1
	return _commit(before)

func buy_suit(id: String) -> bool:
	if not RKRules.SUITS.has(id) or id in suits:
		return false
	var cost: int = RKRules.SUITS[id].price
	if not RKRules.locked_by(RKRules.SUITS[id],total_kills).is_empty():
		return false
	if coins < cost:
		return false
	var before:=_snapshot()
	coins -= cost
	suits=RKRules.SUIT_ORDER.filter(func(s): return s==id or s in suits)
	equipped_suit = id
	return _commit(before)

func equip_weapon(id: String) -> bool:
	if not weapons.has(id) or not RKRules.WEAPONS.has(id):
		return false
	var before:=_snapshot()
	equipped_weapon=id
	return _commit(before)

func equip_suit(id: String) -> bool:
	if id not in suits or not RKRules.SUITS.has(id):
		return false
	var before:=_snapshot()
	equipped_suit=id
	return _commit(before)

func buy_trap(id: String) -> bool:
	if not RKRules.TRAPS.has(id) or id in traps:
		return false
	var cost: int = RKRules.TRAPS[id].price
	if coins < cost:
		return false
	var before:=_snapshot()
	coins -= cost
	traps=RKRules.TRAP_ORDER.filter(func(t): return t==id or t in traps)
	equipped_trap = id
	return _commit(before)

func equip_trap(id: String) -> bool:
	if id not in traps or not RKRules.TRAPS.has(id):
		return false
	var before:=_snapshot()
	equipped_trap=id
	return _commit(before)

func begin_mission() -> int:
	if write_blocked or active_session!=0 or last_settled_session>=MAX_COUNTER:
		return 0
	active_session=last_settled_session+1
	return active_session

func checkpoint_cargo(session_id: int, reward: float, delivered: int) -> bool:
	if session_id!=active_session or session_id<=last_settled_session or reward<cargo_reward or delivered<cargo_delivered:
		return false
	var before:=_snapshot()
	cargo_session=session_id
	cargo_reward=_half(reward)
	cargo_delivered=delivered
	return _commit(before)

func settle(earned: float, kills: int, success: bool, session_id: int, difficulty:int=-1, mode:int=-1, mission_weapon:String="", personal_kills:int=0) -> bool:
	if session_id<=0 or session_id!=active_session or session_id<=last_settled_session:
		return false
	var before:=_snapshot()
	coins=minf(float(MAX_COUNTER),coins+_half(earned))
	var rank_bonus:=RKRules.rank_bonus(total_kills,mini(MAX_COUNTER,total_kills+maxi(0,kills)))
	coins=minf(float(MAX_COUNTER),coins+rank_bonus)
	total_kills=mini(MAX_COUNTER,total_kills+clampi(kills,0,MAX_COUNTER))
	matches=mini(MAX_COUNTER,matches+1)
	wins=mini(matches,wins+int(success))
	# Certify only an authorized, successful mission with real journaled
	# cargo and a meaningful objective. A close/crash does not certify.
	if success and can_play(difficulty,mode) and cargo_session==session_id and cargo_delivered>=RKRules.career_goal(difficulty) and cargo_delivered<=kills:
		var objective:=RKRules.career_goal(difficulty) if mode==0 else RKRules.target(difficulty,mode)
		if kills>=objective:
			career[difficulty][mode]=mini(1000000,int(career[difficulty][mode])+1)
			mastery[difficulty][mode]=maxi(int(mastery[difficulty][mode]),cargo_delivered)
			if weapons.has(mission_weapon) and mission_weapon==equipped_weapon and personal_kills<=kills and personal_kills>=RKMastery.required_personal(difficulty,mode):
				weapon_seals[mission_weapon]=field_mask(mission_weapon)|RKMastery.seal_bit(difficulty,mode)
	last_settled_session=session_id
	cargo_session=0
	cargo_reward=0.0
	cargo_delivered=0
	if not _commit(before):
		return false
	active_session=0
	return true

# Offline, owner-requested secret rewards. Use the same atomic transaction as
# purchases; these do not change career statistics or multiply mission payouts.
func redeem_secret_code(raw_code: String) -> Dictionary:
	var code:=raw_code.strip_edges().to_upper()
	if code not in ["RKMAX","RK10000","RKALL"]:
		return {"ok":false,"message":"Código no reconocido."}
	if active_session!=0:
		return {"ok":false,"message":"Termina tu misión antes de canjear."}
	if write_blocked:
		return {"ok":false,"message":profile_warning if not profile_warning.is_empty() else "El perfil no se puede guardar."}
	var before:=_snapshot()
	if code=="RK10000":
		# Never silently award fewer coins than promised at the profile limit.
		if coins>float(MAX_COUNTER)-10000.0:
			return {"ok":false,"message":"No hay espacio para otras 10.000 monedas."}
		coins+=10000.0
	elif code=="RKALL":
		all_missions_unlocked=true
	else:
		for id in RKRules.WEAPON_ORDER:
			weapons[id]=RKRules.MAX_WEAPON_LEVEL
		suits=RKRules.SUIT_ORDER.duplicate()
		traps=RKRules.TRAP_ORDER.duplicate()
		for id in RKRules.EQUIPMENT_UPGRADES:
			equipment[id]=RKRules.EQUIPMENT_UPGRADES[id].values.size()
		for role in RKRules.HELPER_ROLES:helper_slots[role]=[3,3]
	if not _commit(before):
		return {"ok":false,"message":save_error if not save_error.is_empty() else "No se pudo guardar el canje."}
	if code=="RKALL":
		return {"ok":true,"message":"¡Todas las misiones desbloqueadas! Tu historial y equipo se conservan."}
	return {"ok":true,"message":"+10.000 monedas añadidas." if code=="RK10000" else "¡Armería, trajes, trampas y equipo al máximo!"}
