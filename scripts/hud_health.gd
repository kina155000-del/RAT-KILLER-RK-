class_name RKHudHealth
extends ProgressBar

func _ready() -> void:
	show_percentage=false
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("background",StyleBoxEmpty.new())
	add_theme_stylebox_override("fill",StyleBoxEmpty.new())
	value_changed.connect(func(_value: float):queue_redraw())

func _draw() -> void:
	var fraction:=clampf(value/maxf(max_value,1.0),0.0,1.0)
	var color:=Color(0.32,0.77,0.62)
	if fraction<=0.25:color=Color(0.98,0.31,0.26)
	elif fraction<=0.5:color=Color(1.0,0.65,0.25)
	var gap:=3.0
	var width:=(size.x-gap*9.0)/10.0
	if width<=0:return
	for i in 10:
		var rect:=Rect2(Vector2(i*(width+gap),1),Vector2(width,maxf(1,size.y-2)))
		draw_rect(rect,Color(0.13,0.18,0.19,0.96))
		var fill:=clampf(fraction*10.0-i,0.0,1.0)
		if fill>0.0:
			var active:=Rect2(rect.position,Vector2(rect.size.x*fill,rect.size.y))
			draw_rect(active,color)
			draw_line(active.position,active.position+Vector2(active.size.x,0),color.lightened(.2),1.0,true)
