extends "res://ridge.gd"

const SHELF=Vector3(-8,-1.,-.7)
const SEAT=Vector3(8,-1.,-.51)
var field
var allies=[]
var targets=[]
var planes=[]
var phase=0
var hp=100
var next_fire=0.
var next_fx=.1
var next_smoke=.2
var warning=null
var flash_time=0.
var plane
var falling=false
var burning=false
var fall_speed=0.
var strikes=[0,0,0]
var smoke=[]
var wreck_time=0.
var pickup
var mounted
var prop
var comets=[]
var drift=Vector3.ZERO
var roll_dir=1.

func build():
	field=scenery("field")
	pickup=field.get_node("Pickup")
	mounted=field.get_node("Mount")
	g.sun.rotation_degrees=Vector3(-29,46,0)
	g.sun.light_color=Color("ffdfb6")
	# Low wooden barricades on the flanks, built from individually breakable planks.
	for flank in [-1,1]:
		for j in 6:
			var x=flank*(21.+j*2.15)
			g.block(Vector3(x,.46,-12),Vector3(.21,1.92,.21),"624831",1)
			if j<5:
				for h in [.56,1.05]:
					g.block(Vector3(x+flank*1.075,h,-12.),Vector3(2.15,.28,.16),"987148",1)
	var env=g.get_world_3d().environment
	env.fog_density=.0095
	env.fog_light_color=Color("b8a98a")
	env.fog_sky_affect=.52
	for i in 5:
		var obj=machine("bison")
		obj.position=Vector3((i-2)*15.,0,-58.-i%2*13.)
		obj.rotation.y=PI
		targets.append({"node":obj,"hits":0,"i":i,"mobile":true})
	for side in [-1,1]:
		var obj=machine("cedar")
		obj.position=Vector3(side*13.,0,-18.)
		allies.append(obj)
	for i in 3:
		var obj=machine("swift") if i==0 else spawn("swift")
		planes.append(obj)
	plane=planes[0]
	prop=plane.get_node("Rotor")
	for i in range(7):
		smoke.append(Vector3(randf_range(-50,50),.45,randf_range(-72,-29)))
	title="Возьмите ручной гранатомёт"
	hint="Пройдите налево вдоль окопа"
	goal=SHELF
	stats="Здоровье   100 / 100"
	move_planes(0.)

func action():
	if phase==0 and g.player.position.distance_to(SHELF)<2.35:return "Взять"
	if phase==2 and g.player.position.distance_to(SEAT)<2.4:return "Сесть за пулемёт"
	return ""

func interact():
	if action()=="Взять":
		phase=1
		pickup.hide()
		var item=spawn("handheld",g.hand)
		item.position=Vector3(.22,.015,-.56)
		fire_name="Огонь"
		var ally=allies.pop_front()
		streak(targets[0].node.position+Vector3.UP*2.,ally.position+Vector3.UP)
		wreck(ally)
		next_fire=elapsed+2.25
		title="Уничтожьте танки противника"
		hint="Попадания отрывают детали  •  Уходите от меток"
		goal=null
	elif action()=="Сесть за пулемёт":
		phase=3
		goal=null
		fire_name="Огонь"
		title="Сбейте самолёт"
		hint="Удерживайте огонь и следите за самолётом"
		g.player.position=SEAT
		var toward=g.camera.global_position.direction_to(plane.position)
		g.player.rotation.y=atan2(-toward.x,-toward.z)
		g.pitch=asin(toward.y)
		g.camera.rotation.x=g.pitch
		next_fire=elapsed+3.
		g.hand.hide()

func move_special(_dt,_x,_z):
	if phase==1:g.camera.position.y=1.96
	if phase>=3:
		g.player.position=SEAT
		g.player.velocity=Vector3.ZERO
		g.camera.position.y=2.06
		mounted.rotation.y=g.player.rotation.y
		mounted.rotation.x=g.pitch-.12
		return true
	return false

func streak(a,b):
	var obj=spawn("streak")
	obj.position=a.lerp(b,.5)
	if a.distance_to(b)>.05:obj.look_at(b)
	obj.scale.z=maxf(.1,a.distance_to(b))
	obj.create_tween().tween_interval(.078).finished.connect(obj.queue_free)

func wreck(obj):
	var p=obj.position+Vector3.UP*1.35
	burst(p,2.)
	smoke.append(p)
	impact(obj,p,Vector3.UP,1.,true)

# Segment intersections in each surviving panel's own coordinate system.
func contact(obj,a,b,pad):
	var best=null
	var distance=INF
	for part in obj.get_children():
		if not part is MeshInstance3D or part.is_queued_for_deletion():continue
		var point=part.get_aabb().grow(pad).intersects_segment(part.to_local(a),part.to_local(b))
		if point==null:continue
		var pos=part.to_global(point)
		var d=pos.distance_squared_to(a)
		if d<distance:
			distance=d
			best=[part,pos]
	return best

