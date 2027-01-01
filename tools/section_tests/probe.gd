extends SceneTree
var begin=0
func _initialize():call_deferred("run")
func onphysics():begin=Time.get_ticks_usec()
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.start(3)
	var s=g.ship
	var d=s.draws
	physics_frame.connect(onphysics)
	var hidden=[]
	for owner in d.owners:
		for item in d.owners[owner]:
			hidden.append([item.original,item.original.transform,item.original.is_transform_notification_enabled(),item.original.physics_interpolation_mode])
	print("Hidden ",hidden.size()," state ",hidden[0]," pages ",d.get_child_count()," other meshes ",s.hull.find_children("*","MeshInstance3D",true,false).size()-hidden.size())
	var f=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	f.store_line("round,mode,frame,physics,ship,start,buoy,forces,obstacles,assign")
	var modes=["base","pose","quiet","off","top","still"]
	for j in 4:
		if j%2==1:modes.reverse()
		elif j>0:modes.append(modes.pop_front())
		for mode in modes:
			s.probe_mode=0 if mode=="base" else (2 if mode=="still" else 1)
			for entry in hidden:
				var n=entry[0]
				n.top_level=mode=="top"
				if not n.top_level:n.transform=entry[1]
				n.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF if mode in ["off","top"] else entry[3]
				n.set_notify_transform(false if mode in ["quiet","off","top"] else entry[2])
			var last=0
			for i in range(-10,80):
				await process_frame
				var now=Time.get_ticks_usec()
				if i>=0:
					f.store_csv_line(PackedStringArray([j,mode,now-last,now-begin,g.debris_meter.vessel_us]+s.probe_us))
				last=now
			f.flush()
		print("Round ",j," no damage ",s.panels.size()," position ",s.pos)
	f.close()
	g.leave()
	g.free()
	for k in 6:await process_frame
	quit()
