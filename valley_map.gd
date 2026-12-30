extends "res://ridge.gd"

const FINISH=2850.
const LIMIT=22.
const RADIUS=1.84
const SECTION=60
var scene
var obstacles={}
var roadsides={}
var trucks=[]
var count_in=3.
var view_heading=0.
var shake=0.
var rank=1
var timer=0.
var results=[]
var dust=0.
var crash_time=0.
var loop_sound
var leaves=ShaderMaterial.new()

# Same terrain functions as the Blender generator. s measures travel along -Z.
func center(s):
	return 27*sin(s*.015)-14*sin(s*.029)+3.6*(1.-cos(s*.049))
func elevation(s,d):
	return 4*sin(s*.022)+2.3*sin(s*.041)+.18*sin(s*.32)+.078*sin(s*.63+d*.58)+.09*sin(d*1.17+s*.19)+clampf((absf(d)-18)/16,0,1)*(3+2.6*cos(s*.129+d*.29))
func ground(x,s):
	return elevation(s,x-center(s))
func bypass(s):
	var k=fposmod(s-220.,475.)
	return 16.*pow(sin(PI*k/144.),2.)*(1 if int(floor((s-220.)/475.))%2 else -1) if k<144 else 0.

func build():
	scene=spawn("valley")
	g.camera.far=178.
	g.cam_dist=12.
	g.cam_pitch=.255
	g.sun.rotation_degrees=Vector3(-37,-28,0)
	var env=g.get_world_3d().environment
	env.fog_light_color=Color("abbec4")
	env.fog_density=.0095
	for n in scene.get_children():
		n.visibility_range_end=215.
		if n.name.begins_with("Road"):
			n.create_trimesh_collision()
	load_verge()
	for i in 3:
		var obj=machine("truck%d"%i)
		var x=[0.,-4.81,4.81][i]
		obj.position=Vector3(x,ground(x,0.),0.)
		var wheels=[]
		for part in obj.get_children():
			if part.name.begins_with("Tire"):wheels.append([part,part.position])
		trucks.append({"obj":obj,"id":i,"v":Vector2.ZERO,"heading":0.,"missing":0,"steer":0.,"vy":0.,"spin":0.,"wheels":wheels,"hp":100,"lock":0.,"finish":-1.,"roll":0.,"tilt":0.})
	g.player.collision_layer=0
	g.player.collision_mask=0
	g.player_model.hide()
	title="Гонка по бездорожью"
	hint="Три машины  •  один финиш"
	view(0.)
	motor_audio()

# Blender linked instances are batched by section, so only nearby plants draw.
func load_verge():
	var prototypes=spawn("verge")
	leaves.shader=preload("res://ridge_wind.gdshader")
	var batches={}
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/ridge/verge.json"))
	for row in data:
		var id=row[0]
		var at=Vector3(row[1],row[2],row[3])
		var section=int(floor(-at.z/SECTION))
		var key=str(section)+id
		if not batches.has(key):batches[key]=[id,[]]
		if row[6]>0.:
			if not obstacles.has(section):obstacles[section]=[]
			obstacles[section].append([Vector2(at.x,-at.z),row[6]*row[5],id,key,batches[key][1].size()])
		batches[key][1].append(Transform3D(Basis(Vector3.UP,row[4]).scaled(Vector3.ONE*row[5]),at))
	for key in batches:
		var entry=batches[key]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=prototypes.get_node(entry[0]).mesh
		mm.instance_count=entry[1].size()
		for i in mm.instance_count:mm.set_instance_transform(i,entry[1][i])
		var inst=MultiMeshInstance3D.new()
		scene.add_child(inst)
		inst.multimesh=mm
		roadsides[key]=mm
		if entry[0] in ["Grass","Bush","Tree0","Tree1"]:inst.material_override=leaves
		if entry[0] in ["Twigs","Grass","Bush"]:
			inst.visibility_range_end=69.
			inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:inst.visibility_range_end=165.
	prototypes.free()

