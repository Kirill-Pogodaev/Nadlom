import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler

OUT_DIR = r"c:\Users\Кирил и семья\Desktop\НАДЛОМ\Taiga\assets\nadlom"
TEX_DIR = r"c:\Users\Кирил и семья\Desktop\НАДЛОМ\Taiga\textures"
os.makedirs(OUT_DIR, exist_ok=True)

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def make_mat(name, hex_color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0, tex_file=None, uv_scale=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    c = hex_color.lstrip("#")
    r, g, b = int(c[0:2], 16) / 255.0, int(c[2:4], 16) / 255.0, int(c[4:6], 16) / 255.0
    # sRGB to linear approx
    col = (pow(r, 2.2), pow(g, 2.2), pow(b, 2.2), 1.0)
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
            mix.data_type = 'RGBA'
            mix.blend_type = 'MULTIPLY'
            mix.inputs["Factor"].default_value = 0.85
            mix.inputs[6].default_value = col
            nt.links.new(uv.outputs["UV"], mapping.inputs["Vector"])
            nt.links.new(mapping.outputs["Vector"], tex.inputs["Vector"])
            nt.links.new(tex.outputs["Color"], mix.inputs[7])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    if emission and emission_strength > 0.0:
        ec = emission.lstrip("#")
        er, eg, eb = int(ec[0:2], 16) / 255.0, int(ec[2:4], 16) / 255.0, int(ec[4:6], 16) / 255.0
        bsdf.inputs["Emission Color"].default_value = (pow(er, 2.2), pow(eg, 2.2), pow(eb, 2.2), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat

def assign_box_uv(obj, scale=0.5):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * scale, co.y * scale)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y * scale, co.z * scale)
            else:
                loop[uv_layer].uv = (co.x * scale, co.z * scale)
    bm.to_mesh(mesh)
    bm.free()

# Note: Blender uses Z-up (x, y, z) -> glTF exporter converts Z-up to Godot Y-up (x, z, -y) automatically!
# So in our helper we accept Godot coordinates (gx, gy, gz) and convert to Blender (gx, -gz, gy)!
def g2b(gx, gy, gz):
    return (gx, -gz, gy)

def add_box(gx, gy, gz, sx, sy, sz, mat, rot_g=(0, 0, 0), bevel=0.0, uv_scale=0.35):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g2b(gx, gy, gz))
    obj = bpy.context.active_object
    obj.scale = (sx, sz, sy)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", 'BEVEL')
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.rotation_euler = Euler((rot_g[0], -rot_g[2], rot_g[1]), 'XYZ')
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    obj.data.materials.append(mat)
    assign_box_uv(obj, uv_scale)
    return obj

def add_cyl(gx, gy, gz, radius_b, radius_t, height, segs, mat, axis='Y', rot_g=(0, 0, 0), uv_scale=0.4):
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=radius_b, radius2=radius_t, depth=height, location=(0, 0, 0))
    obj = bpy.context.active_object
    if axis == 'X':
        obj.rotation_euler = Euler((0, math.pi * 0.5, 0), 'XYZ')
    elif axis == 'Z':
        obj.rotation_euler = Euler((math.pi * 0.5, 0, 0), 'XYZ')
    # axis 'Y' in Godot = Z in Blender (default cone orientation!)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    obj.rotation_euler = Euler((rot_g[0], -rot_g[2], rot_g[1]), 'XYZ')
    obj.location = g2b(gx, gy, gz)
    obj.data.materials.append(mat)
    assign_box_uv(obj, uv_scale)
    return obj

def add_beam(p1_g, p2_g, width, depth, mat):
    a = Vector(g2b(*p1_g))
    b = Vector(g2b(*p2_g))
    diff = b - a
    length = diff.length
    if length < 0.01:
        return None
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(a + b) * 0.5)
    obj = bpy.context.active_object
    obj.scale = (width, depth, length)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_mode = 'QUATERNION'
    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(diff.normalized())
    obj.data.materials.append(mat)
    assign_box_uv(obj, 0.4)
    return obj

def join_and_export(filename):
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    if not objs:
        return
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_materials='EXPORT',
        export_texcoords=True,
        export_normals=True,
        export_yup=True,
    )
    print(f"EXPORTED {filename} ({os.path.getsize(out_path)} bytes)")

def wheel(gx, gy, gz, outer_r, width, mat_tire, mat_rim, mat_hub):
    add_cyl(gx, gy, gz, outer_r, outer_r, width, 20, mat_tire, axis='X')
    sign = 1.0 if gx >= 0 else -1.0
    add_cyl(gx + sign * (width * 0.5 + 0.015), gy, gz, outer_r * 0.56, outer_r * 0.56, 0.06, 16, mat_rim, axis='X')
    add_cyl(gx + sign * (width * 0.5 + 0.05), gy, gz, outer_r * 0.24, outer_r * 0.24, 0.09, 10, mat_hub, axis='X')
    for j in range(6):
        a = j * math.tau / 6.0
        add_cyl(gx + sign * (width * 0.5 + 0.055), gy + math.sin(a) * outer_r * 0.38, gz + math.cos(a) * outer_r * 0.38, 0.035, 0.035, 0.05, 6, mat_hub, axis='X')

