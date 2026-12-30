extends RefCounted

var g
var captures=false
var failed=0

func check(ok,msg):
	print("PASS " if ok else "FAIL ",msg)
	if not ok: failed+=1

func stats():
	var awake=0
	var slow=0
	var minimum=100.
	var maximum=-100.
	for r in g.scraps:
		if not is_instance_valid(r): continue
		if not r.sleeping: awake+=1
		if r.linear_velocity.length()<.19 and r.angular_velocity.length()<.55: slow+=1
		minimum=min(minimum,r.position.y)
		maximum=max(maximum,r.position.y)
	print("Scene ",g.level," ",g.fracture.stats," standing ",g.parts.size()," fixtures ",g.fracture.fixtures.size()," debris ",g.scraps.size()," slow ",slow," awake ",awake," low ",minimum," high ",maximum)

func frames(count):
	for i in count: await g.get_tree().physics_frame

func capture(name,eye,look):
	if not captures: return
	await g.get_tree().process_frame
	var camera=Camera3D.new()
	g.world.add_child(camera)
	camera.global_position=eye
	camera.look_at(look)
	camera.current=true
	camera.fov=65.
	g.ui.hide()
	g.hand.hide()
	await g.get_tree().process_frame
	RenderingServer.force_draw()
	RenderingServer.force_draw()
	g.get_viewport().get_texture().get_image().save_png("/tmp/"+name+".png")

func setup(i):
	g.start(i)
	g.player.position=Vector3(0,1,32)
	await frames(2)
	g.collapse()
	check(g.scraps.is_empty(),"no spontaneous collapse on map "+str(i))

func house():
	await setup(0)
	var f=g.fracture
	var a=Vector3(2.38,1.62,6.7)
	var hit=g.ray(a,a-Vector3.BACK*2.)
	check(not hit.is_empty(),"wood panel in aim")
	if hit:
		f.strike(hit.collider,hit.position,Vector3.FORWARD,1)
		await frames(2)
		g.collapse()
		var hole=g.ray(a,a-Vector3.BACK*2.)
		var near=a+Vector3.RIGHT*.41
		check(not hole and g.ray(near,near-Vector3.BACK*2.),"precise through hole, adjacent wall solid")
		print("Single hit ",f.stats)
	var start=Time.get_ticks_msec()
	g.boom(Vector3(-3.14,1.75,5.11),5.2)
	print("Blast cost ",Time.get_ticks_msec()-start," ms")
	stats()
	await frames(22)
	await capture("flight",Vector3(-3.5,2.1,12.3),Vector3(-3.3,1.91,4.8))
	var total=g.scraps.size()
	await frames(586)
	stats()
	check(total>30 and g.scraps.size()>=total,"fragments persist after ten seconds")
	var ground=0
	var chip=null
	print("Sleeping meshes ",f.parked.size())
	for r in g.scraps:
		if is_instance_valid(r) and r.position.y>=-.15 and r.position.y<1.:
			ground+=1
			# A sleeping wall section can legitimately split into new chips on
			# the second blast. Track a batched chip that should wake in place.
			if r.sleeping and f.parked.has(r) and (chip==null or r.position.z>chip.position.z):
				chip=r
	check(ground>total*.45,"substantial rubble on the ground")
	await capture("ruin",Vector3(-3.7,2.56,10.78),Vector3(-3.3,.93,4.))
	check(is_instance_valid(chip),"a settled chip is available for the wake-up test")
	if is_instance_valid(chip):
		var old=chip.position
		g.boom(old-Vector3.BACK*.32,2.)
		await frames(18)
		check(is_instance_valid(chip) and not f.parked.has(chip) and chip.position.distance_to(old)>.04,"a blast can wake resting debris")
	return true

func bridge():
	await setup(1)
	var f=g.fracture
	var original=f.deck.size()
	print("Span count ",original)
	g.boom(Vector3(6,1.82,-39.05),5.2)
	stats()
	check(not f.fallen.is_empty() and f.deck.size()>0,"one bearing lost, a portion starts tipping")
	await frames(64)
	if f.fallen:
		var first=f.fallen[0]
		print("First ",first.position," ",first.rotation_degrees," contacts ",first.get_child_count())
		check(abs(first.basis.y.x)>.06 and first.position.y<5.3,"asymmetric tilt after losing pier")
	await capture("tipping",Vector3(1.7,3.6,-27.5),Vector3(0,4,-40))
	g.boom(Vector3(-6,1.87,-45.12),5.2)
	await frames(120)
	stats()
	print("Span remaining ",f.deck.size())
	for body in f.fallen: print("Landed ",body.position," ",body.rotation_degrees)
	check(f.fallen.size()>=2 and f.deck.is_empty(),"remaining unsupported deck falls")
	await capture("bridge",Vector3(1.7,4.5,-27.5),Vector3(0,2,-40))
	await frames(440)
	check(f.fallen.size()>=2 and f.fallen[0].position.y<4.9,"bridge still present after landing")
	if f.fallen:
		var body=f.fallen[0]
		var count=body.get_meta("count")
		var target=body.get_child(0).global_position
		g.boom(target,3.8)
		await frames(6)
		check(is_instance_valid(body) and body.get_meta("count")<count,"landed deck can be fractured again")
	return true

