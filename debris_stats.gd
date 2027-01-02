extends RefCounted

# Time ring for the pause menu. Counting bodies, copying timings, sorting
# and reading process RSS are intentionally done only once on entry.
const CAP=1024
const WINDOW=10000000
var time=PackedInt64Array()
var frame=PackedInt32Array()
var physics=PackedInt32Array()
var outside=PackedInt32Array()
var steps=PackedInt32Array()
var bend=PackedInt32Array()
var moves=PackedInt32Array()
var exchange=PackedInt32Array()
var bodies=PackedInt32Array()
var deck=PackedInt32Array()
var vessel=PackedInt32Array()
var vessel_us=0
var hydro=PackedInt32Array()
var solves=PackedInt32Array()
var records=0
var last=0
var start=0
var tick_start=0
var game_us=0
var ticks=0
var bend_us=0
var move_us=0
var flow_us=0
var draw_calls=-1
var primitives=-1
var next_draw=0
var stopped=false
var lines=[]
var slowest=""
var heading="ОБЛОМКИ И КАДР"
var cut_times=PackedInt64Array()
var cut_cost=PackedInt32Array()
var link_cost=PackedInt32Array()
var cuts=0

# Short viewport sample on a slow Android ship scene. Four consecutive
# >38 ms intervals arm it. Never leave timestamp queries on continuously.
var probe_view:=RID()
var sampling:=false
var slow_run:=0
var probe_tick:=0
var probe_start:=0
var next_probe:=0
var last_probe:=0
var cpu_samples:=0
var gpu_samples:=0
var cpu_sum:=0.
var gpu_sum:=0.

func stop_probe():
	if sampling:
		RenderingServer.viewport_set_measure_render_time(probe_view,false)
		sampling=false

func _sample_render(now:int,interval:int):
	if now<next_probe:return
	if not sampling:
		slow_run=slow_run+1 if interval>38000 else 0
		if slow_run<4:return
		RenderingServer.viewport_set_measure_render_time(probe_view,true)
		sampling=true
		slow_run=0
		probe_start=now
		probe_tick=0
		cpu_samples=0
		gpu_samples=0
		cpu_sum=0.
		gpu_sum=0.
		last_probe=0
		return
	probe_tick+=1
	# Results can lag by multiple frames. Leave the first four to fill the
	# query ring and sample only alternate frames. No readback of pixels.
	if probe_tick>=5 and probe_tick%2==1:
		var cpu=RenderingServer.viewport_get_measured_render_time_cpu(probe_view)
		var gpu=RenderingServer.viewport_get_measured_render_time_gpu(probe_view)
		if is_finite(cpu) and cpu>0.:
			cpu_sum+=cpu
			cpu_samples+=1
		if is_finite(gpu) and gpu>0.:
			gpu_sum+=gpu
			gpu_samples+=1
		last_probe=now
	if probe_tick>=19 or now-probe_start>=2000000:
		stop_probe()
		next_probe=now+8000000

func render_summary()->String:
	if not last_probe or last-last_probe>WINDOW:return ""
	var cpu="%.1f мс"%(cpu_sum/cpu_samples) if cpu_samples>0 else "н/д"
	var gpu="%.1f мс"%(gpu_sum/gpu_samples) if gpu_samples>0 else "н/д"
	if cpu_samples>0:cpu+=" ×%d"%cpu_samples
	if gpu_samples>0:gpu+=" ×%d"%gpu_samples
	return "Рендер при просадке  •  CPU %s  •  GPU %s"%[cpu,gpu]

# Damage events only. Timings end before the next water and Jolt steps.
func cut(started:int,before_links:int):
	if stopped:return
	var end=Time.get_ticks_usec()
	var i=cuts%CAP
	cut_times[i]=end
	cut_cost[i]=end-started
	link_cost[i]=end-before_links
	cuts+=1

func _init():
	for array in [time,frame,physics,outside,steps,bend,moves,exchange,bodies,deck,vessel,hydro,solves,cut_times,cut_cost,link_cost]:array.resize(CAP)

