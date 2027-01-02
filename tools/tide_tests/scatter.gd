extends SceneTree
var g
var s
var f
var bodies=[]
var first=[]
var invalid=0
var peak=[]
var start_y=0.
func _initialize():call_deferred("run")
func run():
	seed(627)
	g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.demo=true
	g.start(3)
	s=g.ship
	f=g.fracture
	for i in 6:await physics_frame
	seed(2314)
	var hit=s.hull.to_global(Vector3(3.0,2.0,-2.8))
	start_y=hit.y
	s.damage(hit,4.7,Vector3.ZERO,true)
	for r in g.scraps:
		if not r.has_meta("chip_size"):continue
		if absf(r.position.y-hit.y)>.48: continue
		bodies.append(r)
		first.append(r.global_position)
		peak.append(0.)
	print("COUNT ",bodies.size()," all ",g.scraps.size()," seed=",hash(first)," origin ",hit)
	for t in 181:
		if t in [0,1,6,12,24,45,90,180]:snapshot(t)
		g.fluid.step(1./60.)
		f.step_bending(1./60.)
		await physics_frame
		for i in bodies.size():
			peak[i]=maxf(peak[i],bodies[i].position.y-first[i].y)
	var smooth=0
	var align=0
	var faces=0
	var err=0
	for k in 16:
		var mesh=f.chip_mesh(k)
		var data=mesh.surface_get_arrays(0)
		var v=data[Mesh.ARRAY_VERTEX]
		var n=data[Mesh.ARRAY_NORMAL]
		var ix=data[Mesh.ARRAY_INDEX]
		for i in range(0,(ix.size() if ix!=null else v.size()),3):
			var a=ix[i] if ix!=null else i
			var b=ix[i+1] if ix!=null else i+1
			var c=ix[i+2] if ix!=null else i+2
			var normal=(v[c]-v[a]).cross(v[b]-v[a]).normalized()
			if normal.dot(n[a])<.999 or normal.dot(n[b])<.999 or normal.dot(n[c])<.999:smooth+=1
			if normal.abs()[normal.abs().max_axis_index()]>.9999:align+=1
			if normal.dot(v[a])<.0:err+=1
			faces+=1
	print("MESH triangles=",faces," smooth=",smooth," parallel=",align," inverted=",err)
	g.leave()
	g.free()
	for k in 4: await process_frame
	quit(invalid)
func snapshot(t):
	var d=[]
	var v=[]
	var z=[]
	var held=0
	var above=0
	var risen=0
	var travelled=0
	for i in bodies.size():
		var b=bodies[i]
		var offset=b.position-first[i]
		d.append(offset.length())
		z.append(Vector2(offset.x,offset.z).length())
		v.append(b.linear_velocity.length())
		if b.freeze:held+=1
		if b.position.y>start_y+.35:above+=1
		if peak[i]>.4:risen+=1
		if d[i]>1.:travelled+=1
		if not b.global_transform.is_finite():invalid+=1
	if d.is_empty():
		invalid+=1
		return
	d.sort()
	z.sort()
	v.sort()
	var k=d.size()/2
	print("T=",t," d50 %.3f r50 %.3f v50 %.3f above %d risen %d travel1 %d held %d invalid %d"%[d[k],z[k],v[k],above,risen,travelled,held,invalid])
