extends Control

# One role per finger. Dragging from the trigger also turns the view.
const INK=Color("0c161dd9")
const MILK=Color("f6f6ed")
const SUN=Color("ffc34c")
const RIM=Color("fafbf872")
var game
var roles={}
var stick=Vector2.ZERO
var base=Vector2.ZERO
var trigger=false
var jump=false
var dive=false
var use=false
var pending=false
var axes=Vector2.ZERO
var action="Действие"
var fire_pos
var use_pos
var jump_pos
var dive_pos
var pause_pos
var fly_pos
var pump_pos
var sim_pos
var speed_pos=Vector2.ZERO
var speed_minus_pos=Vector2.ZERO
var speed_plus_pos=Vector2.ZERO
var zoom_in_pos
var zoom_out_pos
var belt
var info
var inset=54.

# Controls editor state & persisted custom layout
var hud_cfg={}
var editor_mode=false
var editor_selected="fire"
var editor_dragging=""
var editor_drag_offset=Vector2.ZERO
var editor_return_page=2
const EDIT_ITEMS=[
	["stick","Джойстик"],
	["fire","Атака / Луч"],
	["use","Действие"],
	["jump","Прыжок"],
	["dive","Вниз"],
	["pause","Пауза"],
	["fly","Полёт"],
	["pump","Насос"],
	["sim","Пауза физ."],
	["zoom_in","Зум +"],
	["zoom_out","Зум −"],
	["belt","Инвентарь"]
]

func sc(id:String)->float:
	return clampf(float(hud_cfg.get(id+"_s",1.0)),0.55,1.8)

func load_hud_cfg():
	hud_cfg.clear()
	var cfg=ConfigFile.new()
	if cfg.load("user://prefs.cfg")==OK and cfg.has_section("hud"):
		for key in cfg.get_section_keys("hud"):
			hud_cfg[key]=cfg.get_value("hud",key)

func save_hud_cfg():
	var cfg=ConfigFile.new()
	cfg.load("user://prefs.cfg")
	if cfg.has_section("hud"):
		cfg.erase_section("hud")
	for key in hud_cfg.keys():
		cfg.set_value("hud",key,hud_cfg[key])
	cfg.save("user://prefs.cfg")

func reset_hud_cfg():
	hud_cfg.clear()
	layout()
	queue_redraw()

func setup(g,is_editor=false,return_page=2):
	game=g
	editor_mode=is_editor
	editor_return_page=return_page
	load_hud_cfg()
	mouse_filter=Control.MOUSE_FILTER_STOP if editor_mode else Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(layout)
	layout()

func _apply_pos(id:String,default_p:Vector2)->Vector2:
	if hud_cfg.has(id+"_x") and hud_cfg.has(id+"_y"):
		var x=clampf(float(hud_cfg[id+"_x"])*size.x,32.,maxf(32.,size.x-32.))
		var y=clampf(float(hud_cfg[id+"_y"])*size.y,32.,maxf(32.,size.y-32.))
		return Vector2(x,y)
	return default_p

func _set_pos(id:String,p:Vector2):
	var cx=clampf(p.x,32.,maxf(32.,size.x-32.))
	var cy=clampf(p.y,32.,maxf(32.,size.y-32.))
	hud_cfg[id+"_x"]=cx/maxf(1.,size.x)
	hud_cfg[id+"_y"]=cy/maxf(1.,size.y)
	_assign_pos(id,Vector2(cx,cy))

func _assign_pos(id:String,p:Vector2):
	match id:
		"stick":
			base=p
			stick=p
		"fire": fire_pos=p
		"use": use_pos=p
		"jump": jump_pos=p
		"dive": dive_pos=p
		"pause": pause_pos=p
		"fly": fly_pos=p
		"pump": pump_pos=p
		"sim": sim_pos=p
		"zoom_in": zoom_in_pos=p
		"zoom_out": zoom_out_pos=p
		"belt":
			var bw=496.*sc("belt")
			var bh=80.*sc("belt")
			belt=Vector2(clampf(p.x-bw*.5,8.,maxf(8.,size.x-bw-8.)),clampf(p.y-bh*.5,8.,maxf(8.,size.y-bh-8.)))

func _get_pos(id:String)->Vector2:
	match id:
		"stick": return base
		"fire": return fire_pos
		"use": return use_pos
		"jump": return jump_pos
		"dive": return dive_pos
		"pause": return pause_pos
		"fly": return fly_pos
		"pump": return pump_pos
		"sim": return sim_pos
		"zoom_in": return zoom_in_pos
		"zoom_out": return zoom_out_pos
		"belt":
			var s_b=sc("belt")
			return belt+Vector2(248.*s_b,40.*s_b)
	return Vector2.ZERO

func _item_name(id:String)->String:
	for it in EDIT_ITEMS:
		if it[0]==id: return it[1]
	return id