func begin():
	tick_start=Time.get_ticks_usec()
	if ticks==0:start=tick_start
	ticks+=1

func end_tick():
	game_us+=Time.get_ticks_usec()-tick_start

func record(fluid):
	if stopped:return
	var now=Time.get_ticks_usec()
	if now>=next_draw:
		draw_calls=int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		primitives=int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		next_draw=now+250000
	if last>0 and now>last:
		if probe_view.is_valid():_sample_render(now,now-last)
		var j=records%CAP
		time[j]=now
		frame[j]=now-last
		physics[j]=now-start if ticks else 0
		# Elapsed time outside main._game_tick, including engine steps,
		# other callbacks and waits. Neither CPU time nor a Jolt-only timer.
		outside[j]=maxi(0,physics[j]-game_us)
		steps[j]=ticks
		bend[j]=bend_us
		moves[j]=move_us
		vessel[j]=vessel_us
		# Pack/apply run INSIDE ship.step. Deck bookkeeping is part of
		# fluid.step, separate from the native adapter and worker buoyancy.
		exchange[j]=fluid.pack_us+fluid.apply_us if fluid else 0
		deck[j]=fluid.deck_us if fluid else 0
		bodies[j]=maxi(0,flow_us-deck[j])
		hydro[j]=fluid.buoy_us if fluid else 0
		solves[j]=fluid.solves if fluid else 0
		records+=1
	last=now
	ticks=0
	game_us=0
	bend_us=0
	move_us=0
	flow_us=0
	vessel_us=0
	if fluid:
		fluid.deck_us=0
		fluid.pack_us=0
		fluid.apply_us=0
		fluid.buoy_us=0
		fluid.solves=0

static func memory()->String:
	# Android/Linux may provide the process's own RSS even when release
	# templates compile out Godot's allocator statistics.
	if OS.get_name() in ["Android","Linux"]:
		var f=FileAccess.open("/proc/self/status",FileAccess.READ)
		if f:
			for i in 96:
				var s=f.get_line()
				if s.begins_with("VmRSS:"):
					var kb=s.get_slice(":",1).to_int()
					if kb>0:return "RSS %.1f МиБ"%(kb/1024.)
				if f.eof_reached():break
	# Android Debug reports KiB. RSS is public since API 35. PSS is a
	# different metric (includes proportional shared memory), API 14+.
	# Query only when opening pause and if /proc was unavailable.
	if OS.get_name()=="Android" and Engine.has_singleton(&"JavaClassWrapper"):
		var bridge=Engine.get_singleton(&"JavaClassWrapper")
		var stats=bridge.wrap("android.os.Debug") if bridge else null
		if stats:
			if stats.has_java_method(&"getRss"):
				var rss=stats.getRss()
				if typeof(rss)==TYPE_INT and rss>0:return "RSS %.1f МиБ"%(rss/1024.)
			if stats.has_java_method(&"getPss"):
				var pss=stats.getPss()
				if typeof(pss)==TYPE_INT and pss>0:return "PSS %.1f МиБ"%(pss/1024.)
	var bytes=OS.get_static_memory_usage()
	return "Память Godot %.1f МиБ"%(bytes/1048576.) if bytes>0 else "Память недоступна"

