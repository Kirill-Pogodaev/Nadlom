extends "res://ridge.gd"

const SWITCH=Vector3(0,-9.065,-37)
const CRATE=Vector3(11.9,-19.11,-78)
var mine
var cart
var at=78.
var lever_right=false
var stock=4
var inventory=0
var attached=[]
var seams=[]
var fuse=-1.
var ore=[]
var broken=false
var carried=null
var loaded=0
var pulling=false
var shock=0.
var lighter
var glow
var dust_timer=0.
var quake=0.
var faces=[]
var supports=[]
var last_night:=-1.

func rail(s):
	return Vector3(clampf(s-34,0,18)*.55,-.245*clampf(s,0,84),-s)

func build():
	mine=scenery("mine")
	g.label3(Vector3(0,4.02,1.02),"Ш А Х Т А   •   07",.39,"ffcd54")
	for s in range(0,110,10):
		g.light(rail(s)+Vector3.UP*2.99,"ffb65c",8.,2.8)
	for s in [45,55]:
		var p=rail(s)
		p.x=-p.x
		g.light(p+Vector3.UP*2.99,"ffb65c",8.,2.4)
	g.light(Vector3(0,3.8,1.6),"ffbd74",6.,2.3)
	glow=g.light(Vector3.ZERO,"ffd6aa",6.,1.)
	cart=spawn("cart")
	place_cart()
	sync_lever()
	slots=["Шашки  0","Зажигалка"]
	lighter=spawn("lighter",g.camera)
	lighter.position=Vector3(.19,-.17,-.41)
	lighter.hide()
	for i in 4:
		seams.append(mine.get_node("Seam%d"%i))
		var group=[]
		for row in 6:
			for col in 8:
				group.append(mine.get_node("Shard%d_%d_%d"%[i,row,col]))
		faces.append(group)
		var body=StaticBody3D.new()
		g.world.add_child(body)
		body.position=seams[i].position
		g.shape(body,Vector3(1.59,2.88,3.8))
		supports.append(body)
		mine.get_node("Chip%d"%i).hide()
	title="Спуститесь по рельсам"
	hint="Найдите вагонетку и ящик с шашками"

func sync_lever():
	var lever=mine.get_node("Lever")
	lever.rotation.z=-.66 if lever_right else .66

func place_cart():
	cart.position=rail(at)
	var d=rail(at+1.)-rail(at-1.)
	cart.look_at(cart.position+d)

func select(i):
	selected=i
	lighter.visible=i==1 and not broken
	fire_name="Поджечь" if lighter.visible else ""

func closest_item(items):
	var pick=null
	var dist=INF
	for o in items:
		var r=g.player.position.distance_to(o.global_position)
		if r<dist:
			pick=o
			dist=r
	return pick

func nearby_seam():
	var seam=closest_item(seams)
	if seam and seam.position.distance_to(g.player.position)<3.64:return seam
	return null

func action():
	if shock>0 or fuse>0:return ""
	if pulling:
		if at<=39.1 and not lever_right:return "Перевести стрелку"
		return "Отпустить"
	var p=g.player.position
	if p.distance_to(SWITCH)<3.3:return "Путь налево" if lever_right else "Путь направо"
	if p.distance_to(CRATE)<3.15 and stock>0:return "Взять шашки"
	if not broken and nearby_seam():
		if selected==1 and attached.size()==4:return "Поджечь"
		if selected==0 and inventory and not attached.has(nearby_seam()):return "Прикрепить"
	if carried:
		if p.distance_to(cart.position)<3.3:return "В вагонетку"
	elif ore.size() and closest_item(ore).position.distance_to(p)<2.65:return "Взять уголь"
	elif loaded==4 and p.distance_to(cart.position)<3.3:return "Тянуть наверх"
	return ""

func interact():
	var act=action()
	match act:
		"Путь направо","Путь налево","Перевести стрелку":
			lever_right=not lever_right
			sync_lever()
		"Взять шашки":
			for i in 4:mine.get_node("Stock%d"%i).hide()
			inventory=stock
			stock=0
			select(0)
		"Прикрепить":
			var seam=nearby_seam()
			attached.append(seam)
			mine.get_node("Chip%d"%seams.find(seam)).show()
			inventory-=1
		"Поджечь":fuse=4.
		"Взять уголь":
			carried=closest_item(ore)
			ore.erase(carried)
			carried.freeze=true
			carried.collision_layer=0
			carried.collision_mask=0
			carried.reparent(g.camera)
			carried.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.61),Vector3(.28,-.34,-.78))
		"В вагонетку":
			carried.reparent(cart)
			carried.transform=Transform3D(Basis.IDENTITY,Vector3((loaded%2-.5)*.64,1.34,(int(loaded/2)-.5)*.89))
			carried=null
			loaded+=1
		"Тянуть наверх":
			pulling=true
			g.player.rotation.y=PI
			g.pitch=-.04
		"Отпустить":pulling=false
	if act!="":g.sound(0,g.player.position)
	if not slots.is_empty():slots[0]="Шашки  %d"%inventory

func on_fire():
	if action()=="Поджечь":interact()
	return true

