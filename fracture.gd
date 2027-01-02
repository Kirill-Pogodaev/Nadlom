extends RefCounted

# Positions and connectivity of standing parts are kept separate from moving wreckage.
const CELL=0.25
const POSTS=[Vector3(-6,0,-40),Vector3(6,0,-40),Vector3(-6,0,-46),Vector3(6,0,-46)]
const Materials=preload("res://debris_material.gd")
const DENSITY=Materials.DENSITY
# Dynamic, potentially bendable bodies only. Key by instance id so invalid
# entries can be pruned even after a level script deletes a body.
var bend_targets={}
var flow
const BEND_STRENGTH=[38.,15.,13.,9.,22.,8.,4.5,24.,18.]
var bend_vels={}
var bend_cooldowns={}
var g
var bounds={}
var fixtures={}
var sections=preload("res://support_sections.gd").new()
var dependents={}
var prop_order={}
var prop_checks={}
var pier={}
var deck={}
var rails={}
var fallen=[]
var scars={}

var chips={}

var noise=FastNoiseLite.new()
var physics=PhysicsMaterial.new()

var stats={"cut":0,"released":0,"chips":0,"dropped":0}
var hit_center=Vector3.ZERO

var hit_dir=Vector3.ZERO
var is_blast=false
var hot_sound=false

func _init(game):
	g=game
	physics.friction=.82
	physics.bounce=.055
	noise.frequency=1.8
	noise.seed=8127

func bounds_of(b):
	var s=b.get_meta("size")
	return b.transform*AABB(-s*.5,s)

func keys(box):
	var cells=[]
	var lo=(box.position*.5).floor()
	var hi=(box.end*.5).floor()
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for z in range(lo.z,hi.z+1):
				cells.append(Vector3i(x,y,z))
	return cells

func join(a,b):
	if not bounds[a].grow(.036).intersects(bounds[b].grow(.036)): return
	if a.has_meta("ladder")!=b.has_meta("ladder"): return
	if deck.has(a)!=deck.has(b): return
	if pier.has(a)!=pier.has(b): return
	if pier.has(a) and pier[a]!=pier[b]: return
	g.parts[a].append(b)
	g.parts[b].append(a)

func box_distance(a,b):
	return ((a.position-b.end).max(b.position-a.end)).max(Vector3.ZERO).length()

# Attach fixtures before gameplay. A shelf can carry dishes but cannot hold up a roof.
func build():
	var grid={}
	var nodes=[]
	var boxes:Array[AABB]=[]
	var padded:Array[AABB]=[]
	var structural:Array[bool]=[]
	var tested=PackedInt32Array()
	var attachments=[]
	# Insert in scene order. Look backwards as each piece enters the grid,
	# so a pair is tested once even when both pieces span several cells.
	for b in g.world.get_children():
		if b is Label3D or b is OmniLight3D:
			attachments.append(b)
			continue
		if not b is StaticBody3D or not b.has_meta("kind") or b.get_meta("kind")==8 or b.has_meta("mission_lock"): continue
		var box:AABB=bounds_of(b)
		var i=nodes.size()
		var solid=g.parts.has(b)
		nodes.append(b)
		bounds[b]=box
		boxes.append(box)
		padded.append(box.grow(.036))
		structural.append(solid)
		tested.append(-1)
		for id in keys(box.grow(.04)):
			if not grid.has(id): grid[id]=[]
			var bin=grid[id]
			if solid:
				for j in bin:
					if tested[j]==i or not structural[j]: continue
					tested[j]=i
					if padded[i].intersects(padded[j]): join(b,nodes[j])
			bin.append(i)
	for i in nodes.size():
		if structural[i]: continue
		var b=nodes[i]
		var box=boxes[i]
		if box.position.y<.08 and not b.has_meta("hinge"): continue
		var mount=b.get_meta("mount") if b.has_meta("mount") else null
		var ring=b.has_meta("ring")
		var best=INF
		var candidates=[]
		for id in keys(box.grow(1.25)):
			if not grid.has(id): continue
			for j in grid[id]:
				if i==j or tested[j]==i: continue
				tested[j]=i
				var other=nodes[j]
				var ob=boxes[j]
				if not structural[j]:
					if mount!=null or other.position.y>=b.position.y-.02 or absf(ob.end.y-box.position.y)>.18: continue
					if not ob.grow(.09).intersects(box): continue
				if ring and not other.has_meta("tower"): continue
				var score=mount.distance_to(mount.clamp(ob.position,ob.end)) if mount!=null else box_distance(box,ob)
				if not structural[j]: score+=.012
				if score<best-.01:
					best=score
					candidates.clear()
				if score<=best+.01: candidates.append(other)
		if candidates: fixtures[b]=candidates
	# Free-standing signs, lights and ladders need the closest host.
	# Restore scene order for ties. If the nearest point might be outside
	# the local search region, fall back to the full set.
	attachments.append_array(g.ladders)
	for item in attachments:
		var ladder=item is Array
		var p:Vector3=item[0]+Vector3.UP*(item[1]-.25) if ladder else item.position
		var local={}
		for id in keys(AABB(p,Vector3.ZERO).grow(2.)):
			if grid.has(id):
				for j in grid[id]: local[j]=true
		var indices=local.keys()
		indices.sort()
		var best=INF
		var links=[]
		var tolerance=.01 if ladder else 0.
		for attempt in 2:
			if attempt==1:
				indices=range(nodes.size())
				best=INF
				links.clear()
			for j in indices:
				if ladder and (not structural[j] or nodes[j].has_meta("ladder")): continue
				var box=boxes[j]
				var at=p.clamp(box.position,box.end)
				var d=p.distance_to(at) if ladder else p.distance_squared_to(at)
				if d<best-tolerance:
					best=d
					links.clear()
				if d<=best+tolerance: links.append(nodes[j])
			if best<(1.96 if ladder else 4.): break
		if ladder: rails[item[0]]=links
		elif links: item.reparent(links[0])

	sections.build(g,self)
	for obj in fixtures:
		prop_order[obj]=prop_order.size()
		for host in fixtures[obj]:_watch(host,obj)

func _watch(host,obj):
	if not dependents.has(host):dependents[host]={}
	dependents[host][obj]=true

func _unwatch(b):
	# A split can replace a host before it is unlinked. Notify only props
	# previously supported here. The exact support predicate is unchanged.
	if dependents.has(b):
		for child in dependents[b]:
			if fixtures.has(child):
				fixtures[child].erase(b)
				prop_checks[child]=true
		dependents.erase(b)
	if fixtures.has(b):
		for host in fixtures[b]:
			if dependents.has(host):
				dependents[host].erase(b)
				if dependents[host].is_empty():dependents.erase(host)
	prop_order.erase(b)
	prop_checks.erase(b)

func unlink(b):
	_unwatch(b)
	if g.parts.has(b):
		sections.forget(b,g.parts)
		for other in g.parts[b]: g.parts[other].erase(b)
		g.parts.erase(b)
	bounds.erase(b)
	fixtures.erase(b)
	g.burning.erase(b)
	g.fire_age.erase(b)
	g.heat.erase(b)
	deck.erase(b)
	pier.erase(b)
	scars.erase(b)
	g.dirty=true
	b.collision_layer=0
	b.collision_mask=0
	b.queue_free()