func freeze(scraps:Array,fluid):
	if stopped:return
	stop_probe()
	stopped=true
	var n=0
	var asleep=0
	var touching=0
	var fixed=0
	var still=0
	for body in scraps:
		if not is_instance_valid(body) or not body is RigidBody3D or body.is_queued_for_deletion():continue
		n+=1
		if body.freeze:fixed+=1
		elif body.sleeping:asleep+=1
		elif body.linear_velocity.length_squared()<.0004 and body.angular_velocity.length_squared()<.01:still+=1
		if body.max_contacts_reported>0 and body.get_contact_count()>0:touching+=1
	var water=fluid.snapshot() if fluid else [0,0,0]
	var held=fluid.deck.held.size() if fluid and "deck" in fluid else 0
	var total=0
	var step=0
	var other=0
	var body_time=0
	var deck_time=0
	var count=0
	var stress=0
	var draw=0
	var flow=0
	var force=0
	var jobs=0
	var hull=0
	var saturated=0
	var peak_frame=-1
	var ms:Array[int]=[]
	for l in mini(records,CAP):
		var j=(records-1-l)%CAP
		if time[j]<last-WINDOW or (total>0 and total+frame[j]>WINDOW):break
		total+=frame[j]
		ms.append(frame[j])
		if peak_frame<0 or frame[j]>frame[peak_frame]:peak_frame=j
		step+=physics[j]
		other+=outside[j]
		body_time+=bodies[j]
		deck_time+=deck[j]
		count+=steps[j]
		hull+=vessel[j]
		if steps[j]>=Engine.max_physics_steps_per_frame:saturated+=1
		stress+=bend[j]
		draw+=moves[j]
		flow+=exchange[j]
		force+=hydro[j]
		jobs+=solves[j]
	# Save the three timings from the same interval. The vessel runs
	# within physics, and the rest of the frame also includes waiting.
	if peak_frame>=0:
		var k=peak_frame
		slowest="Пик %.1f мс  •  физика %.1f  •  судно %.1f  •  тиков %d"%[frame[k]*.001,physics[k]*.001,vessel[k]*.001,steps[k]]
	lines.append("Всего %d    •    Активны %d    •    Спят %d"%[n,n-asleep-fixed,asleep]+("   •   Закреплено %d"%held if held else ("    •    Фикс. %d"%fixed if fixed else "")))
	lines.append("В воде %d  •  Лёгкий режим %d  •  Контакт %d  •  Почти стоят %d"%[water[1],water[2],touching,still])
	if ms.size()>0 and total>0:
		heading+="   /   %.1f с    •    %.2f тика/кадр    •    Физика %.1f мс/кадр"%[total*.000001,float(count)/ms.size(),step/(1000.*ms.size())]
		ms.sort()
		lines.append("Кадр %.2f мс    •    p95 %.2f мс    •    %.1f FPS"%[total/(1000.*ms.size()),ms[ceili(.95*ms.size())-1]*.001,ms.size()*1000000./total])
	else:lines.append("Для оценки кадра нужно немного игрового времени")
	if count>0:
		var scale=1./(1000.*count)
		lines.append("Физика %.2f мс/тик  •  Вне main.gd %.2f  •  Изгиб %.2f  •  Позы %.2f"%[step*scale,other*scale,stress*scale,draw*scale])
		var status="Предел тиков %d%%"%roundi(100.*saturated/maxi(1,ms.size()))
		if fluid:
			lines.append("Обмен с водой %.2f  •  Тела %.2f  •  Крепления %.2f мс/тик"%[flow*scale,body_time*scale,deck_time*scale])
			status+="  •  Судно %.2f мс/тик"%(hull*scale)
			if jobs>0:status+="  •  Плавучесть %.2f мс/шаг"%(force/(1000.*jobs))
		lines.append(status)
	lines.append(("Вызовов %d   •   Примитивов %.1f тыс."%[draw_calls,primitives*.001] if draw_calls>=0 else "Отрисовка —")+"    •    "+memory())
	var ncuts=0
	var cost=0
	var peak=0
	var links=0
	var since=last-total if total else Time.get_ticks_usec()-WINDOW
	for k in mini(cuts,CAP):
		var i=(cuts-1-k)%CAP
		if cut_times[i]<since:break
		ncuts+=1
		cost+=cut_cost[i]
		peak=maxi(peak,cut_cost[i])
		links+=link_cost[i]
	if ncuts:
		lines.append("Разрушение ×%d  •  среднее %.2f мс  •  пик %.2f  •  связи %.2f мс"%[ncuts,cost*.001/ncuts,peak*.001,links*.001/ncuts])
