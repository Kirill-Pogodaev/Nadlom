extends RefCounted

const COAL = "222f39"
const RUST = "ae4830"
const CREAM = "e8e2ca"
const YELLOW = "f9af32"
const BLUE = "3b606f"
const SEA_GREEN = "276d6e"
const LAMP = "ffdc93"
const STEEL = "838b90"
const SAND = "b8a885"
const FOAM = "ddeef2"
const MOSS = "395a40"
const PINE_DARK = "1d4638"
const PINE_MID = "285d46"
const PINE_LIGHT = "347352"
const TRUNK = "593b29"
const SLATE = "3d474d"
const GRANITE = "535f66"

const SEABED_Y=preload("res://ship.gd").SEABED_Y
const BED_CENTER=SEABED_Y-1.
const CHUNK_SIZE = 120.0
const LOAD_R = 2
const UNLOAD_R = 4

var g
var fixed = {}
var static_obstacles = []
var loaded_chunks = {}
var obstacles = []
var active_ship = null
var sea_node: Node3D
var bed_node: StaticBody3D
var last_chunk = Vector2i(999999, 999999)
var rng = RandomNumberGenerator.new()
var sea_material:ShaderMaterial

func _init(game):
	g=game
	rng.seed=2104

func build():
	sea()
	quay()
	stores()
	breakwater()
	bake()
	# The berth is exactly on x=0. Millimetres of normal wave motion can
	# otherwise create the next five chunks in one live physics tick.
	stream(Vector3(0.,0.,-9.6),true)

func sea():
	bed_node=g.ground(Vector3(0,BED_CENTER,0),Vector3(768,2,768),"16333d")
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://sea.gdshader")
	var noise=FastNoiseLite.new()
	noise.frequency=.061
	noise.fractal_octaves=4
	var waves=noise.get_seamless_image(256,256,false,false,.2)
	var detail=waves.duplicate()
	detail.bump_map_to_normal_map(1.4)
	waves.generate_mipmaps()
	detail.generate_mipmaps()
	mat.set_shader_parameter("swell",ImageTexture.create_from_image(waves))
	mat.set_shader_parameter("detail",ImageTexture.create_from_image(detail))
	sea_material=mat
	sea_node=preload("res://sea_tiles.gd").build("Sea",768.,.45,mat)
	g.world.add_child(sea_node)

# Batch the permanent harbour scenery separately from the destructible cargo.
func add(p,s,c,basis=Basis.IDENTITY,round_shape=false):
	var cell=Vector2i(round(p.x/44.),round(p.z/44.))
	var key=[cell,c,round_shape]
	if not fixed.has(key): fixed[key]=[]
	fixed[key].append(Transform3D(basis.scaled_local(s),p))

func box(x,y,z,w,h,d,c):
	add(Vector3(x,y,z),Vector3(w,h,d),c)

func drum(x,y,z,w,h,c):
	add(Vector3(x,y,z),Vector3(w,h,w),c,Basis.IDENTITY,true)

func beam(p,q,d,c):
	var b=Basis(Quaternion(Vector3.UP,p.direction_to(q)))
	add((p+q)*.5,Vector3(d,p.distance_to(q),d),c,b)

func bake():
	_bake_batches(fixed,g.world,true)

# Static batches share opaque paint only inside their old spatial cell.
# Keep lights, shadow policy and distant streamed chunks separate.
func _bake_batches(store:Dictionary,parent:Node3D,quay:bool):
	var cube=BoxMesh.new()
	var tube=CylinderMesh.new()
	tube.height=1.
	tube.radial_segments=12
	tube.rings=0
	var groups={}
	for old in store:
		var color=old[-2]
		var mat=g.material(color,5 if color==LAMP else 0)
		var paint=mat.get_meta(&"instance_tint",mat)
		var key=[old[0] if quay else Vector2i.ZERO,paint,old[-1],paint!=mat]
		if not groups.has(key):groups[key]=[[],[]]
		var group=groups[key]
		group[0].append_array(store[old])
		if key[3]:
			var tint=mat.albedo_color.srgb_to_linear()
			for i in store[old].size():group[1].append(tint)
	for key in groups:
		var group=groups[key]
		var batch=MultiMeshInstance3D.new()
		var m=MultiMesh.new()
		m.mesh=tube if key[2] else cube
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.use_colors=key[3]
		m.instance_count=group[0].size()
		for i in m.instance_count:
			m.set_instance_transform(i,group[0][i])
			if key[3]:m.set_instance_color(i,group[1][i])
		batch.multimesh=m
		batch.material_override=key[1]
		if not quay:batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)
	store.clear()

# Rail geometry shares the permanent quay batches. Keep each original
# collision box on the inclined gangway. This static ground has no damage
# metadata and never moves with the vessel.
func gangway_box(ramp:StaticBody3D,local_position:Vector3,size:Vector3,color:String):
	var t=ramp.transform
	add(t*local_position,size,color,t.basis)

