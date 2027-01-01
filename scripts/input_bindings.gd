class_name RKInputBindings
extends RefCounted
# Semantic rows preserve the existing internal action aliases and menu inputs.
# Overrides are per device family; UI navigation is never remapped.
const ROWS=[
	["forward","Avanzar","rk_forward","rk_pad_up"],["back","Retroceder","rk_back","rk_pad_down"],
	["left","Mover a la izquierda","rk_left","rk_pad_left"],["right","Mover a la derecha","rk_right","rk_pad_right"],
	["aim_left","Mirar a la izquierda","rk_aim_left","rk_aim_left"],["aim_right","Mirar a la derecha","rk_aim_right","rk_aim_right"],
	["aim_up","Mirar arriba","rk_aim_up","rk_aim_up"],["aim_down","Mirar abajo","rk_aim_down","rk_aim_down"],
	["attack","Atacar","rk_attack","rk_attack_pad_rb"],["reload","Recargar","rk_reload","rk_reload"],
	["jump","Saltar","rk_jump","rk_jump"],["crouch","Agacharse","rk_crouch","rk_crouch"],
	["sprint","Correr","rk_sprint","rk_sprint"],["interact","Interactuar / recoger","rk_light_switch","rk_light_switch"],
	["trap","Colocar / retirar trampa","rk_trap","rk_trap"],["trap_next","Cambiar trampa","rk_trap_next","rk_trap_next"],
	["drop","Dejar bolsa","rk_drop_bag","rk_drop_bag"],["throw","Lanzar bolsa","rk_throw_bag","rk_throw_bag"],
	["bag_combo","Bolsa: pulsar / mantener","rk_bag_pad","rk_bag_pad"],["pause","Pausa","rk_pause","rk_pause"]
]
const ALIASES=["rk_attack_enter","rk_attack_pad_a","rk_attack_trigger","rk_mouse_attack"]

static func key(code:int)->Dictionary:return {"type":"key","code":code}
static func mouse(code:int)->Dictionary:return {"type":"mouse","code":code}
static func pad(code:int)->Dictionary:return {"type":"pad","code":code}
static func axis(code:int,direction:int)->Dictionary:return {"type":"axis","code":code,"dir":direction}

static var _defaults_cache:Dictionary={}
static func defaults()->Dictionary:
	if not _defaults_cache.is_empty():return _defaults_cache
	_defaults_cache={
		"forward":{"keyboard":[key(KEY_W),key(KEY_UP)],"gamepad":[pad(JOY_BUTTON_DPAD_UP),axis(JOY_AXIS_LEFT_Y,-1)]},
		"back":{"keyboard":[key(KEY_S),key(KEY_DOWN)],"gamepad":[pad(JOY_BUTTON_DPAD_DOWN),axis(JOY_AXIS_LEFT_Y,1)]},
		"left":{"keyboard":[key(KEY_A),key(KEY_LEFT)],"gamepad":[pad(JOY_BUTTON_DPAD_LEFT),axis(JOY_AXIS_LEFT_X,-1)]},
		"right":{"keyboard":[key(KEY_D),key(KEY_RIGHT)],"gamepad":[pad(JOY_BUTTON_DPAD_RIGHT),axis(JOY_AXIS_LEFT_X,1)]},
		"aim_left":{"keyboard":[],"gamepad":[axis(JOY_AXIS_RIGHT_X,-1)]},"aim_right":{"keyboard":[],"gamepad":[axis(JOY_AXIS_RIGHT_X,1)]},
		"aim_up":{"keyboard":[],"gamepad":[axis(JOY_AXIS_RIGHT_Y,-1)]},"aim_down":{"keyboard":[],"gamepad":[axis(JOY_AXIS_RIGHT_Y,1)]},
		"attack":{"keyboard":[key(KEY_F),key(KEY_ENTER),mouse(MOUSE_BUTTON_LEFT)],"gamepad":[pad(JOY_BUTTON_RIGHT_SHOULDER),axis(JOY_AXIS_TRIGGER_RIGHT,1)]},
		"reload":{"keyboard":[key(KEY_R)],"gamepad":[pad(JOY_BUTTON_X)]},
		"jump":{"keyboard":[key(KEY_SPACE)],"gamepad":[pad(JOY_BUTTON_A)]},
		"crouch":{"keyboard":[key(KEY_C),key(KEY_CTRL)],"gamepad":[pad(JOY_BUTTON_RIGHT_STICK)]},
		"sprint":{"keyboard":[key(KEY_SHIFT)],"gamepad":[axis(JOY_AXIS_TRIGGER_LEFT,1)]},
		"interact":{"keyboard":[key(KEY_E)],"gamepad":[pad(JOY_BUTTON_Y)]},
		"trap":{"keyboard":[key(KEY_G)],"gamepad":[pad(JOY_BUTTON_LEFT_SHOULDER)]},
		"trap_next":{"keyboard":[key(KEY_Q)],"gamepad":[pad(JOY_BUTTON_BACK)]},
		"drop":{"keyboard":[key(KEY_T)],"gamepad":[]},"throw":{"keyboard":[key(KEY_V)],"gamepad":[]},
		"bag_combo":{"keyboard":[],"gamepad":[pad(JOY_BUTTON_LEFT_STICK)]},
		"pause":{"keyboard":[key(KEY_ESCAPE),key(KEY_BACKSPACE)],"gamepad":[pad(JOY_BUTTON_START),pad(JOY_BUTTON_B)]}
	}
	return _defaults_cache

