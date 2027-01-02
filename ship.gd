extends RefCounted

# One moving collision body. All structural tests and paint coordinates are
# evaluated in its rest frame, including after repeated cuts and listing.
const BAYS=7
const Materials=preload("res://debris_material.gd")
const SCALE=Vector3.ONE*1.8
const RHO=1000.0
const GRAVITY=9.81
const WATER_WEIGHT=0.68
# World Y at the top face shared by both sea maps and vessel contacts.
const SEABED_Y=-48.0
const QUAY_Z=6.0
const HALF_LEN=22.0
var dry_mass=0.
var dry_center=0.
var dry_cog_local=Vector3.ZERO
var panel_mass_loss=0.
var base_panel_count=0
var wave_time=0.
var wave_amp=1.0
var storm_mix=0.0
var storm_wind=Vector3.ZERO
var harbour_quay_enabled=true
var skip_default_cargo=false
var pos=Vector3(0.,0.,-12.6)
var lin_vel=Vector3.ZERO
var orient=Basis.IDENTITY
var ang_vel=Vector3.ZERO
var buoy_cells=[]
var corner_pts=[]
var horn_played=false
var helm_active=false
var throttle=0.
var rudder=0.
var propeller_nodes=[]
var rudder_node:Node3D=null
var throttle_cur=0.
var rudder_cur=0.
var unmoored=false
var crash_cooldown=0.
var obstacles=[]
var hull_probe_pts=[]
var detached_hulls=[]
var bend_fatigue=0.
var x_min_hull=-22.
var x_max_hull=22.
var last_bed_force={}
const BAY_BOTTOM=-1.6
const BAY_TOP=2.0
const IVORY="f7efd5"
const NAVY="153c51"
const EDGE="10202d"
const OXIDE="b53624"
const OCHRE="f6a82e"
const TEAL="287a81"
const GLASS="27424c"
const BRASS="db9a49"
var g
var art
var hull: AnimatableBody3D
var sea_material:ShaderMaterial
var interior
var panels={}
var index=preload("res://panel_index.gd").new()
var paint={}
var water=[]
var water_volume=[]
var hold
var hatches=[ [Vector3(-9,1.96,0),1.2,Vector3.DOWN,0.], [Vector3(1,1.96,0),1.2,Vector3.DOWN,0.] ]
var holes=[]
var portals=[]
var portals_dirty=true
var breached=false
var pump_on=false
var pump_accum=0.
var flooded=0.
var sinking=false
var settled=false
var roll=0.
var trim=0.
var heave_velocity=0.
var roll_velocity=0.
var trim_velocity=0.
var status_time=0.
var last_status:Array=[]

func _init(game):
	g=game
	art=g.art
	hull=AnimatableBody3D.new()
	hull.name="Sever"
	hull.sync_to_physics=false
	g.world.add_child(hull)
	pos=Vector3(0.,0.,-12.6)
	orient=Basis.IDENTITY
	hull.transform=Transform3D(orient.scaled(SCALE),pos)
	var s3=pow(SCALE.x,3.)
	var layer_h=(BAY_TOP-BAY_BOTTOM)/3.
	for i in BAYS:
		water.append(0.)
		water_volume.append(0.)
		holes.append([])
		var x=-18.+6.*i
		var hb=beam(x)
		var displaced=bay_capacity(i)*(-BAY_BOTTOM)/(BAY_TOP-BAY_BOTTOM)*RHO
		dry_mass+=displaced
		dry_center+=x*displaced
		for side in [-1.,1.]:
			for layer in 3:
				var cy=BAY_BOTTOM+(layer+.5)*layer_h
				var cz=side*hb*.5
				var vol=6.*hb*layer_h*s3
				buoy_cells.append([Vector3(x,cy,cz),Vector3(3.,layer_h*.5,hb*.5),vol,i,false])
	dry_center/=dry_mass
	dry_cog_local=Vector3(dry_center,-.82,0.)
	# Wheelhouse reserve buoyancy keeps capsizing heavy and physical.
	for wx in [-12.,-6.]:
		for side in [-1.,1.]:
			buoy_cells.append([Vector3(wx,3.8,side*1.8),Vector3(2.8,1.5,1.8),5.6*3.6*3.0*s3*.24,-1,true])
	for x in [-20.5,20.5]:
		var hb=beam(x)
		for y in [BAY_BOTTOM,BAY_TOP]:
			for z in [-hb,hb]:
				corner_pts.append(Vector3(x,y,z))
	for z in [-3.4,3.4]:
		corner_pts.append(Vector3(-11.,6.2,z))
	# Dense perimeter probe points so the ship cannot slip past narrow rocks or islands.
	for ox in [-20.5,-15.5,-10.5,-5.5,0.,5.5,10.5,15.5,20.5]:
		var hb=beam(ox)
		for oz in [-hb,0.,hb]:
			hull_probe_pts.append(Vector3(ox,-.8,oz))
	paint[NAVY]=g.surface("painted_plaster_wall",3.9,"285978",1.3,.46,.25)
	paint[OXIDE]=g.surface("rusty_painted_metal",3.6,"ffafa1",1.6,.57,.53)
	paint[IVORY]=g.surface("painted_plaster_wall",3.4,"fff5dc",1.92,.52,.24)
	paint[TEAL]=g.surface("painted_plaster_wall",2.4,"369a94",1.44,.58,.21)
	paint["d3d5c9"]=g.surface("painted_plaster_wall",2.2,"d3d5c9",1.12,.74,.34)
	paint["315a63"]=g.surface("painted_plaster_wall",2.8,"78929a",.94,.72,.28)

var draws
func restore_panel(body):
	if draws:draws.restore(body)

# Only local X/Y, material, size and scale affect the first section pass.
# Doors slide along local Z. Motion, water and all dynamic loads stay live.
var section_dirty=true
var section_min=0.
var section_max=0.
var section_scale=0.
var panel_weight=[]
var panel_strength=[]

# Independently removable rigid assets. The source GLB remains a fallback.
func attach_fixture(host:Node3D,code:String,offset:Vector3,yaw:float,size:Vector3):
	var path="res://assets/ship_draw/"+code+".scn"
	var scene=load(path) if ResourceLoader.exists(path) else null
	var visual:Node3D
	if scene:
		visual=scene.instantiate()
		visual.position=offset
		visual.rotation.y=yaw
		visual.scale=size
		host.add_child(visual)
	else:
		visual=art.attach_glb(host,code,offset,yaw,size)
	if visual:visual.set_meta(&"ship_fixture",true)

# Section bodies have unit scale. Preserve the full relative transform of
# trim and fittings, including nested GLB roots and pre-hidden proxies.
func move_panel_art(panel,section,relative:Vector3,scale_factor:float):
	restore_panel(panel)
	var local=Transform3D(panel.basis.scaled_local(Vector3.ONE*scale_factor),relative)
	for part in panel.get_children():
		if part is MeshInstance3D or part.has_meta(&"ship_fixture"):
			var pose=local*part.transform
			part.reparent(section,false)
			part.transform=pose

func plate(p,s,c,k=0,skin=false):
	section_dirty=true
	g.shape(hull,s,p)
	var b=hull.get_child(-1)
	var n=g.mesh(b,Vector3.ZERO,s,c,k)
	n.visibility_range_end=0
	if paint.has(c): n.material_override=paint[c]
	b.set_meta("kind",k)
	b.set_meta("size",s)
	b.set_meta("color",c)
	b.set_meta("skin",skin)
	panels[b]=true
	index.add(b)
	return b

func build():
	var tide=AudioStreamPlayer.new()
	g.world.add_child(tide)
	tide.stream=preload("res://harbour_wash.wav")
	tide.volume_db=-17.
	tide.tree_exiting.connect(tide.stop)
	tide.play()
	shell()
	wheelhouse()
	build_stern_propulsion()
	preload("res://cargo.gd").new().build(self)
	interior=preload("res://ship_interior.gd").new()
	interior.build(self)
	var profile=g.water_profile()
	hold=preload("res://hold.gd").new(g.HOLD_COUNTS[profile],[.44,.38,.34,.30,.28][profile],2+g.fluid_quality,.88)
	hold.attach(hull)
	if g.fluid is Object and g.fluid.has_method("wake_deck"):g.fluid.deck.enabled=true
	base_panel_count=panels.size()
	for b in panels: anchor(b)
	draws=preload("res://ship_draw.gd").new()
	hull.add_child(draws)
	hold.deferred_upload=not g.demo
	draws.build(panels,interior.doors,hold,g.harbour.sea_node if g.harbour else null)
	update_sea()
	refresh_portals()
	# Seed the connectivity proof once on load. Do not detach anything yet.
	index.components(self)

func wave_height(wx:float,wz:float)->float:
	var t=wave_time
	var a=wx*.11+wz*.16+t*.85
	var b=-wx*.18+wz*.12+t*1.15
	var c=wx*.49+wz*.37+t*1.55
	var h=(.22*sin(a)+.14*sin(b)+.05*sin(c))*wave_amp
	if storm_mix>.001:
		h+=.55*storm_mix*sin(wx*.065+wz*.095+t*.92)
	return h

func apply_impulse(world_point:Vector3,impulse:Vector3):
	var cur_mass=maxf(400000.,dry_mass-panel_mass_loss)
	lin_vel+=impulse/cur_mass
	var cog_w=pos+orient*(dry_cog_local*SCALE)
	var r=world_point-cog_w
	var torque=r.cross(impulse)
	var l=42.*SCALE.x
	var b=beam(0.)*2.*SCALE.x
	var h=(BAY_TOP-BAY_BOTTOM)*SCALE.x
	var inv_i=Vector3(12./(cur_mass*(b*b+h*h)*1.35),12./(cur_mass*(l*l+b*b)*1.25),12./(cur_mass*(l*l+h*h)*1.45))
	var lt=orient.transposed()*torque
	ang_vel+=orient*(lt*inv_i)

func anchor(b):
	for n in b.get_children():
		if n is MeshInstance3D: g.fracture.anchor_texture(n,n.global_transform)

func update_sea():
	if not sea_material: return
	var inv=hull.global_transform.affine_inverse()
	for axis in 3:
		var row=Vector3(inv.basis.x[axis],inv.basis.y[axis],inv.basis.z[axis])
		sea_material.set_shader_parameter(["ship_inverse_x","ship_inverse_y","ship_inverse_z"][axis],Vector4(row.x,row.y,row.z,inv.origin[axis]))
	sea_material.set_shader_parameter("sea_time",wave_time)
	if hold and (hold.sea_span.x!=x_min_hull or hold.sea_span.y!=x_max_hull):
		hold.sea_span=Vector2(x_min_hull,x_max_hull)
		sea_material.set_shader_parameter("ship_span",hold.sea_span)

func bay_capacity(i:int)->float:
	return 6.0*beam(-18.+i*6.)*2.0*(BAY_TOP-BAY_BOTTOM)*pow(SCALE.x,3.)

func sections(x):
	return 10 if x>=9 or x< -12 else 1

func beam(x):
	# Realistic symmetric cargo ship hull: sleek flared curved bow (x=10..22) and tapered cruiser stern (x=-22..-12).
	if x>10.0:
		var t=clampf((x-10.0)/12.0,0.0,1.0)
		return maxf(0.35,5.0*pow(1.0-t*t,0.78))
	if x< -12.0:
		var t=clampf((-x-12.0)/10.0,0.0,1.0)
		return maxf(1.85,5.0*(1.0-0.58*t*t))
	return 5.0

