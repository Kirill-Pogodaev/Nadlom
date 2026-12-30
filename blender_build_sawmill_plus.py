import bpy, bmesh, math, os, random
from mathutils import Vector, Euler

OUT_DIR = r"c:\Users\Кирил и семья\Desktop\НАДЛОМ\Taiga\assets\nadlom"
TEX_DIR = r"c:\Users\Кирил и семья\Desktop\НАДЛОМ\Taiga\textures"
os.makedirs(OUT_DIR, exist_ok=True)

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def make_mat(name, hex_color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0, tex_file=None, uv_scale=1.0):
    if name in bpy.data.materials: return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    c = hex_color.lstrip("#")
    col = (pow(int(c[0:2],16)/255.0,2.2), pow(int(c[2:4],16)/255.0,2.2), pow(int(c[4:6],16)/255.0,2.2), 1.0)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if tex_file:
        tpath = os.path.join(TEX_DIR, tex_file)
        if os.path.exists(tpath):
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(tpath, check_existing=True)
            uv = nt.nodes.new("ShaderNodeUVMap")
            mapping = nt.nodes.new("ShaderNodeMapping")
            mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
            mix.inputs["Factor"].default_value = 0.85
            mix.inputs[6].default_value = col
            nt.links.new(uv.outputs["UV"], mapping.inputs["Vector"])
            nt.links.new(mapping.outputs["Vector"], tex.inputs["Vector"])
            nt.links.new(tex.outputs["Color"], mix.inputs[7])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if emission and emission_strength > 0.0:
        ec = emission.lstrip("#")
        bsdf.inputs["Emission Color"].default_value = (pow(int(ec[0:2],16)/255.0,2.2), pow(int(ec[2:4],16)/255.0,2.2), pow(int(ec[4:6],16)/255.0,2.2), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat

def assign_box_uv(obj, scale=0.5):
    bm = bmesh.new(); bm.from_mesh(obj.data)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal; ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay: loop[uv_layer].uv = (co.x * scale, co.y * scale)
            elif ax >= ay: loop[uv_layer].uv = (co.y * scale, co.z * scale)
            else: loop[uv_layer].uv = (co.x * scale, co.z * scale)
    bm.to_mesh(obj.data); bm.free()

def g2b(gx, gy, gz): return (gx, -gz, gy)

def add_box(gx, gy, gz, sx, sy, sz, mat, rot_g=(0,0,0), bevel=0.0, uv_scale=0.35):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g2b(gx, gy, gz))
    obj = bpy.context.active_object
    obj.scale = (sx, sz, sy)
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", 'BEVEL'); mod.width = bevel; mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.rotation_euler = Euler((rot_g[0], -rot_g[2], rot_g[1]), 'XYZ')
    bpy.ops.object.transform_apply(rotation=True)
    obj.data.materials.append(mat); assign_box_uv(obj, uv_scale)
    return obj

def add_cyl(gx, gy, gz, r1, r2, h, segs, mat, axis='Y', uv_scale=0.4):
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=h, location=(0,0,0))
    obj = bpy.context.active_object
    if axis == 'X': obj.rotation_euler = Euler((0, math.pi*0.5, 0), 'XYZ')
    elif axis == 'Z': obj.rotation_euler = Euler((math.pi*0.5, 0, 0), 'XYZ')
    bpy.ops.object.transform_apply(rotation=True)
    obj.location = g2b(gx, gy, gz)
    obj.data.materials.append(mat); assign_box_uv(obj, uv_scale)
    return obj

def add_beam(p1, p2, w, d, mat):
    a, b = Vector(g2b(*p1)), Vector(g2b(*p2))
    diff = b - a
    if diff.length < 0.01: return
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(a+b)*0.5)
    obj = bpy.context.active_object
    obj.scale = (w, d, diff.length)
    bpy.ops.object.transform_apply(scale=True)
    obj.rotation_mode = 'QUATERNION'
    obj.rotation_quaternion = Vector((0,0,1)).rotation_difference(diff.normalized())
    obj.data.materials.append(mat); assign_box_uv(obj, 0.4)

def export_glb(filename):
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', use_selection=True,
                              export_apply=True, export_materials='EXPORT', export_texcoords=True, export_normals=True, export_yup=True)
    print(f"EXPORTED {filename} ({os.path.getsize(out_path)} bytes)")

def build_sawmill_conveyor():
    # Powered industrial steel roller conveyor segment (4.2 m along Z, top roller surface y=1.02)
    clear_scene()
    m_coal = make_mat("CCoal", "#242b30", 0.65, 0.55)
    m_steel = make_mat("CSteel", "#859096", 0.35, 0.8)
    m_yel = make_mat("CYel", "#eaa623", 0.48, 0.2)
    for lx in [-0.78, 0.78]:
        for lz in [-1.85, 0.0, 1.85]:
            add_box(lx, 0.44, lz, 0.14, 0.88, 0.14, m_coal)
            add_box(lx, 0.05, lz, 0.30, 0.10, 0.30, m_steel)
        add_box(lx, 0.94, 0.0, 0.14, 0.20, 4.2, m_coal, bevel=0.015)
        add_box(lx, 1.09, 0.0, 0.12, 0.10, 4.2, m_yel)
    for rz in [-1.8, -1.2, -0.6, 0.0, 0.6, 1.2, 1.8]:
        add_cyl(0.0, 0.94, rz, 0.11, 0.11, 1.44, 12, m_steel, axis='X')
    # Side chain guard & drive motor
    add_box(0.95, 0.92, 0.0, 0.20, 0.28, 1.1, m_yel)
    add_cyl(0.98, 0.62, 0.0, 0.20, 0.20, 0.55, 12, m_coal, axis='Z')
    export_glb("sawmill_conveyor.glb")