# ============================================================
# 1. QUARRY ASSETS
# ============================================================
def build_quarry_truck():
    # Cab + Chassis + 6 heavy mining wheels (front = -Z)
    clear_scene()
    m_yellow = make_mat("QYellow", "#f0a925", roughness=0.45, metallic=0.15, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.5)
    m_coal = make_mat("QCoal", "#252c31", roughness=0.65, metallic=0.35)
    m_steel = make_mat("QSteel", "#7e8a90", roughness=0.42, metallic=0.72)
    m_tire = make_mat("QTire", "#181d21", roughness=0.92, metallic=0.05)
    m_glass = make_mat("QGlass", "#264857", roughness=0.08, metallic=0.3)
    m_lamp = make_mat("QLamp", "#fff0be", roughness=0.15, emission="#ffe49c", emission_strength=3.5)
    m_tail = make_mat("QTail", "#d93426", roughness=0.25, emission="#ff3b28", emission_strength=2.0)

    # Heavy frame rails
    for sx in [-0.72, 0.72]:
        add_box(sx, 0.85, 0.0, 0.28, 0.42, 6.75, m_coal, bevel=0.03)
    add_box(0, 0.86, 0.0, 1.85, 0.28, 6.3, m_coal)
    # Armored mining cab (offset left/center modern dump truck look!)
    add_box(0, 1.56, -2.05, 2.76, 1.04, 2.42, m_yellow, bevel=0.06)
    # Engine grille & recessed bumper
    add_box(0, 1.02, -3.38, 2.95, 0.42, 0.28, m_steel, bevel=0.03)
    add_box(0, 1.48, -3.28, 1.55, 0.68, 0.08, m_coal)
    for gi in range(5):
        add_box(0, 1.24 + gi * 0.12, -3.33, 1.44, 0.04, 0.04, m_steel)
    # Upper cab greenhouse & sloped windshield
    add_box(0, 2.48, -2.00, 2.58, 0.96, 2.15, m_yellow, bevel=0.05)
    add_box(0, 2.46, -3.09, 2.26, 0.68, 0.07, m_glass)
    for sx in [-1.31, 1.31]:
        add_box(sx, 2.46, -2.05, 0.07, 0.66, 1.55, m_glass)
        # Side mirrors + ladder steps + fenders + vertical exhaust
        add_box(sx * 1.18, 2.38, -2.85, 0.14, 0.48, 0.12, m_coal)
        add_beam((sx * 1.02, 2.56, -2.85), (sx * 1.18, 2.56, -2.85), 0.05, 0.05, m_steel)
        add_box(sx * 1.06, 1.16, -2.18, 0.56, 0.14, 1.56, m_yellow)
        add_box(sx * 1.08, 0.68, -1.25, 0.28, 0.72, 0.36, m_steel)
        add_cyl(sx * 0.94, 2.35, -0.78, 0.09, 0.09, 2.1, 12, m_steel, axis='Y')
        add_cyl(sx * 0.94, 3.45, -0.78, 0.11, 0.11, 0.18, 12, m_coal, axis='Y')
        # Headlights & amber warning beacon
        add_box(sx * 0.78, 1.38, -3.32, 0.38, 0.22, 0.08, m_lamp)
        add_box(sx * 0.85, 1.02, 3.38, 0.42, 0.18, 0.08, m_tail)
    # Cab roof visor & amber strobe
    add_box(0, 3.00, -2.05, 2.74, 0.16, 2.34, m_yellow, bevel=0.04)
    add_cyl(0, 3.22, -2.15, 0.14, 0.12, 0.26, 12, make_mat("QBeacon", "#ffaa22", emission="#ff9911", emission_strength=4.0))
    # 6 big deep-tread mining wheels
    for sx in [-1.32, 1.32]:
        for wz in [-2.12, 1.08, 2.52]:
            wheel(sx, 0.66, wz, 0.66, 0.48, m_tire, m_yellow, m_coal)
    join_and_export("quarry_truck_cab.glb")

    # Separate hinged dump bed pivoted at (0, 0, 0) = rear hinge axle (local front = -Z)!
    clear_scene()
    m_yellow = make_mat("QBedY", "#e8a020", roughness=0.52, metallic=0.18, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.45)
    m_steel = make_mat("QBedS", "#535b61", roughness=0.58, metallic=0.65)
    m_rust = make_mat("QBedR", "#82452f", roughness=0.82, metallic=0.25)
    # Floor (extends from z=0 to z=-4.15)
    add_box(0, 0.0, -2.08, 3.02, 0.22, 4.18, m_steel, bevel=0.02)
    for rz in [-0.5, -1.3, -2.1, -2.9, -3.7]:
        add_box(0, -0.14, rz, 2.95, 0.14, 0.18, m_steel)
    # Front bulkhead + angled rock-shield canopy visor over cab
    add_box(0, 0.78, -4.08, 3.04, 1.56, 0.22, m_yellow, bevel=0.03)
    add_box(0, 1.62, -4.72, 3.06, 0.18, 1.35, m_yellow, bevel=0.02)
    # Ribbed side walls
    for sx in [-1.44, 1.44]:
        add_box(sx, 0.72, -2.05, 0.18, 1.32, 4.14, m_yellow, bevel=0.02)
        add_box(sx, 1.42, -2.05, 0.24, 0.14, 4.22, m_steel)
        for rz in [-0.4, -1.25, -2.1, -2.95, -3.8]:
            add_box(sx + (0.12 if sx > 0 else -0.12), 0.72, rz, 0.12, 1.28, 0.14, m_steel)
        # Inner wear liner
        add_box(sx - (0.10 if sx > 0 else -0.10), 0.68, -2.05, 0.04, 1.15, 3.9, m_rust)
    join_and_export("quarry_truck_bed.glb")

