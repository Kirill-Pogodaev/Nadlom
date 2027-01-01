extends RefCounted

# A continuous opaque side of Sever hides rigid interior details. This is
# a geometric proof in ship coordinates. A window, cut or missing plate
# interrupts coverage. Shadows, collisions and all game logic stay live.
const PLANE=5.
const BOTTOM=-.78
const SEAM=.18
const TOP=1.89
const GUARD=.50
const PAD=.68
const SHADOW=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const ONLY=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
class Detail:
	var node:MeshInstance3D
	var box:AABB
	var hidden:=false

var blockers={}
var details={}
var by_body={}
var spans=[[],[]]
var previous:=Vector3.INF
var center:=Vector3.INF
var stale:=true
var hidden:=0

func build(panels:Dictionary,moving:Dictionary,walls:Dictionary):
	for body in walls:
		var w=walls[body]
		if w.leaf or w.axis!=2 or w.layers!=1 or not body.get_meta(&"skin",false):continue
		var b:AABB=w.box
		var z=PLANE*signf(b.get_center().z)
		if b.position.z<z-.04 and b.end.z>z+.04:blockers[body]=b
	for body in panels:
		if moving.has(body):continue
		for n in body.get_children():
			if n is MeshInstance3D:
				_register(body,n,body.transform*n.transform)
			elif n.has_meta(&"ship_fixture"):
				# Baked GLB furnishings are rigid, with one level of mesh leaves.
				for child in n.get_children():
					if child is MeshInstance3D:_register(body,child,body.transform*n.transform*child.transform)

func _register(body,n:MeshInstance3D,t:Transform3D):
	if not n.visible or n.cast_shadow!=SHADOW or n.get_child_count()!=0 or not n.mesh:return
	var box=(t*n.get_aabb()).grow(.012)
	if box.position.y>TOP or box.end.y<BOTTOM or box.position.z>=PLANE or box.end.z<=-PLANE:return
	var d=Detail.new()
	d.node=n
	d.box=box
	details[d]=true
	if not by_body.has(body):by_body[body]=[]
	by_body[body].append(d)

func _show(d:Detail):
	if d.hidden:
		d.node.cast_shadow=SHADOW
		d.hidden=false
		hidden-=1

func _reset():
	if hidden:
		for d in details:_show(d)
	center=Vector3.INF

func forget(body):
	if by_body.has(body):
		for d in by_body[body]:
			_show(d)
			details.erase(d)
		by_body.erase(body)
	if blockers.erase(body):
		# Restore immediately, even when the edit and rendering occur in
		# different ticks. The next view uses only surviving wall spans.
		_reset()
		stale=true

func _merge(row:Array)->Array:
	var result=[]
	row.sort_custom(func(a,b):return a.x<b.x)
	for pair in row:
		var i=result.size()-1
		if i<0 or result[i].y<pair.x:result.append(pair)
		elif pair.y>result[i].y:result[i].y=pair.y
	return result

func _rebuild():
	for side in 2:
		var low=[]
		var high=[]
		spans[side].clear()
		for body in blockers:
			var box:AABB=blockers[body]
			if (box.position.z>0.)!=(side==1):continue
			var edge=Vector2(box.position.x+.018,box.end.x-.018)
			if box.position.y<BOTTOM and box.end.y>SEAM+.01:low.append(edge)
			if box.position.y<SEAM-.01 and box.end.y>TOP:high.append(edge)
		var upper=_merge(high)
		for a in _merge(low):
			for b in upper:
				var x0=maxf(a.x,b.x)
				var x1=minf(a.y,b.y)
				if x1>x0:spans[side].append(Vector2(x0,x1))
	stale=false

func _behind(box:AABB,eye:Vector3,side:int)->bool:
	# Projection onto the covered plane is monotone in depth for each
	# endpoint. Bound every ray for the entire +/- PAD camera volume.
	var a=box.position
	var b=box.end
	var near_z=b.z if side else -a.z
	if near_z>PLANE-.06:return false
	var far_z=a.z if side else -b.z
	var z=absf(eye.z)
	var t0=(z-PAD-PLANE)/(z-PAD-far_z)
	var t1=(z+PAD-PLANE)/(z+PAD-near_z)
	var y=eye.y-PAD
	if minf(lerpf(y,a.y,t0),lerpf(y,a.y,t1))<=BOTTOM:return false
	y=eye.y+PAD
	if maxf(lerpf(y,b.y,t0),lerpf(y,b.y,t1))>=TOP:return false
	var x=eye.x-PAD
	var x0=minf(lerpf(x,a.x,t0),lerpf(x,a.x,t1))
	x=eye.x+PAD
	var x1=maxf(lerpf(x,b.x,t0),lerpf(x,b.x,t1))
	for pair:Vector2 in spans[side]:
		if x0>pair.x and x1<pair.y:return true
	return false

func update(cam:Camera3D,eye:Vector3,unit:float):
	var old=previous
	previous=eye
	# The guard also covers interpolated cameras. On a jump, an orthogonal
	# view, stereo or an unusually large near clip, draw the normal geometry.
	if not cam or absf(eye.z)<PLANE+2. or eye.distance_squared_to(old)>.25 or cam.projection!=Camera3D.PROJECTION_PERSPECTIVE or (cam.cull_mask&1)==0 or cam.get_viewport().use_xr or unit<1. or cam.near>.2 or cam.fov>100.:
		_reset()
		return
	# A resize or a change to the projection may enlarge the near plane
	# without moving the eye. Recheck it even for a cached viewpoint.
	var ext=cam.get_camera_projection().get_viewport_half_extents()
	if ext.length()+cam.near>unit:
		_reset()
		return
	if eye.distance_squared_to(center)<=GUARD*GUARD:return
	if stale:_rebuild()
	center=eye
	var side=1 if eye.z>0. else 0
	for d:Detail in details:
		var covered=not spans[side].is_empty() and _behind(d.box,eye,side)
		if d.hidden==covered:continue
		if not covered:_show(d)
		else:
			d.node.cast_shadow=ONLY
			d.hidden=true
			hidden+=1