func bilge_z(span:float,y:float)->float:
	var y_bot=-1.78
	var y_turn=-0.82
	if y>=y_turn: return span
	var ry=y_turn-y_bot
	var rz=minf(span*0.44,2.05)
	var z_flat=maxf(0.14,span-rz)
	var c=clampf(1.0-(y-y_bot)/ry,0.0,1.0)
	var st=sqrt(maxf(0.0,1.0-c*c))
	return z_flat+(span-z_flat)*st

func build_stern_propulsion():
	# Detailed Blender marine propulsion: twin Kort-nozzle pods, 4-blade skewed bronze screws & hydrofoil rudder!
	propeller_nodes.clear()
	var pod_sc=load("res://assets/nadlom/ship_pod_nacelle.glb")
	var prop_sc=load("res://assets/nadlom/ship_propeller.glb")
	var rud_sc=load("res://assets/nadlom/ship_rudder.glb")
	for side in [-1.0,1.0]:
		var pz=side*1.45
		if pod_sc:
			var pod=pod_sc.instantiate()
			pod.position=Vector3(-21.45,-2.28,pz)
			hull.add_child(pod)
		var hub=Node3D.new()
		hub.name="Prop%s"%("S" if side>0 else "P")
		hub.position=Vector3(-21.45,-2.28,pz)
		hull.add_child(hub)
		if prop_sc:
			hub.add_child(prop_sc.instantiate())
		propeller_nodes.append(hub)
	# Sole-piece keel shoe + upper transom horn physically bolt the rudder directly to the hull!
	g.mesh(hull,Vector3(-21.25,-2.94,0.0),Vector3(2.20,0.16,0.28),EDGE,0)
	g.mesh(hull,Vector3(-21.95,-1.58,0.0),Vector3(0.85,0.34,0.28),EDGE,0)
	rudder_node=Node3D.new()
	rudder_node.name="SternRudder"
	rudder_node.position=Vector3(-22.10,-2.12,0.0)
	hull.add_child(rudder_node)
	if rud_sc:
		rudder_node.add_child(rud_sc.instantiate())

func shell():
	const Y_BOT=-1.78
	const Y_TURN=-0.82
	const N_BILGE=4
	for x in range(-22,22,2):
		var mid=x+1.
		var za=beam(x)
		var zb=beam(x+2.)
		var count=sections(x)
		for j in count:
			var width=2./count
			var station=x+width*(j+.5)
			var span=beam(station)
			if x in [-10,0]:
				for side in [-1,1]:
					plate(Vector3(station,1.90,side*(span+.78)*.5),Vector3(width+.06,.20,span-.78+.16),TEAL,0,true)
			else:
				plate(Vector3(station,1.90,0),Vector3(width+.06,.20,span*2.+.16),TEAL,0,true)
			# Flat inner walkable tank-top floor tucked strictly inside the rounded bilge curve (zero bleed-through!).
			var z_in=bilge_z(span,-1.40)-0.28
			if z_in>0.12:
				var inner_floor=plate(Vector3(station,-1.42,0),Vector3(width+.06,.08,z_in*2.),"222e36",0,true)
				if count==1: art.box(inner_floor,0,.045,1.44,1.98,.009,.04,OCHRE)
			# Flat narrow keel plate at the very bottom + central bar keel fin.
			var rz_m=minf(span*0.44,2.05)
			var z_flat=maxf(0.14,span-rz_m)
			var keel=plate(Vector3(station,Y_BOT,0),Vector3(width+.08,.18,z_flat*2.+.14),OXIDE,0,true)
			if count==1:
				art.box(keel,0,-.13,0,width+.08,.12,.22,EDGE)
		# Smooth rounded 4-strake U-shaped bilge curve following the exact yaw angle of every bay (ZERO hanging corners!).
		var rz_a=minf(za*0.44,2.05)
		var rz_b=minf(zb*0.44,2.05)
		var zf_a=maxf(0.14,za-rz_a)
		var zf_b=maxf(0.14,zb-rz_b)
		var ry=Y_TURN-Y_BOT
		for bi in N_BILGE:
			var t0=float(bi)/float(N_BILGE)
			var t1=float(bi+1)/float(N_BILGE)
			var s0=sin(PI*.5*t0)
			var c0=1.0-cos(PI*.5*t0)
			var s1=sin(PI*.5*t1)
			var c1=1.0-cos(PI*.5*t1)
			var y0=Y_BOT+ry*c0
			var y1=Y_BOT+ry*c1
			var za0=zf_a+(za-zf_a)*s0
			var za1=zf_a+(za-zf_a)*s1
			var zb0=zf_b+(zb-zf_b)*s0
			var zb1=zf_b+(zb-zf_b)*s1
			var ym=(y0+y1)*.5
			var zam=(za0+za1)*.5
			var zbm=(zb0+zb1)*.5
			var dz_y=(zb1+zb0-za1-za0)*.5
			var chord_h=maxf(.12,sqrt(pow(y1-y0,2.)+pow(((za1-za0)+(zb1-zb0))*.5,2.)))
			var pitch_a=atan2(y1-y0,maxf(.001,((za1-za0)+(zb1-zb0))*.5))
			for side in [-1.,1.]:
				var dz_x=(zbm-zam)*side
				var seg_w=sqrt(4.+dz_x*dz_x)
				var yaw_a=-atan2(dz_x,2.)
				var bp=Vector3(mid,ym,side*(zam+zbm)*.5)
				var bplate=plate(bp,Vector3(seg_w+.18,chord_h+.14,.20),OXIDE,0,true)
				bplate.basis=Basis(Vector3.UP,yaw_a)*Basis(Vector3.RIGHT,side*(PI*.5-pitch_a))
		for side in [-1,1]:
			var dz=(zb-za)*side
			var width=sqrt(4.+dz*dz)
			var angle=-atan2(dz,2.)
			var z=side*(za+zb)*.5
			var red
			var blue
			# Vertical red side wall starts strictly at Y_TURN (-0.82) — ZERO box corners hanging beneath the bilge!
			if side==-1 and x in [-10,-8,-6,-4]:
				var is_left=(x in [-10,-6])
				var sgn=1. if is_left else -1.
				var solid_w=width-.36
				var solid_x=mid-sgn*.18
				var win_x=mid+sgn*(width*.5-.18)
				red=plate(Vector3(solid_x,-.29,z),Vector3(solid_w+.12,1.06,.24),OXIDE,0,true)
				red.rotation.y=angle
				var rl=plate(Vector3(win_x,-.705,z),Vector3(.38,.23,.24),OXIDE,0,true)
				var rt=plate(Vector3(win_x,.075,z),Vector3(.38,.33,.24),OXIDE,0,true)
				var rg=plate(Vector3(win_x,-.34,z),Vector3(.36,.50,.05),GLASS,6,true)
				for wp in [rl,rt,rg]: wp.rotation.y=angle
				art.box(rl,0,.11,0,.38,.04,.24,IVORY)
				art.box(rt,0,-.16,0,.38,.04,.24,IVORY)
				blue=plate(Vector3(solid_x,1.03,z),Vector3(solid_w+.12,1.76,.22),NAVY,0,true)
				blue.rotation.y=angle
				var bl=plate(Vector3(win_x,.505,z),Vector3(.38,.70,.22),NAVY,0,true)
				var bt=plate(Vector3(win_x,1.695,z),Vector3(.38,.42,.22),NAVY,0,true)
				var bg=plate(Vector3(win_x,1.17,z),Vector3(.36,.65,.05),GLASS,6,true)
				for wp in [bl,bt,bg]: wp.rotation.y=angle
				art.box(bl,0,.35,0,.38,.05,.24,IVORY)
				art.box(bt,0,-.20,0,.38,.05,.24,IVORY)
				art.box(bl,0,-.26,.106*side,.36,.105,.024,IVORY)
				art.box(bt,0,-.01,.125*side,.36,.16,.099,EDGE)
				art.box(bt,0,.09,.13*side,.36,.04,.055,"879d9c")
			else:
				red=plate(Vector3(mid,-.29,z),Vector3(width+.16,1.06,.24),OXIDE,0,true)
				blue=plate(Vector3(mid,1.03,z),Vector3(width+.16,1.82,.22),NAVY,0,true)
				red.rotation.y=angle
				blue.rotation.y=angle
			var blue_w=blue.get_meta("size").x
			art.box(blue,0,-.78,.106*side,blue_w,.105,.024,IVORY)
			art.box(blue,0,.68,.125*side,blue_w,.16,.099,EDGE)
			art.box(blue,0,.78,.13*side,blue_w,.04,.055,"879d9c")
			if mid in [-15.,-11.,-9.,-7.,-5.,-3.,-1.,1.] and not (side==-1 and x in [-10,-8,-6,-4]):
				art.round_part(blue,0,.176,.11*side,.48,.052,IVORY,1)
				art.round_part(blue,0,.176,.145*side,.395,.039,EDGE,1)
				art.round_part(blue,0,.176,.169*side,.326,.018,"39586a",1)
			if mid in [-11.,-3.,3.,9.]:
				tire(blue,side)
			if mid==15.:
				var nameplate=art.sign_text(blue,0,.12,.14*side,"СЕВЕР-2",.52)
				if side<0: nameplate.rotation.y=PI
			if mid==17.:
				for j in 9:
					art.box(blue,-.35,-.67+.12*j,side*.116,.11 if j%2 else .25,.033,.024,IVORY)
			# Wide open starboard boarding gate right at the quay gangway (x = 0..6)!
			if side==1 and x in [0,2,4] or side==-1 and x==-10: continue
			var rail=plate(Vector3(mid,2.14,z),Vector3(width+.06,.32,.13),NAVY)
			rail.rotation.y=angle
			for dx in [-.46,.46]:
				art.round_part(rail,dx*width,.51,0,.065,.84,IVORY)
			for dy in [.48,.91]:
				art.round_part(rail,0,dy,0,.049 if dy<.5 else .078,width+.03,IVORY,2)
	# Transom stern plate matching the exact rounded U-shaped bilge curve!
	var z_stern=beam(-22.)
	for sy in range(5):
		var y_mid=Y_BOT+.10+sy*.20
		var sw=bilge_z(z_stern,y_mid)*2.+.22
		plate(Vector3(-22.,y_mid,0),Vector3(.26,.24,sw),OXIDE,0,true)
	plate(Vector3(-22.,-.29,0),Vector3(.26,1.06,z_stern*2.+.26),OXIDE,0,true)
	var stern_p=plate(Vector3(-22.,1.03,0),Vector3(.24,1.78,z_stern*2.+.24),NAVY,0,true)
	art.box(stern_p,-.10,.71,0,.07,.17,z_stern*2.,EDGE)
	plate(Vector3(-22.,2.21,0),Vector3(.24,.47,z_stern*2.),NAVY)
	var bow_stem=plate(Vector3(21.75,.45,0),Vector3(.62,3.2,.92),NAVY,0,true)
	bow_stem.rotation.z=-.12
	var bulb=plate(Vector3(21.5,-1.18,0),Vector3(1.1,.72,.68),OXIDE,0,true)
	bulb.get_child(0).hide()
	art.round_part(bulb,0,0,0,.64,1.25,OXIDE,2)
	# Twin Blender Hall anchors hanging on the flared bow!
	for side in [-1,1]:
		var anchor_host=plate(Vector3(17.5,.85,side*(beam(17.5)+.28)),Vector3(.4,.9,.35),EDGE)
		anchor_host.get_child(0).hide()
		attach_fixture(anchor_host,"ship_anchor",Vector3(0.,-.55,0.),0.0,Vector3.ONE*.75)
	# Tapered raised forecastle deck using the narrower forward width (ZERO corners poking past the bow rails!).
	for fx in range(15,21,1):
		var fc_w=minf(beam(fx),beam(fx+1.0))*2.-.26
		if fc_w<.6: continue
		plate(Vector3(fx+.5,2.44,0),Vector3(1.04,.16,fc_w),TEAL,0,true)
	var wb=plate(Vector3(14.95,2.72,0),Vector3(.20,.64,beam(14.95)*2.-.30),OXIDE,0,true)
	# Raised steel cargo hatch coamings & multi-colored corrugated Blender ISO shipping containers
	# placed cleanly forward & port so the gangway boarding lane (x=0..6, z=1..5) is 100% OPEN!
	if not skip_default_cargo:
		var cont_models=["ship_container","ship_container_blue","ship_container_teal","ship_container_ochre"]
		var coam=plate(Vector3(10.8,2.22,0.0),Vector3(4.6,.44,6.4),EDGE)
		art.box(coam,0,.24,0,4.45,.10,6.2,OXIDE)
		var ci=0
		for cx in [10.8]:
			for cz in [-1.85,0.0,1.85]:
				var tiers=2 if cz<=0.0 else 1
				for tier in tiers:
					var cb=plate(Vector3(cx,3.20+tier*1.58,cz),Vector3(3.6,1.52,1.45),OCHRE)
					cb.get_child(0).hide()
					attach_fixture(cb,cont_models[ci%cont_models.size()],Vector3(0.,-.76,0.),0.0,Vector3(.60,.59,.59))
					ci+=1
		var cb_aft=plate(Vector3(4.4,2.80,-2.65),Vector3(3.6,1.52,1.45),OCHRE)
		cb_aft.get_child(0).hide()
		attach_fixture(cb_aft,"ship_container_blue",Vector3(0.,-.76,0.),0.0,Vector3(.60,.59,.59))
	else:
		# Flat cargo hatch coaming pad for real movable RigidBody3D storm containers!
		var coam_s=plate(Vector3(10.8,2.06,0.0),Vector3(8.0,.14,6.8),EDGE)
		art.box(coam_s,0,.08,0,7.9,.04,6.7,OXIDE)
	# Capstans, mooring posts and anchor winch seated firmly on the tapered forecastle deck.
	for x in [-17.5,14.2]:
		for z in [-2.8,2.8]:
			var base=plate(Vector3(x,2.17,z),Vector3(.81,.34,.45),EDGE)
			for dx in [-.23,.23]:
				art.round_part(base,dx,.19,0,.21,.35,EDGE)
				art.round_part(base,dx,.4,0,.29,.101,"637980")
	var winch=plate(Vector3(16.8,2.78,0),Vector3(1.02,.57,1.24),TEAL)
	for z in [-.56,.56]:
		art.round_part(winch,0,.37,z,.89,.124,EDGE,1)
	for i in 12: art.round_part(winch,0,.37,.09*i-.495,.64,.078,"a98154",1)