# Extend the existing ground boxes downwards, preserving every top face.
func foundation(x:float,top:float,z:float,width:float,length:float,color:String):
	g.ground(Vector3(x,(top+SEABED_Y)*.5,z),Vector3(width,top-SEABED_Y,length),color)

func quay():
	# The pier remains at y=2. A sloping gangway reaches the larger deck at y=3.5.
	foundation(0,2.,14,48,16,"818274")
	static_obstacles.append(["box",Vector3(0.,0.,14.),Vector3(24.,0.,8.),6.])
	# The lower end sinks beneath the quay surface so there is no vertical lip.
	# Lengthened gangway aligned flush from quay (z=6.0, y=2.0) to open ship gate (z=-3.6, y=3.60).
	var gangway=g.ground(Vector3(4.5,2.80,1.20),Vector3(2.4,.16,10.1),"969490")
	gangway.rotation.x=.165
	for side in [-1,1]:
		var x=side*1.14
		# Rails and their posts share the moving slope, with a clear 2.2 m path.
		for z in [-4.5,-2.25,0.,2.25,4.5]:
			gangway_box(gangway,Vector3(x,.58,z),Vector3(.09,1.13,.09),STEEL)
			g.shape(gangway,Vector3(.09,1.13,.09),Vector3(x,.58,z))
		for y in [.73,1.12]:
			gangway_box(gangway,Vector3(x,y,0),Vector3(.075,.075,9.6),YELLOW if y>1. else STEEL)
			g.shape(gangway,Vector3(.075,.075,9.6),Vector3(x,y,0))
		gangway_box(gangway,Vector3(side*1.185,.101,0),Vector3(.09,.03,9.9),YELLOW)
	for i in 28:
		gangway_box(gangway,Vector3(0,.086,-4.6+i*.34),Vector3(2.03,.013,.043),COAL)
	gangway_box(gangway,Vector3(0,.084,0),Vector3(.08,.013,9.8),YELLOW)
	for j in 48:
		var x=j-23.5
		if x>=3. and x<6.: continue
		var c=COAL if j%2==0 else YELLOW
		box(x,1.89,6.1,1,.229,.23,c)
		box(x,2.004,6.62,1,.008,.075,YELLOW)
	for x in [-16,0,16]:
		for side in [-.4,.4]:
			drum(x+side,.92,5.84,.085,2.56,YELLOW)
			box(x+side,2.15,5.99,.09,.09,.36,YELLOW)
			box(x+side,2.08,6.14,.09,.16,.09,YELLOW)
		for i in 7: box(x,-.29+i*.34,5.84,.79,.07,.07,YELLOW)
	for x in [-22,-12,-6,8,12,21]:
		var host=g.block(Vector3(x,2.25,6.73),Vector3(.34,.5,.34),COAL,0)
		g.art.box(host,0,-.2,0,.61,.1,.61,COAL)
		g.art.box(host,0,.18,0,.72,.15,.32,YELLOW)
		box(x,.84,5.94,.6,1.93,.16,COAL)
		for y in [.65,1.43]:
			box(x,y,5.85,.61,.16,.05,STEEL)
	# Lane guides and a hatched loading bay.
	for x in range(-23,23,4): box(x,2.006,12.5,2,.012,.082,CREAM)
	for x in [-20.,-14.,-8.,-2.,4.,10.,16.,22.]:
		box(x,2.006,19,.085,.012,6,CREAM)
		box(x,2.006,16,.69,.012,.085,CREAM)
	for x in [-23.,23.]:
		for i in 14:
			add(Vector3(x,2.006,7+i),Vector3(1.6,.01,.27),YELLOW,Basis(Vector3.UP,-.48))
	for x in [-20,20]:
		var pole=g.block(Vector3(x,5.18,13.3),Vector3(.17,6.36,.17),STEEL,0)
		g.art.box(pole,0,-2.61,0,.31,1.14,.31,COAL)
		g.art.box(pole,0,3.08,-.43,.16,.14,1.04,STEEL)
		g.art.box(pole,0,2.9,-1.03,1.24,.32,.28,COAL).rotation.x=.64
		g.art.box(pole,0,2.82,-1.16,1.1,.22,.11,LAMP,5).rotation.x=.64

func crate(x,y,z):
	var b=g.block(Vector3(x,y+.6,z),Vector3(1.4,1.2,1.24),"b98b57",1)
	for side in [-1,1]:
		for a in [-1,1]:
			g.art.box(b,.55*a,0,.635*side,.112,1.18,.05,"805034")
			g.art.box(b,.716*side,0,.44*a,.044,1.18,.088,"805034")
		g.art.box(b,.55*side,.61,0,.12,.034,1.29,"805034")
		g.art.box(b,0,.12,.634*side,.45,.28,.035,CREAM)
		g.art.box(b,0,.12,.656*side,.26,.05,.016,COAL)

