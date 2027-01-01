class_name RKExpandedArsenal
extends RefCounted
const IDS=["shock_baton","net_launcher","burst_repeater","cryo_projector","nova_launcher"]

static func marker(w:Node3D,id:String,pos:Vector3)->void:
	var m:=Marker3D.new();m.name=id;m.position=pos;w.add_child(m)

static func piece(w:Node3D,kind:String,pos:Vector3,size:Vector3,color:Color,rot:Vector3=Vector3.ZERO,emission:float=0.0)->void:
	var m:=RKVisuals.shape(w,kind,pos,size,color,rot,emission)
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func build(parent:Node3D,id:String)->Node3D:
	var w:=Node3D.new();w.name="Weapon_"+id;parent.add_child(w)
	w.set_meta("rk_original_modular",true)
	var metal:=Color(.19,.24,.28)
	var dark:=Color(.075,.10,.12)
	var light:=Color(.52,.60,.63)
	var accent:Color=RKRules.weapons()[id].color
	marker(w,"GripPrimary",Vector3.ZERO)
	if id=="shock_baton":
		piece(w,"cylinder",Vector3(0,0,-.10),Vector3(.095,.31,.095),dark,Vector3(PI/2,0,0))
		for i in 5:piece(w,"cylinder",Vector3(0,0,-.02-.055*i),Vector3(.108,.025,.108),light,Vector3(PI/2,0,0))
		piece(w,"cylinder",Vector3(0,0,-.49),Vector3(.10,.58,.10),metal,Vector3(PI/2,0,0))
		for side in [-1,1]:
			piece(w,"box",Vector3(side*.047,0,-.49),Vector3(.025,.045,.54),accent,Vector3.ZERO,.8)
			piece(w,"box",Vector3(side*.055,0,-.81),Vector3(.045,.065,.13),light)
		piece(w,"cylinder",Vector3(0,0,-.28),Vector3(.15,.065,.15),metal,Vector3(PI/2,0,0))
		return w
	# Common ergonomic housing and grips; independent silhouettes below.
	piece(w,"box",Vector3(0,.045,-.17),Vector3(.18,.19,.43),metal)
	piece(w,"box",Vector3(0,-.12,-.035),Vector3(.115,.26,.16),dark,Vector3(-.20,0,0))
	piece(w,"box",Vector3(0,.15,-.16),Vector3(.13,.04,.35),light)
	marker(w,"GripSupport",Vector3(0,-.065,-.44))
	for side in [-1,1]:
		piece(w,"box",Vector3(side*.096,.047,-.18),Vector3(.027,.105,.26),accent)
		for i in 3:piece(w,"box",Vector3(side*.113,.06,-.10-.075*i),Vector3(.015,.072,.027),dark)
	match id:
		"net_launcher":
			piece(w,"cylinder",Vector3(0,.06,-.43),Vector3(.29,.23,.29),metal,Vector3(PI/2,0,0))
			for side in [-1,1]:
				piece(w,"box",Vector3(side*.19,.065,-.54),Vector3(.09,.12,.33),accent,Vector3(0,side*.12,0))
				piece(w,"sphere",Vector3(side*.19,.065,-.72),Vector3(.11,.11,.11),accent,Vector3.ZERO,.5)
			piece(w,"box",Vector3(0,-.065,-.43),Vector3(.16,.10,.25),dark)
		"burst_repeater":
			piece(w,"box",Vector3(0,.07,-.56),Vector3(.18,.17,.40),dark)
			for x in [-.053,0,.053]:piece(w,"cylinder",Vector3(x,.06,-.78),Vector3(.038,.40,.038),light,Vector3(PI/2,0,0))
			piece(w,"box",Vector3(0,-.18,-.29),Vector3(.14,.28,.19),dark,Vector3(.10,0,0))
			piece(w,"box",Vector3(0,.035,.16),Vector3(.14,.18,.32),metal)
			piece(w,"box",Vector3(0,.21,-.14),Vector3(.10,.085,.17),accent)
		"cryo_projector":
			piece(w,"cylinder",Vector3(0,.045,-.56),Vector3(.23,.48,.23),metal,Vector3(PI/2,0,0))
			piece(w,"cylinder",Vector3(0,.04,-.81),Vector3(.29,.12,.29),accent,Vector3(PI/2,0,0),.3)
			for side in [-1,1]:
				piece(w,"cylinder",Vector3(side*.17,.045,-.32),Vector3(.11,.44,.11),accent,Vector3(PI/2,0,0),.35)
				piece(w,"box",Vector3(side*.17,.045,-.18),Vector3(.15,.14,.075),light)
			piece(w,"box",Vector3(0,-.10,-.44),Vector3(.19,.085,.28),dark)
		"nova_launcher":
			piece(w,"cylinder",Vector3(0,.07,-.46),Vector3(.35,.51,.35),metal,Vector3(PI/2,0,0))
			piece(w,"cylinder",Vector3(0,.07,-.74),Vector3(.40,.11,.40),accent,Vector3(PI/2,0,0))
			piece(w,"sphere",Vector3(0,.07,-.79),Vector3(.23,.23,.09),accent,Vector3.ZERO,1.0)
			for side in [-1,1]:
				piece(w,"box",Vector3(side*.16,-.02,-.43),Vector3(.10,.14,.34),dark)
			piece(w,"box",Vector3(0,.04,.17),Vector3(.20,.20,.33),dark)
			piece(w,"box",Vector3(0,.26,-.16),Vector3(.115,.075,.19),accent)
	return w