func tire(b,side):
	var fender=torus(b,Vector3(0,.1,.25*side),.51,.155,EDGE)
	fender.rotation.x=PI/2.
	for s in [-1,1]:
		art.pipe(b,Vector3(s*.43,.87,.13*side),Vector3(s*.23,.49,.25*side),.051,"b8a582")

func torus(b,at,r,t,c):
	var n=MeshInstance3D.new()
	var m=TorusMesh.new()
	m.inner_radius=r-t
	m.outer_radius=r+t
	m.rings=24
	m.ring_segments=8
	n.mesh=m
	n.material_override=g.material(c,0)
	n.position=at
	b.add_child(n)
	return n

func wheelhouse():
	# Side entrance opens onto the walkway beside the gangway.
	for side in [-1,1]:
		var z=2.24*side
		for i in 4:
			var x=-5.25+i*1.5
			if i==2 and side==1:
				var lintel=plate(Vector3(x,4.58,z),Vector3(1.5,.50,.16),IVORY)
				art.sign_text(lintel,0,0,.09,"РУБКА",.20,EDGE)
				continue
			var wall=plate(Vector3(x,2.52,z),Vector3(1.5,1.04,.16),IVORY)
			art.box(wall,0,-.38,side*.084,1.5,.17,.028,OXIDE)
			plate(Vector3(x,3.70,z),Vector3(1.49,1.32,.052),GLASS,6)
			var frame=plate(Vector3(x,4.57,z),Vector3(1.5,.42,.16),IVORY)
			art.box(frame,0,-.19,side*.095,1.5,.065,.044,EDGE)
			if i==0:
				var ring=torus(wall,Vector3(0,.35,side*.194),.40,.113,"f54e19")
				ring.rotation.x=PI/2.
				for j in 4:
					var v=Vector3.RIGHT.rotated(Vector3.BACK,PI*.5*j)
					art.box(wall,.4*v.x,.35+.4*v.y,side*.194,.246,.15,.233,IVORY).rotation.z=PI*.5*j
		for i in 5:
			plate(Vector3(-6.+i*1.5,3.68,z),Vector3(.108,1.4,.155),IVORY)
		for y in [2.91,3.03]:
			art.box(plate(Vector3(-.75,y,z),Vector3(1.51,.045,.23),EDGE),0,0,0,1.51,.02,.28,EDGE)
	for x in [-6.,0.]:
		for z in [-1.5,0.,1.5]:
			plate(Vector3(x,2.52,z),Vector3(.17,1.04,1.50),IVORY)
			plate(Vector3(x,3.70,z),Vector3(.052,1.32,1.50),GLASS,6)
			plate(Vector3(x,4.57,z),Vector3(.17,.42,1.50),IVORY)
		for z in [-.75,.75]:
			plate(Vector3(x,3.70,z),Vector3(.165,1.34,.10),IVORY)
	for x in [-5.,-3.,-1.]:
		var roof=plate(Vector3(x,4.89,0),Vector3(2.,.22,5.23),IVORY)
		for side in [-1,1]:
			art.box(roof,0,.091,side*2.61,2.,.17,.085,OXIDE)
			art.box(roof,0,-.145,side*1.41,.63,.079,.13,"ffdfa1",5)
	# Helm, spokes, brass boss, switches and backlit navigation displays.
	var console=plate(Vector3(-.55,2.5,0),Vector3(.75,1.,3.55),TEAL)
	art.box(console,0,.52,0,.88,.08,3.68,EDGE)
	for z in [-1.15,1.15]:
		art.box(console,-.05,.72,z,.26,.45,.77,EDGE).rotation.z=-.22
		art.box(console,-.19,.74,z,.03,.35,.68,"328d8a",5).rotation.z=-.22
		for j in 6:
			art.round_part(console,-.33,.58,z-.26+.106*j,.058,.078,OXIDE if j%3 else OCHRE)
	var wheel=torus(console,Vector3(-.69,.55,0),.36,.045,"804524")
	wheel.rotation.z=PI/2.
	for j in 4:
		art.round_part(console,-.69,.55,0,.04,.89,BRASS,1).rotation.x=j*PI*.25
	art.round_part(console,-.52,.55,0,.13,.43,BRASS,2)
	var chart=plate(Vector3(-5.4,2.48,0),Vector3(.84,.96,2.5),"9a693d",1)
	art.box(chart,0,.506,0,.75,.03,1.5,IVORY)
	var chair=plate(Vector3(-2.10,2.38,0),Vector3(.63,.76,.66),EDGE)
	chair.set_meta(&"debris_profile",Materials.PLASTIC)
	art.box(chair,-.295,.64,0,.12,.65,.66,EDGE)
	# Sculpted cargo-ship funnel seated LEVEL & flush on the wheelhouse roof + twin SOLAS lifeboats on cradles!
	var funnel_host=plate(Vector3(-4.65,6.22,0),Vector3(2.8,2.45,1.8),OCHRE)
	funnel_host.get_child(0).hide()
	attach_fixture(funnel_host,"ship_funnel_cowl",Vector3(0.,-1.22,0.),0.0,Vector3(.80,.82,.80))
	for side in [-1,1]:
		var boat_host=plate(Vector3(-12.2,2.52,side*3.15),Vector3(2.8,1.08,1.3),OXIDE)
		boat_host.get_child(0).hide()
		attach_fixture(boat_host,"ship_lifeboat",Vector3(0.,-.54,0.),0.0 if side<0 else PI,Vector3(.62,.62,.62))
	# Wide cargo-ship bridge wings extending out to z = ±4.5!
	for side in [-1,1]:
		var wing=plate(Vector3(-1.2,2.10,side*3.85),Vector3(2.2,.24,2.8),IVORY)
		art.box(wing,0,.55,side*1.32,2.2,.92,.14,IVORY)
		art.box(wing,0,1.04,side*1.32,2.25,.08,.18,OXIDE)
	# Funnel, mast with radar crossbar, aerials and navigation lights.
	var mast=plate(Vector3(-1.6,7.11,0),Vector3(.16,4.22,.16),IVORY)
	for i in [-1,1]:
		art.pipe(mast,Vector3(0,-2.11,i*1.4),Vector3(0,.19,0),.096,IVORY)
		art.pipe(mast,Vector3(-2.29,-2.11,i*1.8),Vector3(0,1.61,0),.033,EDGE)
		art.box(mast,0,-.26,1.71*i,.25,.23,.26,"17cf84" if i>0 else "ff5024",5)
		art.round_part(mast,0,.025,1.41*i,.046,1.55,IVORY)
	art.box(mast,0,-.45,0,.16,.17,3.71,IVORY)
	art.round_part(mast,0,1.,0,.18,1.,OXIDE)
	art.round_part(mast,0,2.23,0,.19,.27,"ff6136",0,5)
	art.box(mast,.27,.54,0,.75,.135,.42,EDGE)
	art.box(mast,.54,.73,0,.21,.23,1.62,IVORY)

func strike(point,dir,slot):
	damage(point,[.16,.19,0.,.61][slot],dir,false,slot)