func fire_test():
	await setup(0)
	var first=g.ray(Vector3(-3.12,1.44,6.),Vector3(-3.12,1.44,4.))
	g.ignite(first.collider)
	var t=g.burning[first.collider]
	check(t>=17. and t<=21.,"wood burns for 17 to 21 seconds")
	for i in 22: g.burn_step()
	check(g.burning.size()==1,"spread needs sustained heat")
	# Force a full loss of timber support. Check models from the floating props report.
	var hanging=[]
	for b in g.fracture.bounds:
		if b.position.x<7.21 and b.position.x>-7.21 and abs(b.position.z)<6.6:
			if b.get_meta("kind")==1: g.ignite(b)
			if b.get_meta("kind")==6 or b.has_meta("ladder") or b.position.is_equal_approx(Vector3(1.84,2.36,5.19)): hanging.append(weakref(b))
	for i in 115:
		g.burn_step()
		if g.dirty: g.collapse()
		await frames(1)
	stats()
	var stale=0
	for ref in hanging:
		if ref.get_ref()!=null:
			stale+=1
			if stale<6: print("Still attached ",ref.get_ref().position)
	check(stale==0,"sign, plates, ladders and windows detached after fire")
	await frames(170)
	stats()
	await capture("burn",Vector3(2.5,2.14,12.81),Vector3(-.53,1.47,1.86))
	return true

func tower():
	await setup(2)
	var bands=[]
	for b in g.fracture.bounds:
		if b.has_meta("ring"): bands.append(weakref(b))
	check(bands.size()==7,"tower platforms tracked")
	g.boom(Vector3(0,.4,-4.),5.2)
	for i in 20:
		await frames(12)
		if g.blasts.is_empty(): break
	await frames(3)
	var live=0
	for ref in bands:
		if ref.get_ref()!=null: live+=1
	check(live==0,"platforms are no longer suspended")
	stats()
	check(g.blasts.is_empty(),"cascade completes")
	await frames(150)
	stats()
	await capture("tower",Vector3(14,6,27),Vector3(0,4,0))
	return true

func city_cars():
	await setup(1)
	var car=g.cars[0][0]
	check(car.has_meta("vehicle") and car.collision_layer==4,"city traffic cars have vehicle collision and damage tags")
	var before=g.scraps.size()
	g.fracture.damage_vehicle(car,car.to_global(Vector3(0,.92,-1.7)),Vector3.FORWARD,4,true)
	await frames(4)
	check(g.scraps.size()>before,"explosion tears off front vehicle panels")
	var glass=g.cars[1][0]
	before=g.scraps.size()
	g.fracture.damage_vehicle(glass,glass.to_global(Vector3(.774,1.22,-.36)),Vector3.FORWARD,0)
	await frames(4)
	check(g.scraps.size()>before,"crowbar chips city car window")
	var doomed=g.cars[2][0]
	for i in 3: g.fracture.damage_vehicle(doomed,doomed.to_global(Vector3(0,.91,-1.7)),Vector3.FORWARD,4,true)
	await frames(4)
	var intact=[]
	for child in doomed.get_children():
		if child is MeshInstance3D: intact.append(child)
	check(doomed.get_meta("destroyed",false) and intact.is_empty(),"repeated blasts remove the complete car shell")
	check(g.scraps.size()>before+8,"full vehicle destruction leaves physical debris")
	check(g.doors.size()>=12,"city apartment entrances have hinged doors")
	return true

