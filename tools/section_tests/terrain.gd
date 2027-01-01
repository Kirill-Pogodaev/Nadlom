extends SceneTree
# Tiled geometry, distant LOD handover and camera reversal.
var bad=false
func _initialize():call_deferred("run")
func run():
	var dest=OS.get_cmdline_user_args()[0]
	var modern=ResourceLoader.exists("res://support_sections.gd")
	RenderingServer.set_render_loop_enabled(false)
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	var out=FileAccess.open(dest+"/snap.csv",FileAccess.WRITE)
	out.store_line("scene,pose,calls,primitives")
	for l in [7,8,6]:
		g.start(l)
		g.ui.visible=false
		var m=g.mission
		if l==6 and m.rain:m.rain.hide()
		RenderingServer.set_render_loop_enabled(true)
		var home=g.camera.global_transform
		for view in (1 if l==6 else 3):
			if view==1:
				g.camera.global_transform=Transform3D(Basis(Vector3.UP,PI),Vector3(-1,4,9))
			elif view==2:
				g.camera.global_transform=Transform3D(Basis.IDENTITY,Vector3(0,5,74))
			if modern and l!=6:
				m._update_scenery()
				if not m.tiles or m.tiles.visible==m.backdrop.visible or (view==0 and not m.tiles.visible) or (view==2 and m.tiles.visible):bad=true
				print("VIS ",l," ",view," ",m.tiles.visible," / ",m.backdrop.visible)
			for k in 6:await RenderingServer.frame_post_draw
			var row=["v%d_%d"%[l,view],hash(g.camera.global_transform),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
			print("SNAP ",row)
			out.store_csv_line(PackedStringArray(row))
			out.flush()
			root.get_texture().get_image().save_png(dest+"/"+row[0]+".png")
		RenderingServer.set_render_loop_enabled(false)
		if modern and l!=6:
			g.camera.global_transform=home
			m._update_scenery()
			if not m.tiles.visible or m.backdrop.visible:bad=true
		g.leave()
		for q in 6:await process_frame
	out.close()
	g.free()
	for k in 5: await process_frame
	print("DONE ",bad)
	quit(1 if bad else 0)
