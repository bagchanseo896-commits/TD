# PROTOTYPE - NOT FOR PRODUCTION
## Headless check of the sigil recogniser: each sigil drawn wobbly, at other sizes, from other starts, must be
## recognised as itself. Run: godot --headless --path .. -s res://cleave/test_sigils.gd
extends SceneTree

const Sigils := preload("res://cleave/Sigils.gd")

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ok := 0
	var all := 0
	var worst := {}
	for k in Sigils.ORDER:
		for trial in 40:
			var base := Sigils.resample(Sigils.shape(k), 80)
			var line := PackedVector2Array()
			var sx := rng.randf_range(150, 400)
			var sy := sx * rng.randf_range(0.75, 1.3)
			var ph := rng.randf() * TAU
			for i in base.size():
				var q := base[i]
				var wob := Vector2(sin(i * 0.3 + ph), cos(i * 0.23 + ph)) * 0.04
				line.append(Vector2(300, 300) + Vector2((q.x + wob.x + rng.randf_range(-0.015, 0.015)) * sx, (q.y + wob.y + rng.randf_range(-0.015, 0.015)) * sy))
			if Sigils.CLOSED.has(k):   # start somewhere else round it
				var sh := rng.randi() % line.size()
				var l2 := PackedVector2Array()
				for i in line.size():
					l2.append(line[(i + sh) % line.size()])
				line = l2
			if rng.randf() < 0.5:
				line.reverse()
			var r := Sigils.recognise(line)
			all += 1
			if r["best"] == k:
				ok += 1
				worst[k] = minf(worst.get(k, 1.0), r["score"])
			else:
				print("MISS %s -> %s %s" % [k, r["best"], str(r["scores"])])
	# scribbles must not pass as anything with a good score
	var junk := 0
	for trial in 30:
		var line := PackedVector2Array()
		var p := Vector2(300, 300)
		for i in 30:
			p += Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40))
			line.append(p)
		if Sigils.recognise(line)["score"] >= 0.62:
			junk += 1
	print("SIGILS recognised %d/%d  lowest score %s  scribbles passing %d/30" % [ok, all, str(worst), junk])
	quit(0 if ok == all else 1)