def build_quarry_shredder():
    clear_scene()
    m_coal = make_mat("SCoal", "#242c33", roughness=0.58, metallic=0.55)
    m_steel = make_mat("SSteel", "#7b858b", roughness=0.45, metallic=0.72)
    m_rust = make_mat("SRust", "#9e462d", roughness=0.68, metallic=0.32, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.4)
    m_yellow = make_mat("SYellow", "#f2ae2e", roughness=0.48, metallic=0.18)
    m_rubber = make_mat("SRub", "#1b2024", roughness=0.92)
    # Main H-frame legs spanning open 6.2×6.2 m drop pit (y=0 at apron level!)
    for sx in [-3.4, 3.4]:
        for sz in [-3.4, 3.4]:
            add_box(sx, 2.8, sz, 0.56, 6.4, 0.56, m_coal, bevel=0.03)
            add_box(sx, 0.12, sz, 1.1, 0.24, 1.1, m_steel)
    # Diagonal X-bracing trusses
    for sx in [-3.4, 3.4]:
        add_beam((sx, 0.5, -3.2), (sx, 5.4, 3.2), 0.18, 0.18, m_steel)
        add_beam((sx, 0.5, 3.2), (sx, 5.4, -3.2), 0.18, 0.18, m_steel)
        add_beam((sx, 5.6, -3.4), (sx, 5.6, 3.4), 0.42, 0.42, m_coal)
    add_beam((-3.4, 5.6, -3.4), (3.4, 5.6, -3.4), 0.42, 0.42, m_coal)
    add_beam((-3.4, 5.6, 3.4), (3.4, 5.6, 3.4), 0.42, 0.42, m_coal)
    # Sloped wide steel hopper funnel open on WEST face (-X) for dump truck backing!
    add_box(0, 1.45, -3.15, 6.6, 2.85, 0.32, m_rust, rot_g=(0.28, 0, 0), bevel=0.02)
    add_box(0, 1.45, 3.15, 6.6, 2.85, 0.32, m_rust, rot_g=(-0.28, 0, 0), bevel=0.02)
    add_box(3.15, 1.55, 0.0, 0.32, 3.0, 6.5, m_rust, rot_g=(0, 0, -0.22), bevel=0.02)
    # Yellow rim ribs & hazard west truck bumper rail
    add_box(-3.35, 0.45, 0.0, 0.54, 0.9, 7.2, m_yellow, bevel=0.04)
    for sz in [-2.6, -1.3, 0.0, 1.3, 2.6]:
        add_box(-3.63, 0.45, sz, 0.06, 0.88, 0.45, m_coal)
    # Catwalk railing + ladder on north side
    add_box(0, 2.95, -4.15, 7.2, 0.14, 1.2, m_steel)
    for rx in [-3.4, -1.7, 0.0, 1.7, 3.4]:
        add_box(rx, 3.55, -4.72, 0.08, 1.15, 0.08, m_yellow)
    add_box(0, 4.10, -4.72, 7.2, 0.08, 0.08, m_yellow)
    for lr in range(8):
        add_box(-3.9, 0.4 + lr * 0.42, -3.9, 0.55, 0.06, 0.06, m_yellow)
    # Heavy drive motor housing & gearbox on south side
    add_box(0.0, 0.65, 4.15, 2.6, 1.4, 1.5, m_coal, bevel=0.04)
    add_cyl(1.8, 0.8, 4.15, 0.58, 0.58, 1.4, 16, m_yellow, axis='X')
    # Inclined steel ore discharge conveyor belt leaving east pit toward gravel pile
    conv_a = (2.5, -1.8, 0.0)
    conv_b = (16.5, 4.8, 0.0)
    add_beam(conv_a, conv_b, 1.85, 0.35, m_rubber)
    for side in [-1.08, 1.08]:
        add_beam((conv_a[0], conv_a[1] + 0.15, side), (conv_b[0], conv_b[1] + 0.15, side), 0.16, 0.48, m_yellow)
        add_beam((9.5, -3.6, side), (9.5, 1.4, side), 0.24, 0.24, m_coal)
        add_beam((15.0, -3.6, side), (15.0, 4.1, side), 0.24, 0.24, m_coal)
    add_cyl(16.6, 4.85, 0.0, 0.45, 0.45, 2.3, 14, m_steel, axis='Z')
    join_and_export("quarry_shredder.glb")