func container_box(x,y,z,c):
	var b=g.block(Vector3(x,y+1.25,z),Vector3(5.96,2.5,2.46),c,0)
	b.get_child(0).material_override=g.surface("rusty_painted_metal",3.,c,1.55,.53,.86)
	for s in [-1,1]:
		for i in 20:
			g.art.box(b,-2.84+.3*i,0,s*1.25,.1,2.35,.055,c)
		for a in [-1,1]:
			g.art.box(b,0,a*1.16,s*1.25,6,.16,.15,c)
			g.art.box(b,s*3.01,0,a*.6,.08,2.32,.08,STEEL)
		g.art.box(b,s*3.01,0,0,.04,2.42,.045,COAL)
		g.art.box(b,1.97,.58,s*1.3,1.38,.49,.038,CREAM)
		for i in 5: g.art.box(b,1.51+i*.23,.58,s*1.33,.13,.28,.03,c)

func stores():
	container_box(-18,2,18.3,SEA_GREEN)
	container_box(-18,4.5,18.3,RUST)
	container_box(-11.8,2,18.3,YELLOW)
	container_box(18,2,18.3,BLUE)
	for x in [-18.8,-17.1,17.1]:
		crate(x,2,9.5)
	crate(-17.1,3.21,9.5)
	for x in [12.4,13.95,15.5,-11,-9.5]: crate(x,2,20.2)
	# Cargo shed at the edge facing the sea.
	foundation(0,2.,30,48,16,"818274")
	static_obstacles.append(["box",Vector3(0.,0.,30.),Vector3(24.,0.,8.),9.])
	var shed=g.ground(Vector3(0,5.33,30),Vector3(41,6.66,11),"b6b5aa")
	box(0,8.73,30,42,.35,12.5,BLUE)
	box(0,7.53,24.38,41,.79,.24,SEA_GREEN)
	for x in [-16,-8,0,8,16]:
		box(x,4.26,24.46,6,4.52,.11,BLUE)
		for i in 10: box(x,2.22+i*.44,24.38,6,.062,.1,STEEL)
		for side in [-1,1]:
			box(x+side*3,4.4,24.29,.21,4.8,.4,COAL)
			box(x+side*3,2.65,24.04,.21,1.3,.16,YELLOW)
		box(x,6.89,24.06,6.7,.16,.94,COAL)
		box(x,6.75,23.91,1.6,.13,.16,LAMP)
		g.art.sign_text(shed,x,2.23,-5.79,"СКЛАД   %02d"%(3+int(x/8)),.54).rotation.y=PI

func crane(x,z,sign_x):
	var yellow="db7625"
	for side in [-1,1]:
		var foot=Vector3(x+side*3.4,1.7,z)
		var upper=Vector3(x+side*1.7,8.2,z)
		for dz in [-1.6,1.6]:
			var offset=Vector3(0,0,dz)
			beam(foot+offset,upper+offset,.63,yellow)
			beam(foot+offset,upper-offset,.2,yellow)
		box(foot.x,2,z,1.5,1.2,5,COAL)
	box(x,8.1,z,6.3,1.05,4.9,yellow)
	drum(x,9.25,z,3.8,1.35,COAL)
	box(x,10.45,z,8,1.7,4.1,yellow)
	box(x-sign_x*3.,11.3,z,3.7,2.75,4.3,BLUE)
	box(x+sign_x*2.88,11.9,z+1.1,2.08,2.44,2.6,CREAM)
	box(x+sign_x*2.88,12.1,z+1.1,2.11,1.23,2.65,COAL)
	var head=Vector3(x-sign_x*.8,17,z)
	var base=Vector3(x+sign_x*2.2,11.3,z)
	var tip=base+Vector3(sign_x*16,9,0)
	for side in [-1,1]:
		var dz=Vector3(0,0,side*.73)
		beam(head+dz,tip+dz,.12,COAL)
		beam(head+dz,Vector3(x-sign_x*3.,11.7,z)+dz,.16,yellow)
		beam(head+dz,base+dz,.23,yellow)
		beam(base+dz,tip+dz,.3,yellow)
		beam(base+dz+Vector3.UP*1.55,tip+dz+Vector3.UP*1.55,.26,yellow)
		for i in 12:
			var a=base.lerp(tip,i/12.)+dz
			var b=base.lerp(tip,(i+1)/12.)+dz
			beam(a+Vector3.UP*1.55*(i%2),b+Vector3.UP*1.55*(1-i%2),.16,yellow)
		beam(tip+dz*.4,tip+dz*.4-Vector3.UP*8,.092,COAL)
	box(tip.x,tip.y-8.,z,.85,.85,.78,yellow)
	box(tip.x,tip.y-8.6,z,.43,.43,.35,COAL)

