extends Node

const SAVE_PATH = "user://rk_profile_v1.json"
var coins: int = 0
var total_kills: int = 0
var matches: int = 0
var wins: int = 0
var weapons: Dictionary = {"broom":1}
var suits: Array = ["basic"]
var equipped_weapon: String = "broom"
var equipped_suit: String = "basic"
var sensitivity: float = 1.0
var quality: int = 1
var touch: bool = false

func _ready() -> void:
	touch = DisplayServer.is_touchscreen_available() and not OS.has_feature("android_tv")
	quality = 0 if OS.has_feature("mobile") else 1
	load_profile()

func load_profile() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		return
	coins = maxi(0, int(parsed.get("coins",0)))
	total_kills = maxi(0,int(parsed.get("total_kills",0)))
	matches = maxi(0,int(parsed.get("matches",0)))
	wins = maxi(0,int(parsed.get("wins",0)))
	var loaded = parsed.get("weapons",{})
	if loaded is Dictionary:
		for id in RKRules.WEAPON_ORDER:
			if loaded.has(id):
				weapons[id] = clampi(int(loaded[id]),1,RKRules.MAX_WEAPON_LEVEL)
	var loaded_suits = parsed.get("suits",[])
	if loaded_suits is Array:
		for id in RKRules.SUIT_ORDER:
			if id in loaded_suits and id not in suits:
				suits.append(id)
	var weapon: String = str(parsed.get("equipped_weapon","broom"))
	var suit: String = str(parsed.get("equipped_suit","basic"))
	equipped_weapon = weapon if weapons.has(weapon) else "broom"
	equipped_suit = suit if suit in suits else "basic"
	sensitivity = clampf(float(parsed.get("sensitivity",1)),0.3,2.5)
	quality = clampi(int(parsed.get("quality",1)),0,2)
	touch = bool(parsed.get("touch",touch))

func save_profile() -> void:
	var data := {"coins":coins,"total_kills":total_kills,"matches":matches,"wins":wins,
		"weapons":weapons,"suits":suits,"equipped_weapon":equipped_weapon,"equipped_suit":equipped_suit,
		"sensitivity":sensitivity,"quality":quality,"touch":touch}
	var temporary := SAVE_PATH + ".tmp"
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(SAVE_PATH))

func buy_weapon(id: String) -> bool:
	if not RKRules.WEAPONS.has(id) or weapons.has(id):
		return false
	var cost: int = RKRules.WEAPONS[id].price
	if coins < cost:
		return false
	coins -= cost
	weapons[id] = 1
	equipped_weapon = id
	save_profile()
	return true

func upgrade_weapon(id: String) -> bool:
	if not weapons.has(id) or weapons[id] >= RKRules.MAX_WEAPON_LEVEL:
		return false
	var cost := RKRules.upgrade_price(id,weapons[id])
	if coins < cost:
		return false
	coins -= cost
	weapons[id] += 1
	save_profile()
	return true

func buy_suit(id: String) -> bool:
	if not RKRules.SUITS.has(id) or id in suits:
		return false
	var cost: int = RKRules.SUITS[id].price
	if coins < cost:
		return false
	coins -= cost
	suits.append(id)
	equipped_suit = id
	save_profile()
	return true

func settle(earned: int, kills: int, success: bool) -> void:
	coins += maxi(0,earned)
	total_kills += maxi(0,kills)
	matches += 1
	wins += int(success)
	save_profile()