func can_carry(b):
	return b.get_meta("kind")!=6 and not b.has_meta("ladder")

func flood(stack,safe):
	while not stack.is_empty():
		var b=stack.pop_back()
		if not can_carry(b): continue
		for n in g.parts[b]:
			if not safe.has(n):
				safe[n]=b
				stack.append(n)

func components(pending):
	var sets=[]
	while pending:
		var root=pending.keys()[0]
		var queue=[root]
		var group=[]
		pending.erase(root)
		while queue:
			var b=queue.pop_back()
			group.append(b)
			for n in g.parts[b]:
				if pending.erase(n): queue.append(n)
		sets.append(group)
	return sets

func bridge(safe):
	if not deck: return
	var toes={}
	for b in pier:
		if safe.has(b) and bounds[b].end.y>=4.96:
			var id=pier[b]
			if not toes.has(id): toes[id]=[]
			toes[id].append(bounds[b].grow(.055))
	for span in components(deck.duplicate()):
		var contact={}
		var center=Vector3.ZERO
		var mass=0.
		for b in span:
			var vol=bounds[b].get_volume()
			mass+=vol
			center+=b.position*vol
			for id in toes:
				if contact.has(id): continue
				for foot in toes[id]:
					if bounds[b].intersects(foot):
						contact[id]=POSTS[id]
						break
		center/=mass
		# A corner loss leaves a heavy cantilever. Split across the longitudinal
		# seam so the loaded edge rotates around the remaining bearing.
		if contact.size()==4:
			for b in span: safe[b]=true
			continue
		var failing=[]
		var pivot=Vector3.ZERO
		if contact.size()==3:
			var missing=0
			while contact.has(missing): missing+=1
			var bad_z=POSTS[missing].z
			pivot=POSTS[missing^1]
			for b in span:
				if abs(b.position.z-bad_z)<3.01: failing.append(b)
				else: safe[b]=true
			# The opposite half now has two piers and is stable on its own.
			for b in span:
				if safe.has(b): b.set_meta("half_span",true)
		else:
			if contact.size()==2 and span[0].has_meta("half_span"):
				var ids=contact.keys()
				if POSTS[ids[0]].z==POSTS[ids[1]].z:
					for b in span: safe[b]=true
					continue
			failing=span
			for p in contact.values(): pivot+=p
			if contact: pivot/=contact.size()
		if not failing: continue
		var lean=Vector3(center.x-pivot.x,0,center.z-pivot.z)
		if contact.size()==3: lean.z=0.
		if not contact or lean.length()<.45:
			lean=Vector3(.4,0,.99)
		var torque=Vector3.UP.cross(lean.normalized())*.44
		var body=drop_group(failing,Vector3.DOWN*.24,torque,"bridge")
		body.mass=26000.
		body.continuous_cd=true

func grounded(b)->bool:
	return bounds[b].position.y<.07 and not deck.has(b) and not b.has_meta("ladder")

func collapse():
	# Custom level scripts can add parts outside the normal split path.
	if sections.section.size()!=g.parts.size():sections.build(g,self)
	var scope=sections.affected(g,self)
	var safe=sections.paths
	var stack=[]
	for b in scope:
		if grounded(b):
			stack.append(b)
			safe[b]=true
		else:
			# A validated neighbor leads to ground without the removed
			# supports. Glass and ladders cannot transmit that path.
			for n in g.parts[b]:
				if safe.has(n) and can_carry(n):
					safe[b]=n
					stack.append(b)
					break
	flood(stack,safe)
	if sections.changed.has(sections.bridge):bridge(safe)
	# Ladders are supported by buildings, never the reverse.
	for l in g.ladders.duplicate():
		if not sections.changed.has(sections.ladders.get(l[0],-1)):continue
		var hosts=rails.get(l[0],[])
		var held=false
		for host in hosts:
			if safe.has(host): held=true
		var legs=0
		for b in l[2]:
			if g.parts.has(b) and b.get_meta("size").y>1.: legs+=1
		if not held or legs==0:
			g.ladders.erase(l)
			rails.erase(l[0])
		else:
			for b in l[2]:
				if g.parts.has(b): safe[b]=true
	var pending={}
	for b in scope:
		if g.parts.has(b) and not safe.has(b):pending[b]=scope[b]
	sections.changed.clear()
	var groups=[]
	for island in components(sections.ordered(pending)):
		if island.size()<128:
			groups.append(island)
			continue
		# Large unsupported buildings tear along floor and bay boundaries.
		var bays={}
		for b in island:
			var bay=Vector3i((b.position/Vector3(5.,4.,5.)).floor())
			if not bays.has(bay): bays[bay]={}
			bays[bay][b]=true
		for bay in bays.values(): groups.append_array(components(bay))
	for group in groups:
		# A roof or facade comes off in connected sections, including its trim.
		var angle=Vector3(randf_range(-.54,.54),randf_range(-.12,.12),randf_range(-.54,.54))
		if group[0].has_meta("ladder"): angle=Vector3(.96,.0,.14)
		var body=drop_group(group,Vector3.DOWN*.34,angle,"section")
		if group.size()>10: g.sound(3,body.position)
	sections.changed.clear()
	# Visit only the dependency closure, in the same pass and insertion
	# order as the global fixture loop (including plates on shelves).
	var check=prop_checks.keys()
	var cursor=0
	while cursor<check.size():
		var parent=check[cursor]
		cursor+=1
		if not dependents.has(parent):continue
		for child in dependents[parent]:
			if not prop_checks.has(child):
				prop_checks[child]=true
				check.append(child)
	check.sort_custom(func(a,b):return prop_order[a]<prop_order[b])
	var changed=true
	while changed:
		changed=false
		for b in check:
			if not fixtures.has(b):continue
			var supported=false
			for host in fixtures[b]:
				if bounds.has(host):
					supported=true
					break
			if not supported:
				drop_group([b],Vector3.DOWN*.55,spin(1.3),"fixture")
				changed=true
	prop_checks.clear()
	g.dirty=false

func spin(scale_value):
	return Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1)).normalized()*scale_value

func body_at(at,mass,velocity,omega,category,can_bend=true):
	var r=RigidBody3D.new()
	r.position=at
	r.mass=clamp(mass,.08,35000.)
	r.collision_layer=2 if category=="chip" else 4
	r.collision_mask=5 if category=="chip" and mass<1. else 7
	r.physics_material_override=physics
	r.can_sleep=true
	# No game code listens for contact enter/leave events. Keep the four
	# contact points for stress, support checks and the direct-state API.
	r.contact_monitor=false
	r.max_contacts_reported=4
	r.linear_damp=.26
	r.angular_damp=.84
	r.linear_velocity=velocity
	r.angular_velocity=omega
	r.set_meta("category",category)
	g.world.add_child(r)
	g.scraps.append(r)
	if can_bend:bend_targets[r.get_instance_id()]=r
	if g.sim_paused:
		g.paused_vels[r.get_instance_id()]=[velocity,omega]
		r.linear_velocity=Vector3.ZERO
		r.angular_velocity=Vector3.ZERO
		r.freeze=true
	return r

