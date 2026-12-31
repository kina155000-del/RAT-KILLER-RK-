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
	if not value is Dictionary or not value.get("type") is String or not (value.get("code") is int or value.get("code") is float):return false
	var n:float=float(value.code)
	if not is_finite(n) or floorf(n)!=n:return false
	var code:=int(n)
	match value.type:
		"key":return family=="keyboard" and code>0 and code<=0x7FFFFFFF and not OS.get_keycode_string(code).is_empty()
		"mouse":return family=="keyboard" and code in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_XBUTTON1,MOUSE_BUTTON_XBUTTON2]
		"pad":return family=="gamepad" and code>=0 and code<JOY_BUTTON_MAX
		"axis":return family=="gamepad" and code>=0 and code<JOY_AXIS_MAX and value.get("dir",0) in [-1,1]
	return false

static func normalize(value:Dictionary)->Dictionary:
	var spec={"type":String(value.type),"code":int(value.code)}
	if value.type=="axis":spec.dir=int(value.dir)
	return spec

static func identity(value:Dictionary)->String:
	return "%s:%d:%d" % [value.type,int(value.code),int(value.get("dir",0))]

static func sanitize(raw:Variant)->Dictionary:
	var result:Dictionary={}
	if not raw is Dictionary:return result
	for row in ROWS:
		var id:String=row[0]
		if not raw.get(id) is Dictionary:continue
		for family in ["keyboard","gamepad"]:
			var values:Variant=raw[id].get(family)
			if not values is Array:continue
			var clean:Array=[]
			var seen:Dictionary={}
			for item in values.slice(0,4):
				if not valid_spec(item,family):continue
				var spec:=normalize(item)
				if seen.has(identity(spec)):continue
				seen[identity(spec)]=true
				clean.append(spec)
			if not values.is_empty() and clean.is_empty():continue
			if not result.has(id):result[id]={}
			result[id][family]=clean
	return result

static func bindings(overrides:Dictionary,id:String,family:String)->Array:
	if overrides.has(id) and overrides[id].has(family):return overrides[id][family]
	return defaults()[id][family]

static func conflict(overrides:Dictionary,id:String,family:String,spec:Dictionary)->String:
	for row in ROWS:
		if row[0]==id:continue
		for item in bindings(overrides,row[0],family):
			if identity(item)==identity(spec):return row[1]
	return ""

static func event_for(spec:Dictionary)->InputEvent:
	match spec.type:
		"key":
			var e:=InputEventKey.new();e.physical_keycode=int(spec.code);return e
		"mouse":
			var e:=InputEventMouseButton.new();e.button_index=int(spec.code);return e
		"pad":
			var e:=InputEventJoypadButton.new();e.device=-1;e.button_index=int(spec.code);return e
		"axis":
			var e:=InputEventJoypadMotion.new();e.device=-1;e.axis=int(spec.code);e.axis_value=float(spec.dir);return e
	return null

static func capture(event:InputEvent,family:String)->Dictionary:
	if event.is_echo() or event.device==InputEvent.DEVICE_ID_EMULATION:return {}
	if family=="keyboard":
		if event is InputEventKey and event.pressed:
			return key(event.physical_keycode if event.physical_keycode!=0 else event.keycode)
		if event is InputEventMouseButton and event.pressed and event.button_index in [1,2,3,8,9]:
			return mouse(event.button_index)
	else:
		if event is InputEventJoypadButton and event.pressed:return pad(event.button_index)
		if event is InputEventJoypadMotion and absf(event.axis_value)>.72:return axis(event.axis,1 if event.axis_value>0 else -1)
	return {}

static func action_name(row:Array,spec:Dictionary)->String:
	if row[0]=="attack":
		if spec.type=="mouse":return "rk_mouse_attack"
		if spec.type=="axis":return "rk_attack_trigger"
		if spec.type=="pad":return "rk_attack_pad_rb"
		if spec.type=="key" and spec.code==KEY_ENTER:return "rk_attack_enter"
	if row[0] in ["forward","back","left","right"] and spec.type=="axis":return row[3]
	return row[2]

static func install(overrides:Dictionary)->void:
	var actions:Array=ALIASES.duplicate()
	for row in ROWS:
		for name_id in [row[2],row[3]]:
			if name_id not in actions:actions.append(name_id)
	for id in actions:
		if not InputMap.has_action(id):InputMap.add_action(id)
		else:
			Input.action_release(id)
			InputMap.action_erase_events(id)
		InputMap.action_set_deadzone(id,.18 if String(id).begins_with("rk_aim") else (.20 if String(id).begins_with("rk_pad_") else .5))
	var base:=defaults()
	for row in ROWS:
		var id:String=row[0]
		for family in ["keyboard","gamepad"]:
			var events:Array=overrides.get(id,{}).get(family,base[id][family])
			for spec in events:
				var event:=event_for(spec)
				if event!=null:InputMap.action_add_event(action_name(row,spec),event)
	# Fixed UI navigation; gameplay customization cannot strand the player in menus.
	for pair in [["ui_accept",JOY_BUTTON_A],["ui_cancel",JOY_BUTTON_B],["ui_up",JOY_BUTTON_DPAD_UP],["ui_down",JOY_BUTTON_DPAD_DOWN],["ui_left",JOY_BUTTON_DPAD_LEFT],["ui_right",JOY_BUTTON_DPAD_RIGHT]]:
		var event:=event_for(pad(pair[1]))
		if not InputMap.action_has_event(pair[0],event):InputMap.action_add_event(pair[0],event)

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