func damage(point,radius,dir,blast=true,slot=-1):
	# Bow/stern extend to ±22*1.8 = 39.6 m from hull origin; allow up to 44 + radius!
	if hull.position.distance_to(point)>44.+radius: return
	var started=Time.get_ticks_usec()
	var f=g.fracture
	f.hot_sound=false
	var any=false
	if blast:
		hold.blast(hull.to_local(point),radius/1.8)
		var push_dir=(pos-point).normalized()
		apply_impulse(point,push_dir*radius*95000.+Vector3.DOWN*radius*42000.)
	var at=hull.to_local(point)
	# Query in hull space. The narrow phase below is unchanged.
	var nearby=index.nearby(self,at,radius/SCALE.x)
	for b in nearby:
		var size=b.get_meta("size")
		var pos=b.transform.affine_inverse()*at
		var distance=pos.distance_to(pos.clamp(-.5*size,.5*size))
		var k=b.get_meta("kind")
		var reach=radius/1.8
		if blast:
			reach*=.72 if k==6 else (.55 if k==1 else .428)
		if distance>reach: continue
		if slot==0 and k==0:
			if distance<.1 and b.get_child_count()<12:
				art.box(b,pos.x,pos.y,pos.z,.07,.07,.071,EDGE)
			continue
		f.basis=b.global_basis.orthonormalized()
		f.origin=b.global_position
		f.hit_center=point
		f.hit_dir=dir
		f.local_hit=pos
		f.radius=reach
		f.is_blast=blast
		f.surface_kind=k
		f.loose=k==6
		f.charred=false
		f.kept.clear()
		f.removed.clear()
		# A hidden proxy means compound equipment, except while batched.
		var original=b.get_child(0)
		var covered=draws and draws.contains(b,original)
		# Compound equipment and the slender guardrails break off as units.
		if (not original.visible and not covered) or (size.y<.34 and b.position.y>2.05):
			release(b,point,blast)
			any=true
			continue
		f.split_box(Vector3.ZERO,size,0)
		if not f.removed: continue
		restore_panel(b)
		any=true
		if k==6 and not f.hot_sound:
			g.sound(7,b.global_position)
			f.hot_sound=true
		var regions=[]
		var skin=b.get_meta("skin")
		for item in f.kept:
			var a=plate(b.transform*item[0],item[1],b.get_meta("color"),k,skin)
			a.basis=b.basis
			if b.has_meta(&"debris_profile"):a.set_meta(&"debris_profile",b.get_meta(&"debris_profile"))
			if b.has_meta("flood_patch"): a.set_meta("flood_patch",true)
			a.get_child(0).material_override=original.material_override
			regions.append([item[0],item[1],a])
		for item in f.removed:
			f.radius=radius
			var chip=f.fragment(b.to_global(item[0]),item[1]*SCALE,original.material_override,k,Materials.profile(k,b),size*SCALE)
			regions.append([item[0],item[1],chip])
			if skin: breach(b.transform*item[0],item[1])
			f.radius=reach
		if b.get_child_count()>1: f.trim_to_regions(b,regions)
		for item in regions:
			if item[2] is CollisionShape3D: anchor(item[2])
		remove_panel(b)
		f.stats.cut+=1
	if any:
		var before_links=Time.get_ticks_usec()
		release_islands()
		if g.debris_meter:g.debris_meter.cut(started,before_links)
		if blast:
			g.sound(3,point)
			for i in 6:
				g.puff(point,"ffac4e",.13,Vector3(randf_range(-2.,2.),randf_range(1.,3.),randf_range(-2.,2.)),.43,true)

func remove_panel(b):
	if g.fluid is Object and g.fluid.has_method("wake_deck"):g.fluid.deck.topology_changed=true
	restore_panel(b)
	section_dirty=true
	hold.dirty=true
	portals_dirty=true
	if b.has_meta("size"):
		var s:Vector3=b.get_meta("size")
		panel_mass_loss+=minf(8000.,s.x*s.y*s.z*pow(SCALE.x,3.)*650.)
	index.remove(g.fracture,b)
	panels.erase(b)
	g.burning.erase(b)
	g.fire_age.erase(b)
	g.heat.erase(b)
	b.disabled=true
	b.queue_free()

func release(b,point,blast=false):
	restore_panel(b)
	var f=g.fracture
	var size=b.get_meta("size")
	var v=Vector3.DOWN*.4+f.spin(.65)
	if blast: v+=point.direction_to(b.global_position)*5.+Vector3.UP*2.
	var world_size=size*SCALE
	var kind=int(b.get_meta(&"kind",0))
	var profile=Materials.profile(kind,b)
	var piece=f.body_at(b.global_position,Materials.mass_for(world_size,profile),v,f.spin(1.7),"fixture")
	piece.set_meta(&"bend_kind",kind)
	piece.set_meta(&"debris_profile",profile)
	piece.basis=b.global_basis.orthonormalized()
	g.shape(piece,world_size*.975)
	for n in b.get_children():
		n.reparent(piece)
	if g.fluid:g.fluid.register_floater(piece,world_size)
	if b.get_meta("skin"): breach(b.position,size)
	remove_panel(b)
	f.stats.released+=1

# Real graph connectivity: find all connected components of surviving ship panels.
# Keep the largest (main) hull component; any disconnected piece detaches by physics —
# small debris drops via release(), large cut-off sections (bow, stern, half-hull,
# deckhouse) detach as floating/sinking BrokenHullSection RigidBody3Ds!
func reference_components()->Array:
	var grid={}
	var boxes={}
	var alive=[]
	for b in panels.keys():
		if not is_instance_valid(b) or not b.has_meta("size"): continue
		var s:Vector3=b.get_meta("size")
		var bounds=(b.transform*AABB(-s*.5,s)).grow(.034)
		boxes[b]=bounds
		alive.append(b)
		for cell in g.fracture.keys(bounds):
			if not grid.has(cell): grid[cell]=[]
			grid[cell].append(b)
	if alive.is_empty(): return []
	var visited={}
	var comps=[]
	for start in alive:
		if visited.has(start): continue
		var comp=[]
		var stack=[start]
		visited[start]=true
		while stack:
			var b=stack.pop_back()
			comp.append(b)
			if b.get_meta("kind")==6: continue
			var box:AABB=boxes[b]
			for cell in g.fracture.keys(box):
				for other in grid.get(cell,[]):
					if not visited.has(other) and boxes[other].intersects(box):
						visited[other]=true
						stack.append(other)
		comps.append(comp)
	return comps

func release_islands():
	var comps=index.components(self)
	if comps.size()<=1: return
	# Largest connected component stays as the main hull (tie-break: keel mass).
	var main_idx=0
	var main_score=-1.
	for i in comps.size():
		var c:Array=comps[i]
		var score=float(c.size())
		for b in c:
			if b.position.y<-1.1: score+=2.
		if score>main_score:
			main_score=score
			main_idx=i
	var main_comp:Array=comps[main_idx]
	var main_com=Vector3.ZERO
	for b in main_comp: main_com+=b.position
	main_com/=maxf(1.,float(main_comp.size()))
	var s_val=SCALE.x
	for i in comps.size():
		if i==main_idx: continue
		var comp:Array=comps[i]
		if comp.size()==1:
			if is_instance_valid(comp[0]): release(comp[0],Vector3.ZERO)
		else:
			detach_section(comp,main_com,s_val)

func detach_section(cut_list:Array,main_com:Vector3,s:float):
	var com_l=Vector3.ZERO
	var det_mass=0.
	var c_min=Vector3(INF,INF,INF)
	var c_max=Vector3(-INF,-INF,-INF)
	for b in cut_list:
		if not is_instance_valid(b): continue
		var sz:Vector3=b.get_meta("size")
		var m=maxf(50.,sz.x*sz.y*sz.z*pow(s,3.)*650.)
		com_l+=b.position*m
		det_mass+=m
		c_min=c_min.min(b.position-sz*.5)
		c_max=c_max.max(b.position+sz*.5)
	if det_mass<=0.: return
	com_l/=det_mass
	var sep_dir=(com_l-main_com)
	if sep_dir.length_squared()<.01: sep_dir=Vector3.RIGHT
	else: sep_dir=sep_dir.normalized()
	var com_w=pos+orient*(com_l*s)
	var r_off=com_w-pos
	var body=RigidBody3D.new()
	body.name="BrokenHullSection"
	body.mass=maxf(2500. if c_min.y<-1.1 else 80.,det_mass)
	body.collision_layer=4
	body.collision_mask=7
	body.linear_damp=.35
	body.angular_damp=.55
	g.world.add_child(body)
	body.global_position=com_w
	body.global_basis=orient
	body.linear_velocity=lin_vel+ang_vel.cross(r_off)+orient*(sep_dir*.55+Vector3(0.,-.35,0.))
	body.angular_velocity=ang_vel+orient*Vector3(randf_range(-.05,.05),randf_range(-.04,.04),-.18*signf(sep_dir.x))
	if g.sim_paused:
		g.paused_vels[body.get_instance_id()]=[body.linear_velocity,body.angular_velocity]
		body.linear_velocity=Vector3.ZERO
		body.angular_velocity=Vector3.ZERO
		body.freeze=true
	var det_lo=Vector3(INF,INF,INF)
	var det_hi=Vector3(-INF,-INF,-INF)
	var cut_set={}
	var raw_pts=[]
	var hull_bottom_pts=[]
	for b in cut_list:
		if not is_instance_valid(b): continue
		cut_set[b]=true
		var sz:Vector3=b.get_meta("size")
		var rel_p=(b.position-com_l)*s
		var col=CollisionShape3D.new()
		var bx=BoxShape3D.new()
		bx.size=(sz*s*.96).max(Vector3.ONE*.05)
		col.shape=bx
		col.transform=Transform3D(b.basis,rel_p)
		body.add_child(col)
		move_panel_art(b,body,rel_p,s)
		det_lo=det_lo.min(rel_p-bx.size*.5)
		det_hi=det_hi.max(rel_p+bx.size*.5)
		# Only low hull panels (NOT cranes/masts/superstructure air volume!) contribute buoyancy/seabed probes.
		if b.position.y<2.15 and int(b.get_meta("kind",0))!=6:
			raw_pts.append([rel_p,maxf(.25,bx.size.y*.5)])
		if b.position.y<-.4:
			hull_bottom_pts.append(rel_p-Vector3(0.,bx.size.y*.45,0.))
		remove_panel(b)
	var det_size=(det_hi-det_lo).max(Vector3.ONE*1.5)
	var buoy_pts=[]
	if not raw_pts.is_empty():
		var step_p=maxi(1,raw_pts.size()/16)
		var pi=0
		while pi<raw_pts.size():
			buoy_pts.append(raw_pts[pi])
			pi+=step_p
	var seabed_pts=[]
	if not hull_bottom_pts.is_empty():
		var step_b=maxi(1,hull_bottom_pts.size()/12)
		var bi=0
		while bi<hull_bottom_pts.size():
			seabed_pts.append(hull_bottom_pts[bi])
			bi+=step_b
	else:
		seabed_pts.append(Vector3(0.,det_lo.y*.35,0.))
	var max_buoy_factor=.72 if c_min.y<-1.1 else .38
	detached_hulls.append([body,det_size,det_mass*.92,buoy_pts,seabed_pts,max_buoy_factor])
	# Remove buoyancy cells belonging strictly to a detached hull section (only if it reaches the keel).
	if c_min.y<-1.1:
		var det_aabb=AABB(c_min,c_max-c_min).grow(.15)
		hold.remove_particles_in_aabb(det_aabb)
		var new_buoy=[]
		var lost_buoy_mass=0.
		for cell in buoy_cells:
			var cp:Vector3=cell[0]
			if det_aabb.has_point(cp):
				if not cell[4]:
					lost_buoy_mass+=float(cell[2])*RHO*(-BAY_BOTTOM)/(BAY_TOP-BAY_BOTTOM)
				continue
			new_buoy.append(cell)
		buoy_cells=new_buoy
		dry_mass=maxf(dry_mass*0.35,dry_mass-lost_buoy_mass*0.92)
		recompute_hull_inertia_bounds()
		# Recalculate surviving hull X bounds and open breaches along the severed bulkhead.
		var nx0=INF
		var nx1=-INF
		for sb in panels.keys():
			if not is_instance_valid(sb) or not sb.has_meta("size"): continue
			var ssz:Vector3=sb.get_meta("size")
			if sb.position.y<2.2:
				nx0=minf(nx0,sb.position.x-ssz.x*.5)
				nx1=maxf(nx1,sb.position.x+ssz.x*.5)
		if nx0<nx1:
			x_min_hull=nx0
			x_max_hull=nx1
		var cut_x=c_min.x if com_l.x>main_com.x else c_max.x
		var breach_n=Vector3.LEFT if com_l.x>main_com.x else Vector3.RIGHT
		for bz in [-1.8,0.,1.8]:
			for by in [-.7,.6]:
				breach(Vector3(cut_x,by,bz),Vector3(.2,1.2,1.6))
				holes[clampi(floori((cut_x+22.)*(7./44.)),0,BAYS-1)][-1][2]=breach_n
	hold.dirty=true
	var crack_w=pos+orient*((com_l-sep_dir*maxf(1.,(c_max.x-c_min.x)*.35))*s)
	g.sound(3,crack_w)
	g.flash(crack_w,8)
	for i in 10:
		g.puff(crack_w+orient*Vector3(0.,randf_range(-1.2,1.8),randf_range(-2.6,2.6))*s,"c2afa0",.6,Vector3(randf_range(-2.5,2.5),randf_range(.8,3.5),randf_range(-2.5,2.5)),1.1)
	splash(crack_w,1.6)

