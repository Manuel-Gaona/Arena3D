extends Control
class_name CrosshairWidget
## Mira FPS limpia de 4 barras finas (2px) con contorno sutil y hitmarker X.

var spread: float = 0.0
var hit_timer: float = 0.0
var hit_is_kill: bool = false


func kick_spread(amount: float) -> void:
	spread = minf(16.0, spread + amount)


func flash_hit(is_kill: bool) -> void:
	hit_timer = 0.22
	hit_is_kill = is_kill


func _process(delta: float) -> void:
	var dirty := false
	if spread > 0.01:
		spread = lerpf(spread, 0.0, clampf(14.0 * delta, 0.0, 1.0))
		dirty = true
	if hit_timer > 0.0:
		hit_timer = maxf(0.0, hit_timer - delta)
		dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var gap := 5.0 + spread
	var length := 8.5
	var thick := 2.0
	var col := Color(1.0, 1.0, 1.0, 0.95)
	var shadow := Color(0.0, 0.0, 0.0, 0.60)

	var dirs: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
	for d in dirs:
		var p1: Vector2 = c + d * gap
		var p2: Vector2 = c + d * (gap + length)
		draw_line(p1, p2, shadow, thick + 1.8, true)
		draw_line(p1, p2, col, thick, true)

	draw_circle(c, 1.6, col)

	if hit_timer > 0.0:
		var alpha := clampf(hit_timer / 0.22, 0.0, 1.0)
		var base_h := VisualKit.ACCENT_CORAL if hit_is_kill else Color.WHITE
		var hcol := Color(base_h.r, base_h.g, base_h.b, alpha)
		var r1 := 5.5
		var r2 := 14.0 if hit_is_kill else 11.0
		for diag: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var dn: Vector2 = diag.normalized()
			draw_line(c + dn * r1, c + dn * r2, Color(0, 0, 0, alpha * 0.6), 3.6, true)
			draw_line(c + dn * r1, c + dn * r2, hcol, 2.2, true)
