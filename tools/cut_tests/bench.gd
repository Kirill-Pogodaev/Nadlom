extends SceneTree
func _initialize():call_deferred("run")
func run():
	var args=OS.get_cmdline_user_args()
	var wet=int(args[1])
	seed(627)
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=8
	g.fluid_hz=30
	g.fluid_particle_limit=320
	g.start(3)
	var s=g.ship
	var h=s.hold
	for j in 12:await physics_frame
	var file=FileAccess.open(args[0],FileAccess.WRITE)
	file.store_line("i,panels,loose,cut,changed,scan,holes,slots,topology_us,total_damage_us,ports_us,step_us,dispatch_us,end_us,burst_us,wall_us,scan_us,wait_us,water,hash")
	for i in wet:
		var j=(i*1877)%5700
		h.put(Vector3((j%150-74.5)*.239,-1.32+(i/5700)*.22,(j/150-18.5)*.236),Vector3(.25,0,.03))
	seed(314)
	var n=16 if wet else 60
	for i in n:
		for k in 5:await physics_frame
		var point=s.hull.to_global(Vector3(-9.+(i%10)*2.+[-.6,.27,.68][i/20],1.28 if i%20<10 else .6,5.095))
		# Each wet trial starts one job immediately before the cut.
		if wet:
			h.step_async(s,1./30.)
			h.elapsed=0.
		var old=g.fracture.stats.cut
		s.top_us=0
		s.port_us=0
		s.wall_us=0
		s.scan_us=0
		h.wait_us=0
		var t0=Time.get_ticks_usec()
		s.damage(point,.18,Vector3.FORWARD,false)
		var t1=Time.get_ticks_usec()
		var dirty=int(s.portals_dirty)
		s.step(1./60.)
		var t2=Time.get_ticks_usec()
		g.fluid.step(1./60.)
		g.fracture.step_bending(1./60.)
		var t3=Time.get_ticks_usec()
		await physics_frame
		var t4=Time.get_ticks_usec()
		var waiting=h.wait_us
		if h.task_id!=-1:h._apply_completed()
		var digest=[]
		for b in s.panels:digest.append([b.transform,b.get_meta("size"),b.get_meta("kind")])
		file.store_csv_line(PackedStringArray([i,s.panels.size(),g.fracture.stats.released,g.fracture.stats.cut,g.fracture.stats.cut-old,dirty,s.portals.size(),s.draws.owners.size(),s.top_us,t1-t0,s.port_us,t2-t1,t3-t2,t4-t3,t4-t0,s.wall_us,s.scan_us,waiting,h.count,hash([digest,s.portals,h.walls])]))
		if i==0 or i==n-1:print("sample ",i," panels ",s.panels.size()," us ",[s.top_us,t1-t0,s.port_us,t2-t1,t4-t0]," stats ",g.fracture.stats)
	file.close()
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("clean ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
