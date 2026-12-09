## Barra de vida pixelada: corazón + barra con degradado rojo -> verde.
## Solo se ve la parte llena del degradado (con poca vida queda en rojo/naranja).
##
## Uso:  var bar := PixelHealthBar.new()
##       bar.setup(30)          # vida máxima (y vida actual)
##       PixelHealthBar.new(4)  # 4 = cada píxel del arte mide 4 px en pantalla (más grande)
##       bar.set_target(12)     # baja/sube con una animación suave
class_name PixelHealthBar
extends Control

const HEART_PATH := "res://assets/sprites/ui/heart.png"
var max_value: float = 100.0:
	set(v):
		max_value = maxf(1.0, v)
		queue_redraw()
var value: float = 100.0:
	set(v):
		value = v
		queue_redraw()

var pixel: int = 2           ## Tamaño en pantalla de cada píxel del arte (corazón y barra)
var _heart: Texture2D
var _target: float = 100.0
var _tween: Tween
var _bands: Array[Color] = [
	Color8(214, 34, 24), Color8(240, 84, 20), Color8(250, 146, 20), Color8(252, 204, 20),
	Color8(236, 240, 24), Color8(152, 226, 34), Color8(66, 196, 44),
]
var _empty := Color8(142, 142, 146)
var _empty_dark := Color8(112, 112, 118)
var _outline := Color(0.05, 0.03, 0.05)


func _init(pixel_size: int = 2) -> void:
	pixel = pixel_size
	custom_minimum_size = Vector2(0, 12.0 * pixel + 2.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_heart = load(HEART_PATH)


func setup(max_hp: float) -> void:
	max_value = max_hp
	value = max_hp
	_target = max_hp


func set_target(new_value: float) -> void:
	if is_equal_approx(new_value, _target):
		return
	_target = new_value
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "value", new_value, 0.35)


func _draw() -> void:
	var px := float(pixel)
	var heart_w := 0.0
	var heart_h := 0.0
	if _heart:
		heart_w = _heart.get_width() * px
		heart_h = _heart.get_height() * px

	var bar_h := 7.0 * px
	var bar_x := heart_w * 0.55
	var bar_y := (size.y - bar_h) * 0.5
	var bar_w := maxf(10.0 * px, size.x - bar_x)

	# Contorno y fondo vacío
	draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), _outline)
	var inner := Rect2(bar_x + px, bar_y + px, bar_w - 2.0 * px, bar_h - 2.0 * px)
	draw_rect(inner, _empty)
	draw_rect(Rect2(inner.position.x, inner.end.y - px, inner.size.x, px), _empty_dark)

	# Parte llena: el degradado está fijo a lo largo de TODA la barra y se recorta
	var ratio := clampf(value / max_value, 0.0, 1.0)
	var fill_w := inner.size.x * ratio
	var band_w := inner.size.x / _bands.size()
	for i in _bands.size():
		var x0 := inner.position.x + band_w * i
		var x1 := minf(x0 + band_w, inner.position.x + fill_w)
		if x1 <= x0:
			break
		draw_rect(Rect2(x0, inner.position.y, x1 - x0, inner.size.y), _bands[i])
	if fill_w > 0.0:
		draw_rect(Rect2(inner.position.x, inner.position.y, fill_w, px), Color(1, 1, 1, 0.35))
		draw_rect(Rect2(inner.position.x, inner.end.y - px, fill_w, px), Color(0, 0, 0, 0.25))

	# Corazón encima, a la izquierda
	if _heart:
		draw_texture_rect(_heart, Rect2(0.0, (size.y - heart_h) * 0.5, heart_w, heart_h), false)