func strike_plane(part,p):
	var zone=String(part.get_meta("vehicle_zone",""))
	var which=-1
	if zone.begins_with("Motor") or zone.begins_with("Core") or zone=="Rotor":which=0
	if zone.begins_with("Left"):which=1
	if zone.begins_with("Right"):which=2
	plane.velocity=drift
	impact(plane,p,-g.camera.global_basis.z,.34)
	if which<0:return
	strikes[which]+=1
	if strikes[which]>=(4 if which==0 else 5):
		falling=true
		burning=which==0
		roll_dir=-1. if which==1 else 1.
		fire_name=""
		wreck_time=0.
		warning=null
		var prefix=["Motor","Left","Right"][which]
		for o in plane.get_children():
			if not o is MeshInstance3D or o.is_queued_for_deletion():continue
			if String(o.get_meta("vehicle_zone","")).begins_with(prefix):
				g.fracture.remove_shape(o)
				fragment(o,drift*.7+g.fracture.spin(4.))
		if burning:burst(plane.position,1.35)
		hint="Двигатель горит" if burning else "Крыло разрушено"

func contact_vehicle(target,hit):
	var obj=target.node
	var point=hit[1]
	var zone=String(hit[0].get_meta("vehicle_zone",""))
	target.hits+=1
	burst(point,1.45)
	if zone.begins_with("Track") or zone.begins_with("Roll"):target.mobile=false
	impact(obj,point,point.direction_to(obj.position+Vector3.UP*1.5),1.04)
	if target.hits>=2:
		wreck(obj)
		targets.erase(target)
	if targets.is_empty():
		phase=2
		title="Сядьте за пулемёт"
		hint="Перейдите на правый край окопа"
		goal=SEAT
		g.hand.hide()
		fire_name=""
		warning=null

func advance_comets(dt):
	for shot in comets.duplicate():
		var a=shot.obj.position
		var b=a+shot.dir*dt*42.
		var selected_hit=null
		var victim=null
		var terrain=PhysicsRayQueryParameters3D.create(a,b,1)
		var block=g.get_world_3d().direct_space_state.intersect_ray(terrain)
		if block:b=block.position
		for target in targets:
			if a.distance_to(target.node.position)>9.+dt*42.:continue
			var hit=contact(target.node,a,b,.16)
			if hit and (not selected_hit or hit[1].distance_squared_to(a)<selected_hit[1].distance_squared_to(a)):
				selected_hit=hit
				victim=target
		shot.obj.position=b
		shot.life-=dt
		shot.trail-=dt
		if shot.trail<=0:
			shot.trail=.035
			g.puff(a,"c4c2b9",.31,Vector3.UP*.43,.61)
			g.puff(a,"ff9630",.25,Vector3.UP*.06,.135,true)
		if victim or block or shot.life<=0:
			shot.obj.queue_free()
			comets.erase(shot)
			if victim:contact_vehicle(victim,selected_hit)
			elif block:g.boom(b,2.8)

func on_fire():
	if phase not in [1,3] or falling:return true
	g.cooldown=.82 if phase==1 else .117
	g.sound(4 if phase==1 else 1,g.camera.global_position)
	var a=g.camera.global_position
	var d=-g.camera.global_basis.z
	var p=a+d*142.
	if phase==1:
		var obj=spawn("comet")
		obj.position=a+d*1.12+g.camera.global_basis*Vector3(.1,-.07,0)
		obj.look_at(p)
		comets.append({"obj":obj,"dir":d,"life":3.35,"trail":0.})
		g.flash(obj.position,2.4)
	else:
		var hit=contact(plane,a,p,.16)
		if hit:
			p=hit[1]
			g.puff(p,"ffab40",.67,Vector3.UP,.27,true)
			strike_plane(hit[0],p)
		streak(a+g.camera.global_basis*Vector3(.19,-.17,-.55),p)
	return true

func take_hit():
	hp=maxi(0,hp-10)
	flash_time=.24
	g.sound(3,g.player.position)
	if hp==0:finish(false,"Вас убили!","Уничтожено танков  •  %d / 5"%(5-targets.size()))

func incoming(dt):
	if phase not in [1,3] or falling:return
	if warning!=null:
		if elapsed>=warning.time:
			var org=plane.position if phase==3 else targets.pick_random().node.position+Vector3.UP*2.6
			streak(org,warning.p+Vector3.UP*1.28)
			g.puff(warning.p+Vector3.UP,"d6b992",.64,Vector3.UP,.36)
			if warning.p.distance_to(g.player.position)<.86:take_hit()
			warning=null
			next_fire=elapsed+(1.95 if phase==3 else randf_range(1.05,1.95))
	elif elapsed>=next_fire:
		warning={"time":elapsed+.84,"p":g.player.position}

