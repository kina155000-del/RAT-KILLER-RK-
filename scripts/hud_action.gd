class_name RKHudAction
extends Button
# Genuine native Button and hit rect; only its art and pressed indicator are custom.
const GOLD:=Color(0.96,0.76,0.28)
const PAPER:=Color(0.95,0.96,0.92)
var action_kind: String="attack"
var caption: String=""
var held:=false

func configure(kind: String, title: String) -> void:
	action_kind=kind
	caption=title
	text=title
	tooltip_text=title
	add_theme_font_size_override("font_size",11)
	focus_mode=Control.FOCUS_NONE
	mouse_filter=Control.MOUSE_FILTER_STOP
	var empty:=StyleBoxEmpty.new()
	for key in ["normal","hover","pressed","disabled","focus"]:
		add_theme_stylebox_override(key,empty)
	for key in ["font_color","font_hover_color","font_pressed_color","font_disabled_color","font_focus_color"]:
		add_theme_color_override(key,Color.TRANSPARENT)
	queue_redraw()

func indicate(value: bool) -> void:
	if held!=value:
		held=value
		queue_redraw()

func _draw() -> void:
	var r:=minf(size.x,size.y)*0.5-2
	if r<4:return
	var c:=size*0.5
	var active:=held or button_pressed
	var col:=Color(0.08,0.12,0.13,0.86)
	var edge:=Color(0.79,0.81,0.76,0.64)
	if action_kind=="attack":
		col=Color(0.35,0.24,0.09,0.91)
		edge=GOLD
	if active:
		col=GOLD
		edge=Color(1,0.91,0.56)
	var ink:=Color(0.10,0.13,0.13) if active else PAPER
	draw_circle(c,r+1.5,Color(0.0,0.0,0.0,0.45))
	draw_circle(c,r,col)
	draw_arc(c,r-1,0,TAU,48,edge,2.2,true)
	draw_arc(c,r-6,-2.40,-0.72,22,edge.lightened(.1),1.0,true)
	var q:=c+Vector2(0,-r*0.19)
	var k:=clampf(r/45.0,0.55,1.3)
	match action_kind:
		"attack":
			draw_arc(q,12*k,0,TAU,32,ink,2.1,true)
			draw_line(q+Vector2(-17,0)*k,q+Vector2(-7,0)*k,ink,2.0,true)
			draw_line(q+Vector2(7,0)*k,q+Vector2(17,0)*k,ink,2.0,true)
			draw_line(q+Vector2(0,-17)*k,q+Vector2(0,-7)*k,ink,2.0,true)
			draw_line(q+Vector2(0,7)*k,q+Vector2(0,17)*k,ink,2.0,true)
			draw_circle(q,2.5*k,ink)
		"reload":
			draw_arc(q,12*k,-2.4,1.75,24,ink,2.2,true)
			draw_colored_polygon(PackedVector2Array([q+Vector2(-14,-9)*k,q+Vector2(-2,-13)*k,q+Vector2(-8,-1)*k]),ink)
		"place":
			draw_polyline(PackedVector2Array([q+Vector2(-13,-7)*k,q+Vector2(12,-7)*k,q+Vector2(16,7)*k,q+Vector2(-16,7)*k,q+Vector2(-13,-7)*k]),ink,2.0,true)
			draw_line(q+Vector2(-6,-2)*k,q+Vector2(6,-2)*k,ink,2.0,true)
			draw_line(q+Vector2(0,-11)*k,q+Vector2(0,1)*k,ink,2.0,true)
		"cycle":
			draw_line(q+Vector2(-15,-6)*k,q+Vector2(10,-6)*k,ink,2.2,true)
			draw_colored_polygon(PackedVector2Array([q+Vector2(15,-6)*k,q+Vector2(6,-12)*k,q+Vector2(6,0)*k]),ink)
			draw_line(q+Vector2(15,6)*k,q+Vector2(-10,6)*k,ink,2.2,true)
			draw_colored_polygon(PackedVector2Array([q+Vector2(-15,6)*k,q+Vector2(-6,12)*k,q+Vector2(-6,0)*k]),ink)
		"crouch":
			# Bent knee / lowered posture icon, without a message overlay.
			q=c
			draw_circle(q+Vector2(-7,-15)*k,4.8*k,ink)
			draw_polyline(PackedVector2Array([q+Vector2(-6,-8)*k,q+Vector2(-1,2)*k,q+Vector2(10,5)*k,q+Vector2(7,14)*k,q+Vector2(15,14)*k]),ink,3.0*k,true)
			draw_polyline(PackedVector2Array([q+Vector2(-1,2)*k,q+Vector2(-11,10)*k,q+Vector2(-16,10)*k]),ink,3.0*k,true)
			draw_polyline(PackedVector2Array([q+Vector2(-5,-6)*k,q+Vector2(3,-2)*k,q+Vector2(12,0)*k]),ink,2.4*k,true)
		"jump":
			draw_line(q+Vector2(0,13)*k,q+Vector2(0,-12)*k,ink,3.0,true)
			draw_polyline(PackedVector2Array([q+Vector2(-10,-2)*k,q+Vector2(0,-13)*k,q+Vector2(10,-2)*k]),ink,3.0,true)
		"pause":
			draw_rect(Rect2(q+Vector2(-7,-11)*k,Vector2(5,22)*k),ink)
			draw_rect(Rect2(q+Vector2(2,-11)*k,Vector2(5,22)*k),ink)
	var fs:=clampi(int(r*0.3),10,16)
	var font:=get_theme_default_font()
	if not caption.is_empty():
		draw_string(font,Vector2(0,c.y+r*0.55),caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,fs,ink)
