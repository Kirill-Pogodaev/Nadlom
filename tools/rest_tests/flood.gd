extends SceneTree
# Integration check on the shipping Harbour scene, two layers in the lower hold, one completion per water period.
var g
var h
var out
var rows=[]
var marks=[]
var n=539
var workers=2
var extra=0
var last_frame_clock=0
var active=false
var ticks=0
var start=0
var last=0
var overhead=0
var physics_start=0
var tick_count=0
var base_hash=0
var impulse_at=0
var first_pos=[]
var changed=0
var asleep_kicked=0
var woken=0
var invalid=0
var bodies=[]
var anchor=[]
var age=-1
var next=1
var stopping=false

func _initialize():call_deferred("run")
func run():
	var args=OS.get_cmdline_user_args()
	out=args[0]
	if args.size()>1:workers=int(args[1])
	if args.size()>2:n=int(args[2])
	seed(627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.quality=1
	g.fluid_quality=1
	g.fluid_threads=workers
	g.fluid_hz=30
	g.fluid_particle_limit=320
	g.start(3)
	for j in 12:await physics_frame
	var ship=g.ship
	h=ship.hold
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color("ad845e")
	var mats=[]
	for k in 9:
		var color=mat.duplicate()
		color.albedo_color=Color.from_hsv(.07*k,.6,.85)
		mats.append(color)
	var size=Vector3(.389,.392,.345)
	var shape=BoxShape3D.new()
	shape.size=size
	var space=g.world.get_world_3d().direct_space_state
	var query=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	var cells=[]
	for m in 78*32:
		var index=m*7919%(78*32)
		var point=Vector3((index%78-38.5)*.255,-1.23,(index/78-15.5)*.26)
		query.transform=Transform3D(Basis.IDENTITY,ship.hull.to_global(point))
		if not space.intersect_shape(query,1).is_empty():continue
		query.transform=Transform3D(Basis.IDENTITY,ship.hull.to_global(point+Vector3.UP*.245))
		if not space.intersect_shape(query,1).is_empty():continue
		cells.append(point)
		if cells.size()<n:cells.append(point+Vector3.UP*.245)
		if cells.size()==n:break
	if cells.size()!=n:
		print("NO ROOM ",cells.size()," target=",n)
		quit(1)
		return
	# All 539 fragments start inside the hull.
	seed(72712026)
	for j in n:
		var k=[4,0,2,6,0,4,6,1,0,4][j%10]
		var p=ship.hull.to_global(cells[j])
		var r=g.fracture.fragment(p,size,mats[k],k)
		if not "flow" in g.fracture:g.fluid.register_floater(r,size)
		r.linear_velocity=Vector3(.016*sin(.54*j),-.26,.016*cos(.41*j))
		r.angular_velocity=Vector3.ZERO
		r.basis=Basis.IDENTITY
		bodies.append(r)
		first_pos.append_array([r.position,r.linear_velocity,r.angular_velocity])
	for i in 29481:
		var j=(i*1877)%5700
		h.put(Vector3((j%150-74.5)*.239,-1.32+(i/5700)*.22,(j/150-18.5)*.236),Vector3(.25,0,.03))
	print("WORK ",workers," logical=",OS.get_processor_count()," max_ticks=",Engine.max_physics_steps_per_frame," extra_us=",extra)
	base_hash=hash(first_pos)
	print("GAME level=",g.level," panels=",ship.panels.size()," n=",n," bodies=",g.scraps.size()," wet=",h.count," start_hash=",base_hash," limit=",h.capacity)
	g.demo=false
	h.deferred_upload=true
	h.meter=preload("res://water_stats.gd").new(30)
	ticks=0
	start=Time.get_ticks_usec()
	last=start
	active=true

func _physics_process(_dt):
	if not active:return false
	if tick_count==0:physics_start=Time.get_ticks_usec()
	# Keep equal work even under CPU contention in the test VM.
	if h.task_id!=-1:h._apply_completed()
	tick_count+=1
	ticks+=1
	return false

func rss():
	var f=FileAccess.open("/proc/self/status",FileAccess.READ)
	if not f:return 0
	for k in 96:
		var line=f.get_line()
		if line.begins_with("VmRSS:"):return line.get_slice(":",1).to_int()
		if f.eof_reached():break
	return 0

func _process(_delta):
	if not active or not ticks:return false
	var now=Time.get_ticks_usec()
	var phys=now-physics_start if tick_count else 0
	rows.append([ticks,now-start,now-last-overhead,phys,tick_count,h.count,h.meter.total,h.task_id!=-1,h.pending_step,h.last_us,h.state[59],h.state[63],h.render_state,h.surface_uploads])
	tick_count=0
	if ticks>=next or ticks>=360:
		next+=30
		var awake=0
		var asleep=0
		for r in bodies:
			if not is_instance_valid(r) or not r.transform.is_finite():invalid+=1
			elif r.sleeping or r.freeze:asleep+=1
			else:awake+=1
		marks.append([ticks,awake,asleep,g.fluid.deck.held.size() if "deck" in g.fluid else 0,h.count,h.meter.total,rss(),g.scraps.size(),g.ship.pos.y]+g.fluid.snapshot()+[g.ship.lin_vel.length(),g.ship.ang_vel.length()])
		if ticks>=360:
			active=false
			g.menu(3)
			print("FRAME ",g.debris_meter.heading)
			print("END game ",ticks," ticks ",rows.size()," frames. hash=",base_hash," invalid=",invalid," slept before impulse=",asleep_kicked," moved=",changed," awake=",woken," last=",marks[-1])
			print("WATER ",h.meter.summary())
			if "debris_meter" in g:print("DEBRIS ",g.debris_meter.lines)
			save("frame","tick,clock_us,frame_us,physics_us,ticks,water,replies,task,pending,last_us,sleep_water,pair_us,visibility,uploads",rows)
			save("marks","tick,awake,resting,held,water,replies,rss_kib,scraps,hull_y,tracked,wet,lod,quiet,due,near,wakes,lin,ang",marks)
			call_deferred("finish")
	last=now
	overhead=Time.get_ticks_usec()-now
	if extra>0:OS.delay_usec(extra)
	return false

func save(kind,header,data):
	var f=FileAccess.open(out+"_"+kind+".csv",FileAccess.WRITE)
	f.store_line(header)
	for v in data:f.store_csv_line(PackedStringArray(v))
	f.close()

func finish():
	g.leave()
	g.free()
	for j in 8:await process_frame
	print("CLEAN nodes=",get_node_count()," orphan=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(0 if not invalid else 1)
