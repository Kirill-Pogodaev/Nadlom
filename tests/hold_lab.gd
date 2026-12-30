extends SceneTree
func _initialize():
	var h=preload("res://hold.gd").new(8192,.32,3)
	h.state[45]=1.
	for x in [-5.,5.]: h.body_box(h.walls,Transform3D(Basis.IDENTITY,Vector3(x,1.,0)),Vector3(.16,5.,5.))
	for z in [-2.5,2.5]: h.body_box(h.walls,Transform3D(Basis.IDENTITY,Vector3(0,1.,z)),Vector3(10.,5.,.16))
	h.body_box(h.walls,Transform3D(Basis.IDENTITY,Vector3(0,-.1,0)),Vector3(10.,.2,5.))
	h.body_box(h.walls,Transform3D(Basis.IDENTITY,Vector3(0,1.,0)),Vector3(.12,5.,5.))
	for i in 14:
		for j in 6:
			for k in 14: h.put(Vector3(-4.6+i*.33,.18+j*.33,-2.16+k*.33),Vector3.ZERO)
	var amount=h.count
	var mass=h.entered
	var times=[]
	for i in 150:
		if i==70:
			h.walls.resize(h.walls.size()-h.BOX)
			h.dirty=true
		var dynamic=PackedFloat32Array()
		h.body_box(dynamic,Transform3D(Basis.IDENTITY,Vector3(-2.,1.65,0.)),Vector3(.78,.52,.78),450.)
		h.integrate(.05,dynamic)
		times.append(h.last_us)
		var right=0
		var minimum=100.
		for j in h.count:
			var p=h.position(j)
			if p.x>0: right+=1
			minimum=minf(minimum,p.y)
			if not p.is_finite() or absf(p.x)>5. or absf(p.z)>2.5 or p.y<0:
				printerr("OUT ",p)
				quit(1)
				return
		if i in [0,69,149]: print("frame=",i," min_y=",minimum," transferred=",right," count=",h.count," impulse=",h.read_vector(h.state,h.HEADER+h.capacity*7+h.walls.size()+19))
		if (i<70 and right>0) or (i==149 and right<100) or h.count!=amount or absf(mass-h.entered+h.drained)>.01:
			quit(1)
			return
	times.sort()
	print("LAB_PASS median_us=",times[75]," p95_us=",times[142]," mass=",mass)
	quit()
