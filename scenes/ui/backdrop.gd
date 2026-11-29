extends Control
## Procedural dark gradient with subtle wood inlays and a soft vignette.

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.035, 0.028, 0.022))
	var bands := 48
	var top := Color(0.10, 0.075, 0.052)
	var bottom := Color(0.022, 0.020, 0.018)
	for i in bands:
		var t := float(i) / float(bands - 1)
		var y := size.y * t
		draw_rect(Rect2(0, y, size.x, size.y / bands + 1.0), top.lerp(bottom, t))
	# Wood inlay strips at the edges.
	var edge := Color(0.19, 0.11, 0.06, 0.55)
	draw_rect(Rect2(0, 0, size.x, 10), edge)
	draw_rect(Rect2(0, size.y - 10, size.x, 10), edge)
	draw_rect(Rect2(0, 0, 8, size.y), edge)
	draw_rect(Rect2(size.x - 8, 0, 8, size.y), edge)
	# Fine gold rules.
	var gold := Color(0.72, 0.55, 0.28, 0.35)
	draw_rect(Rect2(0, 13, size.x, 1), gold)
	draw_rect(Rect2(0, size.y - 14, size.x, 1), gold)

func _resized() -> void:
	queue_redraw()