func open_seams():
	broken=true
	select(0)
	slots=[]
	quake=.87
	for i in 4:
		var p=mine.get_node("Chip%d"%i).position
		mine.get_node("Chip%d"%i).hide()
		supports[i].queue_free()
		var inward=Vector3.LEFT if i%2==0 else Vector3.RIGHT
		g.boom(p,3.55)
		g.sound(6,p)
		for j in faces[i].size():
			var chunk=faces[i][j]
			var v=chunk.global_position-p
			var push=inward*randf_range(2.4,6.6)+Vector3(0,randf_range(1.4,4.1),v.z*1.64)
			var body=g.fracture.body_at(chunk.global_position,randf_range(2.,6.),push,g.fracture.spin(7.),"chip")
			body.set_meta("no_bend",true)
			body.set_meta(&"debris_profile",preload("res://debris_material.gd").STONE)
			body.collision_mask=3
			chunk.reparent(body)
			g.shape(body,Vector3(.68,.365,.36))
			if j==20:
				body.mass=12.
				body.linear_velocity=inward*2.35+Vector3.UP*2.
				body.collision_layer=2
				ore.append(body)
			elif j%4==0:
				g.puff(body.position,"796a5d",randf_range(1.33,2.9),push*.68,randf_range(2.4,5.1))
		for j in 6:
			var drop=p+Vector3(randf_range(-.8,.8),1.6,randf_range(-1.6,1.6))
			g.puff(drop,"897d70",1.3,Vector3.DOWN*2.,3.)
	g.sound(6,g.player.position)
	var near=closest_item(seams)
	if near.position.distance_to(g.player.position)<6.5:
		shock=.57
		g.blast_velocity=(g.player.position-near.position).normalized()*12.+Vector3.UP*6.
		g.blast_velocity.y=5.5

func move_special(dt,_x,z):
	if quake>0.:
		quake=maxf(0.,quake-dt)
		g.camera.position+=g.fracture.spin(.088)*quake
		g.camera.rotation.z=sin(elapsed*52.)*.04*quake
	if not pulling:return false
	if lever_right or at>39.:
		var pull=maxf(z,0.)
		at=maxf(-1.,at-dt*4.4*pull)
	place_cart()
	g.player.velocity=Vector3.ZERO
	g.player.position=rail(at-2.1)+Vector3.UP*.1
	var direction=rail(at-4.)-rail(at)
	g.player.rotation.y=atan2(-direction.x,-direction.z)
	g.camera.global_position=rail(at+3.45)+Vector3.UP*2.7
	g.camera.look_at(rail(at-4.)+Vector3.UP*1.32)
	if z>0 and (lever_right or at>39.) and fmod(elapsed,.38)<dt:g.sound(3,cart.position)
	if at<=0.:finish(true,"Успех!","Вагонетка на поверхности  •  Уголь 4 / 4")
	return true

func step(dt):
	tick(dt)
	var p=g.player.position
	var s=-p.z
	if p.y< -26 or p.z>40 or absf(p.x)>44:
		g.player.position=rail(at if broken else 0)+Vector3.UP
		g.player.velocity=Vector3.ZERO
	if glow.position!=g.camera.global_position:glow.position=g.camera.global_position
	dust_timer-=dt
	if s>6 and dust_timer<=0.:
		dust_timer=.22
		var mote=g.camera.global_position-g.camera.global_basis.z*randf_range(1.3,4.)+Vector3(randf_range(-1.85,1.85),randf_range(-.59,1.34),0)
		g.puff(mote,"dbba88",.019,Vector3(.34,-.78,.11),1.85)
	var night=clampf((s-1.)/10.,0.,1.)
	if night!=last_night:
		last_night=night
		g.sun.light_energy=1.45*(1.-night)
		var env=g.get_world_3d().environment
		env.ambient_light_energy=lerpf(.72,.23,night)
		env.fog_light_color=Color("abbfc6").lerp(Color("281f1b"),night)
		env.fog_density=.009+night*.014
	stats="Стрелка  /  "+("направо" if lever_right else "налево")
	goal=null
	if broken and not ore.is_empty():
		for b in ore:
			if b.position.y< -23.:
				b.position=rail(88)+Vector3.UP
				b.linear_velocity=Vector3.ZERO
			if fmod(elapsed,.38)<dt:g.puff(b.position+Vector3.UP*.46,"ffc047",.094,Vector3.UP*.27,.44,true)
	if shock>0.:
		shock-=dt
		if shock<=0:finish(false,"Вы подошли слишком близко")
		return
	if fuse>0.:
		fuse-=dt
		title="Отойдите!    %.1f с"%maxf(fuse,0.)
		hint="Вернитесь за вагонетку"
		goal=cart.position
		if fuse<=0.:open_seams()
	elif pulling:
		title="Поднимите вагонетку"
		hint="Держите вперёд" if lever_right or at>39.1 else "Стрелка ведёт в тупик. Переведите её."
		goal=rail(maxf(0,at-8))
		progress=.8+.2*(1.-at/78.)
	elif loaded==4 or carried:
		title="Вернитесь к вагонетке" if carried else "Отвезите уголь наверх"
		hint="Погружено  %d / 4"%loaded
		goal=cart.position
	elif broken:
		title="Соберите уголь  •  %d / 4"%loaded
		hint="Отнесите каждый обломок в вагонетку"
		goal=closest_item(ore).position
		progress=.4+loaded*.1
	elif attached.size()==4:
		title="Выберите зажигалку внизу" if selected!=1 else "Подожгите и отойдите"
		hint="После поджигания бегите за вагонетку"
		goal=closest_item(seams).position
	elif stock==0:
		title="Жёлтые кресты  •  %d / 4"%attached.size()
		hint="Выберите шашки и подойдите к метке"
		var targets=seams.filter(func(o):return not attached.has(o))
		goal=closest_item(targets).position
		progress=.12+attached.size()*.07
	elif s>47 and p.x<0:
		title="Тупик"
		hint="Вернитесь к развилке"
		goal=SWITCH
	else:
		title="Спуститесь по рельсам" if s<56 else "Возьмите шашки из ящика"
		hint="Найдите вагонетку и ящик с шашками" if s<56 else "Ящик стоит справа от вагонетки"
		if s>56:goal=CRATE
