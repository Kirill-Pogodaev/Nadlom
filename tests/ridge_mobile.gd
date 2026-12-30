extends SceneTree
var g
var m
var issues=[]
func tap(p):
	g.tap(1,p,true)
	g.tap(1,p,false)
func check(ok,msg):
	if not ok:
		issues.append(msg)
		push_error(msg)
func _initialize():call_deferred("run")
func walk(target):
	for n in 600:
		var delta=target-g.player.position
		delta.y=0
		if delta.length()<.22:
			g.hud.axes=Vector2.ZERO
			return true
		g.player.rotation.y=atan2(-delta.x,-delta.z)
		g.hud.axes=Vector2.UP
		await physics_frame
	print("Stuck ",target," ",g.player.position)
	return false
func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.select_platform(false)
	for id in [7,8,9]:
		g.menu(1)
		await process_frame
		await g.load_map(id)
		for j in 15:await physics_frame
		m=g.mission
		print("Touch map ",id," ",m.title," ",g.player.position)
		tap(g.hud.pause_pos)
		check(not g.active,"pause")
		g.resume()
		if id==7:
			for s in [34,52,78]:
				check(await walk(m.rail(s)),"walk %d"%s)
			tap(g.hud.use_pos)
			for s in [86,92,98,104]:
				check(await walk(m.rail(s)),"walk to deposit")
				tap(g.hud.use_pos)
			print("Charges ",m.attached.size())
			check(m.attached.size()==4,"attach")
			tap(m.slot_rect(g.hud,1).get_center())
			tap(g.hud.fire_pos)
			await physics_frame
			await physics_frame
			check(m.fuse>0,"ignite")
			# Test the close-range failure using the real physics loop.
			for i in 310:await physics_frame
			check(m.failed and not g.active,"death screen")
			print("Fail ",m.failed)
		if id==8:
			check(await walk(m.SHELF),"walk to shelf")
			tap(g.hud.use_pos)
			check(m.phase==1,"take")
			await walk(Vector3(0,-1.,0.))
			var d=g.camera.global_position.direction_to(m.targets[2].node.position+Vector3.UP*2.)
			g.player.rotation.y=atan2(-d.x,-d.z)
			g.pitch=asin(d.y)
			g.tap(1,g.hud.fire_pos,true)
			for j in 60:await physics_frame
			g.tap(1,g.hud.fire_pos,false)
			check(m.comets.size()>0 and m.targets.size()==5,"in flight")
			for j in 105:await physics_frame
			print("Targets ",m.targets.size())
			check(m.targets.size()==4,"touch shot")
		if id==9:
			g.tap(0,g.hud.base,true)
			g.swipe(0,g.hud.base+Vector2.UP*96,Vector2.UP*96)
			for j in 390:await physics_frame
			print("Race ",m.trucks[0].obj.position)
			check(-m.trucks[0].obj.position.z>21,"touch drive")
			g.tap(1,g.hud.jump_pos,true)
			for j in 150:await physics_frame
			print("Brake ",m.trucks[0].v," ",g.hud.roles)
			check(m.trucks[0].v.length()<.2,"touch brake")
		g.leave()
		await process_frame
	print("ISSUES ",issues)
	m=null
	g.free()
	g=null
	await create_timer(1.).timeout
	quit(issues.size())