func _editor_toolbar_rects()->Dictionary:
	var w=minf(size.x-40.,720.)
	var x=(size.x-w)*.5
	var y=18.
	return {
		"panel":Rect2(x,y,w,92.),
		"minus":Rect2(x+16,y+46,56,36),
		"plus":Rect2(x+80,y+46,56,36),
		"reset":Rect2(x+w-326,y+46,96,36),
		"cancel":Rect2(x+w-220,y+46,96,36),
		"save":Rect2(x+w-114,y+46,98,36),
	}

func _hit_editor_item(p:Vector2)->String:
	var bs=sc("belt")
	if Rect2(belt-Vector2(8,8),Vector2(496.*bs+16.,80.*bs+16.)).has_point(p):
		return "belt"
	var checks=[
		["fire",fire_pos,76.*sc("fire")],
		["use",use_pos,62.*sc("use")],
		["jump",jump_pos,52.*sc("jump")],
		["dive",dive_pos,48.*sc("dive")],
		["pause",pause_pos,38.*sc("pause")],
		["fly",fly_pos,34.*sc("fly")],
		["pump",pump_pos,34.*sc("pump")],
		["sim",sim_pos,34.*sc("sim")],
		["zoom_in",zoom_in_pos,30.*sc("zoom_in")],
		["zoom_out",zoom_out_pos,30.*sc("zoom_out")],
		["stick",base,110.*sc("stick")]
	]
	for ch in checks:
		if p.distance_to(ch[1])<=ch[2]:
			return ch[0]
	return ""

func _editor_input(p:Vector2,pressed:bool,is_drag:bool):
	if is_drag:
		if editor_dragging!="":
			_set_pos(editor_dragging,p+editor_drag_offset)
			queue_redraw()
		return
	if not pressed:
		editor_dragging=""
		queue_redraw()
		return
	var tb=_editor_toolbar_rects()
	if tb["minus"].has_point(p):
		hud_cfg[editor_selected+"_s"]=clampf(sc(editor_selected)-0.1,0.55,1.8)
		if editor_selected=="belt":
			_assign_pos("belt",_get_pos("belt"))
		queue_redraw()
		return
	if tb["plus"].has_point(p):
		hud_cfg[editor_selected+"_s"]=clampf(sc(editor_selected)+0.1,0.55,1.8)
		if editor_selected=="belt":
			_assign_pos("belt",_get_pos("belt"))
		queue_redraw()
		return
	if tb["reset"].has_point(p):
		reset_hud_cfg()
		return
	if tb["cancel"].has_point(p):
		load_hud_cfg()
		game.menu(editor_return_page)
		return
	if tb["save"].has_point(p):
		save_hud_cfg()
		game.menu(editor_return_page)
		return
	if tb["panel"].has_point(p):
		return
	var hit=_hit_editor_item(p)
	if hit!="":
		editor_selected=hit
		editor_dragging=hit
		editor_drag_offset=_get_pos(hit)-p
		queue_redraw()

func _gui_input(event):
	if not editor_mode: return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_editor_input(event.position,event.pressed,false)
		accept_event()
	elif event is InputEventMouseMotion and editor_dragging!="":
		_editor_input(event.position,true,true)
		accept_event()
	elif event is InputEventScreenTouch:
		_editor_input(event.position,event.pressed,false)
		accept_event()
	elif event is InputEventScreenDrag:
		_editor_input(event.position,true,true)
		accept_event()

func layout():
	size=get_viewport_rect().size
	if OS.get_name()=="Android":
		var safe=DisplayServer.get_display_safe_area()
		var screen=DisplayServer.screen_get_size()
		if screen.x>0 and safe.size.x>0:
			inset=max(46.,max(safe.position.x,screen.x-safe.end.x)*size.x/screen.x+14)
	var w=size.x-inset
	var h=size.y
	fire_pos=_apply_pos("fire",Vector2(w-91,h-157))
	use_pos=_apply_pos("use",Vector2(w-235,h-105))
	jump_pos=_apply_pos("jump",Vector2(w-78,h-310))
	dive_pos=_apply_pos("dive",Vector2(w-235,h-310))
	pause_pos=_apply_pos("pause",Vector2(w-39,60))
	fly_pos=_apply_pos("fly",Vector2(w-118,60))
	pump_pos=_apply_pos("pump",Vector2(w-196,60))
	sim_pos=_apply_pos("sim",Vector2(w-274,60))
	speed_pos=sim_pos+Vector2(-78,0)
	speed_minus_pos=speed_pos+Vector2(-22,46)
	speed_plus_pos=speed_pos+Vector2(22,46)
	zoom_in_pos=_apply_pos("zoom_in",Vector2(w-39,142))
	zoom_out_pos=_apply_pos("zoom_out",Vector2(w-39,212))
	var bs=sc("belt")
	var belt_center=_apply_pos("belt",Vector2(size.x/2.,h-62))
	belt=Vector2(clampf(belt_center.x-248.*bs,8.,maxf(8.,size.x-496.*bs-8.)),clampf(belt_center.y-40.*bs,8.,maxf(8.,size.y-80.*bs-8.)))
	info=Vector2(inset,28)
	base=_apply_pos("stick",Vector2(inset+121,h-167))
	reset()