func motor_audio():
	var stream=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate=16000
	var pcm=PackedByteArray()
	for i in 8000:
		var t=TAU*i/16000.
		pcm.append(int(35*sin(t*58)+19*sin(t*116)+13*sin(t*174)+randf_range(-6.,6.))&255)
	stream.data=pcm
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=8000
	loop_sound=AudioStreamPlayer.new()
	g.world.add_child(loop_sound)
	loop_sound.stream=stream
	loop_sound.volume_db=-17.
	loop_sound.play()

func driving_active():return true

func step(dt):
	tick(dt)
	leaves.set_shader_parameter("breeze",elapsed)
	if count_in>0:
		var prev=ceili(count_in)
		count_in-=dt
		if prev!=ceili(count_in):g.sound(0,g.camera.global_position)
	else:timer+=dt
	shake=maxf(0.,shake-dt*1.4)
	dust-=dt

func drive(dt,x,z):
	if crash_time>0.:
		crash_time-=dt
		view(dt)
		if crash_time<=0.:
			finish(false,"Машина разбита","До финиша оставалось %d м"%int(FINISH+trucks[0].obj.position.z))
		return
	if count_in<=0:
		for car in trucks:
			if car.finish>=0:continue
			if car.id==0:
				simulate(car,dt,x,z,g.hud.roles.values().has("jump") or (g.pc_mode and Input.is_key_pressed(KEY_SPACE)))
			else:
				var controls=rival(car)
				simulate(car,dt,controls.x,controls.y,false)
			if car.hp<=0 and car.id==0:
				impact(car.obj,car.obj.position,Vector3.UP,1.,true)
				crash_time=1.1
				loop_sound.stop()
				g.sound(2,car.obj.position)
				title="Машина разбита"
				hint="Повреждения критические"
				return
		for i in 3:
			for j in range(i+1,3):bump(trucks[i],trucks[j])
	if dust<=0:dust=.11
	var player=trucks[0]
	var s=-player.obj.position.z
	rank=1
	for c in trucks:
		if c.id>0 and (c.finish>=0 or -c.obj.position.z>s):rank+=1
	progress=clampf(s/FINISH,0.,1.)
	title="Место  %d / 3       •       %s       •       %d м"%[rank,format_time(timer),maxi(0,ceili(FINISH-s))]
	hint="Держите газ и рулите левым джойстиком" if s<35 and not g.pc_mode else "Финишируйте первым"
	if absf(bypass(s+28))>4.:hint="Впереди развилка  •  выбирайте путь"
	elif in_barn(s+16):hint="Амбар впереди"
	stats="%d км/ч     •     Прочность  %d%%"%[roundi(player.v.length()*3.6),player.hp]
	loop_sound.pitch_scale=.69+player.v.length()*.083
	view(dt)
	if player.finish>=0:
		results.sort_custom(func(a,b):return a.finish<b.finish)
		rank=results.find(player)+1
		finish(rank==1,"Победа!" if rank==1 else "Финиш  •  %d место"%rank,"Ваше время  %s     •     Лучшее  %s"%[format_time(player.finish),format_time(results[0].finish)])

func format_time(t):
	return "%02d:%02d.%02d"%[int(t/60.),int(t)%60,int(t*100)%100]

func in_barn(s):
	return s>110 and s<2680 and absf(fposmod(s-140.+157.5,315.)-157.5)<11.

func rival(car):
	var p=car.obj.position
	var s=-p.z
	var look=clampf(car.v.length()*.54,7.,12.)
	var u=s+look
	var lane=[0.,-2.37,2.37][car.id]
	var offset=bypass(u)
	if offset*lane>0 and absf(offset)>2.35:
		lane=offset
	else:
		var sec=int(floor(u/SECTION))
		var correction=0.
		for k in range(sec-1,sec+2):
			for row in obstacles.get(k,[]):
				if row[1]<0:continue
				var gap=absf(row[0].y-u)
				if gap>18.:continue
				var d=row[0].x-center(row[0].y)
				var clearance=RADIUS+row[1]+1.29
				if absf(d-lane)>clearance:continue
				var solution=d-signf(d)*clearance
				var shift=(solution-lane)*smoothstep(18.,4.,gap)
				if absf(shift)>absf(correction):correction=shift
		lane+=correction
	# Leave a gap for a slower truck ahead, including a player braking.
	if car.id>0:
		for other in trucks:
			if car.id==other.id or other.finish>=0:continue
			var ahead=-other.obj.position.z-s
			if ahead< -2. or ahead>15. or other.v.length()+1.>car.v.length():continue
			var line=other.obj.position.x-center(-other.obj.position.z)
			if absf(lane-line)<4.8:
				var pass_side=signf(lane-line)
				lane=clampf(line+pass_side*5.25,-4.58,4.58)
	var desired=atan2(center(u)+lane-p.x,look)
	var course=atan2(car.v.x,maxf(1.,car.v.y))
	var steer=clampf((desired-car.heading)*2.65+(course-car.heading)*1.12,-1.,1.)
	var pace=(18.05+1.25*sin(s*.027+car.id*4.2))-2.3*absf(steer)
	return Vector2(steer,clampf((pace-car.v.length())*.42+.31,-.17,1.))