func breakwater():
	# Doubled harbour basin: wide maneuvering room on all sides of the moored ship.
	# Ship (50.4 x 13.0 m) sits at (0, 0, -9.6): 52 m north, 53 m east, 46+ m west clear.
	foundation(57,1.5,-74,66,12,"969490")
	foundation(84,1.5,-18,12,124,"969490")
	static_obstacles.append(["box",Vector3(57.,0.,-74.),Vector3(33.,0.,6.),10.])
	static_obstacles.append(["box",Vector3(84.,0.,-18.),Vector3(6.,0.,62.),10.])
	crane(36,-73,-1)
	crane(84,-10,-1)
	for x in [48,54.2,60.4,66.6,72.8]:
		for i in 2:
			box(x,2.75+i*2.5,-70,6,2.5,2.4,[SEA_GREEN,RUST,CREAM][(i+int(x/6))%3])
			for j in 18: box(x-2.85+j*.33,2.75+i*2.5,-68.75,.066,2.38,.08,BLUE)
	# Rocky headland with a banded harbour light far on the port side of the mouth.
	var hx=-82.
	var hz=-46.
	static_obstacles.append(["circle",Vector3(hx,0.,hz),11.2,20.])
	var rocks=StaticBody3D.new()
	g.world.add_child(rocks)
	for i in 28:
		var a=TAU*i/28.
		var p=Vector3(hx+cos(a)*rng.randf_range(3.,10.),.1,hz+sin(a)*rng.randf_range(3.,9.))
		var b=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,rng.randf_range(-.65,.65))
		var s=Vector3(5,rng.randf_range(3.,6.),5)
		add(p,s,[COAL,BLUE,STEEL][i%3],b)
		g.shape(rocks,s,p)
		rocks.get_child(-1).basis=b
	foundation(hx,3.5,hz,11,11,"969490")
	for i in 5:
		drum(hx,4.75+2.5*i,hz,5-i*.43,2.51,CREAM if i%2==0 else RUST)
	drum(hx,16,hz,4.5,.4,COAL)
	drum(hx,17.35,hz,2.32,2.22,LAMP)
	drum(hx,18.55,hz,3.15,.42,RUST)
	drum(hx,18.99,hz,1.86,.57,RUST)
	drum(hx,19.65,hz,.15,1.45,COAL)
	for i in 12:
		var a=TAU*i/12.
		drum(hx+cos(a)*1.24,17.4,hz+sin(a)*1.24,.115,2.3,COAL)
		drum(hx+cos(a)*2,16.75,hz+sin(a)*2,.1,1.1,COAL)
	shore()

func shore():
	# One continuous, irregular silhouette under the horizon. Trees are part
	# of the same low-poly mesh and cost no separate instances or shadows.
	var coast=MeshInstance3D.new()
	var surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=[]
	var count=192
	for i in count:
		var a=TAU*i/count
		var d=Vector3(sin(a),0,cos(a))
		var r=108.+sin(5.*a)*5.+sin(11.*a)*3.+rng.randf_range(-1.5,1.5)
		var h=9.+sin(4.*a)*2.4+cos(7.*a)*2.8+sin(a*17.)+rng.randf_range(-.8,.8)
		rows.append([
			d*(r-1.)+Vector3.UP*SEABED_Y,
			d*r+Vector3.UP*rng.randf_range(.2,1.5),
			d*(r+4.)+Vector3.UP*(h*.47),
			d*(r+12.)+Vector3.UP*h,
			d*(r+28.)+Vector3.UP*(h+.3+cos(a*8.)*3.5)])
	var colors=[Color("625e56"),Color("50504b"),Color("344a41"),Color("394548")]
	var boundary=PackedVector3Array()
	for i in count:
		var a=rows[i]
		var b=rows[(i+1)%count]
		# Leave a very wide harbour mouth on the open-sea (-Z / -X) side.
		var angle=TAU*i/count
		if cos(angle)<-.35 and absf(sin(angle))<.85: continue
		if i%3==0:
			var cp=a[1]+(a[1].normalized())*2.5
			static_obstacles.append(["circle",Vector3(cp.x,0.,cp.z),4.8,16.])
		for row in 4:
			var color=colors[row].darkened(rng.randf_range(0,.19))
			g.art.triangle(surface,a[row],b[row],a[row+1],color)
			g.art.triangle(surface,b[row],b[row+1],a[row+1],color)
			boundary.append_array([a[row],b[row],a[row+1],b[row],b[row+1],a[row+1]])
		for j in 7:
			var row=rng.randi_range(2,3)
			var ground=a[row].lerp(b[row],rng.randf())-Vector3.UP*.38
			var h=rng.randf_range(1.7,5.4)
			var side=ground.cross(Vector3.UP).normalized()*h*.21
			var shade=Color("193938").darkened(rng.randf_range(0,.35))
			g.art.triangle(surface,ground-side,ground+side,ground+Vector3.UP*h,shade)
			g.art.triangle(surface,ground-side*.86+Vector3.UP*h*.33,ground+side*.86+Vector3.UP*h*.33,ground+Vector3.UP*h*1.14,shade)
	surface.generate_normals()
	coast.mesh=surface.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1.
	coast.material_override=mat
	coast.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.world.add_child(coast)
	var barrier=StaticBody3D.new()
	var col=CollisionShape3D.new()
	col.shape=ConcavePolygonShape3D.new()
	col.shape.backface_collision=true
	col.shape.set_faces(boundary)
	barrier.add_child(col)
	g.world.add_child(barrier)

