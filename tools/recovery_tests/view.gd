extends SceneTree
var g
var s
var c
var out
var bad=0
func _initialize():call_deferred("run")
func shot(name):
	for k in 3:await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	var center=im.get_pixel(im.get_width()/2,im.get_height()/2)
	if im.save_png(out+name+".png")!=OK:bad+=1
	print("PIC ",name," rgb ",center," mode ",g.sea_boundary.mode," visible ",g.sea_boundary.visible)
	return center
func place(at:Vector3,target:Vector3):
	c.global_position=s.hull.to_global(at)
	c.look_at(s.hull.to_global(target),Vector3.UP)
	g.update_immersion()
func run():
	out=OS.get_cmdline_user_args()[0]
	var vp=root.get_viewport_rid()
	Engine.max_fps=0
	RenderingServer.directional_shadow_atlas_set_size(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size.mobile",2048),ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits",true))
	RenderingServer.viewport_set_measure_render_time(vp,true)
	seed(627)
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
	g.hand.visible=false
	g.ui.visible=false
	g.hud.visible=false
	g.player.position=Vector3(10,20,0)
	c.top_level=true
	var aim=Vector3(3.,-.36,5.)
	var inside=Vector3(3.,-.31,3.8)
	place(inside,aim)
	var panel
	for b in s.panels.keys():
		if b.position.distance_to(Vector3(3.,-.29,5.))<.04:panel=b
	if not panel:
		print("ERROR no panel")
		quit(1)
		return
	await shot("wall")
	s.restore_panel(panel)
	s.remove_panel(panel)
	s.refresh_portals()
	g.update_immersion()
	g.sea_boundary.visible=false
	var air=await shot("gap_reference")
	g.update_immersion()
	var blue=await shot("gap")
	if blue.b-blue.r<=air.b-air.r+.04:bad+=1
	var h=s.hold
	for i in 400:
		h.put(Vector3(2.+(i%8)*.26,-1.23+(i/80)*.245,2.50+((i/8)%10)*.254),Vector3.ZERO)
	h.step_async(s,1./30.)
	g.toggle_sim_pause()
	place(Vector3(3.,.10,3.4),Vector3(3.,-.17,5.))
	await shot("hold")
	place(Vector3(3.,-.55,6.45),Vector3(3.,-.68,4.0))
	await shot("inlet")
	place(Vector3(3.,-.63,4.),Vector3(3.,-.45,5.))
	await shot("under")
	# Frozen scene. Same aperture, ship, water and viewpoints in both versions.
	g.toggle_sim_pause()
	for k in 23648:
		var j=(k*1877)%5700
		h.put(Vector3((j%150-74.5)*.239,-1.32+(k/5700)*.22,(j/150-18.5)*.236),Vector3(.25,0,.03))
	h.step_async(s,1./30.)
	g.toggle_sim_pause()
	var f=FileAccess.open(out+"gfx.csv",FileAccess.WRITE)
	f.store_line("view,frame,us,particles,tris,calls,primitives,cpu,gpu")
	for v in ["inside","below"]:
		if v=="inside":place(Vector3(3.,.54,2.1),Vector3(-1.,-.53,1.9))
		else:place(Vector3(3.,-.55,6.45),Vector3(3.,-.68,4.0))
		s.draws.sight.update(c,s.hull.global_transform)
		await shot(v)
		for j in 9:await process_frame
		print("BENCH ",v," ",h.count," ",h.render_state," ",h.surface_mesh.get_aabb()," ",hash(c.global_transform))
		var prev=Time.get_ticks_usec()
		for j in 18:
			await process_frame
			var now=Time.get_ticks_usec()
			f.store_csv_line(PackedStringArray([v,j,now-prev,h.count,h.surface_mesh.surface_get_array_index_len(0)/3,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp)]))
			prev=now
	f.close()
	print("FINAL failures ",bad)
	g.leave()
	g.free()
	for k in 5:await process_frame
	quit(bad)
