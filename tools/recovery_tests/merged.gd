extends SceneTree
func _initialize():call_deferred("run")
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.fluid_threads=2
	g.start(3)
	var s=g.ship
	var h=s.hold
	h.deferred_upload=true # Use the play-mode upload path with the scripted camera.
	g.camera.top_level=true
	for i in 2400:
		h.put(Vector3((i%40-19.5)*.24,-1.34+(i/1200)*.22,(i/40%30-14.5)*.24),Vector3.ZERO)
	h.step_async(s,1./30.)
	g.toggle_sim_pause()
	var good=h.count>0 and h.pending_surface.size()>=3
	if not good:quit(1);return
	var vertices=h.pending_surface[0]
	var triangles=h.pending_surface[2].size()/3
	var initial=h.surface_uploads
	for eye in [Vector3(0.,-.9,6.6),Vector3(.1,-.95,6.5),Vector3(.1,.45,1.9)]:
		g.camera.global_position=s.hull.to_global(eye)
		g.camera.look_at(s.hull.to_global(Vector3(0.,-1.15,0.)))
		g.update_immersion()
		s.draws.sight.update(g.camera,s.hull.global_transform)
		print("EYE ",eye," mode ",g.sea_boundary.mode," ",h.render_state," uploads ",h.surface_uploads-initial," tris ",triangles)
		if eye.y<0:
			good=good and h.render_state=="в море" and not h.surface_node.visible and h.surface_uploads==initial and not h.pending_surface.is_empty()
		else:
			good=good and h.surface_node.visible and h.surface_uploads==initial+1 and h.surface_mesh.surface_get_arrays(0)[0]==vertices
	g.leave()
	g.free()
	for k in 5:await process_frame
	print("FINAL ",int(not good)," failures orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(int(not good))
