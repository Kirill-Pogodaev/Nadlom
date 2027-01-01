extends SceneTree
# Alternating real gameplay on a software Vulkan renderer, Mobile pipeline.
# Use the Android shadow map setting in both builds. No interpolation override.
var began=0
var redraws=0
func _initialize():call_deferred("run")
func onphysics():began=Time.get_ticks_usec()
func redraw():redraws+=1
func sync_block(label):
	print("BLOCK ",label)
	if OS.read_string_from_stdin().strip_edges()!="1":
		printerr("No barrier ",label)
		quit(3)
func run():
	var args=OS.get_cmdline_user_args()
	var blocks=args[1].to_int()
	var frames=args[2].to_int()
	var vp=root.get_viewport_rid()
	RenderingServer.set_render_loop_enabled(false)
	for i in 4:await process_frame
	sync_block("load-3")
	# Let pending focus notifications from both X11 windows arrive before play.
	for i in 4:await process_frame
	Engine.max_fps=0
	var atlas=ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size.mobile",2048)
	var sixteen=ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits",true)
	RenderingServer.directional_shadow_atlas_set_size(atlas,sixteen)
	RenderingServer.viewport_set_measure_render_time(vp,true)
	physics_frame.connect(onphysics)
	print("DISPLAY ",root.size," shadow=",atlas," 16bit=",sixteen," adapter=",RenderingServer.get_video_adapter_name())
	var f=FileAccess.open(args[0]+".csv",FileAccess.WRITE)
	f.store_line("map,block,i,frame_us,physics_us,ship_us,view,hull,particles,debris,panels,steps,calls,primitives,view_cpu_ms,view_gpu_ms,redraws,chunks")
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=false
	g.menu()
	for q in 3:await process_frame
	await g.load_map(3)
	g.hud.draw.connect(redraw)
	for j in 60:await process_frame
	var s=g.ship
	RenderingServer.set_render_loop_enabled(true)
	for i in 12:await process_frame
	# Fence both pipelines before each hand-off. Exclude readback and the
	# first four intervals after resuming, including the OS scheduling gap.
	for block in blocks:
		var fence=root.get_texture().get_image()
		if fence==null or fence.is_empty():
			printerr("Unexpected game state, no renderer")
			quit(1)
			return
		sync_block("3-"+str(block))
		for j in 4:await process_frame
		var last=Time.get_ticks_usec()
		var rows=[]
		for i in frames:
			await process_frame
			var now=Time.get_ticks_usec()
			if not g.active or g.sim_paused or not g.debris_meter or g.debris_meter.ticks!=1:
				printerr("Unexpected game state ",block," ",i)
				quit(2)
				return
			var calls=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var primitives=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			rows.append([3,block,i,now-last,now-began,g.debris_meter.vessel_us,hash(g.camera.global_transform),hash(s.hull.global_transform),s.hold.count,g.scraps.size(),s.panels.size(),g.debris_meter.ticks,calls,primitives,RenderingServer.viewport_get_measured_render_time_cpu(vp),RenderingServer.viewport_get_measured_render_time_gpu(vp),redraws,g.harbour.loaded_chunks.size()])
			last=now
		for row in rows:f.store_csv_line(PackedStringArray(row))
		f.flush()
	root.get_texture().get_image()
	sync_block("exit-3")
	RenderingServer.set_render_loop_enabled(false)
	f.close()
	g.leave()
	g.free()
	for i in 6:await process_frame
	print("DONE ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)," draws ",redraws)
	quit()
