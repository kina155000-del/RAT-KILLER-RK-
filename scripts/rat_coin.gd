class_name RKCoin
extends RefCounted
## Shared rat-face currency art; presentation only, never alters numeric rules.
const TEXTURE: Texture2D=preload("res://assets/ui/rat_coin.svg")

static func wrap(label: Label, pixels: int=24) -> TextureRect:
	var parent:=label.get_parent()
	var index:=label.get_index()
	var row:=HBoxContainer.new()
	row.name="CurrencyRow"
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",7)
	parent.add_child(row)
	parent.move_child(row,index)
	label.reparent(row,false)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var icon:=TextureRect.new()
	icon.name="RatCoin"
	icon.texture=TEXTURE
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size=Vector2(pixels,pixels)
	icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	row.move_child(icon,0)
	return icon

static func mark_button(button: Button, monetary: bool, pixels: int=25) -> void:
	button.icon=TEXTURE if monetary else null
	button.add_theme_constant_override("icon_max_width",pixels)
	button.add_theme_constant_override("h_separation",7)