func impulse_test():
	await setup(0)
	g.player.position=Vector3(-12,.08,32)
	await frames(12)
	var origin=g.player.position
	var source=origin+Vector3(0,1.04,-2.)
	g.impulse(source-Vector3.BACK*10.,5.2)
	check(g.blast_velocity.is_zero_approx(),"no push beyond blast reach")
	g.impulse(source,5.2)
	var clear=g.blast_velocity.length()
	g.blast_velocity=Vector3.ZERO
	g.player.velocity=Vector3.ZERO
	g.impulse(source-Vector3.BACK*4.,5.2)
	check(g.blast_velocity.length()>0. and g.blast_velocity.length()<clear*.5,"distance attenuates blast")
	g.blast_velocity=Vector3.ZERO
	g.player.velocity=Vector3.ZERO
	var wall=g.ground(source+Vector3.BACK,Vector3(4.,5.,.2),g.ROCK)
	await frames(2)
	g.impulse(source,5.2)
	check(g.blast_velocity.length()<clear*.2,"solid cover attenuates blast")
	wall.queue_free()
	g.blast_velocity=Vector3.ZERO
	g.player.velocity=Vector3.ZERO
	await frames(2)
	g.step_out=.6
	g.hud.jump=true
	g.boom(origin+Vector3(0,.1,-1.),5.2)
	check(g.step_out==0. and g.blast_lock>0. and g.player.velocity.y>7.,"impulse releases ladder")
	await frames(14)
	check(g.player.position.y>origin.y+1.2 and g.player.position.z>origin.z+2.,"blast lifts and pushes player despite jump")
	await frames(94)
	check(g.player.is_on_floor() and g.blast_velocity.is_zero_approx(),"lands and stops sliding")
	wall=g.ground(g.player.position+Vector3(0,2.,1.5),Vector3(4.,8.,.2),g.ROCK)
	await frames(2)
	for i in 4: g.impulse(g.player.position+Vector3(0,1.,-.8),6.5)
	check(g.blast_velocity.length()<=18.01 and g.player.velocity.y<=12.,"chain impulses capped")
	await frames(16)
	check(g.player.position.z<wall.position.z-.35 and g.blast_velocity.z<.01,"collision blocks blast drift")
	return true

func vessel_test():
	g.start(3)
	await frames(9)
	var ship=g.ship
	ship.release_islands()
	check(g.scraps.is_empty() and ship.panels.size()>200,"intact vessel has no unsupported cargo")
	# Use ship coordinates for version 0.12. Isolated tank, door, transfer,
	# buoyancy and progressive damage tests live in res://tests/.
	g.player.position=ship.hull.to_global(Vector3(-12.,-1.38,1.35))
	await frames(12)
	check(g.player.is_on_floor() and not g.swimming,"aft compartment is dry and has a floor")
	g.player.position=ship.hull.to_global(Vector3(11.,.41,1.2))
	await frames(12)
	check(g.player.is_on_floor() and not g.swimming,"forward compartment has a middle deck")
	ship.damage(ship.hull.to_global(Vector3(-2.,4.7,2.24)),5.2,Vector3.ZERO)
	await frames(10)
	check(g.scraps.size()>0 and ship.hold.count==0,"damage above the waterline stays dry")
	ship.damage(ship.hull.to_global(Vector3(-9.,-.8,3.55)),5.2,Vector3.ZERO)
	await frames(120)
	check(ship.hold.count>0 and not ship.sinking,"a local hit admits water and leaves time to react")
	var before=ship.hold.entered
	g.menu(3)
	await frames(10)
	check(ship.hold.entered==before,"pausing stops flooding")
	g.resume()
	await frames(60)
	check(ship.hold.count>0 and ship.hold.state[11]>=0,"resumed water simulates with loose debris")
	g.start(3)
	await frames(5)
	check(not g.ship.sinking and g.ship.flooded==0. and not g.swimming and g.scraps.is_empty(),"restart restores a dry intact ship")
	g.start(0)
	await frames(3)
	check(g.ship==null and not g.swimming,"no water effects on land maps")
	return true

func run(game):
	g=game
	g.demo=true
	var args=OS.get_cmdline_user_args()
	captures=args.has("--render")
	var mode=args[-1]
	g.quality=0 if args.has("--low") else 1
	g.demo=false
	var cases={"house":house,"bridge":bridge,"fire":fire_test,"tower":tower,
		"city":city_cars,"impulse":impulse_test,"ship":vessel_test}
	if mode!="all" and not cases.has(mode): check(false,"unknown test: "+mode)
	for id in cases:
		if mode!=id and mode!="all": continue
		# A GDScript runtime error can return null to the awaiting caller.
		var completed=await cases[id].call()
		if completed!=true: check(false,"aborted test: "+id)
	await frames(50)
	print("Stress finished ",failed)
	g.get_tree().quit(failed)

