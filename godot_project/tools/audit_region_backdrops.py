#!/usr/bin/env python3
"""审计 83 个区域背景图使用情况：有专属舞台 / 借景 / 纯色 三档清单

输出三档分类，并列出每个区域的 scene_background 来源。
"""
import json, os, sys

DATA = os.path.join(os.path.dirname(__file__), "..", "data")
ASSETS_WORLD = os.path.join(os.path.dirname(__file__), "..", "assets", "world")

regions = json.load(open(os.path.join(DATA, "regions.json")))
sb = json.load(open(os.path.join(DATA, "scene_background_assets.json")))
sl = json.load(open(os.path.join(DATA, "stage_layer_assets.json")))

region_ids = [r["id"] for r in regions]
region_meta = {r["id"]: r for r in regions}

# ---- 从 game_data.gd 提取 fallback 逻辑 ----
SCENE_FALLBACK_TERRAIN = {
    "desert": "longxi_desert", "oasis": "longxi_desert",
    "volcanic": "huanghe_valley", "ice_cave": "western_plateau",
    "fortress": "tongguan_pass", "valley": "shennongjia",
    "mystic": "emei_sacred", "mountain": "huashan_cliff",
    "forest": "funiu_mtn", "jungle": "shennongjia",
    "cave": "daba_mtn", "plain": "dangyang_plain",
}

def get_scene_background_path(rid):
    direct = sb.get(rid, "")
    if direct:
        return "direct", rid, direct
    region = region_meta.get(rid, {})
    terrain = region.get("terrain", "").lower()
    borrowed = SCENE_FALLBACK_TERRAIN.get(terrain)
    if borrowed:
        path = sb.get(borrowed, "")
        return ("borrow_terrain", borrowed, path) if path else ("borrow_terrain", borrowed, "")
    rtype = region.get("type", "").lower()
    if rtype == "sect":
        path = sb.get("taiji_sect", "")
        return ("borrow_type_sect", "taiji_sect", path) if path else ("borrow_type_sect", "taiji_sect", "")
    path = sb.get("beiling_mtn", "")
    return ("borrow_fallback", "beiling_mtn", path) if path else ("borrow_fallback", "beiling_mtn", "")

# ---- 文件大小检查 ----
def file_size(path):
    if not path:
        return 0
    fpath = path.replace("res://", "")
    abspath = os.path.join(os.path.dirname(os.path.dirname(__file__)), fpath)
    if os.path.isfile(abspath):
        return os.path.getsize(abspath)
    # try alternate
    abspath2 = os.path.join(os.path.dirname(__file__), "..", *fpath.split("/"))
    if os.path.isfile(abspath2):
        return os.path.getsize(abspath2)
    return 0

def scene_file_size(path):
    if not path:
        return 0
    fpath = path.replace("res://", "")
    for root_dir in [ASSETS_WORLD, os.path.join(os.path.dirname(__file__), "..")]:
        abspath = os.path.join(root_dir, "world", fpath) if not fpath.startswith("assets") else os.path.join(root_dir, fpath)
        # try different shapes
        for p in [(root_dir, "world", fpath), (root_dir, fpath), (os.path.dirname(__file__), "..", *fpath.split("/"))]:
            ap = os.path.join(*p)
            if os.path.isfile(ap):
                return os.path.getsize(ap)
    return 0

# ---- 分类 ----
dedicated = []   # 有专属 scene_background 且文件存在
borrowed = []    # 借景
pure_color = []  # 无 scene_background（回退到纯色/程序化）

for rid in region_ids:
    kind, src_id, path = get_scene_background_path(rid)
    fsize = scene_file_size(path)
    r = region_meta[rid]
    sz = f"{fsize//1024}K" if fsize else "MISS"
    entry = f"{rid:25s} | {r['name']:8s} | type={r['type']:5s} terrain={r.get('terrain',''):12s} | src={src_id:20s} file={os.path.basename(path) if path else 'N/A':45s} size={sz:>6s}"

    has_stage = rid in sl
    stage_info = f" stage=YES" if has_stage else " stage=--"

    if path and fsize > 0:
        dedicated.append((rid, src_id, fsize, has_stage))
        print(f"[专属]  {entry}{stage_info}" if rid in sb else f"[借景专属] {entry}{stage_info}")
    elif path and fsize == 0:
        borrowed.append((rid, src_id, has_stage))
        print(f"[借景]  {entry}  ** PATH EXISTS BUT FILE MISSING **{stage_info}")
    else:
        pure_color.append((rid, src_id, has_stage))
        print(f"[纯色]  {entry}{stage_info}")

print("\n" + "=" * 80)
print(f"SUMMARY: total={len(region_ids)}  dedicated_stage={len(sl)}  dedicated_scene={len(sb)}  borrowed={len(borrowed)}  pure_color={len(pure_color)}")
print(f"  With stage_layer_assets: {len(sl)}")
print(f"  Regions with scene_background in JSON: {len(sb)}")
print(f"  Regions with actual file on disk (any): {sum(1 for _ in region_ids if scene_file_size(sb.get(_, '')) > 0)}")

# Which regions have NO scene background at all?
no_scene_regions = [r for r in region_ids if not sb.get(r, "")]
print(f"\n  Regions WITHOUT their own scene_background entry: {len(no_scene_regions)}")
for r in no_scene_regions:
    kind, src_id, path = get_scene_background_path(r)
    print(f"    {r:25s} -> fallback {kind:20s} src={src_id:20s} file_exists={'YES' if path and scene_file_size(path) else 'NO'}")

# Stages without scene background
no_stage_but_have_scene = [r for r in region_ids if r not in sl and r in sb]
no_stage_and_no_scene = [r for r in region_ids if r not in sl and r not in sb]
print(f"\n  Stage layers for {27} known entries, {len(sb)} scene entries")
print(f"  Regions with scene but NO stage: {len(no_stage_but_have_scene)}")
for r in no_stage_but_have_scene:
    print(f"    {r:25s} {region_meta[r]['name']}")

print(f"\n  Regions with NO scene AND NO stage (pure procedural): {len(no_stage_and_no_scene)}")
for r in no_stage_and_no_scene:
    print(f"    {r:25s} {region_meta[r]['name']}")

print("\n  Stage layer files on disk:")
sla_dir = os.path.join(ASSETS_WORLD, "stage_layers")
if os.path.isdir(sla_dir):
    files = [f for f in os.listdir(sla_dir) if f.endswith(".png")]
    print(f"    {len(files)} files, ~{sum(os.path.getsize(os.path.join(sla_dir,f)) for f in files)//1024//1024}MB")
else:
    print(f"    Directory not found: {sla_dir}")

print(f"\n  Scene files on disk:")
scene_dir = os.path.join(ASSETS_WORLD, "scenes")
if os.path.isdir(scene_dir):
    files = [f for f in os.listdir(scene_dir) if f.endswith(".png")]
    print(f"    {len(files)} files, ~{sum(os.path.getsize(os.path.join(scene_dir,f)) for f in files)//1024//1024}MB")
else:
    print(f"    Directory not found: {scene_dir}")
