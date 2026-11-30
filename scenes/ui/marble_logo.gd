extends Control
## Decorative drawn steel marble with a moving specular highlight.

var _phase := 0.0
var _since_redraw := 0.0

func _process(delta: float) -> void:
	_phase += delta
	# The highlight moves slowly; 20 Hz is visually identical to 60 Hz here
	# while avoiding a 14-circle + 48-segment redraw on every frame.
	_since_redraw += delta
	if _since_redraw >= 0.05:
		_since_redraw = 0.0
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	var bands := 14
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var offset := (t - 0.5) * radius * 0.78
		var r := sqrt(maxf(0.0, radius * radius - offset * offset))
		var shade := 0.35 + 0.65 * (1.0 - absf(t - 0.36) * 1.8)
		var col := Color(shade * 0.86, shade * 0.93, shade, 1.0)
		var p := center + Vector2(offset, offset * 0.25)
		draw_circle(p, maxf(1.0, r * 0.92), col)
	var hx := center.x + cos(_phase * 0.6) * radius * 0.22 - radius * 0.24
	var hy := center.y + sin(_phase * 0.6) * radius * 0.14 - radius * 0.28
	draw_circle(Vector2(hx, hy), radius * 0.13, Color(1, 1, 1, 0.92))
	draw_arc(center, radius * 0.98, 0, TAU, 48, Color(0.9, 0.74, 0.4, 0.7), 2.0)
