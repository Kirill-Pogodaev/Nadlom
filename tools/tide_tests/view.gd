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
	print("FINAL failures ",bad)
	g.leave()
	g.free()
	for k in 5:await process_frame
	quit(bad)
