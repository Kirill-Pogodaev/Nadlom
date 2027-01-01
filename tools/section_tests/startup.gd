extends SceneTree
var redraws=0
var before=0
func _initialize():call_deferred("run")
func before_physics():before=Time.get_ticks_usec()
func drawn():redraws+=1
func run():
	var args=OS.get_cmdline_user_args()
	var f=FileAccess.open(args[0]+".csv",FileAccess.WRITE)
	f.store_line("i,us,chunks,obstacles,view,hull,panels,nodes,hud_draws,global_checks,local_checks")
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=false
	g.menu()
	for q in 3:await process_frame
	await g.load_map(3)
	var s=g.ship
	var h=g.harbour
	var modern=ResourceLoader.exists("res://hull_visibility.gd")
	var chunks=h.loaded_chunks.size()
	g.hud.draw.connect(drawn)
	physics_frame.connect(before_physics)
	var first=chunks
	for i in 300:
		await process_frame
		var dt=Time.get_ticks_usec()-before
		if h.loaded_chunks.size()!=chunks:
			print("SPAWN tick ",i," ",chunks," -> ",h.loaded_chunks.size()," elapsed ",dt)
			chunks=h.loaded_chunks.size()
		f.store_csv_line(PackedStringArray([i,dt,chunks,h.obstacles.size(),hash(g.camera.global_transform),hash(s.hull.global_transform),s.panels.size(),get_node_count(),redraws,s.index.full_checks if modern else -1,s.index.local_checks if modern else -1]))
	f.close()
	print("IDLE ",first," -> ",chunks," HUD ",redraws," obstacles ",h.obstacles.size())
	var fail=false
	if modern:
		if chunks!=first or s.index.full_checks!=1 or s.index.local_checks>0:fail=true
		var sample=g.debris_meter
		sample.freeze(g.scraps,g.fluid)
		print("PAUSE ",sample.slowest," / ",sample.lines.back())
		if sample.slowest.is_empty():fail=true
		g.menu(3)
		await process_frame
		var maxright=0.
		var count=0
		for n in g.ui.get_children():
			if n is Label and n.position.x>=500:
				count+=1
				maxright=maxf(maxright,n.position.x+n.size.x)
		print("PANEL ",count," rows, right ",maxright)
		if maxright>1213 or count<6:fail=true
		g.resume()
		await process_frame
		if not g.active:fail=true
	# Check the complete, ordered obstacle set at stream boundaries in both directions.
	var states=[]
	for x in [-.02,0.03,-.01,-120.1,-361.,-481.,0.,250.,.01]:
		h.stream(Vector3(x,0.,-12.6))
		states.append([h.loaded_chunks.keys(),h.obstacles])
	print("ROUTE ",hash(states))
	g.leave()
	g.free()
	for i in 6:await process_frame
	print("DONE ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(1 if fail else 0)