func disable_light(n):
	if n is OmniLight3D: n.visible=false

# Instance uniforms reserve 16 global slots per mesh, even for hidden
# geometry in a MultiMesh. Only a moving part needs a rest transform.
const FIXED=preload("res://surface.gdshader")
const ANCHORED=preload("res://anchored.gdshader")
var moving_materials={}
var originals={}

func anchor_texture(mesh, reference: Transform3D):
	if not mesh is MeshInstance3D or mesh.has_meta("texture_anchor"): return
	var mat=mesh.material_override
	if not mat is ShaderMaterial: return
	if mat.shader==FIXED:
		if not moving_materials.has(mat):
			var anchored=ShaderMaterial.new()
			anchored.shader=ANCHORED
			for uniform in FIXED.get_shader_uniform_list():
				var value=mat.get_shader_parameter(uniform.name)
				if value!=null: anchored.set_shader_parameter(uniform.name,value)
			moving_materials[mat]=anchored
			originals[anchored]=mat
		mesh.material_override=moving_materials[mat]
	elif mat.shader!=ANCHORED: return
	for axis in 3:
		var row=Vector3(reference.basis.x[axis],reference.basis.y[axis],reference.basis.z[axis])
		mesh.set_instance_shader_parameter(["texture_x","texture_y","texture_z"][axis],Vector4(row.x,row.y,row.z,reference.origin[axis]))
	mesh.set_meta("texture_anchor",true)

var rubble_materials={}
func rubble_material(mat):
	if not mat is ShaderMaterial: return mat
	mat=originals.get(mat,mat)
	if mat.shader!=FIXED: return mat
	if not rubble_materials.has(mat):
		var local=mat.duplicate()
		local.set_shader_parameter("local_rubble",true)
		rubble_materials[mat]=local
	return rubble_materials[mat]

func drop_group(group,v,omega,category):

	var com=Vector3.ZERO
	var total=0.
	for b in group:
		var m=b.get_meta("size")
		var weight=max(.08,m.x*m.y*m.z*DENSITY[Materials.profile(b.get_meta("kind"),b)])
		com+=b.position*weight
		total+=weight
	com/=total
	var r=body_at(com,total,v,omega,category)
	r.set_meta("count",group.size())
	r.set_meta("bend_kind",group[0].get_meta("kind",4))
	r.set_meta(&"debris_profile",Materials.profile(group[0].get_meta("kind",4),group[0]))
	stats.released+=group.size()
	stats.dropped+=1
	for b in group:
		g.unbatch(b,true)
		var size=b.get_meta("size")
		var col=CollisionShape3D.new()
		col.shape=shape_for(size*.982)
		col.transform=Transform3D(b.basis,b.position-com)
		r.add_child(col)
		var visuals=[]
		for n in b.get_children():
			if n is CollisionShape3D or n is OccluderInstance3D: continue
			disable_light(n)
			anchor_texture(n,n.global_transform)
			n.reparent(r)
			visuals.append(n)
		if b.has_meta("panel") and visuals:
			col.set_meta("stock",[size,b.get_meta("kind"),visuals[0].material_override,visuals])
		if b.has_meta("tree_id"): g.lost_trees[b.get_meta("tree_id")]=true
		unlink(b)
	if category=="bridge": fallen.append(r)
	return r

func shape_for(size):
	if not g.shapes.has(size):
		var box=BoxShape3D.new()
		box.size=size
		g.shapes[size]=box
	return g.shapes[size]


# A box is refined only in the neighbourhood of an impact. Far portions stay
# intact. The finest cuts are quarter-metre sections even on the low preset.
var kept=[]
var removed=[]
var local_hit=Vector3.ZERO
var surface_kind=0
var basis=Basis.IDENTITY
var origin=Vector3.ZERO
var charred=false
var radius=0.
var loose=false

func split_box(center,size,depth):
	var half=size*.5
	var offset=(local_hit-center).abs()
	var close=(offset-half).max(Vector3.ZERO).length()
	if close>radius*1.16 and not loose:
		kept.append([center,size])
		return
	var axis=size.max_axis_index()
	var far=(offset+half).length()
	var distance=offset.length()
	var ratio=clamp(distance/max(.01,radius),0.,1.)
	var min_size=CELL
	if charred:
		min_size=1.1
		if size.y>.51 and size.x+size.z>1.:
			axis=1
			min_size=.51
	elif is_blast or loose:
		# Keep the fine outline but let material break away in larger masses.
		if far<=radius*.89 or loose:
			min_size=clampf(.26+ratio*1.17,.26,1.14)
			if surface_kind==6: min_size=.47
			elif surface_kind==1 and size.y>.32 and size.y>=size[axis]*.38:
				axis=1
				min_size=clamp(.25+ratio*.25,.25,.43)
			if loose and not is_blast: min_size=.46
	if size[axis]>min_size*1.15 and depth<13:
		var left=size
		var right=size
		var fraction=.5
		if far<radius*.84 or loose: fraction=randf_range(.446,.554)
		left[axis]*=fraction
		right[axis]-=left[axis]
		var d=Vector3.ZERO
		d[axis]=1.
		var k0=kept.size()
		var r0=removed.size()
		split_box(center-d*right[axis]*.5,left,depth+1)
		split_box(center+d*left[axis]*.5,right,depth+1)
		if r0==removed.size():
			kept.resize(k0)
			kept.append([center,size])
		elif is_blast and kept.size()==k0:
			var limit=clampf(.26+ratio*1.08,.26,1.06)
			if surface_kind==6: limit=min(limit,.51)
			if size[size.max_axis_index()]<=limit and (surface_kind!=1 or size.y<=.48):
				removed.resize(r0)
				removed.append([center,size])
		return
	var pos=origin+basis*center
	var edge=noise.get_noise_3dv(pos)*.22
	if loose or distance<radius*(1.+edge) or close<.024:
		removed.append([center,size])
	else: kept.append([center,size])