func rebuild_obstacles():
	var merged=[]
	merged.append_array(static_obstacles)
	for k in loaded_chunks:
		merged.append_array(loaded_chunks[k].obs)
	obstacles=merged
	if active_ship:
		active_ship.obstacles=obstacles

func stream(center:Vector3,at_berth:=false):
	var sx=roundf(center.x/16.)*16.
	var sz=roundf(center.z/16.)*16.
	var at=Vector3(sx,0.,sz)
	if sea_node and sea_node.position!=at:sea_node.position=at
	at.y=BED_CENTER
	if bed_node and bed_node.position!=at:bed_node.position=at
	var ck=Vector2i(floori(center.x/CHUNK_SIZE),floori(center.z/CHUNK_SIZE))
	if ck==last_chunk: return
	last_chunk=ck
	var changed=false
	for k in loaded_chunks.keys():
		if maxi(abs(k.x-ck.x),abs(k.y-ck.y))>UNLOAD_R:
			loaded_chunks[k].node.queue_free()
			loaded_chunks.erase(k)
			changed=true
	if _populate(ck):changed=true
	# Preserve the old insertion order of every collider and visual.
	if at_berth and _populate(ck+Vector2i.LEFT):changed=true
	if changed:rebuild_obstacles()

func _populate(ck:Vector2i)->bool:
	var changed=false
	for dx in range(-LOAD_R,LOAD_R+1):
		for dz in range(-LOAD_R,LOAD_R+1):
			var key=Vector2i(ck.x+dx,ck.y+dz)
			if loaded_chunks.has(key): continue
			loaded_chunks[key]=build_chunk(key)
			changed=true
	return changed

func chunk_add(store:Dictionary,p:Vector3,s:Vector3,c:String,basis:Basis=Basis.IDENTITY,round_shape:bool=false):
	var key=[c,round_shape]
	if not store.has(key): store[key]=[]
	store[key].append(Transform3D(basis.scaled_local(s),p))

func chunk_box(store:Dictionary,x:float,y:float,z:float,w:float,h:float,d:float,c:String,basis:Basis=Basis.IDENTITY):
	chunk_add(store,Vector3(x,y,z),Vector3(w,h,d),c,basis,false)

func chunk_drum(store:Dictionary,x:float,y:float,z:float,w:float,h:float,c:String,basis:Basis=Basis.IDENTITY):
	chunk_add(store,Vector3(x,y,z),Vector3(w,h,w),c,basis,true)

func chunk_beam(store:Dictionary,p:Vector3,q:Vector3,d:float,c:String):
	var dir=p.direction_to(q)
	var up=Vector3.UP
	var b=Basis(Quaternion(up,dir))
	chunk_add(store,(p+q)*.5,Vector3(d,p.distance_to(q),d),c,b,false)

func chunk_bake(store:Dictionary,parent:Node3D):
	_bake_batches(store,parent,false)

