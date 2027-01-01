extends SceneTree
# Fixed simulated time, real monotonic timing. Run separately with the dummy
# renderer and the Mobile renderer. No physics or in-game processing disabled.
class TimedGame:
	extends "res://main.gd"
	var game_us:=0
	var collapse_calls:=0
	func _physics_process(dt):
		var start_us=Time.get_ticks_usec()
		super._physics_process(dt)
		game_us+=Time.get_ticks_usec()-start_us
	func collapse():
		collapse_calls+=1
		super.collapse()
var phys_started=0
var bad=false
func _initialize():call_deferred("run")
func onphysics():phys_started=Time.get_ticks_usec()
func run():
	var args=OS.get_cmdline_user_args()
	var video=args[1]=="vk"
	var count=args[2].to_int()
	var warm=10 if video else 0
	var f=FileAccess.open(args[0]+".csv",FileAccess.WRITE)
	f.store_line("map,i,frame_us,physics_us,main_us,ship_us,flow_us,steps,active,pairs,nodes,static,calls,primitives,objects,cpu_vp_ms,gpu_vp_ms,player,hull,particles,debris,panels,collapses")
	var meta=FileAccess.open(args[0]+"-info.csv",FileAccess.WRITE)
	meta.store_line("map,load_ms,nodes,meshes,mm,shapes,static_bodies,dynamic_bodies,parts,fixtures,panels,buoy,obstacles,wall_boxes,static_bytes")
	Engine.max_fps=0
	var vp=root.get_viewport_rid()
	if video:
		RenderingServer.set_render_loop_enabled(false)
		RenderingServer.viewport_set_measure_render_time(vp,true)
	physics_frame.connect(onphysics)
	print("CONFIG fixed 60 | ",Engine.physics_ticks_per_second," | ",root.size," | ",OS.get_processor_count()," | ",RenderingServer.get_video_adapter_name())
	for k in range(3,args.size()):
		var number=args[k].to_int()
		var g=TimedGame.new()
		root.add_child(g)
		await process_frame
		g.quality=1
		g.pc_mode=false
		g.demo=false
		g.menu()
		for q in 3:await process_frame
		var t=Time.get_ticks_usec()
		await g.load_map(number)
		var init_us=Time.get_ticks_usec()-t
		if not g.active or g.level!=number or g.sim_paused:
			printerr("LOAD FAILED ",number)
			quit(2)
			return
		var s=g.ship
		var setup=[number,init_us*.001,get_node_count()]
		for kind in ["MeshInstance3D","MultiMeshInstance3D","CollisionShape3D","StaticBody3D","RigidBody3D"]:
			setup.append(g.world.find_children("*",kind,true,false).size())
		setup.append_array([g.parts.size(),g.fracture.fixtures.size(),s.panels.size() if s else 0,s.buoy_cells.size() if s else 0,s.obstacles.size() if s else 0,s.hold.walls.size()/27 if s else 0,OS.get_static_memory_usage()])
		meta.store_csv_line(PackedStringArray(setup))
		meta.flush()
		print("SETUP ",setup)
		for j in 60:await process_frame
		if video:RenderingServer.set_render_loop_enabled(true)
		var rows=[]
		var total=0.
		var mtot=0.
		var last=0
		for i in range(-1-warm,count):
			g.game_us=0
			await process_frame
			var now=Time.get_ticks_usec()
			if not g.active or g.sim_paused or not g.debris_meter:
				printerr("IDLE STOPPED ",number," ",i)
				bad=true
				break
			if i>=0:
				var meter=g.debris_meter
				var row=[number,i,now-last,now-phys_started,g.game_us,meter.vessel_us,meter.flow_us,meter.ticks,PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS),PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS),get_node_count(),OS.get_static_memory_usage()]
				if meter.ticks!=1:bad=true
				if video:
					for which in [RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME,RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME,RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME]:
						row.append(RenderingServer.get_rendering_info(which))
					row.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
					row.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				else:row.append_array([0,0,0,0,0])
				row.append_array([hash(g.camera.global_transform),hash(s.hull.global_transform) if s else 0,s.hold.count if s else 0,g.scraps.size(),s.panels.size() if s else 0,g.collapse_calls])
				rows.append(row)
				total+=now-last
				mtot+=g.game_us
			last=now
		if video:RenderingServer.set_render_loop_enabled(false)
		for row in rows:f.store_csv_line(PackedStringArray(row))
		f.flush()
		print("SAMPLE ",number," mean_us ",total/count," main_us ",mtot/count," last ",rows.back() if rows else [])
		g.leave()
		g.free()
		for j in 6:await process_frame
		print("EXIT ",number," nodes=",get_node_count()," orphan=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	f.close()
	meta.close()
	quit(1 if bad else 0)
