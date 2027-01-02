extends RefCounted

# A close, intact, opaque rectangle can bound the entire visible part of
# the frustum. Use the actual front face of the mesh, never its collider.
# All tests run in hull coordinates so roll, pitch and translation cancel.
const Surface=preload("res://hold.gd").Surface
const CELL=4.0
const EDGE=0.005
const SEA_MASK=AABB(Vector3(-9.9,-.81,-4.93),Vector3(19.8,2.80,9.86))
var hold
var sea:Node3D
var boundary
var pages:Array=[]
var guard:=AABB()
var grid:Dictionary={}
var walls:Dictionary={}
var screen:=Rect2()
var eye:Transform3D
var near_z:float
var limit:=AABB()

class Wall:
	var box:AABB
	var axis:int
	var leaf:Node3D
	var door:Dictionary
	var owner:Node3D
	var layers:int
	var intact:=true

func register_wall(body:Node3D,door:Dictionary,paint:Shader):
	if body.get_child_count()==0 or body.get_meta(&"kind",0)==6:return
	var n=body.get_child(0)
	if not n is MeshInstance3D or not n.visible or not n.mesh is BoxMesh:return
	if n.visibility_range_end or n.visibility_range_begin or n.transparency>0.:return
	if n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:return
	var mat=n.material_override
	if mat is ShaderMaterial:
		if mat.shader!=paint:return
	elif not mat is StandardMaterial3D or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return
	var t:Transform3D=body.transform*n.transform
	if t.basis!=Basis.IDENTITY:return
	var size:Vector3=n.mesh.size
	var a=size.min_axis_index()
	if size[a]>.55 or minf(size[(a+1)%3],size[(a+2)%3])<.64:return
	var w=Wall.new()
	w.box=AABB(t.origin-size*.5,size)
	w.axis=a
	w.owner=body
	w.layers=n.layers
	var moving=not door.is_empty()
	if moving:
		w.door=door
		w.leaf=n
		w.box.position-=body.position
	walls[body]=w
	# Sliding leaves move less than 1.4 units. A missed candidate simply
	# keeps rendering. Every accepted candidate uses its current transform.
	var area=AABB(t.origin-size*.5,size).grow(3.0 if moving else 1.6)
	var lo=Vector3i((area.position/CELL).floor())
	var hi=Vector3i((area.end/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for z in range(lo.z,hi.z+1):
				var key=Vector3i(x,y,z)
				if not grid.has(key):grid[key]=[]
				grid[key].append(w)

func forget(body):
	if walls.has(body):
		walls[body].intact=false
		walls.erase(body)

# Each corner ray hits the same convex face beyond the near clip. Hence
# the rectangle between those rays is also covered, including its centre.
# Expand the screen slightly to include edge pixels on narrow viewports.
func _covered(w:Wall,rect:Rect2,mask:int)->bool:
	if not w.intact or (mask&w.layers)==0:return false
	var box=w.box
	if w.leaf:
		# Door tweens run after _process. During a slide keep the opening
		# visible until the leaf has actually reached its new position.
		if w.door.get("moving",false):return false
		if not w.leaf.visible or w.owner.basis!=Basis.IDENTITY:return false
		box.position+=w.owner.position
	var a=w.axis
	var p=eye.origin
	if p[a]>=box.position[a] and p[a]<=box.end[a]:return false
	var depth=(box.position[a] if p[a]<box.position[a] else box.end[a])-p[a]
	if depth*(-eye.basis.z[a])<=0.:return false
	var u=(a+1)%3
	var v=(a+2)%3
	var clip=AABB(p,Vector3.ZERO)
	for i in 4:
		var x=rect.position.x if (i&1)==0 else rect.end.x
		var y=rect.position.y if (i&2)==0 else rect.end.y
		var ray=eye.basis*Vector3(x,y,-1.)
		if absf(ray[a])<1e-6:return false
		var d=depth/ray[a]
		if d<=near_z:return false
		var hit=p+d*ray
		if hit[u]<=box.position[u]+EDGE or hit[u]>=box.end[u]-EDGE:return false
		if hit[v]<=box.position[v]+EDGE or hit[v]>=box.end[v]-EDGE:return false
		clip=clip.expand(hit)
	limit=clip.grow(EDGE)
	return true

# Enclose the perspective projection even if the nearest and furthest
# corners lie on different sides of an axis. A near-plane crossing keeps
# the whole screen as a conservative fallback.
func _projection(bounds:AABB)->Rect2:
	var b=eye.affine_inverse()*bounds
	if b.position.z>=0.:return Rect2()
	if b.end.z>=-near_z:return screen
	var a=Vector2(b.position.x,b.position.y)
	var z=Vector2(b.end.x,b.end.y)
	var small=-1./b.position.z
	var large=-1./b.end.z
	return Rect2((a*small).min(a*large),Vector2.ZERO).expand((z*small).max(z*large)).grow(.006).intersection(screen)

# Keep the original shadow passes. Pages only leave the colour pass when
# even their all-slots bounds cannot touch the visible volume. Reuse an
# oversized guard while the camera remains inside it.
func _pages(covered:bool):
	if covered:
		if guard.has_volume() and guard.encloses(limit):return
		guard=limit.grow(.20)
	elif not guard.has_volume():return
	else:guard=AABB()
	for page in pages:
		var mode=page.shadow_mode if not covered or guard.intersects(page.hull_box) else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if page.cast_shadow!=mode:page.cast_shadow=mode

func update(cam:Camera3D,hull:Transform3D):
	if not hold:return
	var wet=hold.surface_bounds.has_surface()
	var state=Surface.DRAW if wet else Surface.EMPTY
	var full=false
	var sea_blocked=false
	var exit_blocked=false
	var merged=false
	if cam and cam.projection==Camera3D.PROJECTION_PERSPECTIVE and not cam.get_viewport().use_xr:
		eye=hull.affine_inverse()*cam.get_camera_transform()
		var proj=cam.get_camera_projection()
		var corner=Vector2(1.015/proj.x.x,1.015/proj.y.y)
		screen=Rect2(-corner,2.*corner)
		near_z=cam.near+.006
		var water=screen
		if wet:
			water=_projection(hold.surface_bounds.grow(EDGE))
			if not water.has_area():state=Surface.OUTSIDE
		var key=Vector3i((eye.origin/CELL).floor())
		if grid.has(key):
			for w:Wall in grid[key]:
				if _covered(w,screen,cam.cull_mask):
					full=true
					if wet and state==Surface.DRAW and not hold.touches_surface(limit):state=Surface.BLOCKED
					break
				if wet and state==Surface.DRAW and water!=screen and _covered(w,water,cam.cull_mask) and not hold.touches_surface(limit):
					state=Surface.BLOCKED
		if full and (sea or boundary):
			var region=hull*limit
			var masked:bool=boundary.encloses_view(limit) if boundary else SEA_MASK.encloses(limit)
			if boundary:
				exit_blocked=masked or region.position.y>boundary.max_wave+.05
			if sea:
				var inside=masked and limit.position.x>hold.sea_span.x+.08 and limit.end.x<hold.sea_span.y-.08
				var crest:float=boundary.max_wave+.02 if boundary else .43
				sea_blocked=inside or region.position.y>crest or region.end.y< -crest
		# In sea mode the connected interface has exactly zero alpha below
		# the lowest possible trough minus .18 m. Keep the latest CPU mesh
		# pending and restore it as soon as any part could become visible.
		if state==Surface.DRAW and boundary and boundary.mode==2 and (hull*hold.surface_bounds).end.y< -boundary.max_wave-.20:
			merged=true
			state=Surface.BLOCKED
	if boundary:boundary.set_occluded(exit_blocked)
	_pages(full)
	if sea and sea.visible==sea_blocked:sea.visible=not sea_blocked
	hold.present_surface(state)
	if merged:hold.render_state="в море"
