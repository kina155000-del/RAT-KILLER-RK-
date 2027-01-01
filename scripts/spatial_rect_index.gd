class_name RKSpatialRectIndex
extends RefCounted
## Conservative broad phase for static rectangular footprints. The original
## exact rectangle, height and door tests remain authoritative.
const CELL:=1.75
const MARGIN:=1.5
const FAST_MARGIN:=0.60
const EMPTY:Array=[]
var buckets:Dictionary={}
var small_buckets:Dictionary={}
var all:Array[int]=[]
var count:=-1

func rebuild(source:Array,field:String)->void:
	buckets.clear()
	small_buckets.clear()
	all.clear()
	count=source.size()
	for i in count:
		all.append(i)
		var rect:Rect2=source[i] if field.is_empty() else source[i][field]
		insert(small_buckets,rect.grow(FAST_MARGIN),i)
		insert(buckets,rect.grow(MARGIN),i)

func insert(index:Dictionary,rect:Rect2,i:int)->void:
	var lo:=Vector2i(floori(rect.position.x/CELL),floori(rect.position.y/CELL))
	var hi:=Vector2i(floori(rect.end.x/CELL),floori(rect.end.y/CELL))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var cell:=Vector2i(x,y)
			if not index.has(cell):index[cell]=[]
			index[cell].append(i)

func candidates(source:Array,point:Vector2,radius:float,field:String="")->Array:
	if count!=source.size():rebuild(source,field)
	if not Profile.performance_mode or radius>MARGIN:return all
	var cell:=Vector2i(floori(point.x/CELL),floori(point.y/CELL))
	return small_buckets.get(cell,EMPTY) if radius<=FAST_MARGIN else buckets.get(cell,EMPTY)