static func row_for(id:String)->Array:
	for row in ROWS:
		if row[0]==id:return row
	return []

static func valid_spec(value:Variant,family:String)->bool:
	return RKRustCore.valid_input_spec(value,family,JOY_BUTTON_MAX,JOY_AXIS_MAX)

static func normalize(value:Dictionary)->Dictionary:
	return RKRustCore.normalize_input_spec(value)

static func identity(value:Dictionary)->String:
	return RKRustCore.input_identity(value)

static func sanitize(raw:Variant)->Dictionary:
	return RKRustCore.sanitize_controls(raw,ROWS,JOY_BUTTON_MAX,JOY_AXIS_MAX)

static func bindings(overrides:Dictionary,id:String,family:String)->Array:
	if overrides.has(id) and overrides[id].has(family):return overrides[id][family]
	return defaults()[id][family]

static func conflict(overrides:Dictionary,id:String,family:String,spec:Dictionary)->String:
	return RKRustCore.input_conflict(overrides,defaults(),ROWS,id,family,spec)

static func capture(event:InputEvent,family:String)->Dictionary:
	return RKRustCore.capture_input_event(event,family,InputEvent.DEVICE_ID_EMULATION)

static func install(overrides:Dictionary)->void:
	var ui_pairs:Array=[["ui_accept",JOY_BUTTON_A],["ui_cancel",JOY_BUTTON_B],["ui_up",JOY_BUTTON_DPAD_UP],["ui_down",JOY_BUTTON_DPAD_DOWN],["ui_left",JOY_BUTTON_DPAD_LEFT],["ui_right",JOY_BUTTON_DPAD_RIGHT]]
	if not RKRustCore.install_input_bindings(overrides,defaults(),ROWS,ALIASES,ui_pairs,KEY_ENTER):
		push_error("Motor nativo de entradas no disponible")

static func spec_label(spec:Dictionary)->String:
	match spec.type:
		"key":return OS.get_keycode_string(int(spec.code)).replace("Space","Espacio")
		"mouse":return {1:"Clic izq.",2:"Clic der.",3:"Clic central",8:"Ratón 4",9:"Ratón 5"}.get(int(spec.code),"Ratón "+str(spec.code))
		"pad":
			return {JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB",JOY_BUTTON_START:"Start",JOY_BUTTON_BACK:"Select",JOY_BUTTON_LEFT_STICK:"L3",JOY_BUTTON_RIGHT_STICK:"R3",JOY_BUTTON_DPAD_UP:"Cruceta ↑",JOY_BUTTON_DPAD_DOWN:"Cruceta ↓",JOY_BUTTON_DPAD_LEFT:"Cruceta ←",JOY_BUTTON_DPAD_RIGHT:"Cruceta →"}.get(int(spec.code),"Botón "+str(spec.code))
		"axis":
			if spec.code==JOY_AXIS_TRIGGER_LEFT:return "LT"
			if spec.code==JOY_AXIS_TRIGGER_RIGHT:return "RT"
			var direction:="←" if spec.dir<0 else "→"
			if spec.code in [JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_Y]:direction="↑" if spec.dir<0 else "↓"
			return ("Stick izq. " if spec.code in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] else "Stick der. ")+direction
	return "?"

static func label_for(overrides:Dictionary,id:String,family:String)->String:
	var names:PackedStringArray=[]
	for spec in bindings(overrides,id,family):names.append(spec_label(spec))
	return "Sin asignar" if names.is_empty() else " / ".join(names)