def build_quarry_excavator():
    clear_scene()
    m_y = make_mat("EYel", "#eea522", roughness=0.45, metallic=0.18, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.5)
    m_c = make_mat("ECoal", "#242b30", roughness=0.68, metallic=0.45)
    m_s = make_mat("ESteel", "#859096", roughness=0.35, metallic=0.8)
    m_g = make_mat("EGlass", "#264857", roughness=0.08, metallic=0.3)
    # Tracked undercarriage
    for sx in [-1.35, 1.35]:
        add_box(sx, 0.52, 0.0, 0.72, 0.92, 4.8, m_c, bevel=0.18)
        for wz in [-2.0, 2.0]:
            add_cyl(sx, 0.52, wz, 0.48, 0.48, 0.76, 14, m_c, axis='X')
    add_box(0, 0.78, 0.0, 2.2, 0.44, 2.4, m_c)
    add_cyl(0, 1.15, 0.0, 1.05, 1.05, 0.35, 18, m_s)
    # Upper revolving body & counterweight + operator cab
    add_box(0, 1.98, 0.55, 2.65, 1.38, 3.6, m_y, bevel=0.06)
    add_box(0, 1.95, 2.35, 2.62, 1.28, 0.78, m_c, bevel=0.08)
    add_box(-0.92, 2.62, -0.78, 1.05, 1.48, 1.55, m_y, bevel=0.04)
    add_box(-0.92, 2.74, -1.58, 0.88, 1.02, 0.06, m_g)
    add_box(-1.46, 2.74, -0.78, 0.06, 0.98, 1.28, m_g)
    # Articulated boom, hydraulic rams, stick & toothed bucket
    add_beam((0.4, 2.0, -0.6), (0.4, 5.4, -3.6), 0.52, 0.62, m_y)
    add_beam((0.4, 5.4, -3.6), (0.4, 6.2, -5.8), 0.48, 0.54, m_y)
    add_beam((0.4, 1.55, -1.3), (0.4, 4.1, -2.55), 0.14, 0.14, m_s)
    add_beam((0.4, 6.2, -5.8), (0.4, 2.6, -6.9), 0.38, 0.42, m_y)
    add_box(0.4, 1.95, -6.65, 1.55, 1.15, 1.25, m_c, rot_g=(0.55, 0, 0), bevel=0.04)
    for tx in [-0.55, -0.18, 0.18, 0.55]:
        add_box(0.4 + tx, 1.38, -6.05, 0.12, 0.18, 0.36, m_s, rot_g=(0.35, 0, 0))
    join_and_export("quarry_excavator.glb")

def build_quarry_silo():
    clear_scene()
    m_s = make_mat("SiSteel", "#8b9296", roughness=0.45, metallic=0.68, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.35)
    m_c = make_mat("SiCoal", "#252c31", roughness=0.68, metallic=0.5)
    m_y = make_mat("SiYel", "#f2ae2e", roughness=0.48)
    for sx in [-2.0, 2.0]:
        for sz in [-2.0, 2.0]:
            add_box(sx, 2.1, sz, 0.34, 4.2, 0.34, m_c)
    add_cyl(0, 4.2, 0, 2.65, 0.65, 2.8, 20, m_s)
    add_cyl(0, 8.8, 0, 2.65, 2.65, 6.4, 20, m_s)
    add_cyl(0, 12.6, 0, 2.75, 0.25, 1.2, 20, m_y)
    for ry in [5.6, 7.6, 9.6, 11.6]:
        add_cyl(0, ry, 0, 2.72, 2.72, 0.16, 20, m_c)
    # Side ladder cage
    for lr in range(22):
        add_box(0, 0.5 + lr * 0.52, 2.82, 0.52, 0.06, 0.06, m_y)
    for lx in [-0.28, 0.28]:
        add_box(lx, 6.2, 2.82, 0.07, 12.0, 0.07, m_y)
    join_and_export("quarry_silo.glb")

def build_ore_boulder():
    clear_scene()
    m_ore = make_mat("OreRock", "#937c5e", roughness=0.92, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.8)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.48, location=(0, 0, 0))
    obj = bpy.context.active_object
    rng = random.Random(42)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        v.co.x *= rng.uniform(0.78, 1.28)
        v.co.y *= rng.uniform(0.72, 1.18)
        v.co.z *= rng.uniform(0.78, 1.25)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.append(m_ore)
    assign_box_uv(obj, 0.9)
    join_and_export("quarry_ore.glb")

