extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.start(3)
	game.demo=true
	var ship=game.ship
	var panels=ship.panels.keys()
	ship.release_islands()
	for b in panels:
		if not ship.panels.has(b): print("LOOSE ",b.position," ",b.get_meta("size"))
	var missing=0
	for x in [-13.85,-13.1,-12.1,-11.,10.3,11.,12.1,13.,13.85]:
		for frac in [-.86,0.,.86]:
			for y in [-1.50,.31,1.90]:
				var point=Vector3(x,y,frac*ship.beam(x))
				var found=false
				for b in ship.panels:
					var s=b.get_meta("size")
					if AABB(-s*.5,s).grow(.001).has_point(b.transform.affine_inverse()*point):
						found=true
						break
				if not found: missing+=1
	print("MISSING ",missing," LOOSE ",panels.size()-ship.panels.size())
	var loose=panels.size()-ship.panels.size()
	game.release_world()
	game.free()
	quit(1 if missing or loose else 0)
