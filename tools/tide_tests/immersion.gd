extends SceneTree
var g
var s
var c
var checks=0
var bad=0
func _initialize():call_deferred("run")
func check(flag:bool,label:String):
	checks+=1
	if not flag:bad+=1
	print("CHECK ",label," ",flag)
func eye(p):
	c.global_position=s.hull.to_global(p)
	g.update_immersion()
	return g.underwater
func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=2
	g.fluid_particle_limit=320
	g.start(3)
	s=g.ship
	c=g.camera
	c.top_level=true
	var h=s.hold
	g.toggle_sim_pause()
	check(not eye(Vector3(0.,-.45,3.8)),"dry compartment below sea level")
	var count=0
	for k in 16:
		for j in 40:
			for i in 150:
				var p=Vector3((i-74.5)*.24,-1.34+.20*k,(j-19.5)*.23)
				if h.put(p,Vector3.ZERO):count+=1
	check(count==96000,"96000 particles frozen")
	var state=h.state.duplicate()
	var t0=Time.get_ticks_usec()
	check(eye(Vector3(0.,-.57,0.)),"first wet eye")
	var idx=h.paused_index
	var us=Time.get_ticks_usec()-t0
	t0=Time.get_ticks_usec()
	var wet=0
	var old_hits=0
	for i in 320:
		var p=Vector3(10.*sin(.055*i),-.69+.5*sin(.073*i),3.7*cos(.034*i))
		if eye(p):wet+=1
		var point=s.hull.to_global(p)
		s.surface_at(point)
	var probe=Time.get_ticks_usec()-t0
	# Previous paused eye estimate, sampled at the identical 320 poses.
	for i in 320:
		var p=Vector3(10.*sin(.055*i),-.69+.5*sin(.073*i),3.7*cos(.034*i))
		for j in range(0,count,maxi(1,count/450)):
			var d=h.position(j)-p
			if absf(d.y)<1.2 and d.x*d.x+d.z*d.z<h.spacing*h.spacing*2.4 and d.y*1.8+h.spacing*.83>.08:
				old_hits+=1
				break
	print("METRIC first_us=",us," total_320_us=",probe," old_wet=",old_hits," new_wet=",wet)
	check(wet==320 and idx==h.paused_index,"all 320 wet samples, single index")
	check(h.task_id==-1 and state==h.state,"no simulation or mutation during pause")
	s.hull.basis=Basis(Vector3.RIGHT,.63).scaled(Vector3.ONE*1.8)
	check(eye(Vector3(-2.,-.75,-.53)),"rolled hold")
	check(not eye(Vector3(20.,1.,0.)),"air pocket remains clear")
	s.hull.basis=Basis.IDENTITY.scaled(Vector3.ONE*1.8)
	var dry_ok=true
	for i in 25:
		if eye(Vector3(-5.+i*.35,1.99,2.)):dry_ok=false
	check(dry_ok,"above liquid stays dry")
	check(eye(Vector3(0.,-.9,5.6)) and g.sea_boundary.mode==2,"ocean immersion")
	check(eye(Vector3(0.,-.8,4.36)) and g.sea_boundary.mode==1,"ocean to flooded hold")
	h.pump(count)
	check(not eye(Vector3(0.,-.8,4.36)) and h.paused_index==null,"dry after drain")
	g.toggle_sim_pause()
	check(h.paused_index==null and not g.sim_paused,"resume frees pause index")
	g.start(6)
	s=g.ship
	c=g.camera
	c.top_level=true
	var env=g.get_world_3d().environment
	var color=env.fog_light_color
	var den=env.fog_density
	var energy=env.ambient_light_energy
	check(eye(Vector3(0.,-2.,7.)),"storm sea")
	check(not eye(Vector3(0.,3.,7.)) and color==env.fog_light_color and is_equal_approx(den,env.fog_density) and is_equal_approx(energy,env.ambient_light_energy),"storm fog fully restored")
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("FINAL ",checks," checks, failures ",bad," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