def build_quarry_rocks():
    # Sculpted jagged stratified rock cliff slab to line quarry benches!
    clear_scene()
    m_rock = make_mat("QCliffRock", "#8e7b63", roughness=0.94, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.18)
    m_strata = make_mat("QCliffDark", "#6b5a47", roughness=0.95, tex_file="concrete_wall_007_diff.jpg", uv_scale=0.16)
    rng = random.Random(77)
    for i in range(3):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(i * 5.2 - 5.2, 0, 0))
        obj = bpy.context.active_object
        obj.scale = (6.2, 5.2, 6.0)
        bpy.ops.object.transform_apply(scale=True)
        sub = obj.modifiers.new("Sub", 'SUBSURF')
        sub.levels = 2
        sub.subdivision_type = 'SIMPLE'
        bpy.ops.object.modifier_apply(modifier=sub.name)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        for v in bm.verts:
            v.co.x += rng.uniform(-0.7, 0.7)
            v.co.y += rng.uniform(-0.9, 0.9)
            v.co.z += rng.uniform(-0.4, 0.4)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.materials.append(m_rock if i != 1 else m_strata)
        assign_box_uv(obj, 0.22)
    join_and_export("quarry_cliff_cluster.glb")

# ============================================================
# 2. LOGGER ASSETS
# ============================================================
def build_logger_truck():
    clear_scene()
    m_green = make_mat("LGreen", "#355e3b", roughness=0.52, metallic=0.14, tex_file="green_metal_rust_diff.jpg", uv_scale=0.5)
    m_wood = make_mat("LWood", "#875c36", roughness=0.84, tex_file="weathered_plank_siding_diff.jpg", uv_scale=0.5)
    m_coal = make_mat("LCoal", "#22292e", roughness=0.68, metallic=0.35)
    m_steel = make_mat("LSteel", "#7e8a90", roughness=0.4, metallic=0.72)
    m_tire = make_mat("LTire", "#171b1f", roughness=0.92)
    m_glass = make_mat("LGlass", "#264857", roughness=0.08, metallic=0.3)
    m_lamp = make_mat("LLamp", "#ffeaa6", emission="#ffda75", emission_strength=3.5)

    for sx in [-0.68, 0.68]:
        add_box(sx, 0.76, 0.0, 0.22, 0.34, 7.1, m_coal)
    add_box(0, 1.08, 1.25, 2.75, 0.22, 4.65, m_wood, bevel=0.02)
    for sx in [-1.32, 1.32]:
        add_box(sx, 1.48, 1.25, 0.14, 0.72, 4.65, m_wood)
        for rz in [-0.8, 0.2, 1.2, 2.2, 3.2]:
            add_box(sx + (0.09 if sx > 0 else -0.09), 1.68, rz, 0.11, 1.15, 0.12, m_coal)
        add_box(sx * 0.94, 1.42, -1.65, 0.12, 0.12, 0.9, m_coal)
        add_cyl(sx * 0.85, 2.25, -1.05, 0.07, 0.07, 1.8, 10, m_steel)
        add_cyl(sx * 0.82, 1.34, -3.48, 0.19, 0.19, 0.09, 14, m_lamp, axis='Z')
        add_box(sx * 1.12, 2.22, -2.5, 0.12, 0.38, 0.09, m_coal)
    # Ural-style rounded hood cab (front = -Z)
    add_box(0, 1.48, -2.85, 1.68, 0.92, 1.35, m_green, bevel=0.08)
    add_box(0, 1.42, -3.52, 1.38, 0.65, 0.08, m_coal)
    for gi in range(5):
        add_box(-0.48 + gi * 0.24, 1.42, -3.57, 0.06, 0.56, 0.04, m_steel)
    add_box(0, 0.98, -3.48, 2.65, 0.32, 0.28, m_coal, bevel=0.03)
    add_box(0, 1.86, -1.78, 2.48, 1.56, 1.68, m_green, bevel=0.07)
    add_box(0, 2.18, -2.63, 2.12, 0.62, 0.07, m_glass)
    for sx in [-1.26, 1.26]:
        add_box(sx, 2.18, -1.78, 0.06, 0.58, 1.15, m_glass)
        add_box(sx * 0.94, 1.05, -2.8, 0.48, 0.12, 1.15, m_green)
    for sx in [-1.22, 1.22]:
        for wz in [-2.35, 0.72, 2.38]:
            wheel(sx, 0.58, wz, 0.58, 0.42, m_tire, m_green, m_coal)
    join_and_export("logger_truck.glb")