func simulate(car,dt,x,gas,brake):
	var obj=car.obj
	var s=-obj.position.z
	var old_s=s
	var offset=obj.position.x-center(s)
	var loose=absf(offset)>7. and absf(offset-bypass(s))>4.5
	car.lock=maxf(0,car.lock-dt)
	if car.id==0 and absf(x)<.04 and gas>0:
		# Self-centering steering follows the direction of the dirt track.
		var tangent=atan2(center(s+8)-center(s),8.)
		x=clampf((tangent-car.heading)*1.85,-.56,.56)
	car.steer=move_toward(car.steer,x,dt*5.7)
	var f=Vector2(sin(car.heading),cos(car.heading))
	var speed=car.v.dot(f)
	var grip=(4.2 if loose else 8.4)*(1.-.24*car.missing)
	car.heading=clampf(car.heading+car.steer*dt*1.52*clampf(speed*.29,-1.,1.),-1.33,1.33)
	f=Vector2(sin(car.heading),cos(car.heading))
	var force=0. if brake else 8.7*gas*(.78+.22*car.hp/100.)
	if speed*gas<0:force*=1.83
	if gas<0 and speed< -6.:force=0.
	var slope=(ground(obj.position.x,s+1.)-ground(obj.position.x,s-1.))*.5
	var ahead=car.v.dot(f)
	var skid=car.v-f*ahead
	var v=f*(ahead+(force-4.7*slope)*dt)+skid*exp(-grip*dt)
	v=v.move_toward(Vector2.ZERO,dt*(24. if brake else (4.65 if loose else 1.15)+.005*v.length_squared()))
	car.v=v.limit_length(LIMIT-3.5*car.missing)
	var pos=Vector2(obj.position.x,s)+car.v*dt
	pos.y=maxf(pos.y,-6.)
	var sec=int(floor(pos.y/SECTION))
	for k in range(sec-1,sec+2):
		for row in obstacles.get(k,[]):
			if row[1]<0 or absf(pos.y-row[0].y)>4.8:continue
			var sep=pos-row[0]
			var r=RADIUS+row[1]
			if sep.length_squared()>=r*r:continue
			var n=sep.normalized() if not sep.is_zero_approx() else Vector2.RIGHT
			var impact=-car.v.dot(n)
			if impact>0:
				if row[2] in ["Box","Fence","Root"] and impact>5.5:
					scatter_wood(row,car.v)
					car.v*=.84
					hit(car,impact*.39,n)
					continue
				hit(car,impact,n)
				car.v+=n*impact*1.26
				car.heading=clampf(car.heading+n.x*.16,-1.3,1.3)
			pos=row[0]+n*(r+.01)
	var d=pos.x-center(pos.y)
	if in_barn(pos.y) and absf(absf(d)-6.65)<RADIUS:
		var n=Vector2(signf(d)*(-1 if absf(offset)<6.65 else 1),0)
		var strike=maxf(-car.v.dot(n),absf(car.v.y)*.43)
		hit(car,strike,n)
		pos.x=center(pos.y)+signf(d)*6.65+n.x*(RADIUS+.05)
		car.v.x=n.x*2.7
	if absf(d)>23.:
		pos.x=center(pos.y)+signf(d)*23.
		car.v.x=-signf(d)*3.
		car.heading=-signf(d)*.48
	pos.y=minf(pos.y,old_s+LIMIT*dt)
	obj.position.x=pos.x
	obj.position.z=-pos.y
	suspension(car,dt,f)
	if pos.y>=FINISH:
		car.finish=timer-dt*clampf((pos.y-FINISH)/maxf(pos.y-old_s,.001),0.,1.)
		results.append(car)
		car.v=Vector2.ZERO

