extends SceneTree
var g
var s
var h
var sight
var errors=0
func _initialize():call_deferred("run")
func check(test:bool,what:String):
	if not test:
		print("FAIL ",what)
		errors+=1
func view(p:Vector3,yaw:float,pitch:float):
	g.camera.global_transform=s.hull.global_transform.orthonormalized()*Transform3D(Basis.from_euler(Vector3(pitch,yaw,0.)),p*1.8)
	sight.update(g.camera,s.hull.global_transform)
	print("VIS ",p," ",h.render_state," uploads=",h.surface_uploads," pending=",h.pending_surface.size()," guard=",sight.guard)
func run():
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.demo=true
	g.fluid_particle_limit=320
	g.fluid_threads=4
	g.fluid_hz=30
	g.start(3)
	s=g.ship
	h=s.hold
	sight=s.draws.sight
	h.deferred_upload=true
	print("WALLS ",sight.walls.size()," pages ",sight.pages.size())
	var wall
	for panel in s.panels:
		if panel.position.distance_to(Vector3(2,-.5775,-1.87))<.01:wall=panel
		if panel.get_meta("kind")==6:check(not sight.walls.has(panel),"glass")
	check(wall!=null and sight.walls.has(wall),"wall")
	for ix in 57:
		for iy in 15:
			for iz in 32:h.put(Vector3(2.62+ix*.24,-1.27+iy*.202,-3.86+iz*.246),Vector3.ZERO)
	var water
	print("ASPECT ",root.size," ",g.camera.get_camera_projection())
	for i in 4:
		h.step_async(s,1./30.)
		h._apply_completed()
		view(Vector3(1.63,-.575,-1.87),-PI*.5,0.)
		print("SURFACE ",h.count," ",h.surface_bounds," hash ",hash(h.state))
		check(h.pending_surface.size()==4 and h.surface_uploads==0 and h.render_state=="за стеной","wall hides")
		if h.pending_surface.size()==4:
			water=h.pending_surface[0]
			var idx=h.pending_surface[2]
			for j in idx:
				if not h.surface_bounds.has_point(water[j]):
					check(false,"global bound excludes a rendered point")
					break
			if i==3:
				# Test every triangle against the exact bounds stored by C.
				var tiles=[]
				for j in range(2,h.regions.size(),2):
					tiles.append(AABB(h.regions[j],h.regions[j+1]-h.regions[j]).grow(.0001))
				var misses=0
				for j in range(0,idx.size(),3):
					var found=false
					for b:AABB in tiles:
						if b.has_point(water[idx[j]]) and b.has_point(water[idx[j+1]]) and b.has_point(water[idx[j+2]]):
							found=true
							break
					if not found:misses+=1
				print("TILES ",tiles.size()," triangles ",idx.size()/3," uncovered ",misses)
				check(not misses,"triangle bounds")
	check(h.count>27000 and h.surface_uploads==0,"live")
	view(Vector3(1.63,-.575,-1.87),PI*.5,0.)
	check(h.render_state=="за кадром","away")
	view(Vector3(1.63,-.575,1.44),-PI*.5,0.)
	check(h.render_state=="в кадре" and h.surface_uploads==1 and h.pending_surface.is_empty(),"return")
	if h.surface_mesh.get_surface_count():
		check(h.surface_mesh.surface_get_arrays(0)[0]==water,"exact snapshot")
	view(Vector3(1.35,-.575,.68),-PI*.5,0.)
	check(h.render_state=="в кадре","edge")
	view(Vector3(1.92,-.575,-1.87),-PI*.5,0.)
	check(h.render_state=="в кадре","near")
	var leaf=s.interior.doors[3]
	leaf.leaf.position.z=leaf.closed_z
	view(Vector3(1.8,-.575,1.44),-PI*.5,0.)
	# The whole mesh overlaps the viewing volume but none of its triangles
	# are in front of this door. Verify independently with the index array.
	check(h.surface_bounds.intersects(sight.limit),"large bound crosses door")
	var vertices=h.surface_mesh.surface_get_arrays(0)[0]
	var indices=h.surface_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var in_front=0
	for k in range(0,indices.size(),3):
		var face=AABB(vertices[indices[k]],Vector3.ZERO).expand(vertices[indices[k+1]]).expand(vertices[indices[k+2]])
		if face.intersects(sight.limit):in_front+=1
	print("DOOR triangles in front ",in_front)
	check(in_front==0 and h.render_state=="за стеной","closed sliding")
	var actual=h.regions
	h.regions=actual.duplicate()
	h.regions.append(Vector3(2.06,-.6,1.4))
	h.regions.append(Vector3(2.08,-.5,1.5))
	view(Vector3(1.8,-.575,1.44),-PI*.5,0.)
	check(h.render_state=="в кадре","local surface in front of leaf")
	h.regions=actual
	leaf.moving=true
	view(Vector3(1.8,-.575,1.44),-PI*.5,0.)
	check(h.render_state=="в кадре","moving sliding")
	leaf.leaf.position.z=leaf.open_z
	leaf.moving=false
	view(Vector3(1.8,-.575,1.44),-PI*.5,0.)
	check(h.render_state=="в кадре","open sliding")
	s.hull.transform=Transform3D(Basis.from_euler(Vector3(.026,.049,-.059)).scaled(Vector3.ONE*1.8),Vector3(.1,-.28,-12.45))
	s.update_sea()
	view(Vector3(1.63,-.575,-1.87),-PI*.5,0.)
	check(h.render_state=="за стеной","roll")
	s.remove_panel(wall)
	view(Vector3(1.63,-.575,-1.87),-PI*.5,0.)
	check(h.render_state=="в кадре" and g.harbour.sea_node.visible,"breach")
	for p in sight.pages:check(p.cast_shadow==p.shadow_mode,"shadow")
	h.pump(h.count)
	check(h.render_state=="пусто" and h.surface_mesh.get_surface_count()==0 and h.pending_surface.is_empty(),"empty")
	g.leave()
	g.free()
	for k in 5:await process_frame
	print("DONE ",errors," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(errors)
