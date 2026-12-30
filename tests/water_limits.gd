extends SceneTree
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	for n in [105,150,220,320]:
		g.fluid_particle_limit=n
		g.start(3)
		var s=g.ship
		var h=s.hold
		print("start ",h.capacity," portals ",s.portals.size())
		for i in 200:
			h.put(Vector3(-2+i%10*.27,-1.25+int(i/50)*.29,-1+int(i/10)%5*.29),Vector3.ZERO)
		h.step_async(s,.04)
		for cap in g.HOLD_COUNTS:
			if cap>h.capacity:
				h.set_capacity(cap)
				h.step_async(s,.04)
		if h.task_id!=-1:h._apply_completed()
		print("water ",h.count," faces ",h.surface_mesh.get_surface_count())
		assert(h.count>0 and h.surface_mesh.get_surface_count()==1)
		if n!=320:continue
		s.damage(s.hull.to_global(Vector3(0,-.42,5)),2.8,Vector3.FORWARD)
		s.refresh_portals()
		var holes=s.portals.filter(func(port):return not port[4])
		print("holes ",holes.size())
		assert(holes.size()>0)
		h.step_async(s,.04)
		g.toggle_sim_pause()
		for port in holes:
			var dir=s.hull.global_basis.orthonormalized()*port[2]
			var a=s.hull.to_global(port[0])-dir*2.
			var hit=g.patch_target(a,dir)
			if hit:s.patch(hit.position,hit.normal,hit.local_basis)
		g.toggle_sim_pause()
		var before=h.entered
		for i in 15:s.step(.04)
		print("remaining ",s.portals.filter(func(port):return not port[4]).size()," inflow ",h.entered-before)
		assert(h.entered<=before+.01)
	g.free()
	quit()