func reset():
	roles.clear()
	trigger=false
	jump=false
	dive=false
	pending=false
	use=false
	axes=Vector2.ZERO
	stick=base
	queue_redraw()

func update_stick(p):
	axes=((p-stick)/88.).limit_length()
	if axes.length()<.11: axes=Vector2.ZERO

func touch(e):
	var p=e.position
	var id=e.index
	if e is InputEventScreenDrag:
		match roles.get(id,""):
			"move": update_stick(p)
			"aim","fire":
				var m_drv=game.mission!=null and game.mission.has_method("driving_active") and game.mission.driving_active()
				if game.riding or game.driving_ship or m_drv:
					game.cam_yaw-=e.relative.x*.0048
					game.cam_pitch=clamp(game.cam_pitch+e.relative.y*.0042,-1.50,1.50)
				else:
					game.player.rotate_y(-e.relative.x*.0042)
					game.pitch=clamp(game.pitch-e.relative.y*.0042,-1.50,1.50)
		queue_redraw()
		return
	if not e.pressed or e.canceled:
		roles.erase(id)
		trigger=roles.values().has("fire")
		use=roles.values().has("use")
		dive=roles.values().has("dive")
		if not roles.values().has("move"):
			axes=Vector2.ZERO
			stick=base
		queue_redraw()
		return
	if p.distance_to(pause_pos)<52*sc("pause"):
		game.menu(3)
		return
	if game.level>=7 and game.mission.slot_touch(self,p):return
	if game.level<7 and p.distance_to(fly_pos)<40*sc("fly") and not game.riding and not game.driving_ship:
		game.flying=not game.flying
		game.ladder_hold=null
		queue_redraw()
		return
	if game.ship and p.distance_to(pump_pos)<38*sc("pump"):
		game.ship.pump_on=not game.ship.pump_on
		queue_redraw()
		return
	if game.level<7 and p.distance_to(sim_pos)<38*sc("sim"):
		game.toggle_sim_pause()
		return
	if game.level<7 and p.distance_to(speed_pos)<36*sc("sim"):
		game.cycle_time_mode()
		return
	if game.time_mode==3:
		if p.distance_to(speed_minus_pos)<24*sc("sim"):
			game.adjust_manual_time(-0.05)
			return
		if p.distance_to(speed_plus_pos)<24*sc("sim"):
			game.adjust_manual_time(0.05)
			return
	var m_drv_t=game.mission!=null and game.mission.has_method("driving_active") and game.mission.driving_active()
	if (game.driving_ship or game.riding or m_drv_t) and p.distance_to(zoom_in_pos)<32*sc("zoom_in"):
		if game.driving_ship or m_drv_t: game.cam_dist=clampf(game.cam_dist-6.,10.,64.)
		else: game.car_dist=clampf(game.car_dist-1.4,3.5,14.)
		return
	if (game.driving_ship or game.riding or m_drv_t) and p.distance_to(zoom_out_pos)<32*sc("zoom_out"):
		if game.driving_ship or m_drv_t: game.cam_dist=clampf(game.cam_dist+6.,10.,64.)
		else: game.car_dist=clampf(game.car_dist+1.4,3.5,14.)
		return
	var bs=sc("belt")
	var n_slots=9 if game.level==5 else 8
	var step_t=56. if n_slots==9 else 62.
	var belt_x0=belt.x+(float(8)*62.-float(n_slots)*step_t)*.5*bs
	if game.level<7 and Rect2(Vector2(belt_x0,belt.y-6),Vector2(float(n_slots)*step_t*bs,95*bs)).has_point(p):
		game.equip(clampi(int((p.x-belt_x0)/(step_t*bs)),0,n_slots-1))
	elif game.slot==6 and game.ship and not game.riding and not game.driving_ship and touch_patch_pad(id,p):
		pass
	elif game.mission and game.mission.has_method("secondary_action") and game.mission.secondary_action()!="" and p.distance_to(Vector2(fire_pos.x-165*sc("use"),jump_pos.y+8*sc("use")))<52*sc("use"):
		game.mission.secondary_interact()
		queue_redraw()
		return
	elif game.level!=9 and p.distance_to(use_pos)<66*sc("use"):
		roles[id]="use"
		use=true
		game.interact()
	elif (game.level<7 or game.mission.fire_name!="") and p.distance_to(fire_pos)<84*sc("fire"):
		roles[id]="fire"
		trigger=true
		pending=true
	elif (game.swimming or game.flying) and p.distance_to(dive_pos)<53*sc("dive"):
		roles[id]="dive"
		dive=true
	elif p.distance_to(jump_pos)<59*sc("jump"):
		roles[id]="jump"
		jump=true
	elif p.x<size.x*.40 and not roles.values().has("move"):
		roles[id]="move"
		stick=base if hud_cfg.has("stick_x") else Vector2(clamp(p.x,inset+70,size.x*.4),clamp(p.y,112,size.y-98))
		update_stick(p)
	else:
		roles[id]="aim"
	queue_redraw()

