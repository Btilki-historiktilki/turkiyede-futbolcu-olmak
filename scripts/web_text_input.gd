class_name WebTextInput
extends RefCounted
## Telefon tarayıcılarında (iOS Safari, Android Chrome) Godot'nun LineEdit'i
## ekran klavyesini güvenilir açamıyor. Dokunmatik web'de alana dokununca
## tarayıcının kendi yazı penceresi (window.prompt) açılır; yazılan alana aktarılır.
## Masaüstünde ve yerel sürümlerde LineEdit olduğu gibi çalışır.


static func needed() -> bool:
	if not OS.has_feature("web"):
		return false
	return OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or DisplayServer.is_touchscreen_available()


static func attach(e: LineEdit, title: String) -> void:
	if not needed():
		return
	e.virtual_keyboard_enabled = false
	e.editable = false
	e.focus_mode = Control.FOCUS_NONE
	e.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Yazılamaz alan soluk görünmesin: normal görünümü kullan.
	e.add_theme_stylebox_override("read_only", e.get_theme_stylebox("normal"))
	e.add_theme_color_override("font_uneditable_color", e.get_theme_color("font_color"))
	e.gui_input.connect(func(ev: InputEvent) -> void:
		# Dokunuş, fareye çevrilmiş olarak da gelir (emulate_mouse_from_touch);
		# yalnızca fare bırakmayı dinle ki pencere iki kez açılmasın.
		if not (ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
			return
		e.accept_event()
		var js := "(function(){var r=window.prompt(%s,%s);return r===null?null:String(r);})()" % [
			JSON.stringify(title), JSON.stringify(e.text)]
		var res: Variant = JavaScriptBridge.eval(js, true)
		if res == null or typeof(res) != TYPE_STRING:
			return
		var t: String = (res as String).strip_edges()
		if e.max_length > 0:
			t = t.left(e.max_length)
		e.text = t
		e.text_changed.emit(t))
