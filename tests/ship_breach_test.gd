extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.start(3)
	game.demo=true
	var ship=game.ship
	seed(2314)
	ship.breach(Vector3(-12.,-.71,3.55),Vector3(2.,1.3,.2))
	for i in 1800:
		ship.step(1./30.)
		if i%150==149: print(i," count=",ship.hold.count," water=",ship.water," time(us)=",ship.hold.last_us," roll=",ship.roll," height=",ship.hull.position.y)
	print("BREACH water=",ship.water," volume=",ship.water_volume," y=",ship.hull.position.y," roll=",ship.roll," trim=",ship.trim)
	assert(ship.water_volume[0]>10.)
	assert(ship.water_volume[1]>0.)
	assert(ship.hull.position.y<-.1)
	game.release_world()
	game.free()
	OS.delay_msec(100)
	quit()