func chip_mesh(variant):
	if chips.has(variant):return chips[variant]
	# The original sheet has flat painted faces. Chip one corner instead
	# of warping all eight vertices and averaging normals across edges.
	var rng=RandomNumberGenerator.new()
	rng.seed=variant+766
	var corner=variant&7
	var points=[]
	for i in 8:
		points.append(Vector3(1 if i&1 else -1,1 if i&2 else -1,1 if i&4 else -1)*.46)
	var cuts={}
	for bit in [1,2,4]:
		var neighbor=corner^bit
		cuts[neighbor]=points[corner].lerp(points[neighbor],rng.randf_range(.10,.24))
	var cap=cuts.values()
	if (cap[2]-cap[0]).cross(cap[1]-cap[0]).dot(points[corner])<0.:cap.reverse()
	var faces=[cap]
	for q in [[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]:
		var face=[]
		for i in 4:
			if q[i]==corner:
				face.append(cuts[q[(i+3)%4]])
				face.append(cuts[q[(i+1)%4]])
			else:face.append(points[q[i]])
		faces.append(face)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces:
		var normal=(face[2]-face[0]).cross(face[1]-face[0]).normalized()
		for i in range(2,face.size()):
			for j in [0,i-1,i]:
				st.set_normal(normal)
				st.add_vertex(face[j])
	st.index()
	chips[variant]=st.commit()
	return chips[variant]

# Radial motion nearly parallel to a plate jams shards into the uncut
# rim in the first few Jolt steps. Redirect a surface break through its
# open face, preserving speed, collisions and individual angular motion.
func release_direction(direction:Vector3,panel_size:Vector3)->Vector3:
	var axis=panel_size.min_axis_index()
	var depth=panel_size[axis]
	if depth<=0. or depth>.65*minf(panel_size[(axis+1)%3],panel_size[(axis+2)%3]):return direction
	var normal=basis[axis].normalized()
	var offset=normal.dot(hit_center-origin)
	if absf(offset)>.55*depth+.10:return direction
	if absf(offset)<.01:offset=direction.dot(normal)
	if offset<0.:normal=-normal
	var along=direction.dot(normal)
	if along>=.91:return direction
	var tangent=direction-normal*along
	return (tangent*.43+normal).normalized()

func fragment(pos,size,mat,kind,profile=-1,panel_size:Vector3=Vector3.ZERO):
	var dist=pos.distance_to(hit_center)
	var radial=(pos-hit_center).normalized()
	if radial.is_zero_approx(): radial=Vector3.UP
	var strength=clamp(1.-dist/max(.01,radius*1.24),.09,1.)
	var velocity=hit_dir*(1.1+strength*3.2)+spin(1.25)
	if is_blast:
		var direction=release_direction((radial+Vector3.UP*.42+spin(.27)).normalized(),panel_size)
		velocity=direction*(2.3+strength*10.6)*randf_range(.74,1.18)
	elif charred:
		velocity=Vector3.DOWN*.62+spin(.65)
	if pos.y<.55: velocity.y=abs(velocity.y)+.55
	if charred:
		size*=Vector3(.91,.47,.83)
	if profile<0:profile=Materials.profile(kind)
	var m=Materials.mass_for(size,profile)
	# Quantise only the collision proxy cache, never the visual or impact point.
	var physical=(size*.89).snapped(Vector3.ONE*.015).max(Vector3.ONE*.026)
	var short_box=physical[physical.max_axis_index()]<1.35
	var r=body_at(pos,m,velocity,spin((2.5+7.*strength)*(.28 if charred else 1.)),"chip",not short_box)
	r.set_meta(&"debris_profile",profile)
	r.basis=basis
	r.set_meta("bend_kind",kind)
	r.set_meta("chip_size",size)
	r.set_meta("chip_mat",mat)
	var col=CollisionShape3D.new()
	col.shape=shape_for(physical)
	# A chip has a single immutable, axis-aligned local collision box.
	# This flag only affects the bending test, not subsequent damage.
	if short_box:
		r.set_meta(&"short_bend_box",true)
	r.add_child(col)
	var geometry=chip_mesh(randi()%16)
	var shader=rubble_material(mat)
	# Keep alpha sorting, range culling and articulated geometry on their
	# original nodes. Opaque immutable shards can share the entire draw.
	var opaque=(shader is StandardMaterial3D and shader.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED) or (shader is ShaderMaterial and shader.shader==FIXED)
	if short_box and size.length()>=.38 and opaque:
		add_to_page(r,size,geometry,shader)
	else:
		var n=MeshInstance3D.new()
		n.mesh=geometry
		n.scale=size
		n.material_override=shader
		r.add_child(n)
		r.sleeping_state_changed.connect(sync_chip.bind(r,n),CONNECT_DEFERRED)
		r.tree_exiting.connect(forget_parked.bind(r),CONNECT_ONE_SHOT)
		if size.length()<.38:
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visibility_range_end=42.+g.quality*12
	r.continuous_cd=not charred and physical[physical.min_axis_index()]<.083
	if short_box:
		r.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
		r.reset_physics_interpolation()
	if flow:flow.register_floater(r,size)
	stats.chips+=1
	return r

func refresh_links(b,new_blocks):
	sections.replace(b,new_blocks)
	var old=g.parts.get(b,[])
	for a in new_blocks:
		for other in old:
			if not other.is_queued_for_deletion(): join(a,other)
		for other in new_blocks:
			if a==other: break
			join(a,other)
	# Only a fragment touching the previous mounting point can keep a prop up.
	for obj in dependents.get(b,{}):
		var list=fixtures[obj]
		if not list.has(b): continue
		list.erase(b)
		var box=bounds[obj]
		var before=box_distance(box,bounds[b])
		for a in new_blocks:
			if box_distance(box,bounds[a])<before+.055:
				list.append(a)
				_watch(a,obj)
	for point in rails:
		var list=rails[point]
		if list.has(b):
			list.erase(b)
			for a in new_blocks:
				if bounds[a].grow(1.).has_point(Vector3(point.x,a.position.y,point.z)): list.append(a)

func trim_to_regions(b,regions):
	# Decorations are moved with surviving or ejected material. Clip long frame
	# strips rather than letting a whole window sill hover across a hole.
	for n in b.get_children():
		if n==b.get_child(0) or n is CollisionShape3D or n is OccluderInstance3D: continue
		if n is MeshInstance3D and n.mesh is BoxMesh and n.basis.is_equal_approx(Basis.IDENTITY):
			var s=n.mesh.size
			var box=AABB(n.position-s*.5,s)
			var outer=b.get_meta("size")
			for region in regions:
				var clipped=AABB(region[0]-region[1]*.5,region[1])
				for a in 3:
					if clipped.end[a]>=outer[a]*.5-.0001: clipped.size[a]+=.4
					if clipped.position[a]<=-outer[a]*.5+.0001:
						clipped.position[a]-=.4
						clipped.size[a]+=.4
				var overlap=box.intersection(clipped)
				if overlap.get_volume()<.000001: continue
				var patch=MeshInstance3D.new()
				patch.mesh=BoxMesh.new()
				patch.mesh.size=overlap.size
				patch.position=overlap.get_center()-region[0]
				patch.material_override=n.material_override
				region[2].add_child(patch)
				if region[2] is RigidBody3D:
					anchor_texture(patch,b.global_transform*Transform3D(Basis.IDENTITY,overlap.get_center()))
		else:
			var near=INF
			var owner=null
			for region in regions:
				var d=region[0].distance_squared_to(n.position)
				if d<near:
					owner=region[2]
					near=d
			if owner is RigidBody3D:
				disable_light(n)
				anchor_texture(n,n.global_transform)
			n.reparent(owner)

func cut(b,at,r,dir,blast=false,burnt=false):
	if b.is_queued_for_deletion(): return
	var k=b.get_meta("kind")
	if b.has_meta("logger_tree"): return
	var size=b.get_meta("size")
	var solid=g.parts.has(b)
	var force=at.direction_to(b.position)*3.+Vector3.UP if blast else dir*2.
	if b.has_meta("mission_lock"):
		hit_center=at
		hit_dir=dir
		is_blast=blast
		charred=burnt
		basis=b.basis
		radius=r
		var axis=size.max_axis_index()
		var piece=size
		piece[axis]/=7.
		for index in range(-3,4):
			var offset=Vector3.ZERO
			offset[axis]=piece[axis]*index
			fragment(b.to_global(offset),piece,g.material("e33724",0),0)
		g.sound(3,b.position)
		unlink(b)
		return
	if b.has_meta("glb_furniture"):
		# Preserve the exact real Blender GLB furniture mesh as a tumbling physics prop (NEVER turn into brown wood cubes!).
		if b.get_child_count()>0 and b.get_child(0) is MeshInstance3D and not b.get_child(0).visible:
			b.get_child(0).queue_free()
		drop_group([b],force*1.15+Vector3.UP*0.8,spin(2.4),"fixture")
		g.sound(0,b.global_position)
		return
	if k==7: g.blasts.append([b.position,6.5])
	if k==8:
		var rtree=drop_group([b],Vector3(1.47,0,-1.26)+force*.25,Vector3(.43,0,.51),"tree")
		rtree.mass=560.
		return
	if k==6 and not hot_sound:
		g.sound(7,b.position)
		hot_sound=true
	if b.has_meta("tower"):
		# Crack the cylindrical shell instead of leaving a complete upright
		# cylinder where the destroyed section used to stand.
		hit_center=at
		hit_dir=dir
		radius=max(2.5,r)
		is_blast=blast
		charred=false
		for i in 10:
			var a=TAU*i/10.
			basis=Basis(Vector3.UP,a)
			for y in [-.75,.75]:
				fragment(b.position+basis*Vector3(0,y,1.29),Vector3(.76,1.48,.51),b.get_child(0).material_override,k)
		unlink(b)
		return
	if g.level==1 and not b.has_meta("panel"):
		# Restore the fixture before counting its decorative children.
		g.unbatch(b,true)
	if not b.has_meta("panel") and (solid or b.get_child_count()>2 or k==7 or size.length()>3.3):
		drop_group([b],force,spin(1.7 if burnt else 3.3),"fixture")
		return
	surface_kind=k
	local_hit=b.to_local(at)
	basis=b.basis
	origin=b.position
	hit_center=at
	hit_dir=dir
	is_blast=blast
	radius=r
	charred=burnt
	loose=burnt or not solid or k==6
	kept.clear()
	removed.clear()
	split_box(Vector3.ZERO,size,0)
	if not removed: return
	stats.cut+=1
	g.unbatch(b,true)
	var mat=b.get_child(0).material_override
	var new_blocks=[]
	var regions=[]
	for item in kept:
		var a=g.block(b.to_global(item[0]),item[1],b.get_meta("color"),k,true)
		a.basis=b.basis
		a.set_meta("panel",true)
		if b.has_meta("ore_screen"): a.set_meta("ore_screen",true)
		if deck.has(b): deck[a]=true
		if b.has_meta("half_span"): a.set_meta("half_span",true)
		if pier.has(b): pier[a]=pier[b]
		bounds[a]=bounds_of(a)
		a.get_child(0).material_override=mat
		if g.burning.has(b):
			g.burning[a]=g.burning[b]
			g.fire_age[a]=g.fire_age.get(b,0.)
		new_blocks.append(a)
		regions.append([item[0],item[1],a])
	for item in removed:
		var chip=fragment(b.to_global(item[0]),item[1],mat,k,Materials.profile(k,b),size)
		regions.append([item[0],item[1],chip])
	if b.get_child_count()>2: trim_to_regions(b,regions)
	if solid and new_blocks: refresh_links(b,new_blocks)
	unlink(b)

func panel_shape(car,n):
	var size=n.get_aabb().size
	if size.length()<.22 and not n.mesh is CylinderMesh: return
	if n.mesh is CylinderMesh and n.position.y<.56 and abs(n.position.z)<1.6:
		n.set_meta("wheel_id",str(Vector2(sign(n.position.x),sign(n.position.z))))
		if size.x<.6: return
	g.shape(car,size,n.position+n.basis*n.get_aabb().get_center() if car.has_meta("sectioned") else n.position)
	var col=car.get_child(-1)
	col.basis=n.basis
	n.set_meta("panel_shape",col)

func remove_shape(n):
	if n.has_meta("panel_shape"):
		var col=n.get_meta("panel_shape")
		col.disabled=true
		col.queue_free()
		n.remove_meta("panel_shape")

# Subdivide only near the impact. A new collision box follows each surviving piece.
func chip_panel(car,n,hit,r,center,size,groups):
	var half=size*.5
	var delta=hit-center
	var d=delta.distance_to(delta.clamp(-half,half))
	var axis=size.max_axis_index()
	if d<=r and size[axis]>(clampf(r*.3,.16,.34) if car.has_meta("sectioned") else max(.19,r*.54)) and delta.length()+half.length()>r:
		size[axis]*=.5
		var offset=Vector3.ZERO
		offset[axis]=size[axis]*.5
		chip_panel(car,n,hit,r,center-offset,size,groups)
		chip_panel(car,n,hit,r,center+offset,size,groups)
		return
	var piece=MeshInstance3D.new()
	piece.mesh=BoxMesh.new()
	piece.mesh.size=size
	piece.material_override=n.material_override
	piece.transform=n.transform.translated_local(center)
	piece.set_meta("vehicle_zone",n.get_meta("vehicle_zone","trim"))
	car.add_child(piece)
	if d<=r:
		groups[piece.get_instance_id()]=[piece]
	else:
		g.shape(car,size,piece.position)
		var col=car.get_child(-1)
		col.basis=piece.basis
		piece.set_meta("panel_shape",col)

func vehicle_blast(car,at,r):
	# Measure from the closest remaining surface, including rotated cars.
	var dist=r
	var contact=at
	for n in car.get_children():
		if not n is MeshInstance3D or n.is_queued_for_deletion(): continue
		var box=n.get_aabb()
		var p=n.to_global(n.to_local(at).clamp(box.position,box.end))
		if p.distance_to(at)<dist:
			dist=p.distance_to(at)
			contact=p
	var power=clampf(1.-dist/r,0.,1.)
	if power<.22: return
	var inside=car.to_local(at).abs()
	var direct=power>.91 or (inside.x<.8 and inside.z<1.85 and inside.y<1.55)
	damage_vehicle(car,contact,at.direction_to(car.position)*power,4,direct,.08+1.55*power*power)

func damage_vehicle(car,at,dir,slot,blast=false,reach=0.):
	if not is_instance_valid(car) or car.get_meta("destroyed",false): return
	if car.has_meta(&"rigid_draw"):
		var draws=car.get_meta(&"rigid_draw")
		draws.restore(car)
		car.remove_meta(&"rigid_draw")
		draws.free()
	var momentum=car.velocity.limit_length(9.)
	var radius_m=.34 if slot==3 else (.105 if slot==0 else .078)
	if reach>0.: radius_m=reach
	var groups={}
	var wheels={}
	var stop=blast
	var glass=false
	var panels=car.get_children()
	for n in panels:
		if not n is MeshInstance3D or n.is_queued_for_deletion(): continue
		var hit=n.to_local(at)
		var box=n.get_aabb()
		if not blast and hit.distance_to(hit.clamp(box.position,box.end))>radius_m: continue
		var zone=n.get_meta("vehicle_zone","trim")
		if car.has_meta("sectioned") and n.name.begins_with("Tire") and not blast:continue
		if n.has_meta("wheel_id"):
			wheels[n.get_meta("wheel_id")]=true
			stop=true
			continue
		if zone=="motor": stop=true
		if zone=="glass": glass=true
		remove_shape(n)
		if not blast and n.mesh is BoxMesh and box.size.length()>.24:
			chip_panel(car,n,hit,max(.32,radius_m) if zone=="glass" else radius_m,Vector3.ZERO,box.size,groups)
			n.queue_free()
		else:
			var key=n.get_instance_id()
			if blast and box.size.length()<.56: key=str((n.position*2.).round())
			if blast and car.has_meta("sectioned"):key=str((n.position/.83).round())
			if not groups.has(key): groups[key]=[]
			groups[key].append(n)
	for n in panels:
		if n.is_queued_for_deletion(): continue
		if n is Label3D:
			if blast or n.global_position.distance_to(at)<radius_m+.31: n.queue_free()
		elif n is MeshInstance3D and n.mesh is CylinderMesh and n.position.y<.56 and abs(n.position.z)<1.6:
			var wheel=str(Vector2(sign(n.position.x),sign(n.position.z)))
			if wheels.has(wheel):
				remove_shape(n)
				if not groups.has(wheel): groups[wheel]=[]
				groups[wheel].append(n)
	if not blast and not car.has_meta("sectioned"):
		var frame=false
		for panel in car.get_children():
			if panel is MeshInstance3D and not panel.is_queued_for_deletion() and panel.has_meta("panel_shape") and panel.get_meta("vehicle_zone","")=="floor":
				frame=true
				break
		if not frame:
			# Release whatever remains with the last piece of the floor.
			stop=true
			blast=true
			for rest in car.get_children():
				if rest.is_queued_for_deletion(): continue
				if rest is Label3D: rest.queue_free()
				if rest is MeshInstance3D:
					var taken=false
					for bucket in groups.values():
						if rest in bucket:
							taken=true
							break
					if not taken:
						remove_shape(rest)
						groups[rest.get_instance_id()]=[rest]
	if stop:
		car.set_meta("engine_hp",0.)
		car.velocity=Vector3.ZERO
	if blast:
		car.set_meta("destroyed",true)
		car.collision_layer=0
		car.collision_mask=0
	for key in groups:
		var nodes=groups[key]
		var bounds_local=AABB()
		var first=true
		for n in nodes:
			if n is MeshInstance3D:
				var box=n.transform*n.get_aabb()
				bounds_local=box if first else bounds_local.merge(box)
				first=false
		var body=RigidBody3D.new()
		g.world.add_child(body)
		body.global_transform=car.global_transform*Transform3D(Basis.IDENTITY,bounds_local.get_center())
		var zone=String(nodes[0].get_meta("vehicle_zone","trim"))
		var profile=Materials.vehicle_profile(zone)
		body.mass=Materials.panel_mass(bounds_local.size,profile)
		body.collision_layer=2
		body.set_meta("category","chip")
		body.collision_mask=5
		body.physics_material_override=physics
		g.shape(body,bounds_local.size.max(Vector3.ONE*.045)*.88)
		for n in nodes:
			anchor_texture(n,n.global_transform)
			n.reparent(body)
		body.linear_velocity=momentum+dir*2.+at.direction_to(body.position)*(5. if blast else 2.)+Vector3.UP*randf_range(2.,4.)
		body.angular_velocity=spin(4.)
		body.set_meta(&"debris_profile",profile)
		# A hollow vehicle part keeps its lightweight gameplay mass. Shape
		# dimensions are an envelope, not the volume of a solid metal block.
		bend_targets[body.get_instance_id()]=body
		g.scraps.append(body)
		if g.sim_paused:
			g.paused_vels[body.get_instance_id()]=[body.linear_velocity,body.angular_velocity]
			body.linear_velocity=Vector3.ZERO
			body.angular_velocity=Vector3.ZERO
			body.freeze=true
	stats.cut+=groups.size()
	if glass: g.sound(7,at)

# Real physical bending-stress fracture: computes local bending moment
# M = F * lever from actual Jolt contact points and impulses, breaking any
# elongated falling debris (roofs, slabs, beams, planks) right at the point
# of maximum stress with zero hardcoded break seams.
func step_bending(dt:float):
	# Draw updates follow the physics pose even at the slowest time scale.
	var started=Time.get_ticks_usec()
	for batch in live_pages:batch.draw()
	draw_us=Time.get_ticks_usec()-started
	if dt<=0.001: return
	if bend_targets.is_empty():return
	# A snapshot of keys permits snap_body() to append successors safely.
	for id in bend_targets.keys():
		var body=bend_targets[id]
		if not is_instance_valid(body) or body.is_queued_for_deletion() or body.has_meta("no_bend") or body.has_meta("indestructible_cargo"):
			bend_targets.erase(id)
			bend_vels.erase(id)
			bend_cooldowns.erase(id)
			continue
		if bend_cooldowns.has(id):
			bend_cooldowns[id]-=dt
			if bend_cooldowns[id]<=0.: bend_cooldowns.erase(id)
			bend_vels[id]=body.linear_velocity
			continue
		if body.sleeping:
			bend_vels[id]=body.linear_velocity
			continue
		var prev_v:Vector3=bend_vels.get(id,body.linear_velocity)
		bend_vels[id]=body.linear_velocity
		var dv=body.linear_velocity-prev_v
		var accel=dv.length()/maxf(dt,0.008)
		if accel<16.: continue
		var cols=[]
		var meshes=[]
		var lo=Vector3(INF,INF,INF)
		var hi=Vector3(-INF,-INF,-INF)
		for ch in body.get_children():
			if ch is CollisionShape3D and ch.shape is BoxShape3D:
				var hs=ch.shape.size*.5
				var b_aabb=ch.transform*AABB(-hs,hs*2.)
				lo=lo.min(b_aabb.position)
				hi=hi.max(b_aabb.end)
				cols.append(ch)
			elif ch is MeshInstance3D:
				meshes.append(ch)
		if cols.is_empty(): continue
		var span=hi-lo
		var axis=span.max_axis_index()
		var length=span[axis]
		var thick=maxf(.12,span[span.min_axis_index()])
		if length<1.35 or length/thick<2.2: continue
		var min_u=lo[axis]
		var max_u=hi[axis]
		var ds=PhysicsServer3D.body_get_direct_state(body.get_rid())
		var break_u=(min_u+max_u)*.5
		var best_sigma=0.
		var hit_world=body.global_position
		if body.get_meta("category","")=="tree" and accel<26.: continue
		var kind=int(body.get_meta("bend_kind",4))
		var yield_lim=BEND_STRENGTH[clampi(kind,0,BEND_STRENGTH.size()-1)]
		if body.get_meta("category","")=="tree": yield_lim*=2.4
		var n_contacts=ds.get_contact_count() if ds else 0
		if n_contacts>0:
			for ci in n_contacts:
				var cw=ds.get_contact_local_position(ci)
				var cl=body.to_local(cw)
				var u=clampf(cl[axis],min_u+.18,max_u-.18)
				var lever=minf(u-min_u,max_u-u)
				var imp=ds.get_contact_impulse(ci).length()
				var force_n=maxf(imp/maxf(dt,0.008),body.mass*accel*.55)
				var sigma=(force_n*(lever+.12*length))/(maxf(.5,body.mass)*maxf(.22,thick)*1.45)
				if sigma>best_sigma:
					best_sigma=sigma
					break_u=u
					hit_world=cw
		else:
			# Fallback when impulse occurred right at center-of-mass deceleration
			var lever=length*.28
			best_sigma=(body.mass*accel*(lever+.10*length))/(maxf(.5,body.mass)*maxf(.22,thick)*1.45)
			break_u=min_u+length*randf_range(.38,.62)
		if best_sigma>yield_lim:
			snap_body(body,axis,break_u,cols,meshes,hit_world,dv.normalized())

func snap_body(body:RigidBody3D,axis:int,break_u:float,cols:Array,meshes:Array,hit_world:Vector3,imp_dir:Vector3):
	var kind=int(body.get_meta("bend_kind",4))
	var base_vel=body.linear_velocity
	var base_ang=body.angular_velocity
	var b_basis=body.global_basis.orthonormalized()
	var b_origin=body.global_position
	var world_n=Vector3.ZERO
	world_n[axis]=1.
	world_n=(b_basis*world_n).normalized()
	var left_cols=[]
	var right_cols=[]
	var left_meshes=[]
	var right_meshes=[]
	# Single elongated box: split geometry & collision cleanly right at break_u.
	if cols.size()==1 and cols[0].shape is BoxShape3D:
		var ch:CollisionShape3D=cols[0]
		var full_s:Vector3=body.get_meta("chip_size",ch.shape.size)
		var local_c=ch.position
		var u_min=local_c[axis]-full_s[axis]*.5
		var u_max=local_c[axis]+full_s[axis]*.5
		var cut_u=clampf(break_u,u_min+.28,u_max-.28)
		var l_len=cut_u-u_min
		var r_len=u_max-cut_u
		if l_len<.22 or r_len<.22: return
		var l_size=full_s; l_size[axis]=l_len
		var r_size=full_s; r_size[axis]=r_len
		var d_loc=Vector3.ZERO; d_loc[axis]=1.
		var l_off=local_c+d_loc*((u_min+l_len*.5)-local_c[axis])
		var r_off=local_c+d_loc*((cut_u+r_len*.5)-local_c[axis])
		var mat=body.get_meta("chip_mat",meshes[0].material_override if meshes.size()>0 else null)
		var total_m=maxf(.4,body.mass)
		var frac=l_len/maxf(.01,full_s[axis])
		for side in 2:
			var s_size=l_size if side==0 else r_size
			var s_off=l_off if side==0 else r_off
			var s_mass=maxf(.15,total_m*(frac if side==0 else 1.-frac))
			var s_wp=b_origin+b_basis*s_off
			var r_vec=s_wp-b_origin
			var s_vel=base_vel+base_ang.cross(r_vec)+world_n*(-.45 if side==0 else .45)+Vector3.UP*.35
			var s_ang=base_ang+spin(.85)
			var is_tree_top=side==1 and body.get_meta("category","")=="tree"
			var nb=body_at(s_wp,s_mass,s_vel,s_ang,"tree" if is_tree_top else "chip")
			nb.global_basis=b_basis
			nb.set_meta("bend_kind",kind)
			nb.set_meta("chip_size",s_size)
			nb.set_meta("chip_mat",mat)
			nb.set_meta(&"debris_profile",Materials.profile(kind,body))
			if flow:flow.register_floater(nb,s_size)
			var nc=CollisionShape3D.new()
			nc.shape=shape_for((s_size*.92).snapped(Vector3.ONE*.015).max(Vector3.ONE*.026))
			nb.add_child(nc)
			var nm=MeshInstance3D.new()
			var bm=BoxMesh.new()
			bm.size=s_size
			nm.mesh=bm
			nm.material_override=mat
			nb.add_child(nm)
			# Preserve tree foliage (pine crown mesh) on the upper snapped section.
			if is_tree_top:
				for om in meshes:
					if is_instance_valid(om) and not (om.mesh is BoxMesh) and om.mesh!=g.meshes.get("trunk"):
						var rel_t=om.transform
						rel_t.origin-=s_off
						om.reparent(nb)
						om.transform=rel_t
						break
			bend_cooldowns[nb.get_instance_id()]=.32
			bend_vels[nb.get_instance_id()]=s_vel
	else:
		# Multi-piece wreckage (roof section, wall slab, bridge span): partition cleanly along break_u.
		for ch in cols:
			if ch.position[axis]<=break_u: left_cols.append(ch)
			else: right_cols.append(ch)
		if left_cols.is_empty() or right_cols.is_empty(): return
		for m in meshes:
			if m.position[axis]<=break_u: left_meshes.append(m)
			else: right_meshes.append(m)
		var l_mass=maxf(.4,body.mass*float(left_cols.size())/float(cols.size()))
		var r_mass=maxf(.4,body.mass-l_mass)
		for side in 2:
			var sc=left_cols if side==0 else right_cols
			var sm=left_meshes if side==0 else right_meshes
			var com_l=Vector3.ZERO
			for ch in sc: com_l+=ch.position
			com_l/=maxf(1.,float(sc.size()))
			var s_wp=b_origin+b_basis*com_l
			var r_vec=s_wp-b_origin
			var s_vel=base_vel+base_ang.cross(r_vec)+world_n*(-.55 if side==0 else .55)+Vector3.UP*.4
			var s_ang=base_ang+spin(.65)
			var nb=body_at(s_wp,l_mass if side==0 else r_mass,s_vel,s_ang,"section")
			nb.global_basis=b_basis
			nb.set_meta("bend_kind",kind)
			for ch in sc:
				var rel_t=ch.transform
				rel_t.origin-=com_l
				ch.reparent(nb)
				ch.transform=rel_t
			for m in sm:
				var rel_t=m.transform
				rel_t.origin-=com_l
				m.reparent(nb)
				m.transform=rel_t
			bend_cooldowns[nb.get_instance_id()]=.35
			bend_vels[nb.get_instance_id()]=s_vel
	g.sound(3,hit_world)
	for i in 5:
		g.puff(hit_world,"c2afa0",.22,spin(1.8)+Vector3.UP*.9,.35)
	g.scraps.erase(body)
	body.queue_free()
	stats.cut+=1

func strike(b,at,dir,slot):
	hot_sound=false
	if b.has_meta("vehicle"):
		damage_vehicle(b,at,dir,slot)
		return
	var k=b.get_meta("kind")
	if slot==0 and k in [2,4]:
		if b.get_child_count()<14: g.mesh(b,b.to_local(at),Vector3(.09,.035,.09),g.DARK)
		return
	var damage=[40,42,0,135][slot]
	if not scars.has(b): scars[b]={}
	var cell=Vector3i((b.to_local(at)/CELL).round())
	var local=scars[b]
	local[cell]=local.get(cell,0)+damage
	if local[cell]>=b.get_meta("hp"):
		cut(b,at,[.245,.168,0.,.56][slot],dir)
	else:
		if b.get_child_count()<14: g.mesh(b,b.to_local(at),Vector3(.075,.052,.075),g.DARK)
		g.puff(at,"998c7e",.117,Vector3.UP*.22,.25)

func blast(at,r,chained):
	hot_sound=false

	# A second explosion reanimates the pile instead of erasing it.
	var query=PhysicsShapeQueryParameters3D.new()
	query.shape=SphereShape3D.new()
	query.shape.radius=r
	query.transform.origin=at
	query.collision_mask=6
	var pushed={}
	for hit in g.get_world_3d().direct_space_state.intersect_shape(query,1400):
		var body=hit.collider
		if pushed.has(body): continue
		pushed[body]=true
		var speed=max(.15,1.-at.distance_to(body.position)/r)
		if body is RigidBody3D:
			var impulse=(at.direction_to(body.position)+Vector3.UP*.6)*speed*min(9.*body.mass,2900.)
			if flow:flow.wake_deck(body)
			body.apply_central_impulse(impulse)
			if body.collision_layer==4 and not chained:
				damage_fallen(body,at,Vector3.ZERO,r*.49,true)
	# Compound cars can exhaust a shape query in dense rubble.
	for pair in g.cars:
		var car=pair[0]
		if not car.get_meta("destroyed",false) and car.position.distance_to(at)<r+3.:
			vehicle_blast(car,at,r)
	var direct=[]
	for hit in g.nearby(at,r+.65):
		var b=hit.collider
		if b.is_queued_for_deletion(): continue
		if not b.has_meta("kind"): continue
		var point=at
		var d=at.distance_to(b.global_position)
		if b.has_meta("kind"):
			var half=b.get_meta("size")*.5
			point=b.to_global(b.to_local(at).clamp(-half,half))
			d=at.distance_to(point)
		var k=b.get_meta("kind")
		var reach=r*[.56,.69,.545,.77,.485,.60,.94,.82,.55][k]
		if chained and g.level==2: reach=r
		if d<=reach:
			direct.append([b,reach])
		elif d<r and randf()<.039:
			g.ignite(b)
	if chained:
		# Secondary shock waves release sections along existing joints. Use
		# bounded connected components rather than erasing or pulverising them.
		var sectors={}
		for pair in direct:
			var b=pair[0]
			if b.is_queued_for_deletion(): continue
			if b.has_meta("tower"):
				cut(b,at,pair[1],Vector3.ZERO,true)
			elif g.parts.has(b) and b.get_meta("kind")!=7:
				var key=Vector3i((b.position/3.5).floor())
				if not sectors.has(key): sectors[key]={}
				sectors[key][b]=true
			else:
				if b.get_meta("kind")==7: g.blasts.append([b.position,6.5])
				drop_group([b],at.direction_to(b.position)*3.,spin(1.3),"fixture")
		for sector in sectors.values():
			for cluster in components(sector):
				var v=at.direction_to(cluster[0].position)*2.6+Vector3.UP*.7
				drop_group(cluster,v,spin(1.14),"section")
	else:
		for pair in direct:
			if not pair[0].is_queued_for_deletion(): cut(pair[0],at,pair[1],Vector3.ZERO,true)



const Page=preload("res://debris_page.gd")
var live_pages=[]
var page_groups={}
var draw_us=0
var piles={}
var parked={}

func add_to_page(r:RigidBody3D,size:Vector3,geometry:Mesh,material:Material):
	var key=[geometry,material,Vector3i((r.position/32.).round())]
	if not page_groups.has(key):page_groups[key]=[]
	var pages=page_groups[key]
	var page=null
	for candidate in pages:
		if candidate.slots.size()<Page.SIZE:
			page=candidate
			break
	if not page:
		page=Page.new(g.world,geometry,material,parked)
		pages.append(page)
		live_pages.append(page)
	page.add(r,size)

func sync_chip(r,n):
	if not is_instance_valid(r) or not is_instance_valid(n): return
	if r.sleeping and not parked.has(r):
		var key=[n.mesh,n.material_override,(r.position/20.).floor()]
		if not piles.has(key): piles[key]=[]
		var pages=piles[key]
		var page=null
		for candidate in pages:
			if candidate.owners.size()<48:
				page=candidate
				break
		if not page:
			var inst=MultiMeshInstance3D.new()
			var multi=MultiMesh.new()
			multi.mesh=n.mesh
			multi.transform_format=MultiMesh.TRANSFORM_3D
			multi.instance_count=48
			multi.visible_instance_count=0
			inst.multimesh=multi
			inst.material_override=n.material_override
			inst.visibility_range_end=52.+g.quality*14.
			g.world.add_child(inst)
			page={"mesh":multi,"owners":[]}
			pages.append(page)
		var slot=page.owners.size()
		page.owners.append(r)
		page.mesh.visible_instance_count=slot+1
		page.mesh.set_instance_transform(slot,n.global_transform)
		parked[r]=[page,slot,n.global_transform]
		n.hide()
	elif not r.sleeping and parked.has(r):
		remove_parked(r)
		n.show()

func forget_parked(r):
	if parked.has(r):remove_parked(r)

func remove_parked(r):
	var pair=parked[r]
	var page=pair[0]
	var last=page.owners.pop_back()
	if last!=r:
		page.owners[pair[1]]=last
		parked[last][1]=pair[1]
		page.mesh.set_instance_transform(pair[1],parked[last][2])
	page.mesh.visible_instance_count=page.owners.size()
	parked.erase(r)

# Break individual panels even after a whole wall or bridge has come down.
func damage_fallen(r,at,d,range_m,explode):
	if r.is_queued_for_deletion() or r.has_meta("indestructible_cargo") or r.has_meta("no_bend"): return
	var broken=0
	for col in r.get_children():
		if not col.has_meta("stock") or col.is_queued_for_deletion(): continue
		var stock=col.get_meta("stock")
		var half=stock[0]*.5
		var local=col.to_local(at)
		if local.distance_to(local.clamp(-half,half))>range_m: continue
		surface_kind=stock[1]
		basis=col.global_basis
		origin=col.global_position
		hit_center=at
		local_hit=local
		hit_dir=d
		is_blast=explode
		loose=false
		charred=false
		radius=range_m
		kept.clear()
		removed.clear()
		split_box(Vector3.ZERO,stock[0],0)
		if not removed: continue
		var regions=[]
		for item in removed+kept:
			var chip=fragment(origin+basis*item[0],item[1],stock[2],surface_kind,-1,stock[0])
			chip.linear_velocity+=r.linear_velocity
			regions.append([item[0],item[1],chip])
		var container=Node3D.new()
		g.world.add_child(container)
		container.global_transform=col.global_transform
		container.set_meta("size",stock[0])
		for n in stock[3]:
			if is_instance_valid(n): n.reparent(container)
		if container.get_child_count()>1: trim_to_regions(container,regions)
		container.queue_free()
		col.queue_free()
		broken+=1
		stats.cut+=1
	if broken:
		r.set_meta("count",r.get_meta("count")-broken)
		if r.get_meta("count")==0:
			fallen.erase(r)
			g.scraps.erase(r)
			r.queue_free()
		else:
			r.sleeping=false
			r.mass=max(.2,r.mass*r.get_meta("count")/(r.get_meta("count")+float(broken)))

