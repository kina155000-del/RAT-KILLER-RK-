class_name RKSpatialRectIndex
extends RefCounted
## Thin bridge: native Rust owns both conservative spatial buckets.
## Original exact geometry checks, ordering, and full-scan fallback remain.
const CELL:=1.75
const MARGIN:=1.5
const FAST_MARGIN:=0.60
var count:=-1
var native:=RKRustSpatialIndex.new()

func rebuild(source:Array,field:String)->void:
	count=source.size()
	var rects:Array[Rect2]=[]
	var bottoms:=PackedFloat64Array()
	var tops:=PackedFloat64Array()
	for i in count:
		rects.append(source[i] if field.is_empty() else source[i][field])
		if not field.is_empty():
			bottoms.append(float(source[i].get("bottom",-INF)))
			tops.append(float(source[i].get("top",source[i].get("height",INF))))
	native.rebuild(rects,bottoms,tops)

func candidates(source:Array,point:Vector2,radius:float,field:String="")->Array:
	if count!=source.size():rebuild(source,field)
	return native.candidates(point,radius,Profile.performance_mode)

func blocks_rect(source:Array,point:Vector2,radius:float,field:String="")->bool:
	if count!=source.size():rebuild(source,field)
	return native.blocks_rect(point,radius,Profile.performance_mode)

func blocks_height(source:Array,point:Vector2,radius:float,height:float)->bool:
	if count!=source.size():rebuild(source,"rect")
	return native.blocks_height(point,radius,height,Profile.performance_mode)

func blocks_overhead(source:Array,point:Vector2,radius:float,height:float)->bool:
	if count!=source.size():rebuild(source,"rect")
	return native.blocks_overhead(point,radius,height,Profile.performance_mode)
