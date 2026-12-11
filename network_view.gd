## Draws the live neural network (green = positive weight, red = negative).
extends Node2D
var genome := {}

func spot(id: int) -> Vector2:
	var layer: Array = genome.nodes.keys().filter(func(n): return genome.nodes[n] == genome.nodes[id])
	return Vector2(20 + genome.nodes[id] * 200, 20 + layer.find(id) * 18)

func _draw() -> void:
	if genome.is_empty(): return
	draw_rect(Rect2(8, 8, 230, 290), Color(0, 0, 0, 0.85))
	for c in genome.conns.values():
		if c.on: draw_line(spot(c.a), spot(c.b), Color.GREEN if c.w > 0 else Color.RED, 1.0)
	for id in genome.nodes: draw_circle(spot(id), 5, Color.WHITE)
