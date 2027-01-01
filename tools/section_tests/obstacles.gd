extends SceneTree
# Compare with the exact previous contact solver (see obstacles.py).
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	var bad=0
	for level in [3,6]:
		g.start(level)
		var s=g.ship
		seed(229)
		var contacts=0
		for i in 2000:
			var o=s.obstacles[randi()%s.obstacles.size()]
			var p=o[1]+Vector3(randf_range(-43,43),0.,randf_range(-43,43))
			p.y=randf_range(-4.,2.)
			var u=Vector3(randf_range(-8,8),0.,randf_range(-8,8))
			var v=Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))
			var a=randf_range(-.25,.25) if i%2 else randf_range(-PI,PI)
			if i%10==0:a=PI*.5+randf_range(-.01,.01)
			s.orient=Basis.from_euler(Vector3(a,randf_range(-PI,PI),randf_range(-.5,.5)))
			var cog=p+s.orient*Vector3(1.,-.8,0.)
			var inertia=Vector3(82500000.,250000000.,200000000.)
			s.crash_cooldown=10.
			s.pos=p
			s.lin_vel=u
			s.ang_vel=v
			s.reference_obstacles(1.8,cog,3200000.,inertia)
			var old=[s.pos,s.lin_vel,s.ang_vel]
			if s.pos!=p:contacts+=1
			s.pos=p
			s.lin_vel=u
			s.ang_vel=v
			s.resolve_obstacles(1.8,cog,3200000.,inertia)
			if old!=[s.pos,s.lin_vel,s.ang_vel]:
				bad+=1
				if bad<4:printerr("MISMATCH ",i," ",p," ",s.orient," ",old," ",s.pos)
		print("COLLISION map ",level," cases 2000 obstacles ",s.obstacles.size()," contacts ",contacts," mismatches ",bad)
		g.leave()
		for q in 6:await process_frame
	g.free()
	for q in 6:await process_frame
	print("DONE ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(1 if bad else 0)