func caption(p,t,sz,c= MILK,centered=true):
	var font=ThemeDB.fallback_font
	var dx=font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*.5 if centered else 0.
	draw_string(font,p+Vector2(-dx,sz*.35),t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func disk(p,r,held=false):
	draw_circle(p,r,Color("ffba39ed") if held else INK,true,-1,true)
	draw_arc(p,r,0,TAU,64,SUN if held else RIM,2,true)

func panel(at,s,c,r=15):
	var box=StyleBoxFlat.new()
	box.set_corner_radius_all(r)
	box.bg_color=c
	draw_style_box(box,Rect2(at,s))

func stroke(p,points,c,width=4):
	var poly=PackedVector2Array()
	for i in range(0,points.size(),2): poly.append(p+Vector2(points[i],points[i+1]))
	draw_polyline(poly,c,width,true)

func symbol(p,i,c):
	match i:
		0:
			stroke(p,[-17,18,11,-14,17,-14,21,-8,17,-4],c,5)
			stroke(p,[-19,21,-14,12],c,4)
		1:
			stroke(p,[-23,9,-11,1,9,-5],c,8)
			stroke(p,[7,-5,24,-10,23,-14],c,3)
			stroke(p,[-5,0,-7,12],c)
			stroke(p,[2,0,7,8,15,11],c,6)
		2:
			stroke(p,[-21,13,-6,2,12,-2],c,6)
			stroke(p,[-10,4,-10,14],c)
			draw_circle(p+Vector2(-15,-4),7,c)
			stroke(p,[14,-3,17,-12,21,-9,24,-16,25,-6,21,-1,14,-3],c,3)
		3:
			stroke(p,[-16,20,10,-12],c,5)
			stroke(p,[-3,-20,21,-2],c,13)
		4:
			stroke(p,[-20,10,11,-5],c,9)
			stroke(p,[9,-4,14,-11,23,-10,17,-3,9,-4],c,5)
			stroke(p,[-4,2,-1,12],c)
		5:
			draw_circle(p+Vector2(-2,5),13,c)
			stroke(p,[-5,-7,-3,-13,9,-12,16,1],c)
			draw_arc(p+Vector2(-8,-14),5,0,TAU,20,c,2,true)
		6:
			draw_rect(Rect2(p+Vector2(-18,-8),Vector2(36,16)),c,false,3)
			draw_line(p+Vector2(-14,0),p+Vector2(14,0),c,2)
			draw_circle(p+Vector2(-11,-4),2,c)
			draw_circle(p+Vector2(11,4),2,c)
		7:
			# Laser cutter icon: emitter + bright beam + burst.
			stroke(p,[-20,8,-4,-1,1,-5],c,6)
			draw_line(p+Vector2(2,-5),p+Vector2(22,-13),Color("38e8ff") if c==MILK else c,3)
			draw_circle(p+Vector2(22,-13),4,c)
		8:
			# Lumberjack axe icon!
			stroke(p,[-16,18,12,-14],c,5)
			draw_colored_polygon(PackedVector2Array([p+Vector2(2,-18),p+Vector2(18,-8),p+Vector2(10,4),p+Vector2(-2,-6)]),c)

func patch_pad_center()->Vector2:
	return Vector2(fire_pos.x-150,jump_pos.y-88)

func patch_btn_defs()->Array:
	var c=patch_pad_center()
	return [
		["py+","↺Y",c+Vector2(-52,0)],
		["py-","↻Y",c+Vector2(52,0)],
		["px+","↑X",c+Vector2(0,-52)],
		["px-","↓X",c+Vector2(0,52)],
		["pz+","↺Z",c+Vector2(-52,-52)],
		["pz-","↻Z",c+Vector2(52,-52)]
	]

func touch_patch_pad(id,p)->bool:
	for b in patch_btn_defs():
		if p.distance_to(b[2])<26:
			roles[id]=b[0]
			return true
	return false

func _draw():
	if not game or is_queued_for_deletion():return
	if editor_mode:
		_draw_editor()
		return
	if game.underwater:
		draw_rect(Rect2(Vector2.ZERO,size),Color(.03,.20,.29,.34))
	var riding=game.riding!=null
	var gold=SUN
	var center=size*.5
	if not riding and game.level!=9:
		draw_circle(center,3,INK)
		draw_circle(center,1.8,MILK)
		for i in 4:
			var d=Vector2.RIGHT.rotated(i*PI/2)
			draw_line(center+d*6,center+d*14,INK,4)
			draw_line(center+d*6,center+d*14,MILK,2)
	var title_txt=game.MAPS[game.level] if not riding else "%d км/ч"%abs(game.speed*3.6)
	var info_w=maxf(224.,ThemeDB.fallback_font.get_string_size(title_txt,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+68.)
	panel(info,Vector2(info_w,62),INK,14)
	draw_circle(info+Vector2(27,31),6,gold)
	caption(info+Vector2(47,30),title_txt,21,MILK,false)
	var has_extra=game.mission!=null and game.mission.has_method("draw_extra_hud")
	var water_y=146. if has_extra else 69.
	if game.mission:
		var m=game.mission
		var origin=Vector2(center.x-228,18)
		var accent=Color("ff5e48") if m.get("failed")==true else (Color("65efb3") if m.complete else SUN)
		panel(origin,Vector2(456,74),INK,12)
		caption(origin+Vector2(228,20),m.title,16,accent)
		caption(origin+Vector2(228,45),m.hint,14,MILK)
		draw_rect(Rect2(origin+Vector2(16,64),Vector2(424,4)),Color("ffffff35"))
		draw_rect(Rect2(origin+Vector2(16,64),Vector2(424*clampf(m.progress,0.,1.),4)),accent)
		if m.get("goal")!=null:
			var goal_p:Vector3=m.goal
			var delta=goal_p-game.camera.global_position
			var dist_m=int(Vector2(delta.x,delta.z).length())
			var angle=atan2(delta.x,-delta.z)+game.camera.global_basis.get_euler().y
			var apos=Vector2(center.x,128)
			draw_circle(apos,26,INK)
			draw_arc(apos,26,0,TAU,32,accent,2,true)
			var dir_v=Vector2.UP.rotated(angle)
			var wing=dir_v.orthogonal()
			draw_colored_polygon(PackedVector2Array([apos+dir_v*20,apos-dir_v*12+wing*12,apos-dir_v*5,apos-dir_v*12-wing*12]),accent)
			panel(apos+Vector2(-38,30),Vector2(76,22),INK,8)
			caption(apos+Vector2(0,41),"%d м"%dist_m,13,MILK)
		if m.has_method("draw_extra_hud"):
			m.draw_extra_hud(self,info)
	if game.pc_mode and game.level>=7:return
	if game.pc_mode:
		var hint="[Esc] Пауза  •  [F] Полёт  •  [T] " + ("Пуск физ." if game.sim_paused else "Стоп физ.")
		if game.driving_ship or riding:
			hint="[Esc] Пауза  •  [E] Выйти  •  [Колёсико] Зум"
		elif game.flying:
			hint="[Esc] Пауза  •  [Space/Ctrl] Высота  •  [T] " + ("Пуск" if game.sim_paused else "Стоп")
		panel(Vector2(size.x-388,28),Vector2(350,38),INK,12)
		caption(Vector2(size.x-213,47),hint,15,SUN if game.sim_paused else MILK)
		var n_pc=9 if game.level==5 else 8
		var pc_bw=float(n_pc)*62.
		panel(belt,Vector2(pc_bw,80),INK,18)
		for i in n_pc:
			var p=belt+Vector2(i*62+31,40)
			if i==game.slot: panel(p-Vector2(27,30),Vector2(54,60),gold,13)
			symbol(p,i,INK if i==game.slot else MILK)
			caption(p+Vector2(-20,22),str(i+1),12,INK if i==game.slot else Color("f6f6edaa"),false)
		var tag=belt+Vector2(245,-25)
		var label=game.NAMES[game.slot]
		if game.slot==6:
			label+="  [Стрелки / Q,R]"
		panel(tag-Vector2(105,17),Vector2(210,34),INK,13)
		caption(tag,label,16)
		if action!="Действие" and not game.driving_ship and not riding:
			var ap=belt+Vector2(245,-70)
			panel(ap-Vector2(115,20),Vector2(230,40),Color("ffba39ed"),12)
			caption(ap,"[E]  "+action,17,INK)
		if game.ship and (game.ship.flooded>.001 or game.ship.sinking):
			var ship=game.ship
			var p=info+Vector2(0,water_y)
			panel(p,Vector2(268,60),INK,12)
			var title="Вода  ·  %d"%ship.hold.count
			if ship.sinking: title="Судно тонет  ·  %d"%ship.hold.count
			if ship.settled: title="Затонуло  ·  %d"%ship.hold.count
			caption(p+Vector2(16,18),title,16,MILK,false)
			for bay in ship.BAYS:
				var bar=Rect2(p+Vector2(16+bay*34,35),Vector2(28,12))
				draw_rect(bar,Color("73869187"))
				var amount=ship.water[bay]
				bar.size.x*=amount
				draw_rect(bar,Color("ff8555" if ship.sinking else "5cd7f1"))
		var fps_p=Vector2(size.x-112,80)
		panel(fps_p,Vector2(88,32),INK,10)
		caption(fps_p+Vector2(44,16),"%d FPS"%int(Engine.get_frames_per_second()),14,Color("5cd7f1"))
		return
	var s_pause=sc("pause")
	var s_fly=sc("fly")
	var s_pump=sc("pump")
	var s_sim=sc("sim")
	var s_zin=sc("zoom_in")
	var s_zout=sc("zoom_out")
	var s_stick=sc("stick")
	var s_use=sc("use")
	var s_jump=sc("jump")
	var s_dive=sc("dive")
	var s_fire=sc("fire")
	var s_belt=sc("belt")
	disk(pause_pos,35*s_pause)
	for x in [-6,6]: draw_line(pause_pos+Vector2(x,-11)*s_pause,pause_pos+Vector2(x,11)*s_pause,MILK,6*s_pause)
	if game.level<7:
		if not riding and not game.driving_ship:
			disk(fly_pos,31*s_fly,game.flying)
			caption(fly_pos,"Полёт",int(12*s_fly),INK if game.flying else MILK)
		if game.ship:
			disk(pump_pos,31*s_pump,game.ship.pump_on)
			caption(pump_pos,"Насос",int(12*s_pump),INK if game.ship.pump_on else MILK)
		disk(sim_pos,31*s_sim,game.sim_paused)
		caption(sim_pos,"Пуск" if game.sim_paused else "Физ.",int(12*s_sim),INK if game.sim_paused else MILK)
		var slowed=game.time_mode!=0
		var spd_lbl=["1x","0.8x","0.5x",("%.2fx"%game.manual_time_scale)][game.time_mode]
		disk(speed_pos,29*s_sim,slowed)
		caption(speed_pos,spd_lbl,int(12*s_sim),INK if slowed else MILK)
		if game.time_mode==3:
			caption(speed_pos+Vector2(0,18*s_sim),"Ручн.",int(9*s_sim),INK)
			disk(speed_minus_pos,18*s_sim)
			caption(speed_minus_pos,"−",int(16*s_sim),MILK)
			disk(speed_plus_pos,18*s_sim)
			caption(speed_plus_pos,"+",int(16*s_sim),MILK)
	var m_drv_b=game.mission!=null and game.mission.has_method("driving_active") and game.mission.driving_active()
	if riding or game.driving_ship or m_drv_b:
		disk(zoom_in_pos,26*s_zin)
		caption(zoom_in_pos,"+",int(24*s_zin),MILK)
		disk(zoom_out_pos,26*s_zout)
		caption(zoom_out_pos,"-",int(24*s_zout),MILK)
	if game.mission and game.mission.has_method("secondary_action"):
		var sact=game.mission.secondary_action()
		if sact!="":
			var s_pos=Vector2(fire_pos.x-165*s_use,jump_pos.y+8*s_use)
			disk(s_pos,48*s_use,true)
			caption(s_pos,sact,int(14*s_use),INK)
	draw_circle(stick,109*s_stick,Color("0a152258"))
	draw_arc(stick,109*s_stick,0,TAU,80,RIM,2,true)
	for n in 4:
		var d=Vector2.UP.rotated(n*PI/2)
		var a=d.orthogonal()
		draw_polyline(PackedVector2Array([stick+(d*82+a*10)*s_stick,stick+d*93*s_stick,stick+(d*82-a*10)*s_stick]),RIM,3,true)
	draw_circle(stick+axes*70*s_stick,44*s_stick,Color("f4f4efb9"),true,-1,true)
	draw_arc(stick+axes*70*s_stick,39*s_stick,0,TAU,48,INK,2,true)
	if game.level>=7:
		disk(jump_pos,49*s_jump,roles.values().has("jump"))
		caption(jump_pos,"Тормоз" if game.level==9 else "Прыжок",int(15*s_jump))
		if game.level==9:return
		disk(use_pos,59*s_use,use or action!="Действие")
		caption(use_pos,"Действие",int(16*s_use),INK if action!="Действие" else MILK)
		if game.mission.fire_name!="":
			disk(fire_pos,67*s_fire,true)
			caption(fire_pos,game.mission.fire_name,int(18*s_fire),INK)
		return
	disk(use_pos,59*s_use,use or action!="Действие")
	var u=INK if use or action!="Действие" else MILK
	stroke(use_pos,[-17*s_use,-14*s_use,-17*s_use,-4*s_use,-7*s_use,5*s_use,10*s_use,5*s_use,19*s_use,-8*s_use,19*s_use,-16*s_use,15*s_use,-17*s_use,12*s_use,-10*s_use,12*s_use,-26*s_use,7*s_use,-26*s_use,6*s_use,-15*s_use,6*s_use,-29*s_use,1*s_use,-29*s_use,0,-14*s_use,-1*s_use,-26*s_use,-6*s_use,-26*s_use,-6*s_use,-10*s_use,-11*s_use,-15*s_use,-17*s_use,-14*s_use],u,3*s_use)
	caption(use_pos+Vector2(0,24*s_use),action,int(16*s_use),u)
	disk(jump_pos,49*s_jump,roles.values().has("jump"))
	var j=INK if roles.values().has("jump") else MILK
	stroke(jump_pos,[-15*s_jump,-5*s_jump,0,-20*s_jump,15*s_jump,-5*s_jump],j,4*s_jump)
	stroke(jump_pos,[0,-18*s_jump,0,6*s_jump],j,4*s_jump)
	caption(jump_pos+Vector2(0,21*s_jump),"Тормоз" if riding else "Прыжок",int(15*s_jump),j)
	if (game.swimming or game.flying) and not riding and not game.driving_ship:
		disk(dive_pos,46*s_dive,dive)
		stroke(dive_pos,[-13*s_dive,-10*s_dive,0,5*s_dive,13*s_dive,-10*s_dive],INK if dive else MILK,4*s_dive)
		caption(dive_pos+Vector2(0,21*s_dive),"Вниз",int(15*s_dive),INK if dive else MILK)
	disk(fire_pos,72*s_fire,true)
	if trigger: draw_circle(fire_pos,64*s_fire,MILK)
	draw_arc(fire_pos,65*s_fire,0,TAU,64,Color("1a20265e"),2,true)
	symbol(fire_pos+Vector2(0,-12*s_fire),game.slot,INK)
	caption(fire_pos+Vector2(0,26*s_fire),["Удар","Огонь","Огонь","Удар","Пуск","Бросок","Залатать","Луч","Рубить"][game.slot],int(19*s_fire),INK)
	var n_mb=9 if game.level==5 else 8
	var step_m=56. if n_mb==9 else 62.
	var start_x=belt.x+(float(8)*62.-float(n_mb)*step_m)*.5*s_belt
	panel(Vector2(start_x,belt.y),Vector2(float(n_mb)*step_m*s_belt,80*s_belt),INK,int(18*s_belt))
	for i in n_mb:
		var p=Vector2(start_x,belt.y)+Vector2(i*step_m+step_m*.5,40)*s_belt
		if i==game.slot: panel(p-Vector2(step_m*.44,30)*s_belt,Vector2(step_m*.88,60)*s_belt,gold,int(13*s_belt))
		symbol(p,i,INK if i==game.slot else MILK)
	if game.slot==6 and game.ship and not riding and not game.driving_ship:
		for b in patch_btn_defs():
			var held=roles.values().has(b[0])
			disk(b[2],24,held)
			caption(b[2],b[1],13,INK if held else MILK)
	var tag=belt+Vector2(245*s_belt,-25*s_belt)
	panel(tag-Vector2(88,17),Vector2(176,34),INK,13)
	caption(tag,game.NAMES[game.slot],17)

	var fps_m=Vector2(size.x-196,96)
	panel(fps_m,Vector2(88,32),INK,10)
	caption(fps_m+Vector2(44,16),"%d FPS"%int(Engine.get_frames_per_second()),14,Color("5cd7f1"))
	if game.ship and (game.ship.flooded>.001 or game.ship.sinking):
		var ship=game.ship
		var p=info+Vector2(0,water_y)
		panel(p,Vector2(268,60),INK,12)
		var title="Вода  ·  %d"%ship.hold.count
		if ship.sinking: title="Судно тонет  ·  %d"%ship.hold.count
		if ship.settled: title="Затонуло  ·  %d"%ship.hold.count
		caption(p+Vector2(16,18),title,16,MILK,false)
		caption(p+Vector2(236,18),"P:"+( "ВКЛ" if ship.pump_on else "OFF" ),13,Color("5cd7f1") if ship.pump_on else Color("f6f6ed88"))
		for bay in ship.BAYS:
			var bar=Rect2(p+Vector2(16+bay*34,35),Vector2(28,12))
			draw_rect(bar,Color("73869187"))
			var amount=ship.water[bay]
			bar.size.x*=amount
			draw_rect(bar,Color("ff8555" if ship.sinking else "5cd7f1"))

func _draw_editor():
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.05,0.09,0.12,0.82))
	var s_pause=sc("pause")
	var s_fly=sc("fly")
	var s_pump=sc("pump")
	var s_sim=sc("sim")
	var s_zin=sc("zoom_in")
	var s_zout=sc("zoom_out")
	var s_stick=sc("stick")
	var s_use=sc("use")
	var s_jump=sc("jump")
	var s_dive=sc("dive")
	var s_fire=sc("fire")
	var s_belt=sc("belt")
	# Draw every movable control visibly
	draw_circle(base,109*s_stick,Color("0a152288"))
	draw_arc(base,109*s_stick,0,TAU,64,SUN if editor_selected=="stick" else RIM,4 if editor_selected=="stick" else 2,true)
	draw_circle(base,44*s_stick,Color("f4f4efb9"),true,-1,true)
	caption(base,"Стик",int(14*s_stick),INK)
	disk(pause_pos,35*s_pause,editor_selected=="pause")
	caption(pause_pos,"||",int(18*s_pause),INK if editor_selected=="pause" else MILK)
	disk(fly_pos,31*s_fly,editor_selected=="fly")
	caption(fly_pos,"Полёт",int(12*s_fly),INK if editor_selected=="fly" else MILK)
	disk(pump_pos,31*s_pump,editor_selected=="pump")
	caption(pump_pos,"Насос",int(12*s_pump),INK if editor_selected=="pump" else MILK)
	disk(sim_pos,31*s_sim,editor_selected=="sim")
	caption(sim_pos,"Физ.",int(12*s_sim),INK if editor_selected=="sim" else MILK)
	disk(zoom_in_pos,26*s_zin,editor_selected=="zoom_in")
	caption(zoom_in_pos,"+",int(22*s_zin),INK if editor_selected=="zoom_in" else MILK)
	disk(zoom_out_pos,26*s_zout,editor_selected=="zoom_out")
	caption(zoom_out_pos,"−",int(22*s_zout),INK if editor_selected=="zoom_out" else MILK)
	disk(use_pos,59*s_use,editor_selected=="use")
	caption(use_pos,"Действие",int(15*s_use),INK if editor_selected=="use" else MILK)
	disk(jump_pos,49*s_jump,editor_selected=="jump")
	caption(jump_pos,"Прыжок",int(14*s_jump),INK if editor_selected=="jump" else MILK)
	disk(dive_pos,46*s_dive,editor_selected=="dive")
	caption(dive_pos,"Вниз",int(14*s_dive),INK if editor_selected=="dive" else MILK)
	disk(fire_pos,72*s_fire,true)
	if editor_selected=="fire":
		draw_arc(fire_pos,76*s_fire,0,TAU,64,Color("ffffff"),4,true)
	caption(fire_pos,"Атака",int(18*s_fire),INK)
	panel(belt,Vector2(496*s_belt,80*s_belt),INK,int(18*s_belt))
	draw_rect(Rect2(belt,Vector2(496*s_belt,80*s_belt)),SUN if editor_selected=="belt" else RIM,false,4 if editor_selected=="belt" else 2)
	caption(belt+Vector2(248*s_belt,40*s_belt),"Панель предметов",int(16*s_belt),MILK)
	# Highlight ring on selected circular item
	if editor_selected!="belt" and editor_selected!="stick":
		var sel_r=76.
		match editor_selected:
			"fire": sel_r=76.*s_fire
			"use": sel_r=63.*s_use
			"jump": sel_r=53.*s_jump
			"dive": sel_r=50.*s_dive
			"pause": sel_r=39.*s_pause
			"fly": sel_r=35.*s_fly
			"pump": sel_r=35.*s_pump
			"sim": sel_r=35.*s_sim
			"zoom_in": sel_r=30.*s_zin
			"zoom_out": sel_r=30.*s_zout
		draw_arc(_get_pos(editor_selected),sel_r,0,TAU,64,Color("ffffff"),3,true)
	# Top toolbar
	var tb=_editor_toolbar_rects()
	panel(tb["panel"].position,tb["panel"].size,Color("0e171df2"),16)
	draw_rect(tb["panel"],SUN,false,2)
	caption(tb["panel"].position+Vector2(tb["panel"].size.x*.5,24),"Перетаскивайте кнопки  •  %s  (%d%%)"%[_item_name(editor_selected),roundi(sc(editor_selected)*100.)],17,MILK)
	var bdefs=[
		[tb["minus"],"−",Color("263540")],
		[tb["plus"],"+",Color("263540")],
		[tb["reset"],"Сброс",Color("3f2e2b")],
		[tb["cancel"],"Отмена",Color("263540")],
		[tb["save"],"Сохранить",SUN]
	]
	for bd in bdefs:
		var r:Rect2=bd[0]
		panel(r.position,r.size,bd[2],10)
		caption(r.get_center(),bd[1],15,INK if bd[2]==SUN else MILK)