func patch(world_point:Vector3,normal:Vector3,rot_basis:Basis=Basis.IDENTITY):
	if hull.position.distance_to(world_point)>65.: return false
	var local=hull.to_local(world_point)
	var sealed=false
	for port in portals:
		if port[0].distance_to(local)<2.4:
			sealed=true
			break
	for bay in BAYS:
		var list=holes[bay]
		for i in range(list.size()-1,-1,-1):
			if list[i][0].distance_to(local)<2.8:
				list.remove_at(i)
				sealed=true
	var n_local=hull.global_basis.inverse()*normal
	if n_local.length_squared()<.001: n_local=Vector3.BACK
	n_local=n_local.normalized()
	var rb=rot_basis.orthonormalized()
	var he=Vector3(1.15,.85,.12)*.5
	var ext=absf(rb.x.dot(n_local))*he.x+absf(rb.y.dot(n_local))*he.y+absf(rb.z.dot(n_local))*he.z
	var patch_plate=plate(local+n_local*(ext+.006),Vector3(1.15,.85,.12),"a76539",1,false)
	patch_plate.basis=rb
	patch_plate.set_meta("flood_patch",true)
	anchor(patch_plate)
	hold.dirty=true
	portals_dirty=true
	return sealed

func portal_is_covered(p:Vector3,inward:Vector3,patches:Array)->bool:
	for panel in patches:
		var inv:Transform3D=panel.transform.affine_inverse()
		var size:Vector3=panel.get_meta("size")
		var bounds=AABB(-size*.5,size).grow(.025)
		if bounds.intersects_segment(inv*(p-inward*1.05),inv*(p+inward*1.05))!=null:
			return true
	return false

func refresh_portals():
	if not hold:return
	portals_dirty=false
	# Scan a wall-only packet. Neither the active solve, its IDs nor
	# the cached collision grid of the previous water step is touched.
	hold.walls=index.static_walls(self)
	hold.dirty=true
	hold.walls_prepared=true
	var packet=PackedFloat32Array()
	packet.resize(hold.HEADER+7)
	packet[1]=hold.spacing
	packet[7]=1.
	packet[8]=hold.walls.size()/hold.BOX
	packet[54]=packet[8]
	packet.append_array(hold.walls)
	var raw:PackedVector3Array=ClassDB.class_call_static(&"SeverWater",&"scan_portals",packet,x_min_hull,x_max_hull)
	portals.clear()
	var patches=index.patches.keys()
	var hull_breach=false
	for i in range(0,raw.size()-1,2):
		var p:Vector3=raw[i]
		var nv:Vector3=raw[i+1]
		var area=nv.length()
		if area<.001 or portal_is_covered(p,nv/area,patches): continue
		var is_hatch=p.y>1.72
		if not is_hatch: hull_breach=true
		portals.append([p,area,nv/area,0.,is_hatch])
	if hull_breach: breached=true

func breach(local,size):
	breached=true
	var bay=clampi(floori((local.x+22.)*(7./44.)),0,BAYS-1)
	var area=size.x*size.y*size.z/maxf(.02,size[size.min_axis_index()])
	var normal=Vector3(0,0,-signf(local.z))
	if local.y<-1.35 or local.y>1.75:
		normal=Vector3.DOWN if local.y>0 else Vector3.UP
	elif absf(local.x)>20.8:
		normal=Vector3(-signf(local.x),0,0)
	elif local.x>10.:
		normal=Vector3(-.70,0,normal.z).normalized()
	elif local.x< -12.:
		normal=Vector3(.62,0,normal.z).normalized()
	holes[bay].append([local,area,normal,0.])

func splash(point,scale):
	if g.sim_paused: return
	if g.fluid: g.fluid.splash(point,scale)

# Pressure sets the inlet velocity. Every admitted parcel enters at the cut
# and must find a path through the surviving panels and sliding doors.
func feed(port,dt,is_hatch=false):
	var p:Vector3=port[0]
	var wp=hull.to_global(p)
	var depth=wave_height(wp.x,wp.z)-wp.y
	if depth<=(0.15 if is_hatch else 0.): return
	var velocity=sqrt(2.*GRAVITY*depth)*1.12
	var coeff=0.24 if is_hatch else 0.42
	var m3=coeff*port[1]*3.24*velocity*dt
	port[3]+=m3*RHO/hold.parcel
	var requested=mini(80,int(port[3]))
	port[3]=minf(port[3]-requested,80.)
	var direction:Vector3=port[2]
	var spread=maxf(hold.spacing*.48,sqrt(maxf(port[1],.01))*.42)
	for j in requested:
		var jitter=Vector3(randf_range(-spread,spread),randf_range(-spread,spread),randf_range(-spread,spread))
		var tangent=jitter.slide(direction)
		var layer=float(j%3)*hold.spacing*.34
		var start:Vector3=p+direction*(.12+hold.spacing*.50+layer)+tangent
		start.y=clampf(start.y,-1.38+hold.spacing*.47,1.78-hold.spacing*.47)
		var vel_jitter=Vector3(randf_range(-.10,.10),randf_range(-.08,.10),randf_range(-.10,.10))
		if not hold.put(start,(direction+vel_jitter)*velocity/1.8): break

