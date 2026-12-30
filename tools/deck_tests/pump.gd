extends SceneTree
# Integration check on the shipping Harbour scene, asynchronous hold jobs.
var g
var h
var out
var rows=[]
var marks=[]
var n=395
var workers=8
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
	for m in (78*32 if n else 0):
		var index=m*7919%(78*32)
		var point=Vector3((index%78-38.5)*.255,.02,(index/78-15.5)*.26)
		query.transform=Transform3D(Basis.IDENTITY,ship.hull.to_global(point))
		if space.intersect_shape(query,1).is_empty():cells.append(point)
		if cells.size()==n:break
	if cells.size()!=n:
		print("NO ROOM ",cells.size()," target=",n)
		quit(1)
		return
	# 189 dry pieces on an isolated flat dock. 664 start inside.
	var pier=StaticBody3D.new()
	var col=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(24.,1.,16.)
	pier.add_child(col)
	g.world.add_child(pier)
	pier.position=Vector3(64.,18.,0.)
	seed(72712026)
	for j in n:
		var k=[1,4,0,6,5,2,8,1,0,4][j%10]
		var p=ship.hull.to_global(cells[j]) if j<664 else Vector3(57.+.71*((j-664)%21),19.6,-3.+.73*((j-664)/21))
		var r=g.fracture.fragment(p,size,mats[k],k)
		if not "flow" in g.fracture:g.fluid.register_floater(r,size)
		r.linear_velocity=Vector3(.11*sin(.54*j),-.74,.11*cos(.41*j))
		r.angular_velocity=Vector3(.42*sin(.71*j),.40*cos(.53*j),.38*sin(.36*j))
		bodies.append(r)
		first_pos.append_array([r.position,r.linear_velocity,r.angular_velocity])
	for i in 81847:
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

var overhead_ids={}
var target=0
var tops=0
func _physics_process(_dt):
	if not active:return false
	ticks+=1
	var deck=g.fluid.deck
	if not target and ticks%6==0 and h.task_id!=-1:h._apply_completed()
	if ticks%100==0:print("MARK ",ticks," held=",deck.held.size()," steps=",h.meter.total," active=",g.active," y=",g.ship.pos.y)
	if not target and ticks>180 and ticks%10==0:
		overhead_ids.clear()
		tops=0
		for slot in deck.held.values():
			if slot.side<0:overhead_ids[slot.chip]=slot.chip.global_position
			else:tops+=1
		if ticks%100==0:print("SIDE ",tops," ",overhead_ids.size())
		if overhead_ids.size()>30:
			g.demo=true
			if h.task_id!=-1:h._apply_completed()
			var volume=h.count
			h.pump(h.count)
			target=ticks+1
			print("PUMP ",ticks," held=",deck.held.size()," on top=",tops," overhead=",overhead_ids.size()," particles ",volume," remaining ",h.count)
	if target:
		g.fluid.step(_dt)
		g.fracture.step_bending(_dt)
		if ticks==target:
			var stuck=0
			for r in overhead_ids:
				if r.freeze:stuck+=1
			print("AFTER_DRAIN still held=",stuck," total=",deck.held.size())
			if stuck:invalid+=1
		if ticks==target+10:
			var moved=0
			for r in overhead_ids:
				if r.position.y<overhead_ids[r].y-.02:moved+=1
			print("FALL ",moved," of ",overhead_ids.size())
			if not moved:invalid+=1
			active=false
			call_deferred("finish")
	if ticks>900 and not target:
		print("FAIL too few overhead supports")
		invalid+=1
		active=false
		call_deferred("finish")
	return false
func finish():
	g.leave()
	g.free()
	for j in 8:await process_frame
	print("CLEAN nodes=",get_node_count()," orphan=",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(0 if not invalid else 1)
