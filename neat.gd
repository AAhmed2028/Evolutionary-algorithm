## NEAT: networks evolve their weights AND their structure.
extends RefCounted
const INPUTS := 12   # nodes 0-11
const OUTPUTS := 3   # nodes 12-14: left, right, jump
var rng := RandomNumberGenerator.new()
var innovations := {}  # "from>to" -> id, so matching genes line up in crossover
var next_node := INPUTS + OUTPUTS
var species := []      # representative genomes
var threshold := 1.5

func new_genome() -> Dictionary:
	var g := {"nodes": {}, "conns": {}}  # node id -> layer position 0..1
	for i in INPUTS: g.nodes[i] = 0.0
	for i in OUTPUTS: g.nodes[INPUTS + i] = 1.0
	for i in 6: add_connection(g)
	return g

func add_gene(g: Dictionary, a: int, b: int, w: float) -> void:
	var key := "%d>%d" % [a, b]
	if not innovations.has(key): innovations[key] = innovations.size()
	g.conns[innovations[key]] = {"a": a, "b": b, "w": w, "on": true}

func add_connection(g: Dictionary) -> void:
	var ids: Array = g.nodes.keys()
	for attempt in 20:
		var a: int = ids[rng.randi() % ids.size()]
		var b: int = ids[rng.randi() % ids.size()]
		if g.nodes[a] < g.nodes[b]:  # feed-forward only
			add_gene(g, a, b, rng.randf_range(-2, 2))
			return

func add_node(g: Dictionary) -> void:
	if g.conns.is_empty(): return
	var c: Dictionary = g.conns.values()[rng.randi() % g.conns.size()]
	c.on = false
	var n := next_node
	next_node += 1
	g.nodes[n] = (g.nodes[c.a] + g.nodes[c.b]) / 2.0
	add_gene(g, c.a, n, 1.0)
	add_gene(g, n, c.b, c.w)

func mutate(g: Dictionary) -> void:
	for c in g.conns.values():
		if rng.randf() < 0.8:
			c.w = clamp(c.w + rng.randfn(0, 0.4), -5.0, 5.0)
	if rng.randf() < 0.3: add_connection(g)
	if rng.randf() < 0.08: add_node(g)

## a is the fitter parent: child keeps its structure, mixes matching weights.
func crossover(a: Dictionary, b: Dictionary) -> Dictionary:
	var child := {"nodes": a.nodes.duplicate(), "conns": a.conns.duplicate(true)}
	for id in child.conns:
		if b.conns.has(id) and rng.randf() < 0.5:
			child.conns[id].w = b.conns[id].w
	return child

## How different two genomes are (decides species).
func distance(a: Dictionary, b: Dictionary) -> float:
	var same := 0
	var diff := 0.0
	for id in a.conns:
		if b.conns.has(id):
			same += 1
			diff += abs(a.conns[id].w - b.conns[id].w)
	var unmatched: int = a.conns.size() + b.conns.size() - 2 * same
	return float(unmatched) / max(a.conns.size(), b.conns.size(), 1) + 0.4 * diff / max(same, 1)

func think(g: Dictionary, inputs: Array) -> Array:
	var value := {}
	for i in INPUTS: value[i] = inputs[i]
	var order: Array = g.nodes.keys()
	order.sort_custom(func(x, y): return g.nodes[x] < g.nodes[y])
	for n in order:
		if n < INPUTS: continue
		var total := 0.0
		for c in g.conns.values():
			if c.on and c.b == n: total += value.get(c.a, 0.0) * c.w
		value[n] = tanh(total)
	return [value[12], value[13], value[14]]

## scored is sorted best first and each entry has .genome and .fitness
func next_generation(scored: Array) -> Array:
	var groups := []
	for s in species: groups.append([])
	for entry in scored:
		var placed := false
		for i in species.size():
			if distance(entry.genome, species[i]) < threshold:
				groups[i].append(entry)
				placed = true
				break
		if not placed:
			species.append(entry.genome)
			groups.append([entry])
	groups = groups.filter(func(m): return not m.is_empty())
	species = groups.map(func(m): return m[0].genome)
	threshold = max(0.5, threshold + (0.1 if species.size() > 8 else -0.1))
	var shares := groups.map(func(m): return m.reduce(func(t, e): return t + e.fitness, 0.0) / m.size())
	var total: float = shares.reduce(func(t, s): return t + s, 0.0)
	var children := [scored[0].genome]  # elitism
	while children.size() < scored.size():
		var pick := rng.randf() * total
		var i := 0
		while i < groups.size() - 1 and pick > shares[i]:
			pick -= shares[i]
			i += 1
		var pool: Array = groups[i].slice(0, max(1, groups[i].size() / 3))
		var p: Dictionary = pool[rng.randi() % pool.size()]
		var q: Dictionary = pool[rng.randi() % pool.size()]
		if q.fitness > p.fitness:
			var t := p
			p = q
			q = t
		var child := crossover(p.genome, q.genome)
		mutate(child)
		children.append(child)
	return children