func build_chunk(key:Vector2i)->Dictionary:
	var node=Node3D.new()
	node.name="Chunk_%d_%d"%[key.x,key.y]
	g.world.add_child(node)
	var col_body=StaticBody3D.new()
	node.add_child(col_body)
	var store={}
	var obs=[]
	var crng=RandomNumberGenerator.new()
	var h=((key.x*73856093)^(key.y*19349663)^42081)&0x7fffffff
	crng.seed=h if h>0 else 1337
	var base_x=key.x*CHUNK_SIZE
	var base_z=key.y*CHUNK_SIZE
	var placed=[]
	var target_count=crng.randi_range(2,3)
	for attempt in target_count*4:
		if placed.size()>=target_count: break
		var px=base_x+crng.randf_range(16.,CHUNK_SIZE-16.)
		var pz=base_z+crng.randf_range(16.,CHUNK_SIZE-16.)
		# Keep the doubled harbour basin and its wide approach channel clear.
		if Vector2(px,pz).length()<152.: continue
		if absf(px)<58. and pz>-185. and pz<45.: continue
		var roll=crng.randf()
		var rad=crng.randf_range(9.5,16.5) if roll<.42 else (crng.randf_range(3.2,6.2) if roll<.74 else (2.1 if roll<.88 else 6.2))
		var too_close=false
		for prev in placed:
			if Vector2(px-prev[0],pz-prev[1]).length()<rad+prev[2]+22.:
				too_close=true
				break
		if too_close: continue
		placed.append([px,pz,rad])
		if roll<.42:
			build_island(store,col_body,obs,crng,px,pz,rad)
		elif roll<.74:
			build_rock_spire(store,col_body,obs,crng,px,pz,rad)
		elif roll<.88:
			build_buoy(store,col_body,obs,crng,px,pz)
		else:
			build_caisson_wreck(store,col_body,obs,crng,px,pz)
	# Also place clear sea-channel markers outside the doubled harbour exit.
	if key==Vector2i(0,-2):
		build_buoy(store,col_body,obs,crng,18.,-168.)
		build_rock_spire(store,col_body,obs,crng,54.,-182.,4.8)
	elif key==Vector2i(-1,-2):
		build_island(store,col_body,obs,crng,-76.,-186.,14.5)
		build_buoy(store,col_body,obs,crng,-42.,-162.)
	chunk_bake(store,node)
	return {"node":node,"obs":obs}

func add_cyl_col(body:StaticBody3D,p:Vector3,rad:float,h:float):
	var cs=CollisionShape3D.new()
	var sh=CylinderShape3D.new()
	sh.radius=rad
	sh.height=h
	cs.shape=sh
	cs.position=p
	body.add_child(cs)

func chunk_foundation(store:Dictionary,body:StaticBody3D,x:float,z:float,radius:float,top:float):
	add_cyl_col(body,Vector3(x,(top+SEABED_Y)*.5,z),radius,top-SEABED_Y)
	# Reuse the chunk's cylinder batch. Floating buoys have no such base.
	chunk_drum(store,x,(SEABED_Y-.3)*.5,z,radius*2.,-.3-SEABED_Y,SLATE)

func build_pine(store:Dictionary,x:float,y:float,z:float,h:float,rot:float):
	var rb=Basis(Vector3.UP,rot)
	chunk_drum(store,x,y+h*.22,z,h*.11,h*.48,TRUNK,rb)
	chunk_drum(store,x,y+h*.42,z,h*.54,h*.28,PINE_DARK,rb)
	chunk_drum(store,x,y+h*.64,z,h*.40,h*.26,PINE_MID,rb)
	chunk_drum(store,x,y+h*.84,z,h*.24,h*.24,PINE_LIGHT,rb)
	chunk_drum(store,x,y+h*.98,z,h*.11,h*.14,PINE_LIGHT,rb)

