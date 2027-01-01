extends SceneTree

func _initialize(): call_deferred("run")

func walk(game, frames:int, forward:float):
	game.hud.axes=Vector2(0,-forward)
	for i in frames:
		await physics_frame
		game.move_player(1./60.,0.,forward,["Действие","none"])

func run():
	var game=load("res://main.gd").new()
	root.add_child(game)
	await process_frame
	game.start(3)
	game.demo=true
	game.player.rotation.y=0.
	game.player.position=Vector3(4.5,2.04,7.45)
	await walk(game,12,0.)
	await walk(game,120,.8)
	print("After 120 frames ",game.player.position," (replay of player_steps)")
	await walk(game,80,.8)
	var deck=game.player.position
	var boarded=deck.z< -4.0 and deck.y>=3.55 and game.player.is_on_floor()

	game.ground(Vector3(14.,2.05,13.),Vector3(2.,.10,1.),"969490")
	game.ground(Vector3(14.,2.51,10.5),Vector3(2.,1.02,1.),"969490")
	game.player.position=Vector3(14.,2.03,15.)
	game.player.velocity=Vector3.ZERO
	await walk(game,12,0.)
	await walk(game,85,.8)
	var obstacle=game.player.position
	var steps_ok=obstacle.z>10.9 and obstacle.z<12.
	print("Gangway ",deck," boarded=",boarded," low ledge passed and tall wall blocked=",steps_ok," at ",obstacle)
	game.release_world()
	game.free()
	OS.delay_msec(100)
	quit(0 if boarded and steps_ok else 1)