def build_logger_debarker():
    clear_scene()
    m_blue = make_mat("DBlue", "#285873", roughness=0.52, metallic=0.32, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.5)
    m_yellow = make_mat("DYel", "#e8a522", roughness=0.48, metallic=0.2)
    m_coal = make_mat("DCoal", "#232a30", roughness=0.65, metallic=0.55)
    m_steel = make_mat("DSteel", "#8c969c", roughness=0.38, metallic=0.78)
    m_red = make_mat("DRed", "#c93829", roughness=0.35, emission="#ff3322", emission_strength=1.5)
    # Bolted open steel leg stand
    for lx in [-1.15, 1.15]:
        for lz in [-2.35, 0.0, 2.35]:
            add_box(lx, 0.48, lz, 0.24, 0.96, 0.24, m_coal)
            add_box(lx, 0.06, lz, 0.46, 0.12, 0.46, m_steel)
        add_box(lx, 0.98, 0.0, 0.26, 0.24, 5.1, m_blue, bevel=0.02)
        add_box(lx, 1.38, 0.0, 0.18, 0.52, 4.9, m_steel)
        add_box(lx, 1.66, 0.0, 0.24, 0.10, 4.95, m_yellow)
    # Central rotary debarking ring drum housing!
    add_box(0, 1.72, 0.0, 2.85, 1.65, 1.15, m_blue, bevel=0.05)
    for sz in [-0.62, 0.62]:
        add_cyl(0, 1.55, sz, 0.72, 0.72, 0.22, 18, m_yellow, axis='Z')
        add_cyl(0, 1.55, sz + (0.08 if sz > 0 else -0.08), 0.52, 0.52, 0.18, 16, m_coal, axis='Z')
    # Electric drive motor + belt guard + operator console
    add_cyl(-1.72, 1.48, 0.0, 0.44, 0.44, 1.05, 16, m_coal, axis='Z')
    add_box(-1.68, 1.48, -0.58, 0.62, 0.58, 0.22, m_yellow)
    add_box(1.62, 1.35, 0.95, 0.55, 0.85, 0.48, m_steel, bevel=0.02)
    add_box(1.62, 1.82, 0.95, 0.16, 0.16, 0.16, m_red)
    join_and_export("logger_debarker.glb")

def build_logger_sawmill():
    clear_scene()
    m_org = make_mat("SOrg", "#cc5523", roughness=0.52, metallic=0.25, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.5)
    m_coal = make_mat("SCoal", "#22292e", roughness=0.65, metallic=0.55)
    m_steel = make_mat("SSteel", "#8a949a", roughness=0.38, metallic=0.8)
    m_yellow = make_mat("SYel", "#f2ae2e", roughness=0.45, metallic=0.18)
    # Long carriage frame & feed rails
    for lx in [-1.22, 1.22]:
        for lz in [-2.4, 0.0, 2.4]:
            add_box(lx, 0.48, lz, 0.24, 0.96, 0.24, m_coal)
            add_box(lx, 0.06, lz, 0.46, 0.12, 0.46, m_steel)
        add_box(lx, 0.98, 0.0, 0.26, 0.26, 5.4, m_steel)
        add_box(lx * 0.72, 1.15, 0.0, 0.12, 0.12, 5.3, m_org)
    # Transverse cross-ties
    for lz in [-2.1, -1.05, 0.0, 1.05, 2.1]:
        add_box(0, 1.02, lz, 2.45, 0.12, 0.18, m_coal)
    # Heavy saw head gantry + shroud + sawdust cyclone pipe
    for sx in [-1.32, 1.32]:
        add_box(sx, 1.98, 0.0, 0.34, 1.95, 0.68, m_org, bevel=0.03)
    add_box(0, 2.86, 0.0, 3.06, 0.42, 0.88, m_coal, bevel=0.03)
    add_box(0, 2.38, 0.0, 2.25, 0.45, 0.72, m_yellow, bevel=0.02)
    add_cyl(1.78, 1.48, 0.0, 0.48, 0.48, 1.15, 16, m_coal, axis='Z')
    # Dust extraction duct rising from saw shroud
    add_cyl(1.22, 3.45, 0.45, 0.22, 0.22, 1.6, 12, m_steel)
    add_cyl(1.22, 4.15, 0.45, 0.48, 0.18, 0.85, 12, m_org)
    join_and_export("logger_sawmill.glb")