func step(dt):
	dt=clampf(dt,.001,.05)
	wave_time+=dt
	status_time-=dt
	if hold.task_id!=-1 and WorkerThreadPool.is_task_completed(hold.task_id):
		hold._apply_completed()
	if portals_dirty:refresh_portals()
	if not portals.is_empty() or hold.count>0:
		hold.elapsed+=dt
		var period=1./g.fluid_hz
		while hold.elapsed+1.e-7>=period:
			hold.elapsed-=period
			hold.state[50]=hold.count
			hold.state[52]=1.
			for port in portals:
				feed(port,period,port[4])
			if hold.count:
				breached=true
				if g.demo: hold.step(self,period)
				else: hold.step_async(self,period)
		# A slow solve can finish between two release times. Reuse that
		# tick instead of waiting for another complete water period.
		if not g.demo: hold.run_pending(self,period)
	if pump_on and hold.count>0:
		pump_accum+=dt*10.
		var take=int(pump_accum)
		if take>0:
			pump_accum-=float(take)
			hold.pump(take)
	flooded=0.
	var water_weight_mass=0.
	var bay_w_mass=[]
	var bay_w_pos=[]
	for i in BAYS:
		var load_kg=hold.state[12+i]
		water_volume[i]=load_kg/RHO
		water[i]=clampf(water_volume[i]/bay_capacity(i),0.,1.)
		flooded+=water[i]
		var wm=load_kg*WATER_WEIGHT
		bay_w_mass.append(wm)
		if load_kg>.01:
			var lp=Vector3(hold.state[26+i]/load_kg,hold.state[33+i]/load_kg,hold.state[19+i]/load_kg)
			bay_w_pos.append(pos+orient*(lp*SCALE))
		else:
			bay_w_pos.append(pos)
		water_weight_mass+=wm
	crash_cooldown=maxf(0.,crash_cooldown-dt)
	# Real-time 6-DOF rigid-body physics: always active, even intact and on the seabed.
	var substeps=2 if dt>.025 else 1
	var hdt=dt/substeps
	var cur_dry=maxf(dry_mass*.65,dry_mass-panel_mass_loss)
	var total_mass=cur_dry+water_weight_mass
	var s=SCALE.x
	var l_len=42.*s
	var b_wid=beam(0.)*2.*s
	var h_dep=(BAY_TOP-BAY_BOTTOM)*s
	var inertia=Vector3(
		total_mass*(b_wid*b_wid+h_dep*h_dep)/12.*1.35,
		total_mass*(l_len*l_len+b_wid*b_wid)/12.*1.25,
		total_mass*(l_len*l_len+h_dep*h_dep)/12.*1.45
	)
	var min_corner_y=INF
	var heel=0.
	for _sub in substeps:
		var dry_cog_w=pos+orient*(dry_cog_local*SCALE)
		var cog_w=dry_cog_w*cur_dry
		for i in BAYS:
			if bay_w_mass[i]>0.: cog_w+=bay_w_pos[i]*bay_w_mass[i]
		cog_w/=maxf(1.,total_mass)
		var force=Vector3(0.,-total_mass*GRAVITY,0.)
		var torque=Vector3.ZERO
		var sub_vol=0.
		var max_vol=0.
		# Pure Archimedes buoyancy: no scripted air-loss timer or forced sinking.
		for cell in buoy_cells:
			var lp:Vector3=cell[0]
			var he:Vector3=cell[1]
			var vol:float=cell[2]
			var cw=pos+orient*(lp*s)
			var wy=wave_height(cw.x,cw.z)
			var half_h=(absf(orient.x.y)*he.x+absf(orient.y.y)*he.y+absf(orient.z.y)*he.z)*s
			var sub=clampf((wy-(cw.y-half_h))/maxf(.05,2.*half_h),0.,1.)
			if not cell[4]: max_vol+=vol
			if sub<=0.: continue
			var eff_vol=vol*sub
			if not cell[4]: sub_vol+=eff_vol
			var lift=eff_vol*RHO*GRAVITY
			var f_cell=Vector3(0.,lift,0.)
			force+=f_cell
			torque+=(cw-cog_w).cross(f_cell)
		var sub_frac=clampf(sub_vol/maxf(1.,max_vol),0.,1.)
		# Smooth, heavy ship engine & rudder inertia when player is at the helm.
		throttle_cur=move_toward(throttle_cur,throttle if helm_active else 0.,hdt*.22)
		rudder_cur=move_toward(rudder_cur,rudder if helm_active else 0.,hdt*.28)
		if sub_frac>.08 and (absf(throttle_cur)>.01 or absf(rudder_cur)>.01):
			if absf(throttle_cur)>.06: unmoored=true
			var fwd_w=orient.x.normalized()
			var fwd_speed=(orient.transposed()*lin_vel).x
			force+=fwd_w*(throttle_cur*total_mass*8.5*clampf(sub_frac*2.,0.,1.))
			var steer_eff=clampf(absf(fwd_speed)/3.5,.35,1.)
			var dir_sign=1. if fwd_speed>=-.4 else -1.
			# Slow, heavy, realistic stern-rudder turning (no snappy spin!)
			var yaw_tau=-rudder_cur*dir_sign*inertia.y*.32*steer_eff
			torque+=Vector3(0.,yaw_tau,0.)
			var stern_lever=maxf(12.,20.5*s)
			force+=orient.z*((-yaw_tau/stern_lever)*0.62)
		if sub_frac>.08 and storm_wind!=Vector3.ZERO:
			var gust=.72+.35*sin(wave_time*.42)+.18*sin(wave_time*1.17)
			force+=storm_wind*(total_mass*gust*clampf(sub_frac*1.6,0.,1.))
			torque+=Vector3(sin(wave_time*.68)*inertia.x*.28*storm_mix,0.,cos(wave_time*.53)*inertia.z*.08*storm_mix)
		# Soft mooring lines keep the ship beside the gangway while afloat, then snap when sinking/capsizing or sailing.
		var up_dot=clampf(orient.y.y,-1.,1.)
		heel=acos(up_dot)
		var moor=0. if unmoored else clampf((1.-maxf(0.,(-pos.y-1.2)/2.2))*(1.-maxf(0.,(heel-.52)/.35)),0.,1.)
		if moor>0.:
			var anchor_err=Vector3(-pos.x,0.,-12.6-pos.z)
			force+=anchor_err*(total_mass*.85*moor)
			# Right-handed Godot: +yaw turns +X toward -Z (orient.x.z < 0), so +orient.x.z restores yaw to 0.
			var yaw_err=orient.x.z
			torque+=Vector3(0.,yaw_err*inertia.y*2.2*moor,0.)
		# Soft contact against the seabed (y = SEABED_Y) and quay face (z = QUAY_Z).
		min_corner_y=INF
		last_bed_force.clear()
		for cp in corner_pts:
			var wp=pos+orient*(cp*s)
			min_corner_y=minf(min_corner_y,wp.y)
			if wp.y<SEABED_Y:
				var pen=minf(SEABED_Y-wp.y,3.5)
				var v_pt=lin_vel+ang_vel.cross(wp-cog_w)
				var fn=maxf(0.,total_mass*GRAVITY*(pen*2.6)-v_pt.y*total_mass*2.1)
				var f_bed=Vector3(-v_pt.x*total_mass*1.4,fn,-v_pt.z*total_mass*1.4)
				force+=f_bed
				torque+=(wp-cog_w).cross(f_bed)
				last_bed_force[cp.x]=last_bed_force.get(cp.x,0.)+fn
				var impact_v=-v_pt.y
				var scrape_v=Vector2(v_pt.x,v_pt.z).length()
				if (impact_v>.85 or scrape_v>1.2) and crash_cooldown<=0.:
					crash_cooldown=.55
					hull.transform=Transform3D(orient.scaled(SCALE),pos)
					damage(wp,clampf(maxf(impact_v*.95,scrape_v*.65),1.6,4.8),Vector3.DOWN,true)
			# Only collide with the actual sea-facing front edge of the pier (5.85..8.5),
			# NOT an infinite phantom wall extending behind the warehouse (z=8.5..+inf)!
			if harbour_quay_enabled and wp.z>QUAY_Z-.15 and wp.z<8.5 and wp.y>SEABED_Y and wp.y<4.5 and absf(wp.x)<24.2:
				var qpen=minf(wp.z-(QUAY_Z-.15),2.0)
				var v_pt=lin_vel+ang_vel.cross(wp-cog_w)
				var qfn=clampf(total_mass*(qpen*5.5)+maxf(0.,v_pt.z)*total_mass*1.8,0.,total_mass*GRAVITY*3.5)
				var f_quay=Vector3(0.,0.,-qfn)
				force+=f_quay
				torque+=(wp-cog_w).cross(f_quay)
				if v_pt.z>1.1 and crash_cooldown<=0.:
					crash_cooldown=.45
					hull.transform=Transform3D(orient.scaled(SCALE),pos)
					damage(wp,clampf(v_pt.z*.85,1.6,4.4),Vector3.BACK,true)
		# Integrate forces with strong hydrodynamic damping so a heavy flooded hull sinks slowly & realistically.
		lin_vel+=(force/maxf(1.,total_mass))*hdt
		if not lin_vel.is_finite(): lin_vel=Vector3.ZERO
		var lv=orient.transposed()*lin_vel
		var dk=Vector3(.32,5.8,3.6)*sub_frac+Vector3(.06,.12,.10)
		lv.x*=exp(-hdt*(dk.x+absf(lv.x)*.12))
		lv.y*=exp(-hdt*(dk.y+absf(lv.y)*2.4))
		lv.z*=exp(-hdt*(dk.z+absf(lv.z)*1.1))
		lin_vel=(orient*lv).limit_length(12.)
		# Also cap vertical drop speed firmly so even a completely flooded hull settles steadily & realistically.
		if lin_vel.y<-2.4: lin_vel.y=lerpf(lin_vel.y,-2.4,minf(1.,hdt*6.0))
		pos+=lin_vel*hdt
		if not pos.is_finite(): pos=Vector3(0.,-1.,-12.6)
		# Hard seabed floor safety clamp so the ship can never plunge into the void.
		if pos.y<SEABED_Y-2.5:
			pos.y=SEABED_Y-2.5
			lin_vel.y=maxf(0.,lin_vel.y)
		var alpha_local=(orient.transposed()*torque)/inertia
		if not alpha_local.is_finite(): alpha_local=Vector3.ZERO
		ang_vel+=orient*(alpha_local*hdt)
		if not ang_vel.is_finite(): ang_vel=Vector3.ZERO
		var la=orient.transposed()*ang_vel
		var ak=Vector3(2.8,3.2,2.6)*sub_frac+Vector3(.28,.45,.28)
		la.x*=exp(-hdt*(ak.x+absf(la.x)*2.4))
		la.y*=exp(-hdt*(ak.y+absf(la.y)*1.8))
		la.z*=exp(-hdt*(ak.z+absf(la.z)*2.4))
		ang_vel=(orient*la).limit_length(1.3)
		var w_len=ang_vel.length()
		if w_len>1e-5:
			orient=(Basis(ang_vel/w_len,w_len*hdt)*orient).orthonormalized()
		# Hard solid-body resolution against all breakwaters, quays, islands, rocks and buoys.
		resolve_obstacles(s,cog_w,total_mass,inertia)
	# Keep hull transform and legacy readouts synced.
	hull.transform=Transform3D(orient.scaled(SCALE),pos)
	# Spin twin brass propellers with throttle & steer stern rudder blade!
	for pi in propeller_nodes.size():
		if throttle_cur!=0. and is_instance_valid(propeller_nodes[pi]):
			var sgn=1.0 if pi==0 else -1.0
			propeller_nodes[pi].rotate_x(throttle_cur*dt*14.0*sgn)
	if is_instance_valid(rudder_node) and (rudder_cur!=0. or rudder_node.rotation.y!=0.):
		rudder_node.rotation.y=lerpf(rudder_node.rotation.y,-rudder_cur*deg_to_rad(32.0),minf(1.0,dt*8.0))
	# Real longitudinal bending-stress check along the entire hull (no scripted break seams!).
	evaluate_hull_bending(dt,s)
	step_detached_hulls(dt)
	var eul=orient.get_euler()
	roll=eul.x
	trim=eul.z
	heave_velocity=lin_vel.y
	roll_velocity=ang_vel.x
	trim_velocity=ang_vel.z
	update_sea()
	var was_sinking=sinking
	sinking=pos.y<-2.2 or heel>.72
	if sinking and not was_sinking and not horn_played:
		horn_played=true
		var horn=AudioStreamPlayer3D.new()
		g.world.add_child(horn)
		horn.stream=preload("res://ship_horn.wav")
		horn.position=hull.to_global(Vector3(-3.,4.,0.))
		horn.unit_size=8.
		horn.volume_db=-4.
		horn.finished.connect(horn.queue_free)
		horn.play()
	settled=min_corner_y<=SEABED_Y+.35 and lin_vel.length()<.35 and ang_vel.length()<.15
	if status_time<=0.:
		status_time=.16
		if g.demo or g.level!=3 or flooded>.001 or sinking:
			last_status.clear()
			g.hud.queue_redraw()
		else:
			# Input and action prompts already invalidate their own controls.
			# A dry ship has no live water bars on the port HUD.
			var status=[int(Engine.get_frames_per_second()),g.swimming,g.flying,g.driving_ship,pump_on,g.time_mode,g.manual_time_scale,g.slot]
			if last_status!=status:
				last_status=status
				g.hud.queue_redraw()