func build_island(store:Dictionary,body:StaticBody3D,obs:Array,crng:RandomNumberGenerator,cx:float,cz:float,rad:float):
	var h=crng.randf_range(5.5,13.5)
	var yaw=crng.randf_range(0.,TAU)
	# Solid circle collision matches the shoreline perimeter tightly.
	obs.append(["circle",Vector3(cx,0.,cz),rad*.96,h+4.])
	chunk_foundation(store,body,cx,cz,rad*.94,h*.78+1.)
	# Foam collar + sandy beach skirt.
	chunk_drum(store,cx,.08,cz,rad*2.14,.16,FOAM)
	chunk_drum(store,cx,-.45,cz,rad*2.0,2.2,SAND)
	# Irregular stacked rocky cliff tiers.
	var tier_colors=[COAL,SLATE,GRANITE]
	for t in 3:
		var frac=1.-t*.19
		var th=h*(.48 if t==0 else (.36 if t==1 else .26))
		var ty=-.8+t*h*.28+th*.5
		var off=Vector3(crng.randf_range(-1.,1.),0.,crng.randf_range(-1.,1.))*rad*.07
		var rb=Basis(Vector3.UP,yaw+t*.65)*Basis(Vector3.RIGHT,crng.randf_range(-.06,.06))
		chunk_box(store,cx+off.x,ty,cz+off.z,rad*1.52*frac,th,rad*1.42*frac,tier_colors[t],rb)
		# Additional beveled cliff shoulder for organic silhouette.
		var rb2=Basis(Vector3.UP,yaw+t*.65+.78)
		chunk_box(store,cx-off.x*.8,ty-.15,cz-off.z*.8,rad*1.36*frac,th*.92,rad*1.36*frac,tier_colors[(t+1)%3],rb2)
	# Mossy grassy plateau.
	var top_y=h*.84
	chunk_drum(store,cx,top_y-.25,cz,rad*1.48,1.1,MOSS)
	chunk_drum(store,cx+.6,top_y+.20,cz-.4,rad*1.04,.65,PINE_MID)
	# Scattered shoreline boulders.
	var rock_count=crng.randi_range(6,10)
	for i in rock_count:
		var a=TAU*i/rock_count+crng.randf_range(-.2,.2)
		var rr=rad*crng.randf_range(.72,.96)
		var rx=cx+cos(a)*rr
		var rz=cz+sin(a)*rr
		var rs=crng.randf_range(1.8,4.2)
		var rb=Basis(Vector3.UP,crng.randf_range(0.,TAU))*Basis(Vector3.RIGHT,crng.randf_range(-.45,.45))*Basis(Vector3.FORWARD,crng.randf_range(-.3,.3))
		chunk_box(store,rx,rs*.22-.1,rz,rs*1.3,rs*.95,rs,GRANITE if i%2==0 else COAL,rb)
	# Multi-tier pine trees across the upper plateau.
	var tree_count=crng.randi_range(5,9)
	for i in tree_count:
		var ta=crng.randf_range(0.,TAU)
		var tr=crng.randf_range(rad*.18,rad*.56)
		var th=crng.randf_range(4.2,8.4)
		build_pine(store,cx+cos(ta)*tr,top_y+.15,cz+sin(ta)*tr,th,crng.randf_range(0.,TAU))
	# Feature structure: striped coastal lighthouse OR red-roofed island cabin.
	var feat=crng.randf()
	if feat<.42:
		var lx=cx+cos(yaw)*rad*.18
		var lz=cz+sin(yaw)*rad*.18
		var ly=top_y+.45
		chunk_drum(store,lx,ly+.55,lz,3.6,1.1,STEEL)
		for band in 4:
			chunk_drum(store,lx,ly+1.1+band*2.0+1.0,lz,2.9-band*.28,2.02,CREAM if band%2==0 else RUST)
		var gal_y=ly+9.2
		chunk_drum(store,lx,gal_y,lz,3.1,.35,COAL)
		chunk_drum(store,lx,gal_y+1.05,lz,1.65,1.8,LAMP)
		chunk_drum(store,lx,gal_y+2.05,lz,2.25,.35,RUST)
		chunk_drum(store,lx,gal_y+2.45,lz,1.15,.55,RUST)
		chunk_drum(store,lx,gal_y+3.1,lz,.12,1.1,COAL)
	elif feat<.82:
		var hx=cx+cos(yaw)*rad*.16
		var hz=cz+sin(yaw)*rad*.16
		var hy=top_y+.4
		var hb=Basis(Vector3.UP,yaw)
		chunk_box(store,hx,hy+1.1,hz,3.6,2.2,2.8,CREAM,hb)
		chunk_box(store,hx,hy+2.5,hz,4.1,.5,3.3,RUST,hb)
		chunk_box(store,hx,hy+2.9,hz,3.2,.45,2.1,RUST,hb)
		chunk_box(store,hx,hy+1.1,hz+.04,.8,.7,2.85,LAMP,hb)
		chunk_box(store,hx+cos(yaw)*2.5,hy+.6,hz+sin(yaw)*2.5,1.2,1.1,1.1,TRUNK,hb)
		# Small wooden jetty extending to the waterline on the cabin side.
		var jdir=Vector3(cos(yaw),0.,sin(yaw))
		for p_i in 4:
			var jp=Vector3(cx,1.0,cz)+jdir*(rad*.62+p_i*1.3)
			chunk_box(store,jp.x,1.0,jp.z,1.4,.18,2.2,TRUNK,hb)
			chunk_drum(store,jp.x,0.,jp.z,.22,2.2,COAL)

func build_rock_spire(store:Dictionary,body:StaticBody3D,obs:Array,crng:RandomNumberGenerator,cx:float,cz:float,rad:float):
	var h=rad*crng.randf_range(1.8,2.8)
	obs.append(["circle",Vector3(cx,0.,cz),rad*.98,h+1.])
	chunk_foundation(store,body,cx,cz,rad*.92,h*.85+1.5)
	# Waterline foam collar.
	chunk_drum(store,cx,.07,cz,rad*2.18,.14,FOAM)
	# Central leaning basalt spire.
	var tilt=Basis(Vector3.UP,crng.randf_range(0.,TAU))*Basis(Vector3.RIGHT,crng.randf_range(-.28,.28))*Basis(Vector3.FORWARD,crng.randf_range(-.22,.22))
	chunk_box(store,cx,h*.38-.6,cz,rad*1.25,h,rad*1.05,COAL,tilt)
	chunk_box(store,cx+.2,h*.72-.4,cz-.2,rad*.72,h*.55,rad*.65,SLATE,tilt)
	# Flanking crags around the base.
	for i in 6:
		var a=TAU*i/6.+crng.randf_range(-.25,.25)
		var rr=rad*crng.randf_range(.42,.78)
		var sh=h*crng.randf_range(.32,.65)
		var sw=rad*crng.randf_range(.55,.88)
		var rb=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,crng.randf_range(-.45,.45))
		chunk_box(store,cx+cos(a)*rr,sh*.3-.4,cz+sin(a)*rr,sw,sh,sw*.85,[SLATE,GRANITE,COAL][i%3],rb)
	# Patch of moss on a flat shoulder.
	chunk_box(store,cx,h*.54-.2,cz,rad*.76,.35,rad*.68,MOSS,Basis(Vector3.UP,crng.randf_range(0.,TAU)))

