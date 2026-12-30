extends SceneTree
# godot --headless --fixed-fps 60 --script res://tests/ridge_test.gd
var g
var m
var issues=[]
func _initialize():call_deferred("run")
func check(test,msg):
	if not test:
		issues.append(msg)
		push_error(msg)

func begin(level):
	g.start(level)
	m=g.mission
	g.demo=true
	await physics_frame
	await physics_frame

func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=0
	g.menu(1)
	print("menu ",g.ui.get_child_count())
	await begin(7)
	g.demo=false
	g.hud.axes=Vector2.UP
	for i in 370:await physics_frame
	print("Mine walk ",g.player.position)
	check(g.player.position.z< -27.,"mine entrance blocked")
	g.hud.axes=Vector2.ZERO
	g.demo=true
	for i in 2:
		if i:await begin(7)
		g.player.position=m.CRATE
		g.interact()
		check(m.inventory==4,"stock")
		for j in 4:
			g.player.position=m.rail(86+6*j)
			g.interact()
		check(m.attached.size()==4,"cross")
		m.select(1)
		g.fire()
		check(m.fuse>0,"lighter")
		if i==1:g.player.position=m.rail(74)
		for _j in 251:m.step(1./60)
		if i==0:
			check(m.shock>0,"shock")
			for _j in 40:
				if not m.ended:m.step(1./60)
			check(m.failed and not g.active,"mine death")
			continue
		check(g.scraps.size()>=192,"rock chunks")
		for j in 100:await physics_frame
		for j in 4:
			var b=m.ore[0]
			print("ore ",b.position)
			g.player.position=b.position
			g.interact()
			g.player.position=m.cart.position
			g.interact()
		check(m.loaded==4,"cart load")
		g.interact()
		for j in 690:m.move_special(1./60,0,1)
		check(m.pulling and absf(m.at-39)<.15,"blocked cart")
		print("switch ",m.at," ",m.action())
		g.interact()
		for j in 670:
			if not m.ended:m.move_special(1./60,0,1)
		check(m.complete and not g.active,"mine finish")
	print("mine done")
	for mode in 4:
		await begin(8)
		g.player.position=m.SHELF
		g.interact()
		check(m.phase==1 and m.allies.size()==1,"pickup")
		if mode==0:
			for i in 10:m.take_hit()
			check(m.hp==0 and m.failed and not g.active,"death")
			continue
		g.camera.position=Vector3.UP*1.62
		g.player.position=Vector3(0,-1.,0.)
		for i in 13:
			if m.targets.is_empty():break
			g.camera.look_at(m.targets[0].node.position+Vector3.UP*1.6)
			var old=m.targets.size()
			g.fire()
			check(m.comets.size()==1 and old==m.targets.size(),"flight begins before impact")
			for frame in 205:
				m.advance_comets(1./60)
				if m.comets.is_empty():break
			print("comet ",i," left ",m.targets.size()," scraps ",g.scraps.size())
			await physics_frame
		check(m.targets.is_empty() and m.phase==2,"targets")
		g.player.position=m.SEAT
		g.interact()
		m.step(.016)
		check(m.phase==3,"mount")
		var prev=m.plane.position
		m.elapsed+=4.
		m.move_planes(.01)
		check(m.plane.position.distance_to(prev)>40,"air patrol")
		m.elapsed=0.
		m.move_planes(.01)
		for i in 17:
			if m.falling:break
			var family=["","Motor","Left","Right"][mode]
			var pieces=m.plane.get_children().filter(func(o):return o is MeshInstance3D and not o.is_queued_for_deletion() and String(o.get_meta("vehicle_zone","")).begins_with(family))
			pieces.sort_custom(func(a,b):return a.get_aabb().get_volume()<b.get_aabb().get_volume())
			if pieces.is_empty():break
			var part=pieces.back()
			m.step(.12)
			g.camera.look_at(part.global_position)
			g.fire()
			print("hits ",m.strikes)
			await physics_frame
		check(m.falling and m.burning==(mode==1),"plane outcome %d"%mode)
		for j in 260:
			if not m.ended:m.step(1./60)
		check(m.complete,"field end %d"%mode)
	print("field done")
	await begin(9)
	m.step(.016)
	m.drive(.016,0,1)
	check(m.trucks[0].obj.position.z==0,"countdown")
	var testcar=m.trucks[0]
	for section in m.obstacles.values():
		var loose=section.filter(func(r):return r[2]=="Fence")
		if loose.size():
			var count=g.fracture.stats.chips
			m.scatter_wood(loose[0],Vector2.UP)
			check(g.fracture.stats.chips>count and loose[0][1]<0,"break fence")
			break
	var before=g.scraps.size()
	for i in 7:
		testcar.lock=0
		m.hit(testcar,21.,Vector2.RIGHT)
		if i==0:print("truck chips ",g.scraps.size()-before);check(g.scraps.size()-before>10,"chip panel")
	m.count_in=0.
	m.drive(.016,0,0)
	check(testcar.missing>0,"tire detached")
	for i in 75:
		if not m.ended:m.drive(1./60,0,0)
	check(m.failed,"wreck")
	await begin(9)
	var player=m.trucks[0]
	for j in 12900:
		var ai=m.rival(player)
		m.step(1./60)
		m.drive(1./60,ai.x,1.)
		if j%600==0:
			print("race ",int(m.timer)," ",m.trucks.map(func(t):return [int(-t.obj.position.z),int(t.v.length()),t.hp]))
		if m.ended:break
		if j%5==0:await physics_frame
	print("race results ",m.trucks.map(func(t):return [t.finish,t.hp]))
	check(player.finish>=120.,"finish and time")
	print("ISSUES ",issues)
	m=null
	g.free()
	g=null
	await create_timer(1.).timeout
	quit(issues.size())
