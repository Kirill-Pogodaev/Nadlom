extends SceneTree
# Automated by pair.py: two separate processes alternate fixed simulation
# blocks. Nothing is timed while waiting for the other game's block.
class TimedGame:
	extends "res://main.gd"
	var game_us=0
	func _physics_process(dt):
		var start=Time.get_ticks_usec()
		super._physics_process(dt)
		game_us+=Time.get_ticks_usec()-start
var phys=0
func _initialize():call_deferred("run")
func onphysics():phys=Time.get_ticks_usec()
func sync_block(label):
	print("BLOCK ",label)
	var signal_text=OS.read_string_from_stdin().strip_edges()
	if signal_text!="1":
		printerr("No barrier ",label)
		quit(3)
func run():
	var args=OS.get_cmdline_user_args()
	var blocks=args[1].to_int()
	var frames=args[2].to_int()
	Engine.max_fps=0
	physics_frame.connect(onphysics)
	var f=FileAccess.open(args[0]+".csv",FileAccess.WRITE)
	f.store_line("map,block,i,frame_us,physics_us,main_us,ship_us,view,hull,particles,debris,panels,steps")
	for k in range(3,args.size()):
		var level=args[k].to_int()
		sync_block("load-"+str(level))
		var g=TimedGame.new()
		root.add_child(g)
		await process_frame
		g.quality=1
		g.pc_mode=false
		g.demo=false
		g.menu()
		for q in 3:await process_frame
		await g.load_map(level)
		for j in 60:await process_frame
		var rows=[]
		var s=g.ship
		for block in blocks:
			sync_block(str(level)+"-"+str(block))
			for j in 3:await process_frame # exclude pipe and rescheduling
			var last=Time.get_ticks_usec()
			for i in frames:
				g.game_us=0
				await process_frame
				var now=Time.get_ticks_usec()
				if not g.active or g.sim_paused or not g.debris_meter or g.debris_meter.ticks!=1:
					printerr("Unexpected game state ",level," ",block," ",i)
					quit(2)
					return
				rows.append([level,block,i,now-last,now-phys,g.game_us,g.debris_meter.vessel_us,hash(g.camera.global_transform),hash(s.hull.global_transform) if s else 0,s.hold.count if s else 0,g.scraps.size(),s.panels.size() if s else 0,g.debris_meter.ticks])
				last=now
		sync_block("exit-"+str(level))
		for row in rows:f.store_csv_line(PackedStringArray(row))
		f.flush()
		g.leave()
		g.free()
		for i in 6:await process_frame
	f.close()
	print("DONE ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit()
