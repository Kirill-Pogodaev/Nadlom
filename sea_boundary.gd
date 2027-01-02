extends MeshInstance3D

# A hull-local exit surface for rays leaving a dry compartment below sea level.
# Its faces point inward. Real opaque geometry closes it without stencil,
# per-hole draw calls, physics queries or a full-screen depth pass.
var water:ShaderMaterial
var sea:ShaderMaterial
var span:=Vector2.INF
var mode:=-1
var last_time:=-INF
var last_sea_time:=-INF
var air:Array=[]
var max_wave:=0.
var vessel:WeakRef
var requested:=false
var occluded:=false

func setup(ship):
	name="SeaBoundary"
	vessel=weakref(ship)
	max_wave=.41*absf(ship.wave_amp)+.55*absf(ship.storm_mix)
	if ship.draws:ship.draws.sight.boundary=self
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water=ship.hold.surface_node.material_override
	sea=ShaderMaterial.new()
	sea.shader=preload("res://sea_boundary.gdshader")
	sea.render_priority=-2
	material_override=sea
	for mat in [sea,water]:
		mat.set_shader_parameter("wave_amp",ship.wave_amp)
		mat.set_shader_parameter("storm_mix",ship.storm_mix)
	visible=false
	ship.hull.add_child(self)
	_resize(ship)

func _ring(ship,x:float)->PackedVector3Array:
	var ring=PackedVector3Array()
	var width:float=ship.beam(x)
	# Follow the same four rounded strakes, bilge and deck as ship.shell().
	for side in [-1.,1.]:
		for i in 6:
			var j=i if side<0. else 5-i
			var y=2. if j==0 else -.82-.96*sin((j-1)*PI/8.)
			var z=width if j==0 else ship.bilge_z(width,y)
			ring.append(Vector3(x,y,side*z))
	return ring

func _resize(ship):
	span=Vector2(ship.x_min_hull,ship.x_max_hull)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x=span.x
	var a=_ring(ship,x)
	# Godot fronts are clockwise. Use the same winding along every strip.
	for i in range(1,a.size()-1):
		st.add_vertex(a[0])
		st.add_vertex(a[i])
		st.add_vertex(a[i+1])
	while x<span.y:
		# The middle 22 m have identical rings. Keep exactly the original
		# endpoints before the curved sections, including after a cut.
		var step=.5
		if x>=-12. and x<9.5:step=.5*floorf((10.-x)*2.)
		x=minf(span.y,x+step)
		var b=_ring(ship,x)
		for j in a.size():
			var k=(j+1)%a.size()
			st.add_vertex(a[j])
			st.add_vertex(b[j])
			st.add_vertex(a[k])
			st.add_vertex(a[k])
			st.add_vertex(b[j])
			st.add_vertex(b[k])
		a=b
	for i in range(1,a.size()-1):
		st.add_vertex(a[0])
		st.add_vertex(a[i+1])
		st.add_vertex(a[i])
	st.index()
	mesh=st.commit()

# The visible frustum ends at an intact opaque wall. Its hull-local box
# must be strictly inside BOTH the exit mesh and the ocean shader mask.
func encloses_view(box:AABB)->bool:
	if box.position.x<=span.x+.09 or box.end.x>=span.y-.09:return false
	if box.position.y<=-1.77 or box.end.y>=1.99:return false
	var ship=vessel.get_ref()
	if not ship:return false
	# Include the next ring on each end. Width is constant on long strips
	# and tapers monotonically towards either end outside the middle.
	var width=minf(ship.beam(box.position.x-.51),ship.beam(box.end.x+.51))
	if box.position.y<-.82:
		# The four straight chords are inside the analytic bilge. Bound
		# by the lower ring, never the outer arc, near the curved bottom.
		for i in range(1,5):
			var y=-.82-.96*sin(i*PI/8.)
			if y<=box.position.y:
				width=ship.bilge_z(width,y)
				break
	return maxf(absf(box.position.z),absf(box.end.z))<width-.06

func set_occluded(blocked:bool):
	if occluded==blocked:return
	occluded=blocked
	visible=requested and not blocked

func update_view(ship,cam:Vector3,paused:bool,was_wet:bool)->bool:
	if span.x!=ship.x_min_hull or span.y!=ship.x_max_hull:_resize(ship)
	var p:Vector3=ship.hull.to_local(cam)
	var interior=p.x>=span.x and p.x<=span.y and p.y>=-1.78 and p.y<=2. and absf(p.z)<=ship.bilge_z(ship.beam(p.x),p.y)
	var submerged:bool
	if interior:
		submerged=ship.hold.camera_wet(p,paused,was_wet)
	else:
		submerged=cam.y<ship.wave_height(cam.x,cam.z)+(.015 if was_wet else -.02)
	var next=0 if not submerged else (1 if interior else 2)
	if next!=mode:
		mode=next
		water.set_shader_parameter("camera_mode",mode)
	# Dry eyes can see through a breach, a porthole or an open hatch.
	requested=not submerged and (interior or (ship.breached and p.y>2. and p.y<7. and absf(p.z)<6. and p.x>span.x-1. and p.x<span.y+1.))
	var show_exit=requested and not occluded
	if visible!=show_exit:visible=show_exit
	if requested and last_sea_time!=ship.wave_time:
		last_sea_time=ship.wave_time
		sea.set_shader_parameter("sea_time",last_sea_time)
	if ship.hold.count>0 and last_time!=ship.wave_time:
		last_time=ship.wave_time
		water.set_shader_parameter("sea_time",last_time)
	return submerged

func set_environment(env:Environment,wet:bool):
	if wet:
		if air.is_empty():
			air=[env.fog_light_color,env.fog_density,env.ambient_light_color,env.ambient_light_energy,env.fog_sky_affect]
		env.fog_light_color=Color("0a384a")
		env.fog_density=.14
		env.ambient_light_color=Color("4b8ca3")
		env.ambient_light_energy=.48
		env.fog_sky_affect=.88
	elif not air.is_empty():
		env.fog_light_color=air[0]
		env.fog_density=air[1]
		env.ambient_light_color=air[2]
		env.ambient_light_energy=air[3]
		env.fog_sky_affect=air[4]
		air.clear()
