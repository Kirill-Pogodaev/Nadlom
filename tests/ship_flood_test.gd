extends SceneTree
func _initialize(): call_deferred("run")

func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.fluid_particle_limit=105
	game.fluid_hz=20
	game.start(3)
	game.demo=true
	var ship=game.ship
	var hold=ship.hold
	var door=ship.interior.doors[0]
	ship.interior.toggle_door(door)
	for frame in 35: await physics_frame
	var d=hold.spacing
	for i in 6:
		for j in 3:
			for k in 4: hold.put(Vector3(-12.54+i*d,-1.17+j*d,.9+k*d),Vector3(1,0,0))
	ship.breached=true
	for i in 60: ship.step(.05)
	print("CLOSED ",ship.water_volume," particles ",hold.count)
	if ship.water_volume[1]>.01 or hold.count!=72: 
		quit(1)
		return
	ship.interior.toggle_door(door)
	for frame in 35: await physics_frame
	for i in 80: ship.step(.05)
	print("OPEN ",ship.water_volume," particles ",hold.count)
	if ship.water_volume[1]<.1 or hold.count!=72: 
		quit(1)
		return
	var sum_kg=0.
	for v in ship.water_volume: sum_kg+=v*1000.
	if absf(sum_kg-hold.entered)>.1 or not ship.hull.position.is_finite(): 
		quit(1)
		return
	print("PASS door transfer, mass ",sum_kg)
	game.release_world()
	game.free()
	OS.delay_msec(100)
	quit()