def build_logger_timber_and_axe():
    # Barked log (3.3 m along Z, clean UV bark!)
    clear_scene()
    m_bark = make_mat("LogBark", "#7a5234", roughness=0.92, tex_file="pine_bark_diff.jpg", uv_scale=0.8)
    m_end = make_mat("LogEnd", "#c8a87a", roughness=0.84, tex_file="wood_floor_worn_diff.jpg", uv_scale=0.9)
    add_cyl(0, 0, 0, 0.26, 0.24, 3.3, 14, m_bark, axis='Z')
    for sz in [-1.66, 1.66]:
        add_cyl(0, 0, sz, 0.24, 0.24, 0.04, 14, m_end, axis='Z')
    join_and_export("logger_log_bark.glb")

    # Peeled log
    clear_scene()
    m_peel = make_mat("LogPeel", "#dfb985", roughness=0.78, tex_file="wood_floor_worn_diff.jpg", uv_scale=0.8)
    add_cyl(0, 0, 0, 0.23, 0.22, 3.25, 14, m_peel, axis='Z')
    join_and_export("logger_log_peeled.glb")

    # Sawn timber beam
    clear_scene()
    m_beam = make_mat("BeamWood", "#e8cb96", roughness=0.72, tex_file="weathered_plank_siding_diff.jpg", uv_scale=0.7)
    add_box(0, 0, 0, 0.34, 0.24, 3.15, m_beam, bevel=0.025)
    join_and_export("logger_beam.glb")

    # Lumberjack axe
    clear_scene()
    m_h = make_mat("AxeHandle", "#966538", roughness=0.78, tex_file="wood_floor_worn_diff.jpg", uv_scale=0.8)
    m_head = make_mat("AxeHead", "#c23928", roughness=0.45, metallic=0.65)
    m_edge = make_mat("AxeEdge", "#c5cfd4", roughness=0.22, metallic=0.92)
    add_box(0, 0, 0, 0.042, 0.78, 0.056, m_h, bevel=0.01)
    add_box(0, 0.32, -0.06, 0.048, 0.14, 0.22, m_head, bevel=0.008)
    add_box(0, 0.32, -0.18, 0.028, 0.22, 0.06, m_edge, bevel=0.005)
    join_and_export("logger_axe.glb")

# ============================================================
# 3. STORM ASSETS
# ============================================================
def build_storm_buoy(filename, hex_col, emit_hex):
    clear_scene()
    m_col = make_mat("BCol", hex_col, roughness=0.48, metallic=0.35, tex_file="rusty_painted_metal_diff.jpg", uv_scale=0.5)
    m_dark = make_mat("BDark", "#22292e", roughness=0.65, metallic=0.5)
    m_lamp = make_mat("BLamp", emit_hex, emission=emit_hex, emission_strength=4.5)
    # Deep submerged ballast skirt (-2.8 m to +0.2 m) so buoys NEVER float in mid-air over wave troughs!
    add_cyl(0, -1.35, 0, 0.72, 1.38, 2.9, 16, m_dark)
    add_cyl(0, 0.55, 0, 1.42, 1.42, 1.05, 16, m_col)
    add_cyl(0, 1.12, 0, 1.52, 1.18, 0.18, 16, m_dark)
    # Steel lattice tower legs
    for i in range(4):
        a = i * math.pi * 0.5 + math.pi * 0.25
        add_beam((math.cos(a) * 1.02, 1.15, math.sin(a) * 1.02), (math.cos(a) * 0.38, 4.15, math.sin(a) * 0.38), 0.12, 0.12, m_col)
    for ry in [2.2, 3.2, 4.1]:
        t = (ry - 1.15) / 3.0
        r = 1.02 * (1 - t) + 0.38 * t
        for i in range(4):
            a0 = i * math.pi * 0.5 + math.pi * 0.25
            a1 = (i + 1) * math.pi * 0.5 + math.pi * 0.25
            add_beam((math.cos(a0) * r, ry, math.sin(a0) * r), (math.cos(a1) * r, ry, math.sin(a1) * r), 0.09, 0.09, m_col)
    # Top beacon cage & glowing dome
    add_cyl(0, 4.48, 0, 0.44, 0.44, 0.56, 12, m_lamp)
    add_cyl(0, 4.84, 0, 0.52, 0.22, 0.22, 12, m_dark)
    join_and_export(filename)

def build_storm_lighthouse():
    clear_scene()
    m_white = make_mat("LHWhite", "#efe7d6", roughness=0.72, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.35)
    m_red = make_mat("LHRed", "#be3728", roughness=0.68, tex_file="painted_plaster_wall_diff.jpg", uv_scale=0.35)
    m_stone = make_mat("LHStone", "#5f6568", roughness=0.9, tex_file="concrete_wall_007_diff.jpg", uv_scale=0.3)
    m_iron = make_mat("LHIron", "#1d242a", roughness=0.5, metallic=0.72)
    m_copper = make_mat("LHCop", "#35665e", roughness=0.42, metallic=0.62)
    m_glass = make_mat("LHGlass", "#ffe596", roughness=0.1, emission="#ffd973", emission_strength=4.5)
    # Wide stone foundation plinth
    add_cyl(0, 1.5, 0, 5.2, 4.8, 3.0, 18, m_stone)
    # Tapered red/white striped lighthouse tower
    for i in range(6):
        r0 = 4.35 - i * 0.36
        r1 = 4.35 - (i + 1) * 0.36
        add_cyl(0, 3.0 + i * 3.8 + 1.9, 0, r0, r1, 3.82, 20, m_white if i % 2 == 0 else m_red)
    # Flared stone gallery deck + iron balustrade railing
    add_cyl(0, 26.2, 0, 2.35, 3.25, 0.9, 20, m_stone)
    add_cyl(0, 26.8, 0, 3.35, 3.35, 0.25, 20, m_iron)
    for i in range(16):
        a = i * math.tau / 16.0
        add_box(math.cos(a) * 3.15, 27.6, math.sin(a) * 3.15, 0.1, 1.45, 0.1, m_iron)
    add_cyl(0, 28.35, 0, 3.2, 3.2, 0.12, 20, m_iron)
    # Glazed lantern room & copper dome roof
    add_cyl(0, 29.8, 0, 2.05, 2.05, 2.8, 16, m_glass)
    add_cyl(0, 31.8, 0, 2.35, 0.2, 1.5, 16, m_copper)
    add_cyl(0, 33.1, 0, 0.16, 0.08, 1.3, 10, m_iron)
    join_and_export("storm_lighthouse.glb")

