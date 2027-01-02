extends SceneTree
# Exercise the Android-only gate explicitly on a Linux software viewport.
func _initialize():call_deferred("run")
var fail=0
func check(ok:bool,what):
	if not ok:
		printerr("FAIL ",what)
		fail+=1
func run():
	var g=load("res://main.gd").new()
	root.add_child(g)
	await process_frame
	g.quality=1
	g.pc_mode=false
	g.menu()
	await g.load_map(3)
	for warm in 6:await process_frame
	var m=g.debris_meter
	check(not m.probe_view.is_valid(),"disabled by default on desktop")
	m.probe_view=root.get_viewport_rid()
	# Alternate synthetic inexpensive intervals with one slow one. No timer
	# should start until four consecutive real or synthetic long intervals.
	for i in 12:m._sample_render(100+i,42000 if i%2==0 else 21000)
	check(not m.sampling and m.slow_run==0,"single spike")
	for i in 4:m._sample_render(Time.get_ticks_usec(),45000)
	check(m.sampling,"trigger")
	# The software fallback may take seconds to compile its very first
	# frame. Keep the synthetic test clock inside a real phone window.
	for i in 19:
		m.probe_start=Time.get_ticks_usec()
		await process_frame
		if not m.sampling:break
	check(not m.sampling,"probe completed")
	check(m.cpu_samples>0 and m.cpu_samples<=8 and m.gpu_samples>0 and m.gpu_samples<=8,"counters")
	var s=m.render_summary()
	check(s.contains("GPU") and s.contains("CPU"),"row ready")
	print("SOFTWARE ",s," samples ",m.cpu_samples," / ",m.gpu_samples)
	for i in 8:m._sample_render(m.next_probe-1,90000)
	check(not m.sampling,"cooldown")
	for i in 8:
		m._sample_render(m.next_probe,99999)
		if m.sampling:break
	check(m.sampling,"next sample")
	m.last_probe=m.last
	m.cpu_sum=23.
	m.cpu_samples=1
	m.gpu_samples=0
	check("GPU н/д" in m.render_summary(),"unavailable timers")
	m.cut(Time.get_ticks_usec()-5400,Time.get_ticks_usec()-1350)
	g.menu(3)
	await process_frame
	check(m.stopped and not m.sampling,"pause")
	var seen=false
	var labels=0
	var right=0.
	var bottom=0.
	var top=-1.
	for n in g.ui.get_children():
		if n is Label and n.text==m.heading:top=n.position.y-18.
	for n in g.ui.get_children():
		if n is Label and n.position.x>=500 and n.position.y>=top and n.position.y<top+304.:
			labels+=1
			print("ROW ",n.text)
			right=maxf(right,n.position.x+n.size.x)
			bottom=maxf(bottom,n.position.y+n.size.y)
			if "Рендер при просадке" in n.text:seen=true
	check(top in [70.,182.] and seen and right<1213. and bottom<=top+304.,"diagnostic labels fit")
	check(labels==10,"heading and all nine rows")
	print("LABELS ",seen," top ",top," bounds ",right," ",bottom," row ",m.render_summary())
	g.resume()
	await process_frame
	m=g.debris_meter
	m.probe_view=root.get_viewport_rid()
	for i in 4:m._sample_render(Time.get_ticks_usec(),41000)
	check(m.sampling,"active probe")
	g.leave()
	check(not m.sampling,"exit")
	g.free()
	for i in 4:await process_frame
	check(get_node_count()==1 and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==0,"cleanup")
	print("RESULT ",fail," failures")
	quit(1 if fail else 0)
