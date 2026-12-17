# SPDX-License-Identifier: 0BSD
"""Offline Blender host. Import one checked Studio package into a new blend file."""
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

VIEWS = {"Front": 0, "Side": 90, "Back": 180, "ThreeQuarter": 45}
PARTS = ("Whole", "Body", "Clothes", "Hair", "Accessories")
CHAINS = [["pelvis", "waist", "neck", "head"]]
for side in ("left-", "right-"):
    CHAINS.append(["neck", side+"shoulder", side+"elbow", side+"wrist"])
    CHAINS.append(["pelvis", side+"hip", side+"knee", side+"ankle"])


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def checked(folder, version):
    data = json.loads((folder / "Planes.json").read_text(encoding="utf-8"))
    require(data["schema"] == 1 and 100 <= data["heightMM"] <= 10000, "Unsupported scale")
    require(sha(version / "Character.json") == data["character"], "Wrong source version")
    source = json.loads((version / "Character.json").read_text(encoding="utf-8"))
    for name, yaw in VIEWS.items():
        v = data["views"][name]
        original = source["views"][name]
        for suffix, key in (("genart", "drawing"), ("png", "preview"),
                            ("gasguides", "guides"), ("gaslook", "look")):
            path = version / (name+"."+suffix)
            require((sha(path) if path.exists() else None) == original[key], str(path))
        w, h = v["page"]
        m = v["metersPerPixel"]
        require(w > 0 and h > 0 and max(w, h) <= 8192 and v["page"] == original["page"], name)
        require(v["joints"] == original["joints"] and len(v["joints"]) == 16, name)
        require(v["axis"] == w / 2 and v["yaw"] == yaw and 0 <= v["crown"] < v["ground"] <= h
                and math.isclose((v["ground"]-v["crown"])*m*1000, data["heightMM"], rel_tol=1e-5), name)
        for part in PARTS:
            path = folder / (name+"-"+part+".png")
            require(sha(path) == v["plates"][part]["sha256"], str(path))
    return data


def linear(channel):
    c = int(channel, 16) / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_materials(view):
    for key, swatch in view["materials"].items():
        rgb = swatch["rgb"]
        finish = swatch["finish"]
        require(key == rgb+"-"+finish and len(rgb) == 6, key)
        if key in bpy.data.materials:
            continue
        mat = bpy.data.materials.new(key)
        mat.use_fake_user = True
        mat.diffuse_color = [linear(rgb[i:i+2]) for i in (0, 2, 4)] + [1]
        mat["studio_finish"] = finish
        mat["studio_rgb"] = rgb
        mat.metallic = float(finish == "metal")


def make_view(folder, data, name):
    v = data["views"][name]
    w, h = v["page"]
    m = v["metersPerPixel"]
    theta = math.radians(v["yaw"])
    right = Vector((math.cos(theta), math.sin(theta), 0))
    up = Vector((0, 0, 1))
    normal = right.cross(up)
    rotation = Matrix((right, up, normal)).transposed().to_quaternion()

    def point(x, y):
        return right*((x-v["axis"])*m) + up*((v["ground"]-y)*m)

    center = point(w/2, h/2)
    span = max(w, h)*m
    scene = bpy.data.scenes.new("Studio "+name)
    scene["studio_sha256"] = data["character"]
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.resolution_percentage = 100

    def add(label, location, block=None):
        obj = bpy.data.objects.new(name+" "+label, block)
        scene.collection.objects.link(obj)
        obj.location = location
        return obj

    camera = bpy.data.cameras.new(name)
    camera.type = "ORTHO"
    camera.ortho_scale = span
    camera.clip_start = 0.001
    camera.clip_end = span*6
    scene.camera = add("Camera", center+normal*span*2, camera)
    scene.camera.rotation_euler = rotation.to_euler()
    for part in PARTS:
        image = bpy.data.images.load(str(folder / (name+"-"+part+".png")), check_existing=False)
        require(tuple(image.size) == (w, h), "Unexpected PNG dimensions")
        image.pack()
        obj = add(part, center)
        obj.empty_display_type = "IMAGE"
        obj.data = image
        obj.rotation_euler = rotation.to_euler()
        obj.empty_display_size = span
        obj.empty_image_depth = "BACK"
        obj.empty_image_offset = (-0.5, -0.5)
        obj.hide_viewport = part != "Whole"
        obj["sha256"] = v["plates"][part]["sha256"]
    for joint, xy in v["joints"].items():
        marker = add(joint, point(*xy))
        marker.empty_display_type = "SPHERE"
        marker.empty_display_size = span*0.004
        marker.show_in_front = True
    lines = bpy.data.curves.new(name+" guides", "CURVE")
    lines.dimensions = "3D"
    for chain in CHAINS + [["floorL", "floorR"]]:
        points = ([point(0, v["ground"]), point(w, v["ground"])] if chain[0] == "floorL"
                  else [point(*v["joints"][key]) for key in chain])
        spline = lines.splines.new("POLY")
        spline.points.add(len(points)-1)
        for pt, xyz in zip(spline.points, points):
            pt.co = (*xyz, 1)
    add("Skeleton and floor", (0, 0, 0), lines).show_in_front = True
    make_materials(v)
    return scene