func build_buoy(store:Dictionary,body:StaticBody3D,obs:Array,crng:RandomNumberGenerator,cx:float,cz:float):
	var col_main=RUST if crng.randf()<.5 else SEA_GREEN
	obs.append(["circle",Vector3(cx,0.,cz),2.15,6.5])
	add_cyl_col(body,Vector3(cx,2.2,cz),1.8,6.0)
	chunk_drum(store,cx,.08,cz,4.2,.14,FOAM)
	chunk_drum(store,cx,.45,cz,2.8,1.5,col_main)
	chunk_drum(store,cx,1.05,cz,2.92,.28,YELLOW)
	chunk_drum(store,cx,1.25,cz,2.4,.22,COAL)
	# Lattice tripod tower.
	var top=Vector3(cx,4.8,cz)
	for i in 4:
		var a=TAU*i/4.
		var foot=Vector3(cx+cos(a)*.95,1.25,cz+sin(a)*.95)
		var mid=Vector3(cx+cos(a)*.35,4.6,cz+sin(a)*.35)
		chunk_beam(store,foot,mid,.14,col_main)
	chunk_drum(store,top.x,top.y,top.z,1.15,.22,COAL)
	chunk_drum(store,top.x,top.y+.55,top.z,.72,.82,LAMP)
	chunk_drum(store,top.x,top.y+1.05,top.z,.95,.22,COAL)

func build_caisson_wreck(store:Dictionary,body:StaticBody3D,obs:Array,crng:RandomNumberGenerator,cx:float,cz:float):
	var hx=crng.randf_range(4.2,6.8)
	var hz=crng.randf_range(3.2,4.8)
	var yaw=crng.randf_range(0.,TAU)
	var r_outer=maxf(hx,hz)
	# Use box obstacle matching the caisson's footprint.
	obs.append(["box",Vector3(cx,0.,cz),Vector3(hx,0.,hz),8.5])
	var cs=CollisionShape3D.new()
	var bx=BoxShape3D.new()
	bx.size=Vector3(hx*2.,5.5-SEABED_Y,hz*2.)
	cs.shape=bx
	cs.position=Vector3(cx,(5.5+SEABED_Y)*.5,cz)
	body.add_child(cs)
	# Foam skirt + weathered concrete caisson block.
	chunk_box(store,cx,.08,cz,hx*2.18,.14,hz*2.18,FOAM)
	chunk_box(store,cx,(1.9+SEABED_Y)*.5,cz,hx*2.,1.9-SEABED_Y,hz*2.,GRANITE)
	chunk_box(store,cx,1.82,cz,hx*2.04,.35,hz*2.04,YELLOW)
	# Mooring bollards at corners.
	for sx in [-1.,1.]:
		for sz in [-1.,1.]:
			chunk_drum(store,cx+sx*(hx-.7),2.35,cz+sz*(hz-.7),.45,.85,COAL)
	# Stacked rusted shipping containers on top.
	var c1=[RUST,BLUE,SEA_GREEN][crng.randi()%3]
	var c2=[YELLOW,RUST,CREAM][crng.randi()%3]
	var b1=Basis(Vector3.UP,yaw*.12)
	var cw=minf(hx*1.45,6.2)
	chunk_box(store,cx-.4,3.15,cz-.2,cw,2.45,2.5,c1,b1)
	chunk_box(store,cx+.3,5.55,cz+.2,cw*.88,2.35,2.45,c2,Basis(Vector3.UP,-yaw*.08)*Basis(Vector3.RIGHT,.05))
	for i in 8:
		var ox=(i-3.5)*(cw/8.5)
		chunk_box(store,cx-.4+ox,3.15,cz-.2+1.27,.08,2.25,.08,COAL,b1)
		chunk_box(store,cx-.4+ox,3.15,cz-.2-1.27,.08,2.25,.08,COAL,b1)
	# Warning beacon pole on one corner.
	chunk_drum(store,cx+hx-.9,4.2,cz+hz-.9,.16,4.5,STEEL)
	chunk_drum(store,cx+hx-.9,6.6,cz+hz-.9,.52,.58,LAMP)
	var _unused_r=r_outer
