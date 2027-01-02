extends SceneTree
# Drive the same cut sequence at fixed simulation times. Join in the harness
# so every variant receives exactly one water result per pair of ticks.
class TimedGame:
	extends "res://main.gd"
	var game_us=0
	func _physics_process(dt):
		var start=Time.get_ticks_usec()
		super._physics_process(dt)
		game_us+=Time.get_ticks_usec()-start
var phys=0
func _initialize():call_deferred("run")
func onphysics():phys=Time.get_ticks_usec()
func barrier(label):
	print("BLOCK ",label)
	if OS.read_string_from_stdin().strip_edges()!="1":quit(3)
func run():
	var args=OS.get_cmdline_user_args()
	var wet=int(args[1])
	var duration=int(args[2])
	var f=FileAccess.open(args[0]+".csv",FileAccess.WRITE)
	f.store_line("tick,wall,phys,game,ship,flow,draw,bend,join,pack,apply,pairs,step,water,n,active,held,sleep,near,contacts,releases,panels,objects,deck")
	Engine.max_fps=0
	physics_frame.connect(onphysics)
	barrier("setup-0")
	var g=TimedGame.new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.fluid_quality=1
	g.fluid_threads=2
	g.fluid_hz=30
	g.fluid_particle_limit=320
	g.start(3)
	for j in 35:await process_frame
	var s=g.ship
	var h=s.hold
	var flow=g.fluid
	var points=[Vector3(3.,2.,2.8),Vector3(-3.,2.,2.8),Vector3(-7.,2.,-2.8),Vector3(7.,2.,-2.8),Vector3(0.,2.8,0.),Vector3(10.,2.,2.7),Vector3(-11.,2.,2.7),Vector3(3.,.4,-2.)]
	var stats=[0,0,0,0,0]
	var frames=[]
	var replies=0
	var last=Time.get_ticks_usec()
	for i in duration:
		if i==duration-240 or i>duration-240 and i%20==0:
			barrier(str(wet)+"-"+str((i-duration+240)/20))
			last=Time.get_ticks_usec()
		if i<points.size()*15 and i%15==0:
			seed(2314+i)
			s.damage(s.hull.to_global(points[i/15]),5.5,Vector3.ZERO,true)
		if i==120 and wet:
			for k in 24048:
				var j=(k*1877)%5700
				h.put(Vector3((j%150-74.5)*.239,-1.32+(k/5700)*.22,(j/150-18.5)*.236),Vector3(.25,0,.03))
		g.game_us=0
		await process_frame
		var now=Time.get_ticks_usec()
		var step=0
		var pair=0
		if h.task_id!=-1:
			h._apply_completed()
			step=h.last_us
			pair=h.state[63]
			replies+=1
		var end=Time.get_ticks_usec()
		if i%30==29:
			stats=[0,0,0,0,0]
			for r in g.scraps:
				if not is_instance_valid(r) or not r.transform.is_finite():quit(2);return
				if r.freeze:stats[1]+=1
				elif r.sleeping:stats[2]+=1
				else:
					stats[0]+=1
					if r.linear_velocity.length_squared()<.0004 and r.angular_velocity.length_squared()<.01:stats[3]+=1
				if r.get_contact_count()>0:stats[4]+=1
			if i%120==119:print("MARK ",i+1," bodies=",g.scraps.size()," active/held/sleep/near/contacts ",stats," water=",h.count," replies=",replies," released=",flow.deck.releases," nodes=",get_node_count())
		var m=g.debris_meter
		var row=[i+1,end-last,now-phys,g.game_us,m.vessel_us,flow.step_us,g.fracture.draw_us,m.bend_us,end-now,flow.pack_us,flow.apply_us,pair,step,h.count,g.scraps.size()]+stats+[flow.deck.releases,s.panels.size(),PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS),flow.deck_us if "deck_us" in flow else 0]
		f.store_csv_line(PackedStringArray(row))
		last=Time.get_ticks_usec()
	barrier("finish-0")
	f.close()
	g.leave()
	g.free()
	for k in 5:await process_frame
	print("DONE ",replies," orphans ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