def build_sawmill_workbench():
    # Rich sawmill workshop workbench w/ vise, stacked tools, oil can & spare circular saw blades!
    clear_scene()
    m_wood = make_mat("WBWood", "#8c5c34", 0.8, tex_file="weathered_plank_siding_diff.jpg", uv_scale=0.6)
    m_coal = make_mat("WBCoal", "#252c31", 0.6, 0.6)
    m_steel = make_mat("WBSteel", "#98a2a8", 0.28, 0.88)
    m_red = make_mat("WBRed", "#be3728", 0.48, 0.2)
    m_yel = make_mat("WBYel", "#f2ae2e", 0.48, 0.2)
    for lx in [-1.25, 1.25]:
        for lz in [-0.38, 0.38]:
            add_box(lx, 0.45, lz, 0.10, 0.90, 0.10, m_coal)
    add_box(0, 0.26, 0, 2.55, 0.06, 0.78, m_wood)
    add_box(0, 0.92, 0, 2.8, 0.10, 0.96, m_wood, bevel=0.015)
    add_box(0, 1.48, -0.44, 2.75, 1.05, 0.08, m_wood)
    # Bench vise, tool chest, oil drum & 2 spare circular saw blades mounted on pegboard!
    add_box(-0.98, 1.06, 0.24, 0.28, 0.22, 0.34, m_red)
    add_box(0.85, 1.12, -0.15, 0.68, 0.34, 0.38, m_red, bevel=0.02)
    add_box(0.85, 1.18, 0.05, 0.18, 0.06, 0.04, m_steel)
    add_cyl(-0.35, 1.56, -0.37, 0.34, 0.34, 0.04, 18, m_steel, axis='Z')
    add_cyl(0.45, 1.56, -0.37, 0.26, 0.26, 0.04, 16, m_steel, axis='Z')
    add_cyl(-0.35, 1.56, -0.34, 0.07, 0.07, 0.06, 12, m_yel, axis='Z')
    add_box(-0.2, 0.46, 0.0, 0.65, 0.34, 0.48, m_yel)
    export_glb("sawmill_workbench.glb")

def build_quarry_mesa():
    # Dramatic central rocky stratified ore mesa / island pillar breaking up the quarry pit floor!
    clear_scene()
    m_rock = make_mat("MRock", "#8a755c", 0.94, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.14)
    m_dark = make_mat("MDark", "#62523f", 0.95, tex_file="concrete_wall_007_diff.jpg", uv_scale=0.16)
    rng = random.Random(314)
    for tier, (rx, rz, h, y0, mat) in enumerate([
        (6.8, 5.8, 3.6, 1.6, m_dark),
        (5.2, 4.4, 3.8, 4.9, m_rock),
        (3.4, 2.9, 2.6, 7.8, m_dark),
    ]):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=g2b(rng.uniform(-0.6,0.6), y0, rng.uniform(-0.6,0.6)))
        obj = bpy.context.active_object
        obj.scale = (rx*2.0, rz*2.0, h)
        bpy.ops.object.transform_apply(scale=True)
        sub = obj.modifiers.new("Sub", 'SUBSURF'); sub.levels = 2; sub.subdivision_type = 'SIMPLE'
        bpy.ops.object.modifier_apply(modifier=sub.name)
        bm = bmesh.new(); bm.from_mesh(obj.data)
        for v in bm.verts:
            v.co.x *= rng.uniform(0.84, 1.16)
            v.co.y *= rng.uniform(0.84, 1.16)
            v.co.z += rng.uniform(-0.35, 0.35)
        bm.to_mesh(obj.data); bm.free()
        obj.data.materials.append(mat); assign_box_uv(obj, 0.16)
    export_glb("quarry_mesa.glb")

def build_quarry_crane():
    # Heavy yard lattice jib crane / hopper frame for quarry industrial storytelling!
    clear_scene()
    m_y = make_mat("QCYel", "#eaa522", 0.48, 0.25)
    m_c = make_mat("QCCoal", "#242b30", 0.65, 0.55)
    m_s = make_mat("QCSteel", "#7b868c", 0.42, 0.75)
    for sx in [-2.6, 2.6]:
        for sz in [-2.6, 2.6]:
            add_beam((sx, 0, sz), (sx*0.65, 9.5, sz*0.65), 0.42, 0.42, m_c)
        add_beam((sx, 0.5, -2.5), (sx, 5.5, 2.5), 0.14, 0.14, m_y)
        add_beam((sx, 0.5, 2.5), (sx, 5.5, -2.5), 0.14, 0.14, m_y)
    add_box(0, 10.0, 0, 4.4, 1.2, 4.4, m_y, bevel=0.04)
    add_beam((0, 10.4, 0), (0, 14.2, -10.5), 0.58, 0.62, m_y)
    add_beam((0, 10.8, 1.4), (0, 14.2, -10.5), 0.14, 0.14, m_s)
    add_beam((0, 14.2, -10.5), (0, 6.2, -10.5), 0.08, 0.08, m_s)
    add_box(0, 5.8, -10.5, 0.85, 0.85, 0.85, m_c)
    add_box(0, 10.4, 3.2, 3.4, 1.4, 1.6, m_c, bevel=0.04)
    export_glb("quarry_crane.glb")

if __name__ == "__main__":
    build_sawmill_conveyor()
    build_sawmill_workbench()
    build_quarry_mesa()
    build_quarry_crane()
    print("PLUS_ASSETS_DONE")
