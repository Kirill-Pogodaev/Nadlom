extends SceneTree
func _initialize():call_deferred("run")
func run():
	var dest=OS.get_cmdline_user_args()[0]
	var modern=ResourceLoader.exists("res://water_view.gd")
	RenderingServer.set_render_loop_enabled(false)
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	g.fluid_particle_limit=320
	g.fluid_threads=1
	g.fluid_hz=30
	g.start(3)
	var s=g.ship
	var h=s.hold
	if modern:h.deferred_upload=true
	g.ui.visible=false
	g.camera.global_transform=Transform3D(Basis(Vector3.UP,-PI*.5),s.hull.to_global(Vector3(1.63,-.575,-1.87)))
	for i in 31163:
		h.put(Vector3(5.15+(i%62)*.218,-1.27+(int(i/62)%16)*.185,-3.45+int(i/992)*.22),Vector3.ZERO)
	print("VIEW ",modern," ",RenderingServer.get_video_adapter_name()," ",root.size," ",h.count)
	var out=FileAccess.open(dest+"/live.csv",FileAccess.WRITE)
	out.store_line("i,n,mesh_us,apply_us,sim_us,frame_us,triangles,hold_triangles,sea_before_frustum,uploads,particle_hash,mesh_hash")
	var rows=[]
	RenderingServer.set_render_loop_enabled(true)
	for i in 12:await RenderingServer.frame_post_draw
	for i in 15:
		var t=Time.get_ticks_usec()
		var start=h.surface_uploads if modern else 0
		h.step_async(s,1./30.)
		h._apply_completed()
		var t1=Time.get_ticks_usec()
		var build=h.work_us-h.solve_us
		await RenderingServer.frame_post_draw
		var frame=Time.get_ticks_usec()-t
		var total=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var present=h.surface_node.visible
		var tri=h.surface_mesh.surface_get_array_index_len(0)/3 if present and h.surface_mesh.get_surface_count() else 0
		# Potential grid, before Godot rejects individual sea tiles.
		var sea=73728 if g.harbour.sea_node.visible else 0
		var uploads=h.surface_uploads-start if modern else 1
		var m=h.pending_surface[2] if modern and h.pending_surface.size() else h.surface_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var row=[i,h.count,build,t1-t-h.work_us,h.solve_us,frame,total,tri,sea,uploads,hash(h.state.slice(64,64+h.count*7)),hash(m)]
		rows.append(row)
		out.store_csv_line(PackedStringArray(row))
		if i in [3,14]:print("VIEW ",row," status=",h.get("render_state"))
	out.close()
	root.get_texture().get_image().save_png(dest+"/live.png")
	g.camera.global_transform=Transform3D(Basis(Vector3.UP,-PI*.5),s.hull.to_global(Vector3(1.63,-.575,1.44)))
	await RenderingServer.frame_post_draw
	print("VIEW reveal ",h.surface_node.visible," tris ",h.surface_mesh.surface_get_array_index_len(0)/3," status ",h.get("render_state"))
	root.get_texture().get_image().save_png(dest+"/reveal.png")
	g.leave()
	g.free()
	for k in 5: await process_frame
	print("DONE ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