def build_storm_sea_stack(filename, seed_val, base_r, height):
    clear_scene()
    m_rock = make_mat("StRock", "#465056", roughness=0.92, tex_file="concrete_wall_004_diff.jpg", uv_scale=0.14)
    m_moss = make_mat("StMoss", "#3c5140", roughness=0.95, tex_file="grass_ground_diff.jpg", uv_scale=0.2)
    rng = random.Random(seed_val)
    bm = bmesh.new()
    rings = 8
    segs = 14
    grid = []
    for r in range(rings + 1):
        t = r / rings
        pts = []
        for s in range(segs):
            a = s * math.tau / segs
            rad = base_r * (1.22 - t * 0.72 if t < 0.78 else (1.0 - t) * 2.15 + 0.14)
            jag = rng.uniform(0.74, 1.24)
            gx = math.cos(a) * rad * jag
            gz = math.sin(a) * rad * jag
            gy = -4.2 + t * (height + 4.2) + (rng.uniform(-0.8, 1.2) if r > 0 else 0.0)
            pts.append(bm.verts.new(g2b(gx, gy, gz)))
        grid.append(pts)
    for r in range(rings):
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((grid[r][s], grid[r][sn], grid[r + 1][sn], grid[r + 1][s]))
    peak = bm.verts.new(g2b(rng.uniform(-1.0, 1.0), height + rng.uniform(1.0, 2.5), rng.uniform(-1.0, 1.0)))
    for s in range(segs):
        sn = (s + 1) % segs
        bm.faces.new((grid[rings][s], grid[rings][sn], peak))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(filename)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(filename, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_rock)
    obj.data.materials.append(m_moss)
    for poly in obj.data.polygons:
        if poly.normal.z > 0.62 and poly.center.z > height * 0.62:
            poly.material_index = 1
    assign_box_uv(obj, 0.12)
    join_and_export(filename)

def build_storm_port_crane():
    clear_scene()
    m_y = make_mat("PCYel", "#e29a24", roughness=0.48, metallic=0.25)
    m_c = make_mat("PCCoal", "#242c33", roughness=0.65, metallic=0.55)
    m_s = make_mat("PCSteel", "#7b868c", roughness=0.42, metallic=0.72)
    for sx in [-4.0, 4.0]:
        for sz in [-4.0, 4.0]:
            add_beam((sx, 0, sz), (sx * 0.85, 16, sz * 0.85), 0.72, 0.72, m_y)
        add_beam((sx, 0, -4.0), (sx, 0, 4.0), 0.9, 1.1, m_c)
        add_beam((sx * 0.85, 16, -3.4), (sx * 0.85, 16, 3.4), 0.65, 0.65, m_y)
    # Long seaward gantry boom overhanging the pier
    add_box(0, 17.0, 0, 8.2, 2.0, 7.6, m_y, bevel=0.05)
    add_beam((-12.0, 17.2, -1.6), (12.0, 17.2, -1.6), 0.75, 0.75, m_y)
    add_beam((-12.0, 17.2, 1.6), (12.0, 17.2, 1.6), 0.75, 0.75, m_y)
    add_beam((-12.0, 17.2, 0.0), (0.0, 26.0, 0.0), 0.24, 0.24, m_s)
    add_beam((12.0, 17.2, 0.0), (0.0, 26.0, 0.0), 0.24, 0.24, m_s)
    add_beam((0.0, 18.0, 0.0), (0.0, 26.0, 0.0), 0.68, 0.68, m_c)
    join_and_export("storm_port_crane.glb")

if __name__ == "__main__":
    build_quarry_truck()
    build_quarry_shredder()
    build_quarry_excavator()
    build_quarry_silo()
    build_ore_boulder()
    build_quarry_rocks()
    build_logger_truck()
    build_logger_debarker()
    build_logger_sawmill()
    build_logger_timber_and_axe()
    build_storm_buoy("storm_buoy_red.glb", "#cc3426", "#ff3b28")
    build_storm_buoy("storm_buoy_green.glb", "#28995a", "#30f095")
    build_storm_lighthouse()
    build_storm_sea_stack("storm_stack_a.glb", 101, 1.0, 1.9)
    build_storm_sea_stack("storm_stack_b.glb", 202, 1.0, 1.45)
    build_storm_port_crane()
    print("ALL_BLENDER_ASSETS_EXPORTED")