func resolve_obstacles(s:float,cog_w:Vector3,total_mass:float,inertia:Vector3):
	var inv_orient=orient.transposed()
	# Enclose BOTH old narrow phases: forward-transformed perimeter probes
	# and inverse-projected box corners. At extreme heel the projected
	# footprint may be singular, so retain the original broad phase.
	var x_limit=42.
	var z_limit=42.
	var det=absf(orient.x.x*orient.z.z-orient.x.z*orient.z.x)
	if det>.1:
		var px=21.*absf(orient.x.x)+absf(orient.y.x)+5.*absf(orient.z.x)
		var pz=21.*absf(orient.x.z)+absf(orient.y.z)+5.*absf(orient.z.z)
		var cx=(21.*absf(orient.z.z)+5.*absf(orient.x.z))/det
		var cz=(21.*absf(orient.z.x)+5.*absf(orient.x.x))/det
		x_limit=minf(x_limit,s*maxf(px,cx)+.1)
		z_limit=minf(z_limit,s*maxf(pz,cz)+.1)
	for obs in obstacles:
		var kind=obs[0]
		var oc:Vector3=obs[1]
		if kind=="circle":
			var orad:float=obs[2]
			var top_y:float=obs[3]
			var broad=orad+42.
			if absf(pos.x-oc.x)>broad or absf(pos.z-oc.z)>broad: continue
			if pos.y-3.2>top_y+1.: continue
			# Exact closest point on the tapered 2D ship hull footprint to the circle center.
			var lc=(inv_orient*(Vector3(oc.x,pos.y,oc.z)-pos))/s
			var qx=clampf(lc.x,-21.0,21.0)
			var hb=beam(qx)
			var qz=clampf(lc.z,-hb,hb)
			var sp=pos+orient*(Vector3(qx,-.5,qz)*s)
			var diff=Vector3(sp.x-oc.x,0.,sp.z-oc.z)
			var dist=diff.length()
			var inside_hull=(absf(lc.x)<21.0 and absf(lc.z)<beam(lc.x))
			if inside_hull or dist<orad:
				var nrm:Vector3
				var pen:float
				if inside_hull:
					var dx_edge=(21.0-absf(lc.x))*s
					var dz_edge=(beam(lc.x)-absf(lc.z))*s
					if dx_edge<dz_edge:
						nrm=orient*Vector3(-1. if lc.x>=0. else 1.,0.,0.)
						pen=orad+dx_edge
					else:
						nrm=orient*Vector3(0.,0.,-1. if lc.z>=0. else 1.)
						pen=orad+dz_edge
					nrm.y=0.
					nrm=nrm.normalized() if nrm.length_squared()>.001 else Vector3.RIGHT
				else:
					nrm=diff/maxf(.001,dist) if dist>.001 else Vector3(pos.x-oc.x,0.,pos.z-oc.z).normalized()
					if nrm.length_squared()<.001: nrm=Vector3.RIGHT
					pen=orad-dist
				pos+=nrm*pen
				var r_pt=sp-cog_w
				var v_pt=lin_vel+ang_vel.cross(r_pt)
				var vn=-v_pt.dot(nrm)
				var vt=(v_pt-nrm*v_pt.dot(nrm)).length()
				if vn>0.:
					lin_vel+=nrm*(vn*0.72)
					var imp=nrm*(total_mass*vn*.38)
					var lt=inv_orient*r_pt.cross(imp)
					ang_vel+=orient*(lt/inertia)
				if crash_cooldown<=0.:
					if vn>1.2:
						crash_cooldown=.32
						hull.transform=Transform3D(orient.scaled(SCALE),pos)
						damage(sp+nrm*pen,clampf(vn*1.05,2.2,5.2),-nrm,true)
					elif vt>1.4:
						crash_cooldown=.22
						hull.transform=Transform3D(orient.scaled(SCALE),pos)
						damage(sp+nrm*pen,clampf(vt*.55,1.8,3.6),-nrm,true)
		elif kind=="box":
			var he:Vector3=obs[2]
			var top_y:float=obs[3]
			if absf(pos.x-oc.x)>he.x+x_limit or absf(pos.z-oc.z)>he.z+z_limit: continue
			if pos.y-3.2>top_y+1.: continue
			# Check ship perimeter probes against the box.
			var hit=false
			var best_pen=0.
			var best_nrm=Vector3.RIGHT
			var best_sp=pos
			for pt in hull_probe_pts:
				var sp=pos+orient*(pt*s)
				if sp.y>top_y+1.: continue
				var dx=sp.x-oc.x
				var dz=sp.z-oc.z
				var ox=he.x-absf(dx)
				var oz=he.z-absf(dz)
				if ox>0. and oz>0.:
					var nrm:Vector3
					var pen:float
					if ox<oz:
						pen=ox
						nrm=Vector3(1. if dx>=0. else -1.,0.,0.)
					else:
						pen=oz
						nrm=Vector3(0.,0.,1. if dz>=0. else -1.)
					if not hit or pen>best_pen:
						hit=true
						best_pen=pen
						best_nrm=nrm
						best_sp=sp
			# Also test all 4 corners of the box against the ship's exact hull footprint
			# so a sharp breakwater corner cannot poke into the side between probes.
			for sx in [-1.,1.]:
				for sz in [-1.,1.]:
					var corner=Vector3(oc.x+sx*he.x,pos.y,oc.z+sz*he.z)
					var lc=(inv_orient*(corner-pos))/s
					if absf(lc.x)<21.0:
						var hb=beam(lc.x)
						if absf(lc.z)<hb:
							var dx_e=(21.0-absf(lc.x))*s
							var dz_e=(hb-absf(lc.z))*s
							var nrm:Vector3
							var pen:float
							if dx_e<dz_e:
								pen=dx_e
								nrm=orient*Vector3(-1. if lc.x>=0. else 1.,0.,0.)
							else:
								pen=dz_e
								nrm=orient*Vector3(0.,0.,-1. if lc.z>=0. else 1.)
							nrm.y=0.
							if nrm.length_squared()>.001: nrm=nrm.normalized()
							else: nrm=Vector3.RIGHT
							if not hit or pen>best_pen:
								hit=true
								best_pen=pen
								best_nrm=nrm
								best_sp=Vector3(corner.x,pos.y-.9,corner.z)
			if hit:
				pos+=best_nrm*best_pen
				var r_pt=best_sp-cog_w
				var v_pt=lin_vel+ang_vel.cross(r_pt)
				var vn=-v_pt.dot(best_nrm)
				var vt=(v_pt-best_nrm*v_pt.dot(best_nrm)).length()
				if vn>0.:
					lin_vel+=best_nrm*(vn*0.72)
					var imp=best_nrm*(total_mass*vn*.38)
					var lt=inv_orient*r_pt.cross(imp)
					ang_vel+=orient*(lt/inertia)
				if crash_cooldown<=0.:
					if vn>1.2:
						crash_cooldown=.32
						hull.transform=Transform3D(orient.scaled(SCALE),pos)
						damage(best_sp+best_nrm*best_pen,clampf(vn*1.05,2.2,5.2),-best_nrm,true)
					elif vt>1.4:
						crash_cooldown=.22
						hull.transform=Transform3D(orient.scaled(SCALE),pos)
						damage(best_sp+best_nrm*best_pen,clampf(vt*.55,1.8,3.6),-best_nrm,true)

# Real longitudinal hull-girder bending: integrates actual vertical loads
# (buoyancy - dry panel weight - real water particle weight + seabed contact)
# into shear V(x) and bending moment M(x) across 28 continuous slices.
# Strength S(x) comes strictly from surviving steel panels crossing slice x.
# Zero scripted break seams: breaks strictly where |M(x)| / S(x) peaks.
func evaluate_hull_bending(dt:float,s:float):
	# An intact or lightly-damaged ship must NEVER snap in half from wave swells or minor pier scrapes!
	var pcount_gate=int(hold.state[0]) if hold else 0
	var lost_frac=1.0-float(panels.size())/maxf(1.0,float(base_panel_count))
	if (not breached and last_bed_force.is_empty()) or (pcount_gate<450 and lost_frac<0.18 and last_bed_force.is_empty()):
		bend_fatigue=maxf(0.,bend_fatigue-dt*2.5)
		return
	var span_x=x_max_hull-x_min_hull
	if span_x<10.5 or panels.size()<24:
		bend_fatigue=maxf(0.,bend_fatigue-dt*2.)
		return
	const N=28
	var dx=span_x/float(N)
	if section_dirty or section_min!=x_min_hull or section_max!=x_max_hull or section_scale!=s:
		panel_weight=[]
		panel_strength=[]
		panel_weight.resize(N)
		panel_strength.resize(N)
		for i in N:
			panel_weight[i]=0.
			panel_strength[i]=0.
		# 1. Real panel weight and real cross-section strength from surviving panels.
		for b in panels:
			if not is_instance_valid(b) or not b.has_meta("size"): continue
			var sz:Vector3=b.get_meta("size")
			var lp=b.position
			var si=clampi(int((lp.x-x_min_hull)/dx),0,N-1)
			var vol=sz.x*sz.y*sz.z*pow(s,3.)
			var kind=int(b.get_meta("kind",0))
			panel_weight[si]-=vol*650.*GRAVITY
			if kind!=6 and lp.y<=2.25:
				var contrib=sz.y*sz.z*(2.4 if lp.y<-1.2 else (1.8 if lp.y>1.65 else 1.25))
				# Spread strength over every slice the panel spans along X.
				var x0=clampi(int((lp.x-sz.x*.5-x_min_hull)/dx),0,N-1)
				var x1=clampi(int((lp.x+sz.x*.5-x_min_hull)/dx),0,N-1)
				for j in range(x0,x1+1):
					panel_strength[j]+=contrib
		section_min=x_min_hull
		section_max=x_max_hull
		section_scale=s
		section_dirty=false
	var slice_f=panel_weight.duplicate()
	var slice_s=panel_strength
	# 2. Real Archimedes buoyancy per slice.
	for cell in buoy_cells:
		var lp:Vector3=cell[0]
		if lp.x<x_min_hull or lp.x>x_max_hull: continue
		var he:Vector3=cell[1]
		var vol:float=cell[2]
		var cw=pos+orient*(lp*s)
		var wy=wave_height(cw.x,cw.z)
		var half_h=(absf(orient.x.y)*he.x+absf(orient.y.y)*he.y+absf(orient.z.y)*he.z)*s
		var sub=clampf((wy-(cw.y-half_h))/maxf(.05,2.*half_h),0.,1.)
		if sub<=0.: continue
		var si=clampi(int((lp.x-x_min_hull)/dx),0,N-1)
		slice_f[si]+=vol*sub*RHO*GRAVITY
	# 3. Real internal water particle weight from hold.state (exact per-particle x).
	var pcount=int(hold.state[0])
	if pcount>0:
		var w_each=hold.parcel*WATER_WEIGHT*GRAVITY
		var step_w=maxi(1,pcount/600)
		var scale_w=float(step_w)
		var k=0
		while k<pcount:
			var px=hold.state[hold.HEADER+k*7]
			if px>=x_min_hull and px<=x_max_hull:
				var si=clampi(int((px-x_min_hull)/dx),0,N-1)
				slice_f[si]-=w_each*scale_w
			k+=step_w
	# 4. Real seabed reaction forces.
	for fx in last_bed_force:
		var si=clampi(int((fx-x_min_hull)/dx),0,N-1)
		slice_f[si]+=last_bed_force[fx]
	# Remove mean net force so V(x) balances globally for a dynamic accelerating body.
	var total_f=0.
	for i in N: total_f+=slice_f[i]
	var avg_f=total_f/float(N)
	var shear=0.
	var moment=0.
	var max_ratio=0.
	var break_idx=-1
	# Hull girder yield threshold calibrated for the 1.5x cargo ship (3.6M kg):
	# minor pier bumps & early flooding (~100-400 particles) stay well below 1.0.
	# Only sustained heavy flooding, major structural loss, or severe grounding breaks the keel!
	var YIELD_MOMENT_PER_S=2.2e7*(1.0+storm_mix*2.8)
	for i in N:
		shear+=(slice_f[i]-avg_f)
		moment+=shear*(dx*s)
		if i<4 or i>=N-4: continue
		var strength=maxf(1.2,slice_s[i])
		var ratio=absf(moment)/(strength*YIELD_MOMENT_PER_S)
		if ratio>max_ratio:
			max_ratio=ratio
			break_idx=i
	if max_ratio>1.0 and break_idx>=0:
		# Cap per-frame gain so a single contact impulse spike can NEVER insta-snap the ship!
		bend_fatigue+=dt*clampf(max_ratio-1.0,0.0,0.65)
		if bend_fatigue>=4.5:
			bend_fatigue=0.
			var x_break=x_min_hull+(float(break_idx)+.5)*dx
			snap_hull(x_break,s)
	else:
		bend_fatigue=maxf(0.,bend_fatigue-dt*1.8)

# Sample real surging water-particle velocity near world_pos so rushing floodwater pushes the player!
func water_current_at(world_pos:Vector3)->Vector3:
	if not hold:
		return Vector3.ZERO
	if not inside(world_pos):
		# Open-sea storm drift when swimming outside the hull
		if world_pos.y<wave_height(world_pos.x,world_pos.z)+0.25 and storm_mix>0.01:
			return Vector3(storm_wind.x*0.28,0.0,storm_wind.z*0.28)
		return Vector3.ZERO
	var pcount=int(hold.state[0])
	if pcount<=0: return Vector3.ZERO
	var lp=hull.to_local(world_pos)
	var step_w=maxi(1,pcount/360)
	var sum_v=Vector3.ZERO
	var hits=0
	var k=0
	while k<pcount:
		var base=hold.HEADER+k*7
		var dx=hold.state[base]-lp.x
		var dy=hold.state[base+1]-lp.y
		var dz=hold.state[base+2]-lp.z
		if dx*dx+dy*dy+dz*dz<7.8:
			sum_v+=Vector3(hold.state[base+3],hold.state[base+4],hold.state[base+5])
			hits+=1
		k+=step_w
	if hits<2: return Vector3.ZERO
	var avg_local=(sum_v/float(hits))*SCALE.x
	var world_v=orient*avg_local
	world_v.y=clampf(world_v.y,-2.5,2.5)
	if world_v.length()>5.5: world_v=world_v.normalized()*5.5
	return world_v