def audit(data):
    result = {"source": data["character"], "heightMM": data["heightMM"], "views": {}}
    for name, yaw in VIEWS.items():
        scene = bpy.data.scenes["Studio "+name]
        bpy.context.window.scene = scene
        # Hidden objects can have unevaluated world matrices after loading.
        for part in PARTS:
            scene.objects[name+" "+part].hide_viewport = False
        scene.view_layers[0].update()
        v = data["views"][name]
        w, h = v["page"]
        cam = scene.camera
        require(scene["studio_sha256"] == data["character"] and cam.data.type == "ORTHO", name)
        expected = Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), 0))
        require((cam.matrix_world.col[2].xyz-expected).length < 1e-5, "Camera axis "+name)
        errors = []

        def back(position, target):
            p = world_to_camera_view(scene, cam, position)
            xy = [p.x*w, (1-p.y)*h]
            require(cam.data.clip_start < p.z < cam.data.clip_end, "Camera clipping")
            errors.append(math.dist(xy, target))
            return xy

        joints = {key: back(scene.objects[name+" "+key].matrix_world.translation, xy)
                  for key, xy in v["joints"].items()}
        floor = scene.objects[name+" Skeleton and floor"].data.splines[-1]
        for pt, x in zip(floor.points, (0, w)):
            require(abs(pt.co.z) < 1e-5, "Ground")
            back(pt.co.xyz, [x, v["ground"]])
        back(Vector((0, 0, data["heightMM"]/1000)), [v["axis"], v["crown"]])
        for part in PARTS:
            obj = scene.objects[name+" "+part]
            expected_hash = v["plates"][part]["sha256"]
            require(hashlib.sha256(obj.data.packed_file.data).hexdigest().upper() == expected_hash,
                    "Packed image "+name+" "+part)
            scale = obj.empty_display_size/max(obj.data.size)
            for x, y in ((0, 0), (w, h)):
                local = Vector(((x-w/2)*scale, (h/2-y)*scale, 0))
                back(obj.matrix_world @ local, [x, y])
        for key, swatch in v["materials"].items():
            mat = bpy.data.materials[key]
            require(mat["studio_finish"] == swatch["finish"] and mat["studio_rgb"] == swatch["rgb"], key)
        require(max(errors) < 0.1, f"{name} projection error {max(errors)} px")
        result["views"][name] = {"pixels": joints, "maxError": max(errors)}
    return result


def main():
    require(bpy.app.background and not bpy.data.filepath, "Start a new background host")
    version, folder, dest = (Path(s).resolve() for s in sys.argv[sys.argv.index("--")+1:])
    report = dest.with_suffix(".json")
    require(dest.suffix == ".blend" and not dest.exists() and not report.exists(), "Use a new output")
    data = checked(folder, version)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    blank = bpy.context.scene
    scenes = [make_view(folder, data, name) for name in VIEWS]
    bpy.context.window.scene = scenes[0]
    bpy.data.scenes.remove(blank)
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), check_existing=True)
    bpy.ops.wm.open_mainfile(filepath=str(dest), load_ui=False, use_scripts=False)
    results = audit(data)
    with report.open("x", encoding="utf-8") as file:
        json.dump(results, file, indent=2)
    error = max(entry["maxError"] for entry in results["views"].values())
    print(f"PASS  Blender {bpy.app.version_string}, 4 scenes, 20 packed images, 64 joints, "
          f"{len(bpy.data.materials)} materials, {data['heightMM']} mm, max error {error:.6f} px")


if __name__ == "__main__":
    main()
