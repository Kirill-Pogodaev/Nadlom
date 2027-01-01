extends SceneTree
# Static reference shots. Freeze simulation on both builds, keep quality,
# transforms, all lights, transparency, shadows and the same view sizes.
var g
var dir
var out
func _initialize():call_deferred("run")
func shot(label:String):
	for i in 5:await RenderingServer.frame_post_draw
	var row=[label,hash(g.camera.global_transform),0,0]
	row[2]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	row[3]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("SNAP ",row)
	out.store_csv_line(PackedStringArray(row))
	out.flush()
	var image=root.get_texture().get_image()
	image.save_png(dir+"/"+label+".png")
func view(p:Vector3,yaw:float,pitch:float):
	g.camera.global_transform=Transform3D(Basis.from_euler(Vector3(pitch,yaw,0.)),p)
func run():
	dir=OS.get_cmdline_user_args()[0]
	out=FileAccess.open(dir+"/snap.csv",FileAccess.WRITE)
	out.store_line("scene,pose,calls,primitives")
	RenderingServer.set_render_loop_enabled(false)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	for k in range(1,OS.get_cmdline_user_args().size()):
		var level=OS.get_cmdline_user_args()[k].to_int()
		g.start(level)
		g.ui.visible=false
		if level==6 and g.mission.rain:g.mission.rain.hide()
		RenderingServer.set_render_loop_enabled(true)
		await shot("map"+str(level))
		if level==3:
			var s=g.ship
			view(Vector3(4.5,3.62,13.),0.,-.032)
			await shot("pier")
			s.hull.transform=Transform3D(Basis.from_euler(Vector3(.026,.049,-.059)).scaled(Vector3.ONE*1.8),Vector3(.1,-.28,-12.45))
			s.update_sea()
			await shot("roll")
			s.hull.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*1.8),Vector3(0,0,-12.6))
			s.update_sea()
			view(s.hull.to_global(Vector3(1.,1.16,1.44)),PI*.5,-.05)
			await shot("inside")
			view(Vector3(23.,10.,11.),.63,-.26)
			await shot("wide")
			view(Vector3(4.5,3.62,13.),0.,-.032)
			seed(999)
			s.damage(s.hull.to_global(Vector3(1.25,1.28,5.095)),.18,Vector3.FORWARD,false)
			await shot("cut")
		if level==0:
			var pos=g.cars[0][0].position
			view(pos+Vector3(4.,1.8,4.),.77,-.16)
			await shot("car")
			view(Vector3(.6,1.5,3.2),.34,-.16)
			await shot("room")
		RenderingServer.set_render_loop_enabled(false)
		g.leave()
		for q in 6:await process_frame
	out.close()
	g.free()
	for k in 6:await process_frame
	print("DONE ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