func recompute_hull_inertia_bounds():
	var sum_x=0.
	var sum_w=0.
	for cell in buoy_cells:
		if not cell[4]:
			var w=float(cell[2])
			sum_x+=float(cell[0].x)*w
			sum_w+=w
	if sum_w>0.:
		dry_center=sum_x/sum_w
		dry_cog_local=Vector3(dry_center,-.82,0.)
	# Keep seabed/quay contact corners strictly within the surviving hull X bounds (never in empty air!).
	corner_pts.clear()
	for x in [x_min_hull+1.2,x_max_hull-1.2]:
		var hb=beam(x)
		for y in [BAY_BOTTOM,BAY_TOP]:
			for z in [-hb,hb]:
				corner_pts.append(Vector3(x,y,z))
	if x_min_hull<-10.5 and x_max_hull>-10.5:
		for z in [-3.4,3.4]:
			corner_pts.append(Vector3(-11.,6.2,z))

func snap_hull(x_break:float,s:float):
	var left_p=[]
	var right_p=[]
	for b in panels.keys():
		if not is_instance_valid(b): continue
		if b.position.x<=x_break: left_p.append(b)
		else: right_p.append(b)
	if left_p.size()<6 or right_p.size()<6: return
	# Detach the smaller broken-off section as its own physical floating/sinking RigidBody3D.
	var detach_left=left_p.size()<=right_p.size()
	var cut_list=left_p if detach_left else right_p
	var com_l=Vector3.ZERO
	var det_mass=0.
	for b in cut_list:
		var sz:Vector3=b.get_meta("size")
		var m=maxf(50.,sz.x*sz.y*sz.z*pow(s,3.)*650.)
		com_l+=b.position*m
		det_mass+=m
	com_l/=maxf(1.,det_mass)
	var com_w=pos+orient*(com_l*s)
	var r_off=com_w-pos
	var body=RigidBody3D.new()
	body.name="BrokenHullSection"
	body.mass=maxf(4000.,det_mass)
	body.collision_layer=4
	body.collision_mask=7
	body.linear_damp=.35
	body.angular_damp=.55
	g.world.add_child(body)
	body.global_position=com_w
	body.global_basis=orient
	body.linear_velocity=lin_vel+ang_vel.cross(r_off)+orient*Vector3(-.35 if detach_left else .35,-.45,0.)
	body.angular_velocity=ang_vel+orient*Vector3(randf_range(-.06,.06),randf_range(-.04,.04),.18 if detach_left else -.18)
	if g.sim_paused:
		g.paused_vels[body.get_instance_id()]=[body.linear_velocity,body.angular_velocity]
		body.linear_velocity=Vector3.ZERO
		body.angular_velocity=Vector3.ZERO
		body.freeze=true
	var det_lo=Vector3(INF,INF,INF)
	var det_hi=Vector3(-INF,-INF,-INF)
	var raw_pts=[]
	var hull_bottom_pts=[]
	for b in cut_list:
		var sz:Vector3=b.get_meta("size")
		var rel_p=(b.position-com_l)*s
		var col=CollisionShape3D.new()
		var bx=BoxShape3D.new()
		bx.size=(sz*s*.96).max(Vector3.ONE*.05)
		col.shape=bx
		col.transform=Transform3D(b.basis,rel_p)
		body.add_child(col)
		move_panel_art(b,body,rel_p,s)
		var bmin=rel_p-bx.size*.5
		var bmax=rel_p+bx.size*.5
		det_lo=det_lo.min(bmin)
		det_hi=det_hi.max(bmax)
		if b.position.y<2.15 and int(b.get_meta("kind",0))!=6:
			raw_pts.append([rel_p,maxf(.25,bx.size.y*.5)])
		if b.position.y<-.4:
			hull_bottom_pts.append(rel_p-Vector3(0.,bx.size.y*.45,0.))
		remove_panel(b)
	var det_size=(det_hi-det_lo).max(Vector3.ONE*2.)
	var buoy_pts=[]
	if not raw_pts.is_empty():
		var step_p=maxi(1,raw_pts.size()/16)
		var pi=0
		while pi<raw_pts.size():
			buoy_pts.append(raw_pts[pi])
			pi+=step_p
	var seabed_pts=[]
	if not hull_bottom_pts.is_empty():
		var step_b=maxi(1,hull_bottom_pts.size()/12)
		var bi=0
		while bi<hull_bottom_pts.size():
			seabed_pts.append(hull_bottom_pts[bi])
			bi+=step_b
	else:
		seabed_pts.append(Vector3(0.,det_lo.y*.35,0.))
	detached_hulls.append([body,det_size,det_mass*.92,buoy_pts,seabed_pts,.72])
	# Update surviving hull bounds, remove trapped water inside the severed half,
	# and recompute center-of-gravity & seabed corners so the surviving hull stays physically balanced!
	var det_aabb=AABB(Vector3(x_min_hull-2. if detach_left else x_break,-3.,-7.),
		Vector3((x_break-x_min_hull+2.) if detach_left else (x_max_hull-x_break+2.),8.,14.))
	hold.remove_particles_in_aabb(det_aabb)
	var new_buoy=[]
	var lost_buoy_mass=0.
	for cell in buoy_cells:
		var cx=cell[0].x
		if (detach_left and cx>x_break) or (not detach_left and cx<=x_break):
			new_buoy.append(cell)
		elif not cell[4]:
			lost_buoy_mass+=float(cell[2])*RHO*(-BAY_BOTTOM)/(BAY_TOP-BAY_BOTTOM)
	buoy_cells=new_buoy
	dry_mass=maxf(dry_mass*0.35,dry_mass-lost_buoy_mass*0.92)
	if detach_left: x_min_hull=x_break
	else: x_max_hull=x_break
	recompute_hull_inertia_bounds()
	# Open real flood breaches right along the fractured bulkhead plane!
	var breach_n=Vector3.RIGHT if detach_left else Vector3.LEFT
	for bz in [-1.8,0.,1.8]:
		for by in [-.7,.6]:
			breach(Vector3(x_break,by,bz),Vector3(.2,1.2,1.6))
			holes[clampi(floori((x_break+22.)*(7./44.)),0,BAYS-1)][-1][2]=breach_n
	hold.dirty=true
	var crack_w=pos+orient*(Vector3(x_break,0.,0.)*s)
	g.sound(3,crack_w)
	g.flash(crack_w,8)
	for i in 12:
		g.puff(crack_w+orient*Vector3(0.,randf_range(-1.5,2.0),randf_range(-3.,3.))*s,"c2afa0",.65,Vector3(randf_range(-3.,3.),randf_range(1.,4.),randf_range(-3.,3.)),1.2)
	splash(crack_w,1.8)

func step_detached_hulls(dt:float):
	for i in range(detached_hulls.size()-1,-1,-1):
		var entry=detached_hulls[i]
		var body:RigidBody3D=entry[0]
		if not is_instance_valid(body):
			detached_hulls.remove_at(i)
			continue
		var sz:Vector3=entry[1]
		var b_pts:Array=entry[3] if entry.size()>3 else []
		var sb_pts:Array=entry[4] if entry.size()>4 else []
		var max_factor:float=entry[5] if entry.size()>5 else .72
		var xf=body.global_transform
		# Real per-panel buoyancy force & torque: ZERO lift above water, NEVER inflated by crane AABB!
		if not b_pts.is_empty():
			var per_pt_max=(body.mass*GRAVITY*max_factor)/float(b_pts.size())
			var sub_sum=0.
			for pt in b_pts:
				var cw:Vector3=xf*pt[0]
				var hh:float=pt[1]
				var wy=wave_height(cw.x,cw.z)
				var sub=clampf((wy-(cw.y-hh))/maxf(.2,2.*hh),0.,1.)
				if sub>0.:
					sub_sum+=sub
					body.apply_force(Vector3.UP*(per_pt_max*sub),cw-body.global_position)
			var avg_sub=sub_sum/float(b_pts.size())
			if avg_sub>0.:
				body.linear_velocity*=exp(-dt*1.15*avg_sub)
				body.angular_velocity*=exp(-dt*1.55*avg_sub)
		else:
			var wy=wave_height(body.global_position.x,body.global_position.z)
			if body.global_position.y<wy:
				var sub=clampf((wy-body.global_position.y)/maxf(.8,minf(sz.y,4.)),0.,1.)
				body.apply_central_force(Vector3.UP*(body.mass*GRAVITY*max_factor*sub))
				body.linear_velocity*=exp(-dt*1.1*sub)
				body.angular_velocity*=exp(-dt*1.4*sub)
		# Real world-space seabed contact from actual hull bottom points (ignores cranes/masts!).
		var deepest_pen=0.
		for sp in sb_pts:
			var pw:Vector3=xf*sp
			var pen=SEABED_Y-pw.y
			if pen>deepest_pen: deepest_pen=pen
		if deepest_pen>0.:
			body.global_position.y+=minf(deepest_pen,.6)
			if body.linear_velocity.y<0.: body.linear_velocity.y*=-.15
			body.linear_velocity.x*=exp(-dt*2.4)
			body.linear_velocity.z*=exp(-dt*2.4)
			body.angular_velocity*=exp(-dt*2.8)

func near_helm(world_pos:Vector3)->bool:
	if settled: return false
	var helm_w=hull.to_global(Vector3(-1.1,2.6,0.))
	return world_pos.distance_to(helm_w)<3.2

func inside(pos_w:Vector3)->bool:
	var p=hull.to_local(pos_w)
	return p.x>x_min_hull and p.x<x_max_hull and absf(p.z)<beam(p.x) and p.y>BAY_BOTTOM and p.y<BAY_TOP

func is_wet(world_point:Vector3)->bool:
	return world_point.y+(.76 if inside(world_point) else .12)<surface_at(world_point)

func surface_at(world_point:Vector3)->float:
	if inside(world_point): return hold.nearby_surface(self,world_point)
	return wave_height(world_point.x,world_point.z)

func boarding(pos):
	# Only a swimmer near the surface can reach a boarding ledge.
	if pos.y>.62 or pos.y < -2.4 or inside(pos): return null
	# Yellow quay ladders and the edges of the pier are reachable from the sea.
	if harbour_quay_enabled:
		if pos.z>=3.9 and pos.z<6.2 and abs(pos.x)<24.:
			var x=clampf(pos.x,-23.,23.)
			for ladder in [-16,0,16]:
				if abs(x-ladder)<1.6: x=ladder
			return Vector3(x,2.1,7.44)
		if abs(pos.x)>23.47 and abs(pos.x)<25.6 and pos.z>=6. and pos.z<37.8:
			return Vector3(sign(pos.x)*22.88,2.1,maxf(7.,pos.z))
	var local=hull.to_local(pos)
	if sinking or abs(local.x)>21. or abs(local.z)>beam(local.x)+1.55: return null
	var top=hull.to_global(Vector3(local.x,2.,sign(local.z)*(beam(local.x)-.69)))
	var deck_hit=g.ray(top+Vector3.UP*.52,top-Vector3.UP*.5)
	if deck_hit and deck_hit.collider==hull and not g.ray(top+Vector3.UP*.24,top+Vector3.UP*1.9):
		return top+Vector3.UP*.33
	return null
