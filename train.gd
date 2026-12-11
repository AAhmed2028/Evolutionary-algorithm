## Train: godot --headless --fixed-fps 60 -s neat/train.gd -- --seed=1 --mode=neat
## Watch: godot --fixed-fps 60 -s neat/train.gd -- --replay=res://neat/best_neat_1.json
extends SceneTree
const NEAT := preload("res://neat/neat.gd")
const View := preload("res://neat/network_view.gd")
const POP := 100
const GENERATIONS := 40
var neat := NEAT.new()

func _init() -> void:
	var args := {"seed": "1", "mode": "neat", "replay": ""}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1]
	await process_frame
	if args.replay != "":
		print(await play(load_genome(args.replay), true))
	else:
		neat.rng.seed = int(args.seed)
		await train(args.mode, args.seed)
	quit()

func load_genome(path: String) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var g := {"nodes": {}, "conns": {}}
	for k in raw.nodes: g.nodes[int(k)] = raw.nodes[k]
	for k in raw.conns:
		var c: Dictionary = raw.conns[k]
		g.conns[int(k)] = {"a": int(c.a), "b": int(c.b), "w": c.w, "on": c.on}
	return g

func ray(p: CharacterBody2D, from: Vector2, to: Vector2) -> float:
	var q := PhysicsRayQueryParameters2D.create(p.global_position + from, p.global_position + to, p.collision_mask, [p.get_rid()])
	return 1.0 if p.get_world_2d().direct_space_state.intersect_ray(q) else 0.0

func nearest(p: Node2D, group: Node) -> Vector2:
	var best := Vector2(300, 0)
	for n in group.get_children():
		var d: Vector2 = n.global_position - p.global_position
		if n.visible and d.length() < best.length(): best = d
	return best / 150.0

## What the network "sees": 12 numbers.
func sense(p: CharacterBody2D, level: Node) -> Array:
	var slime := nearest(p, level.get_node("Enemies"))
	var coin := nearest(p, level.get_node("Coins"))
	return [1.0, float(p.is_on_floor()), p.velocity.x / 130.0, p.velocity.y / 300.0,
		slime.x, slime.y, coin.x, coin.y,
		ray(p, Vector2(20, 0), Vector2(20, 50)), ray(p, Vector2(48, 0), Vector2(48, 50)),
		ray(p, Vector2(0, -5), Vector2(24, -5)), p.global_position.x / 1000.0]

func press(action: String, down: bool) -> void:
	if down: Input.action_press(action)
	else: Input.action_release(action)

func play(genome: Dictionary, show := false) -> Dictionary:
	var level: Node = load("res://game.tscn").instantiate()
	root.add_child(level)
	if show:
		var layer := CanvasLayer.new()
		var view := View.new()
		view.genome = genome
		layer.add_child(view)
		level.add_child(layer)
	var p: CharacterBody2D = level.get_node("Player")
	var shape: Node = p.get_node("CollisionShape2D")
	var best_x := p.global_position.x
	var best := 0.0
	var stale := 0
	var out := [0.0, 0.0, 0.0]
	var jumping := false
	for frame in 1800:  # 30 s limit
		if frame % 4 == 0:
			out = neat.think(genome, sense(p, level))
			jumping = out[2] > 0 and not jumping  # release so it can jump again
		press("move_left", out[0] > 0)
		press("move_right", out[1] > 0)
		press("jump", jumping)
		await physics_frame
		if not is_instance_valid(shape) or shape.is_queued_for_deletion(): break
		best_x = max(best_x, p.global_position.x)
		var score: float = best_x + 20.0 * level.get_node("Game Manager").score
		stale = 0 if score > best + 1 else stale + 1
		best = max(best, score)
		if stale > 180: break  # stuck for 3 s
	var coins: int = level.get_node("Game Manager").score
	for a in ["move_left", "move_right", "jump"]: press(a, false)
	Engine.time_scale = 1.0
	level.free()
	await physics_frame
	return {"fitness": best_x + 20.0 * coins, "distance": best_x, "coins": coins}

func train(mode: String, tag: String) -> void:
	var population := []
	for i in POP: population.append(neat.new_genome())
	var log_file := FileAccess.open("res://neat/log_%s_%s.csv" % [mode, tag], FileAccess.WRITE)
	log_file.store_line("generation,best,mean,species,best_so_far")
	var champion := 0.0
	for gen in GENERATIONS:
		var scored := []
		var total := 0.0
		for g in population:
			var r := await play(g)
			r["genome"] = g
			total += r.fitness
			scored.append(r)
		scored.sort_custom(func(x, y): return x.fitness > y.fitness)
		if scored[0].fitness > champion:
			champion = scored[0].fitness
			FileAccess.open("res://neat/best_%s_%s.json" % [mode, tag], FileAccess.WRITE).store_string(JSON.stringify(scored[0].genome))
		if mode == "neat":
			population = neat.next_generation(scored)
		else:  # control: no learning
			population = range(POP).map(func(_i): return neat.new_genome())
		log_file.store_line("%d,%.1f,%.1f,%d,%.1f" % [gen + 1, scored[0].fitness, total / POP, neat.species.size(), champion])
		log_file.flush()