func suspension(car,dt,f):
	var obj=car.obj
	var h=0.
	var pitch=0.
	var roll=0.
	var heights=[]
	var right=Vector2(f.y,-f.x)
	var pos=Vector2(obj.position.x,-obj.position.z)
	for wheel in car.wheels:
		var local=wheel[1]
		var contact=pos+right*local.x-f*local.z
		var y=ground(contact.x,contact.y)-(.69 if wheel[0]==null else 0.)
		heights.append(y)
		h+=y*.25
		pitch-=signf(local.z)*y/6.6
		roll+=signf(local.x)*y/5.8
	var travel=h-obj.position.y
	var spring=clampf(travel*133.-car.vy*13.,-18.,75.)
	car.vy+=spring*dt
	obj.position.y+=car.vy*dt
	if travel>.45:obj.position.y=h-.45
	car.tilt=lerpf(car.tilt,pitch,dt*8.)
	car.roll=lerpf(car.roll,roll+car.steer*car.v.length()*.0075,dt*7.)
	obj.rotation=Vector3(car.tilt,-car.heading,car.roll)
	car.spin-=car.v.dot(f)*dt/.8
	for i in 4:
		var wheel=car.wheels[i][0]
		if wheel==null:continue
		var local=car.wheels[i][1]
		var contact=obj.to_global(local)
		wheel.position.y=local.y+clampf(heights[i]+.808-contact.y,-.32,.32)
		wheel.rotation=Vector3(car.spin,-car.steer*.43 if local.z<0 else 0.,0.)
		if local.z>0 and dust<=0 and car.v.length()>6. and g.camera.global_position.distance_to(contact)<68.:
			g.puff(contact-Vector3.UP*.43,"b39971",.51,Vector3(0,.84,1.9),.47)
	

func hit(car,impact,n):
	if impact<2.6 or car.lock>0:return
	car.lock=.53
	car.hp-=int(2.5+impact*.65)
	if car.id!=0:car.hp=maxi(car.hp,1)
	var normal=Vector3(n.x,0,-n.y)
	var obj=car.obj
	obj.velocity=Vector3(car.v.x,car.vy,-car.v.y)
	var local=obj.basis.inverse()*normal
	var extent=minf(1.37/maxf(.01,absf(local.x)),2.58/maxf(.01,absf(local.z)))
	var p=obj.position-normal*extent+Vector3.UP*1.63
	var radius=clampf(.27+impact*.043,.36,1.14)
	self.impact(obj,p,normal,radius)
	if impact>12. and car.hp<56 and car.missing<2:
		var nearest=null
		var distance=2.18
		for wheel in car.wheels:
			if wheel[0]==null:continue
			var d=wheel[0].global_position.distance_to(p)
			if d<distance:
				distance=d
				nearest=wheel
		if nearest:
			var tire=nearest[0]
			g.fracture.remove_shape(tire)
			var body=fragment(tire,obj.velocity*.71+Vector3.UP*3.1-normal*2.)
			var cylinder=CylinderShape3D.new()
			cylinder.height=.96
			cylinder.radius=.81
			body.get_child(-1).shape=cylinder
			body.get_child(-1).rotation.z=PI*.5
			body.angular_velocity=obj.basis.x*(-car.v.length()/.81)
			nearest[0]=null
			car.missing+=1
	car.vy+=minf(impact*.16,3.)
	car.roll-=local.x*impact*.014
	car.tilt-=local.z*impact*.014
	for j in 9:
		g.puff(p,"ffb65c" if j<4 else "9d886a",.09 if j<4 else .61,normal+g.fracture.spin(1.7)+Vector3.UP,.46,j<4)
	if car.id==0:
		shake=.35
		g.sound(3,p)
		g.puff(p,"cdb995",1.3,Vector3.UP*2.,.84)

