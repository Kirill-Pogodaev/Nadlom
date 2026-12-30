extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.start(3)
	game.demo=true
	var ship=game.ship
	var player=game.player
	player.global_position=ship.hull.to_global(Vector3(-9.,-1.20,.68))
	player.rotation.y=0.
	await physics_frame
	for i in 12:
		game.move_player(1./60.,0.,1.,["Действие","none"])
	var early=game.ladder_hold!=null
	player.global_position=ship.hull.to_global(Vector3(-9.,-1.20,.03))
	player.velocity=Vector3.ZERO
	var start=player.position.y
	for i in 70:
		game.move_player(1./60.,0.,1.,["Действие","none"])
	var climbed=player.position.y-start
	var held=game.ladder_hold!=null
	for i in 18:
		game.move_player(1./60.,0.,0.,["Действие","none"])
	var still=player.position.y<start+climbed+.05
	for i in 40:
		game.move_player(1./60.,0.,-1.,["Действие","none"])
	var descended=player.position.y<start+climbed-.20
	print("LADDER early=",early," climbed=",climbed," held=",held," still=",still," descended=",descended," end=",player.position.y," start=",start)
	game.release_world()
	game.free()
	quit(0 if not early and climbed>.35 and held and still and descended else 1)
