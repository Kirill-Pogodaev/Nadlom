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
	seed(2314)
	for x in [-11.,-7.,-3.,1.,5.,9.,11.]:
		ship.damage(ship.hull.to_global(Vector3(x,-.65,ship.beam(x))),5.2,Vector3.ZERO)
	var high=0
	for i in 2500:
		ship.step(.05)
		high=maxi(high,ship.hold.count)
		if i%100==99: print(i," particles=",ship.hold.count," y=",ship.hull.position.y," roll=",ship.roll," wet=",ship.water)
		if not ship.hull.transform.is_finite() or ship.hold.state[11]<0:
			quit(1)
			return
		if ship.settled: break
	var error=absf(ship.hold.entered-ship.hold.drained-ship.hold.parcel*ship.hold.count)/maxf(1.,ship.hold.entered)
	print("progressive max_count=",high," relative_error=",error," sinking=",ship.sinking," y=",ship.hull.position.y," settled=",ship.settled)
	var ok=ship.settled and error<.001
	game.release_world()
	game.free()
	OS.delay_msec(100)
	quit(0 if ok else 1)
