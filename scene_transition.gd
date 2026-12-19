extends CanvasLayer
## Autoload "SceneTransition": transisi antar scene dengan tinta yang merembes dari tengah layar,
## lalu surut dari tengah untuk menyingkap scene berikutnya.
## Daftarkan di Project Settings > Globals > Autoload dengan nama persis "SceneTransition".
##
## Pemakaian:   SceneTransition.change_scene("res://main.tscn", "The Tome opens...")
## Scene baru bisa menunggu momen penyingkapan:
##   if SceneTransition.busy: await SceneTransition.reveal_started
##
## Saat game pertama kali dibuka, layar juga tertutup tinta lalu menyingkap menu.

signal reveal_started
signal finished

const FONT_PATH := "res://assets/font/Merriweather-VariableFont_opsz,wdth,wght.ttf"
const COVER_TIME := 0.9          # tinta menutup layar
const REVEAL_TIME := 1.25        # tinta surut
const HOLD_TIME := 0.55         # jeda di layar tertutup (pesan terbaca, scene baru selesai dimuat)
const INK := Color("#4A443F")
const RIM := Color("#B8AA8A")
const MESSAGE_COLOR := Color("#E9DFCB")

const SHADER_CODE := """
shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool reveal = false;
uniform vec4 ink_color : source_color = vec4(0.29, 0.27, 0.25, 1.0);
uniform vec4 rim_color : source_color = vec4(0.72, 0.67, 0.54, 1.0);
uniform float aspect = 1.78;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p *= 2.0;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV - vec2(0.5);
	uv.x *= aspect;
	float d = length(uv) / (0.5 * sqrt(aspect * aspect + 1.0));
	float n = fbm(UV * vec2(aspect, 1.0) * 5.0);
	float edge = d + (n - 0.5) * 0.5;
	float t = mix(-0.4, 1.4, progress);
	float cover;
	float rim;
	if (reveal) {
		cover = smoothstep(t, t + 0.04, edge);
		rim = (1.0 - smoothstep(t + 0.02, t + 0.14, edge)) * cover;
	} else {
		cover = 1.0 - smoothstep(t - 0.04, t, edge);
		rim = smoothstep(t - 0.14, t - 0.02, edge) * cover;
	}
	vec3 col = mix(ink_color.rgb, rim_color.rgb, rim * 0.85);
	COLOR = vec4(col, cover);
}
"""

var busy := false
var _rect: ColorRect
var _mat: ShaderMaterial
var _label: Label


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("ink_color", INK)
	_mat.set_shader_parameter("rim_color", RIM)

	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.color = Color.WHITE
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.resized.connect(_update_aspect)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", MESSAGE_COLOR)
	if ResourceLoader.exists(FONT_PATH):
		_label.add_theme_font_override("font", load(FONT_PATH))
	_label.modulate.a = 0.0
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# game baru dibuka: mulai dari layar tertutup, lalu singkap menu
	busy = true
	_mat.set_shader_parameter("reveal", true)
	_mat.set_shader_parameter("progress", 0.0)
	_update_aspect()
	_boot.call_deferred()


func _update_aspect() -> void:
	if _rect != null and _rect.size.y > 0.0:
		_mat.set_shader_parameter("aspect", _rect.size.x / _rect.size.y)


func _boot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await _do_reveal()


func _animate(from: float, to: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float): _mat.set_shader_parameter("progress", v), from, to, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func change_scene(path: String, message := "") -> void:
	if busy:
		return
	if not ResourceLoader.exists(path):
		push_error("SceneTransition: scene tidak ditemukan: %s" % path)
		return
	busy = true
	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP     # blokir klik selama transisi
	_mat.set_shader_parameter("reveal", false)
	await _animate(0.0, 1.0, COVER_TIME)

	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame

	if message != "":
		_label.text = message
		var lt := create_tween()
		lt.tween_property(_label, "modulate:a", 1.0, 0.35)
		await lt.finished
	await get_tree().create_timer(HOLD_TIME).timeout
	await _do_reveal()


func _do_reveal() -> void:
	_rect.visible = true
	_mat.set_shader_parameter("reveal", true)          # layar masih tertutup penuh, hanya mode yang berganti
	_mat.set_shader_parameter("progress", 0.0)
	if _label.modulate.a > 0.0:
		create_tween().tween_property(_label, "modulate:a", 0.0, 0.45)
	reveal_started.emit()
	await _animate(0.0, 1.0, REVEAL_TIME)
	_rect.visible = false
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
	finished.emit()