func move_planes(dt):
	for i in planes.size():
		var n=planes[i]
		var time=elapsed*(.34+.055*i)+i*2.1
		if i==0 and phase!=4:
			if falling:
				wreck_time+=dt
				drift.y-=13.8*dt
				n.rotation.x-=.73*dt
				n.rotation.z+=dt*roll_dir*(.31 if burning else 1.65)
				n.position+=drift*dt
				if burning:
					g.puff(n.position,"ff7624",1.77,Vector3(0,2,-1),.54,true)
					g.puff(n.position,"373331",1.85,Vector3(0,2,-2),.86)
				if n.position.y<=.54:
					n.velocity=drift
					impact(n,n.position,Vector3.UP,2.,true)
					g.sound(6,n.position)
					g.puff(n.position,"998468",5.,Vector3.UP*4.,1.4)
					phase=4
					wreck_time=0.
				continue
			var angle=elapsed*.46
			n.position=Vector3(8.+45.*sin(angle),16.+5.*sin(2.*angle),-12.-39.*cos(angle))
			drift=Vector3(45.*cos(angle),10.*cos(2.*angle),39.*sin(angle))*.46
			n.look_at(n.position+drift)
			n.rotate_z(-.27+.11*sin(angle))
			if is_instance_valid(prop) and prop.get_parent()==n:prop.rotate_z(dt*23.)
		elif i==0 and phase==4:continue
		else:
			n.position=Vector3(cos(time)*61,16+i*7+sin(time*2.2)*4,-54+sin(time)*34)
			n.look_at(n.position+Vector3(-sin(time)*61,0,cos(time)*34))
			n.rotate_z(-.26)
			n.get_node("Rotor").rotate_z(dt*23.)

func step(dt):
	tick(dt)
	flash_time=maxf(0,flash_time-dt)
	if phase==4:
		wreck_time+=dt
		if wreck_time>1.3:finish(true,"Успех!","Уничтожено 5 танков и самолёт")
		return
	if phase<3:
		g.player.position.x=clampf(g.player.position.x,-22.,22.)
		g.player.position.z=clampf(g.player.position.z,-.81 if absf(g.player.position.x+8.)<1.91 else -1.34,1.34)
	move_planes(dt)
	advance_comets(dt)
	if phase==1:
		for target in targets:
			var obj=target.node
			if target.mobile:
				obj.position.z=minf(-12.-target.i%2*9.,obj.position.z+dt*(.73+.045*target.i))
			var p=obj.position
			obj.position.y=.42*sin(-p.z*.2)+.55*cos(p.x*.21-p.z*.16)
			obj.rotation.y=PI+.13*sin(elapsed*.34+target.i)
			obj.rotation.x=sin(elapsed*1.6+target.i)*.038
			for c in obj.get_children():
				if target.mobile and c.name.begins_with("Roll"):c.rotate_x(-dt)
	if elapsed>next_fx:
		next_fx=elapsed+randf_range(.24,.56)
		var p=Vector3(randf_range(-33,33),1,randf_range(-54,-18))
		var from=planes[1].position if randf()<.5 else allies.pick_random().position+Vector3.UP*2.6
		if not targets.is_empty() and randf()<.41:
			from=targets.pick_random().node.position+Vector3.UP*2.
			p=allies.pick_random().position+Vector3.UP
		streak(from,p)
		g.puff(p,"ff9c35",1.,Vector3.UP,.41,true)
		g.sound(1,p)
	if elapsed>next_smoke:
		next_smoke=elapsed+.42
		for p in smoke:
			g.puff(p,"403e39",randf_range(2.,4.),Vector3(4,8,2),3.7)
			g.puff(p,"ff7627",1.,Vector3.UP*1.62,.83,true)
	stats="ОЗ  %d / 100   •   Танки  %d / 5"%[hp,5-targets.size()]
	progress=.14*(5-targets.size())+.05*strikes.max()
	if phase==3 and not falling:stats="ОЗ %d  •  Мотор %d/4  •  Крыло %d/5"%[hp,strikes[0],maxi(strikes[1],strikes[2])]
	incoming(dt)

func draw_extra_hud(h,info):
	super.draw_extra_hud(h,info)
	if flash_time>0:h.draw_rect(Rect2(Vector2.ZERO,h.size),Color(.97,.09,.04,flash_time))
	if warning!=null and phase==1:
		var p=Vector2(h.size.x*.5,158)
		h.panel(p-Vector2(133,21),Vector2(266,42),Color("b63223"),12)
		h.caption(p,"Смените позицию!",18)
	if phase==3 and not falling:
		var at=plane.position
		var p=g.camera.unproject_position(at)
		if g.camera.is_position_in_frustum(at):
			for side in [-1,1]:
				var start=p+Vector2(side*124,0)
				h.draw_line(start-Vector2(0,15),start+Vector2(0,15),h.SUN,2)
		else:
			var arrow=(p-h.size*.5).normalized()
			if g.camera.is_position_behind(at):arrow=-arrow
			var loc=h.size*.5+arrow*190
			h.draw_line(loc-arrow*36,loc,h.SUN,5)
			h.draw_circle(loc,7,h.SUN)
	if phase==1:
		for t in targets:
			var at=t.node.position+Vector3.UP*4.4
			if g.camera.is_position_in_frustum(at):
				var p=g.camera.unproject_position(at)
				h.draw_rect(Rect2(p-Vector2(16,3),Vector2(32,6)),h.INK)
				h.draw_rect(Rect2(p-Vector2(15,2),Vector2(30-15*t.hits,4)),Color("ff7043"))
