extends Node

func _ready()->void:call_deferred("run")

func attempt(tag:String)->void:
	var snapshot:Dictionary=Profile._snapshot()
	var data:=snapshot.duplicate(true)
	data.coins+=10000.0
	var before_bytes:=JSON.stringify(data)
	var precise_bytes:=JSON.stringify(data,"",true,true)
	var path:="user://rk_diagnostic.json"
	for text:String in [before_bytes,precise_bytes]:
		var f:=FileAccess.open(path,FileAccess.WRITE)
		var code:=FileAccess.get_open_error()
		if f==null:
			print("DIAG open error=",code);continue
		f.store_string(text)
		f.flush()
		var err:=f.get_error()
		f.close()
		var exact:=FileAccess.get_file_as_string(path)==text
		var actual:Dictionary=Profile._read_candidate(path)
		print("DIAG ",tag," mode_full_precision=",text==precise_bytes," io=",err," exact_read=",exact," status=",actual.status)
		if actual.status=="valid":
			for k in data:
				if data[k]!=actual.data[k]:
					print("DIAG DIFF ",k," expected=",JSON.stringify(data[k],"",true,true)," actual=",JSON.stringify(actual.data[k],"",true,true)," repr=",typeof(data[k]),"/",typeof(actual.data[k]))
	var result:Dictionary=Profile.redeem_secret_code("RK10000")
	print("DIAG ACTUAL ",tag," ok=",result.ok," error=",Profile.save_error," coins=",Profile.coins," sensitivity=",JSON.stringify(Profile.sensitivity,"",true,true))
	
func run()->void:
	if OS.get_environment("RK_ISOLATED_TEST")!="1" or OS.get_environment("RK_FRESH_QA")!="1":
		get_tree().quit(2);return
	print("DIAG PLATFORM=",OS.get_name()," debug=",OS.is_debug_build()," fresh=",not FileAccess.file_exists(Profile.SAVE_PATH))
	attempt("fresh-default")
	var slider:=HSlider.new()
	slider.min_value=.3
	slider.max_value=2.5
	slider.step=.1
	add_child(slider)
	for value in [.4,.7,.9,1.1,1.2,1.3,1.4,1.7,1.8,2.3]:
		slider.value=value
		Profile.sensitivity=slider.value
		attempt("slider-"+str(value))
	Profile.sensitivity=1.0
	var result:Dictionary=Profile.redeem_secret_code("RKMAX")
	print("DIAG MAX ok=",result.ok," error=",Profile.save_error)
	get_tree().quit()
