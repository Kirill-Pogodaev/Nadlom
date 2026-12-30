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
	var point=ship.hull.to_global(Vector3(-9.,-.8,3.55))
	ship.damage(point,5.2,Vector3.ZERO,true)
	var count=0
	for list in ship.holes: count+=list.size()
	assert(count>0)
	for i in 300: ship.step(1./30.)
	print("DAMAGE_FLOOD_PASS holes=",count," bays=",ship.water," y=",ship.hull.position.y)
	assert(ship.flooded>0. and not ship.sinking)
	assert(ship.water_volume[0]>0. and ship.water_volume[2]>0.)
	game.release_world()
	game.free()
	OS.delay_msec(100)
	quit()
