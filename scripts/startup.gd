extends Control
## Threaded loading is limited to the actual equipped art. Loading GDScript
## classes through a worker can leak script objects on some engine versions;
## the small scene is opened on the main thread once its visible art is ready.
signal loaded(scene: PackedScene)
const MAIN_PATH: String="res://main.tscn"
var auto_enter:=true
var pending:=false
var paths: Array[String]=[]
var warm_assets: Dictionary={}
@onready var progress: ProgressBar=$Center/Column/Progress
@onready var status: Label=$Center/Column/Status
@onready var retry: Button=$Center/Column/Retry

func _ready() -> void:
	retry.pressed.connect(_begin)
	_begin()

func _begin() -> void:
	retry.hide()
	progress.value=0
	status.text="Cargando el equipo…"
	paths=["res://assets/characters/exterminator.glb"]
	# The expanded arsenal is built procedurally by RKExpandedArsenal.
	# Only models with an imported PackedScene need threaded preloading.
	# Requiring a GLB for every saved weapon trapped those profiles on Retry
	# after a restart even though the weapon worked inside a running lobby.
	var equipped_art: String="res://assets/arsenal/weapon_%s.glb" % Profile.equipped_weapon
	if ResourceLoader.exists(equipped_art,"PackedScene"):
		paths.append(equipped_art)
	warm_assets.clear()
	for path in paths:
		if not ResourceLoader.exists(path,"PackedScene"):
			_failed()
			return
	# Request only the visible starter assets, never the entire playable map.
	for path in paths:
		if ResourceLoader.load_threaded_request(path,"PackedScene")!=OK:
			_failed()
			return
	pending=true
	set_process(true)

func _process(_delta: float) -> void:
	if not pending:return
	var total:=0.0
	for path in paths:
		if warm_assets.has(path):
			total+=1.0
			continue
		var values: Array=[]
		var result:=ResourceLoader.load_threaded_get_status(path,values)
		if result==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not values.is_empty():total+=clampf(float(values[0]),0.0,1.0)
			continue
		if result!=ResourceLoader.THREAD_LOAD_LOADED:
			_failed()
			return
		var packed:=ResourceLoader.load_threaded_get(path) as PackedScene
		if packed==null:
			_failed()
			return
		warm_assets[path]=packed
		total+=1.0
	progress.value=total/float(paths.size())*100.0
	if warm_assets.size()!=paths.size():return
	pending=false
	set_process(false)
	status.text="Abriendo el lobby…"
	# Allow a frame for the final phase text before resolving gameplay scripts.
	await get_tree().process_frame
	var packed:=ResourceLoader.load(MAIN_PATH,"PackedScene") as PackedScene
	if packed==null:
		_failed()
		return
	# Keep the prefetched models alive through the deferred scene transition.
	# Main releases the hand-off after its actual avatar has found the resources.
	get_tree().root.set_meta("rk_boot_art",warm_assets.duplicate())
	status.text="Lobby listo"
	loaded.emit(packed)
	if auto_enter:
		var err:=get_tree().change_scene_to_packed(packed)
		if err!=OK:_failed()

func _failed() -> void:
	pending=false
	# Let any already-requested resource complete and permit the title to retry.
	if get_tree().root.has_meta("rk_boot_art"):get_tree().root.remove_meta("rk_boot_art")
	status.text="No se pudo abrir el juego. Intenta de nuevo."
	retry.show()
	retry.grab_focus()
	set_process(false)