func bump(a,b):
	if a.finish>=0 or b.finish>=0:return
	var delta=a.obj.position-b.obj.position
	var d=Vector2(delta.x,-delta.z)
	if d.length()>=4.07:return
	var n=d.normalized()
	var impact=-(a.v-b.v).dot(n)
	if impact>0:
		a.v=(a.v+n*impact*.61).limit_length(LIMIT)
		b.v=(b.v-n*impact*.61).limit_length(LIMIT)
		hit(a,impact*.63,n)
		hit(b,impact*.63,-n)
	var correction=signf(n.x)*(4.07-d.length())*.55
	a.obj.position.x+=correction
	b.obj.position.x-=correction

func view(dt):
	var car=trucks[0]
	g.player.position=car.obj.position
	view_heading=lerp_angle(view_heading,car.heading,clampf(dt*5.,0.,1.))
	var focus=car.obj.position+Vector3.UP*1.65
	var orbit=Basis(Vector3.UP,g.cam_yaw-view_heading)*Basis(Vector3.RIGHT,-clampf(g.cam_pitch,.08,.54))
	var from=focus+orbit.z*clampf(g.cam_dist,10.,22.)
	from.y=maxf(from.y,ground(from.x,-from.z)+1.2)
	if in_barn(-from.z):from.y=minf(from.y,ground(from.x,-from.z)+4.4)
	g.camera.global_position=from+Vector3.UP*shake*sin(timer*91.)
	g.camera.look_at(focus+Vector3.UP*.2)
	g.camera.fov=65.+car.v.length()*.39

func draw_extra_hud(h,info):
	super.draw_extra_hud(h,info)
	var player=trucks[0]
	var origin=info+Vector2(4,123)
	h.panel(origin,Vector2(140,126),h.INK,11)
	var previous=null
	var previous_alt=null
	for j in range(0,81,2):
		var s=-player.obj.position.z+j
		var p=origin+Vector2(70+(center(s)-player.obj.position.x)*1.17,108-j*1.14)
		var side=p+Vector2(bypass(s)*1.17,0)
		if previous!=null:
			h.draw_line(previous_alt,side,Color("858e7a"),5,true)
			h.draw_line(previous,p,Color("d4b68a"),8,true)
		previous=p
		previous_alt=side
	for c in trucks:
		var ahead=player.obj.position.z-c.obj.position.z
		if ahead>=-8 and ahead<82:
			var dot=origin+Vector2(70+(c.obj.position.x-player.obj.position.x)*1.17,108-ahead*1.14)
			h.draw_circle(dot,4.6,[Color("ff7425"),Color("28bfc4"),Color("dbea3e")][c.id])
	if count_in>0 or timer<.7:
		var p=h.size*.5
		h.draw_circle(p,62,h.INK)
		h.caption(p,str(ceili(count_in)) if count_in>0 else "Газ!",55,h.SUN)


# Remove just the struck instance. Chip the boards with the same cutter used
# for wood in the sandbox. The other cars can drive through the opening.
func scatter_wood(row,velocity):
	var mm=roadsides[row[3]]
	var tr=mm.get_instance_transform(row[4])
	mm.set_instance_transform(row[4],Transform3D(Basis.IDENTITY,Vector3(0,-500,0)))
	row[1]=-1.
	var rot=tr.basis.orthonormalized()
	var dir=Vector3(velocity.x,0,-velocity.y).normalized()
	var boards=[]
	match row[2]:
		"Fence":
			for j in [-1,1]:
				boards.append([Vector3(0,.83,j),Vector3(.17,1.66,.22)])
				boards.append([Vector3(0,1.+j*.35,0),Vector3(.14,.22,2.65)])
		"Box":
			for j in [-1,1]:
				boards.append([Vector3(0,.8,.71*j),Vector3(1.55,1.55,.14)])
				boards.append([Vector3(.71*j,.8,0),Vector3(.14,1.55,1.25)])
		_:
			boards.append([Vector3(0,.5,0),Vector3(.87,1.,.86)])
	for board in boards:
		var b=g.block(tr*board[0],board[1],"96623d",1)
		b.basis=rot
		g.fracture.cut(b,b.position,.91,dir)
	g.sound(0,tr.origin)
