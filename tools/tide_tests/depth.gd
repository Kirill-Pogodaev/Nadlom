extends SceneTree

var g
var failures=0
var checks=0

func _initialize():call_deferred("run")

func check(flag:bool,label:String):
	checks+=1
	if not flag:failures+=1
	print("CHECK ",label," ",flag)

func ray(a:Vector3,b:Vector3):
	var q=PhysicsRayQueryParameters3D.create(a,b,1)
	return g.world.get_world_3d().direct_space_state.intersect_ray(q)

func run():
	seed(684)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	for map in [3,6]:
		g.start(map)
		var s=g.ship
		var seabed=s.SEABED_Y
		var point=Vector3(0.,-2.,-50.) if map==3 else Vector3(12.,-2.,36.)
		for i in 4:await physics_frame
		var floor_hit=ray(point,point+Vector3.DOWN*60.)
		check(floor_hit and absf(floor_hit.position.y-seabed)<.01 and seabed==-48.,"bed top map "+str(map))
		if floor_hit:
			var visual=floor_hit.collider.get_child(0)
			check(absf(visual.global_position.y+visual.mesh.size.y*.5-seabed)<.001,"matching mesh")
		check(s.is_wet(point+Vector3.DOWN*35.),"swimming in deeper water")
		g.player.position=point+Vector3.UP*(seabed-point.y+1.)
		for i in 20:
			g.player.velocity=Vector3.DOWN*5.2
			g.player.move_and_slide()
			await physics_frame
		check(absf(g.player.position.y-seabed)<.08 and g.player.is_on_floor(),"player stands on bottom")
		if map==3:
			var pier=ray(Vector3(0,-38,0),Vector3(0,-38,12))
			check(pier and absf(pier.position.z-6.)<.01,"lower pier face")
			var quay=ray(Vector3(0,5,11),Vector3(0,0,11))
			check(quay and absf(quay.position.y-2.)<.01,"unchanged quay top")
			check(s.boarding(Vector3(0.,-40.,5.))==null and s.boarding(Vector3(0.,-1.,5.))!=null,"boarding only near surface")
			g.harbour.stream(Vector3(145.,0.,-115.))
			await physics_frame
			check(g.harbour.bed_node.position==Vector3(144.,seabed-1.,-112.),"streaming preserves depth")
			var rock=ray(Vector3(54.,-38.,-169.),Vector3(54.,-38.,-182.))
			check(rock and absf(rock.position.z+177.584)<.02,"submerged rock")
		else:
			var pier=ray(Vector3(730,-38,-30),Vector3(774,-38,-30))
			check(pier and absf(pier.position.x-749.)<.01,"lower destination pier")
			var island=ray(Vector3(170,-38,0),Vector3(170,-38,58))
			check(island and absf(island.position.z-24.)<.1,"submerged island")
			var bases=g.mission.root.get_node("SubmergedRock").multimesh
			var islands=0
			for ob in g.mission.storm_obstacles:
				if ob[0]=="circle":islands+=1
			print("FOUNDATIONS obstacles=",islands," mesh=",bases.instance_count)
			check(bases.instance_count==islands and islands>0,"one foundation per physical island or reef")
		# Only probe contact geometry, no scripted flooding or altered mass.
		s.horn_played=true
		s.pos=Vector3(0.,-24.,-12.6)
		s.step(1./60.)
		check(s.last_bed_force.is_empty() and not s.settled,"no old-depth reaction")
		s.pos=Vector3(0.,seabed+2.86,-12.6)
		s.lin_vel=Vector3.ZERO
		s.ang_vel=Vector3.ZERO
		s.orient=Basis.IDENTITY
		s.step(1./60.)
		check(not s.last_bed_force.is_empty() and s.pos.y>=seabed,"hull reacts at new depth")
		g.release_world()
		for i in 4:await physics_frame
	g.free()
	for i in 4:await process_frame
	print("TOTAL ",checks," failures ",failures," orphans ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(failures)
