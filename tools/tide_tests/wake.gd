extends SceneTree
var g
var s
var flow
var deck
var mat=StandardMaterial3D.new()
var checks=0
var bad=0
func _initialize():call_deferred("run")
func ok(flag:bool,what:String):
	checks+=1
	if not flag:bad+=1
	print("CHECK ",what," ",flag)
func chip(p:Vector3,kind=0,size=.28):
	var b=g.fracture.fragment(s.hull.to_global(p),Vector3.ONE*size,mat,kind)
	b.linear_velocity=Vector3.ZERO
	b.angular_velocity=Vector3.ZERO
	b.basis=Basis.IDENTITY
	return b
func advance(n:int):
	for i in n:
		await physics_frame
		flow.step(1./60.)
		g.fracture.step_bending(1./60.)

func run():
	seed(627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.start(3)
	s=g.ship
	flow=g.fluid
	deck=flow.deck
	await advance(3)
	var floor=s.plate(Vector3(0,5.,7.),Vector3(10.,.15,3.),s.TEAL)
	s.anchor(floor)
	var src=floor.get_child(0).material_override
	var f=g.fracture
	var inherited=f.rubble_material(src)
	var matches=true
	for param in ["finish","stain","power","bump","paint","relief","meter","enamel"]:
		if inherited.get_shader_parameter(param)!=src.get_shader_parameter(param):matches=false
	ok(matches,"deck material paint and surface match")
	ok(inherited.get_shader_parameter("local_rubble") and not src.get_shader_parameter("local_rubble"),"texture follows debris, plate intact")
	ok(inherited==f.rubble_material(src),"reuses debris material")
	ok(f.rubble_material(mat)==mat,"untextured material shared unchanged")
	var verts=0
	var closed=true
	var parallel=0
	for k in 16:
		var shape=f.chip_mesh(k)
		var data=shape.surface_get_arrays(0)
		var v=data[Mesh.ARRAY_VERTEX]
		var n=data[Mesh.ARRAY_NORMAL]
		var ix=data[Mesh.ARRAY_INDEX]
		var edges={}
		verts+=v.size()
		for i in range(0,ix.size(),3):
			var a=ix[i]
			var b=ix[i+1]
			var c=ix[i+2]
			var normal=(v[c]-v[a]).cross(v[b]-v[a]).normalized()
			if normal.dot(n[a])<.999 or normal.dot(n[b])<.999 or normal.dot(n[c])<.999 or normal.dot(v[a])<=0.:closed=false
			if normal.abs()[normal.abs().max_axis_index()]>.9999:parallel+=1
			for edge in [[v[a],v[b]],[v[b],v[c]],[v[c],v[a]]]:
				var rev=[edge[1],edge[0]]
				if not edges.erase(rev):edges[edge]=true
		if edges.size():closed=false
	print("MESH vertices ",verts," axial tris ",parallel)
	ok(closed and parallel==240,"all 16 meshes closed, outward flat faces")
	f.basis=Basis(Vector3(1.,.6,.7).normalized(),1.1)
	f.origin=Vector3(3,6,9)
	f.hit_center=f.origin+f.basis.y*.15
	var v=f.release_direction(f.basis.z,Vector3(4.,.30,5.))
	ok(v.dot(f.basis.y)>.9 and is_equal_approx(v.length(),1.),"rotated panel faces outward at unchanged speed")
	f.hit_center=f.origin-f.basis.y*.15
	v=f.release_direction(f.basis.z,Vector3(4.,.30,5.))
	ok(v.dot(f.basis.y)<-.9 and is_equal_approx(v.length(),1.),"back surface")
	ok(f.release_direction(f.basis.z,Vector3.ONE)==f.basis.z,"solid block unchanged")
	f.basis=Basis.IDENTITY
	mat=src
	var pieces=[]
	for j in 3:
		pieces.append(chip(Vector3(0.,5.205+j*.23,7.)))
	var base=s.hull.position
	for i in 112:
		var t=float(i)/60.
		s.hull.position=base+Vector3(.022*sin(t),.08*sin(t*1.16),0.)
		s.lin_vel=Vector3(.022*cos(t),.0928*cos(t*1.16),0.)
		await advance(1)
	ok(deck.held.size()==3,"all layers settle")
	var pos=[]
	for r in pieces:pos.append(r.position)
	f.blast(pieces[0].position+Vector3(.45,-.08,0.),2.5,false)
	await advance(8)
	var moved=0
	for i in 3:
		if pieces[i].position.distance_to(pos[i])>.15 and not pieces[i].freeze:moved+=1
	ok(moved==3,"all layers move after second disturbance")
	print("FINAL ",checks," checks, failures ",bad," moved=",moved," released=",deck.releases)
	g.leave()
	g.free()
	for k in 6:await process_frame
	print("CLEAN ",get_node_count()," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	quit(bad)
