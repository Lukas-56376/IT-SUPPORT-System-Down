#!/usr/bin/env python3
"""
Builds data/world/office_layout.json - the data-driven office building.

The game paints the TileMapLayer and spawns all furniture/interactables from
this file at runtime, so extending the building means editing this script
(or the JSON directly) - no scene editing required.

The script validates the layout: objects must not overlap, must sit inside
their room, and every door, seat and interaction spot must be reachable.

    python3 tools/build_world.py
"""
import json
import os
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
M = 4                      # exterior margin (grass / pavement)
BW, BH = 80, 51            # building size incl. outer walls

rooms = []
doors = []
objects = []


def room(rid, name, x0, y0, x1, y1, floor, wall="office", level=1, ambient="office", dept=""):
    rooms.append({"id": rid, "name": name, "rect": [x0 + M, y0 + M, x1 - x0 + 1, y1 - y0 + 1],
                  "floor": floor, "wall_style": wall, "unlock_level": level,
                  "ambient": ambient, "department": dept})


def door(did, room_id, x, y, level=1, kind="door"):
    doors.append({"id": did, "room": room_id, "x": x + M, "y": y + M, "w": 2,
                  "unlock_level": level, "kind": kind})


def opening(x0, x1, y):
    doors.append({"id": f"open_{x0}_{y}", "room": "", "x": x0 + M, "y": y + M,
                  "w": x1 - x0 + 1, "unlock_level": 1, "kind": "opening"})


SIZES = {
    "workstation": (2, 1), "printer": (1, 1), "server_rack": (1, 1), "network_rack": (1, 1),
    "ac_unit": (1, 1), "ups": (1, 1), "tape_library": (2, 1), "plant_small": (1, 1),
    "plant_big": (1, 1), "couch": (2, 1), "armchair": (1, 1), "table": (2, 1),
    "table_small": (1, 1), "meeting_table": (4, 2), "bookshelf": (2, 1), "cabinet": (1, 1),
    "storage_shelf": (2, 1), "crate": (1, 1), "coffee_machine": (1, 1), "fridge": (1, 1),
    "vending": (1, 1), "water_cooler": (1, 1), "kitchen_counter": (3, 1), "toilet": (1, 1),
    "sink": (1, 1), "floor_lamp": (1, 1), "ewaste_bin": (1, 1), "shredder": (1, 1),
    "beanbag": (1, 1), "delivery_point": (2, 1), "trash_bin": (1, 1), "box_small": (1, 1),
    # wall mounted (no footprint, drawn on the wall face above the tile)
    "whiteboard": (2, 0), "corkboard": (2, 0), "ticket_dashboard": (2, 0), "soc_wall": (3, 0),
    "meeting_display": (2, 0), "picture": (1, 0), "wall_clock": (1, 0), "access_point": (1, 0),
    "extinguisher": (1, 0),
}
SOLID_WALLMOUNT = set()


def obj(otype, x, y, **props):
    o = {"type": otype, "x": x + M, "y": y + M}
    o.update(props)
    if otype == "workstation" and props.get("desk_w", 2) == 3:
        o["w"] = 3
    objects.append(o)
    return o


def ws(x, y, owner, host, style="wood", **extra):
    return obj("workstation", x, y, owner=owner, hostname=host, style=style, **extra)


# --------------------------------------------------------------------------
# Rooms (interior rectangles, building coordinates)
# --------------------------------------------------------------------------
room("mgmt", "Geschäftsführung", 1, 1, 14, 14, "carpet_red", dept="management")
room("accounting", "Buchhaltung", 16, 1, 31, 14, "carpet_beige", dept="accounting")
room("hr", "Personalabteilung", 33, 1, 44, 14, "carpet_green", dept="hr")
room("marketing", "Marketing", 46, 1, 61, 14, "wood", dept="marketing")
room("sales", "Vertrieb", 63, 1, 78, 14, "carpet_blue", dept="sales")
room("corridor_n", "Flur Nord", 1, 16, 78, 18, "stone")
room("it", "IT-Abteilung", 1, 20, 24, 31, "carpet_gray", dept="it")
room("hw_storage", "Hardwarelager", 26, 20, 36, 31, "concrete")
room("corridor_v", "Flur", 38, 19, 40, 32, "stone")
room("dev", "Entwicklung", 42, 20, 61, 31, "wood", dept="development")
room("meeting", "Meetingraum", 63, 20, 70, 31, "carpet_beige")
room("lager", "Lager", 72, 20, 78, 31, "concrete")
room("corridor_s", "Flur Süd", 1, 33, 78, 35, "stone")
room("server", "Serverraum", 1, 37, 12, 49, "server", wall="tech", level=2, ambient="dark")
room("backup", "Backup-Raum", 14, 37, 20, 49, "server", wall="tech", level=3, ambient="dark")
room("network", "Netzwerkraum", 22, 37, 28, 49, "server", wall="tech", level=2, ambient="dark")
room("soc", "Security Operations Center", 30, 37, 39, 49, "soc", wall="tech", level=4, ambient="dark")
room("reception", "Empfang", 41, 37, 53, 49, "stone", dept="reception")
room("break", "Pausenraum", 55, 37, 65, 49, "wood")
room("toilets", "Toiletten", 67, 37, 78, 49, "tile", wall="tile")

# --------------------------------------------------------------------------
# Doors
# --------------------------------------------------------------------------
door("door_mgmt", "mgmt", 7, 15)
door("door_accounting", "accounting", 23, 15)
door("door_hr", "hr", 38, 15)
door("door_marketing", "marketing", 53, 15)
door("door_sales", "sales", 70, 15)
door("door_it_n", "it", 12, 19)
door("door_it_s", "it", 6, 32)
door("door_hw", "hw_storage", 30, 19)
door("door_dev", "dev", 50, 19)
door("door_meeting", "meeting", 66, 19)
door("door_lager", "lager", 75, 19)
door("door_server", "server", 6, 36, level=2)
door("door_backup", "backup", 17, 36, level=3)
door("door_network", "network", 25, 36, level=2)
door("door_soc", "soc", 34, 36, level=4)
door("door_break", "break", 59, 36)
door("door_toilets", "toilets", 72, 36)
opening(44, 50, 36)     # reception is open towards the south corridor
door("exit", "outside", 46, 50, kind="exit")

# --------------------------------------------------------------------------
# Furniture per room
# --------------------------------------------------------------------------
# Management
obj("bookshelf", 1, 1)
obj("bookshelf", 11, 1)
obj("picture", 6, 1)
ws(4, 5, "brandt", "PC-MGT-01", "exec")
ws(10, 9, "feld", "PC-MGT-02", "wood")
obj("couch", 2, 11)
obj("table_small", 4, 11)
obj("plant_big", 14, 1)
obj("plant_big", 1, 14)
obj("cabinet", 13, 1)
obj("floor_lamp", 14, 13)
obj("access_point", 8, 1, device="AP-NORD")

# Accounting
obj("cabinet", 16, 1)
obj("cabinet", 17, 1)
obj("cabinet", 31, 1)
obj("wall_clock", 24, 1)
ws(18, 4, "wagner", "PC-ACC-01")
ws(23, 4, "keller", "PC-ACC-02")
ws(28, 4, "demir", "PC-ACC-03")
ws(18, 9, "", "PC-ACC-04")
obj("printer", 30, 11, printer="PR-ACC")
obj("plant_small", 16, 14)
obj("water_cooler", 26, 11)
obj("shredder", 31, 14)

# HR
obj("cabinet", 33, 1)
obj("cabinet", 34, 1)
obj("corkboard", 38, 1)
ws(35, 4, "krueger", "PC-HR-01")
ws(40, 4, "hoffmann", "PC-HR-02")
obj("printer", 44, 11, printer="PR-HR")
obj("plant_big", 44, 1)
obj("armchair", 34, 11)
obj("table_small", 35, 11)

# Marketing
obj("whiteboard", 50, 1)
ws(48, 4, "schulz", "PC-MKT-01", "white")
ws(53, 4, "braun", "PC-MKT-02", "white")
ws(58, 4, "vogel", "PC-MKT-03", "white")
ws(48, 9, "", "PC-MKT-04", "white")
obj("printer", 61, 11, printer="PR-MKT")
obj("couch", 57, 12)
obj("plant_big", 46, 14)
obj("plant_small", 61, 1)
obj("beanbag", 56, 9)

# Sales
obj("corkboard", 67, 1)
ws(65, 4, "meier", "PC-SAL-01")
ws(70, 4, "richter", "PC-SAL-02")
ws(75, 4, "wolf", "PC-SAL-03")
ws(65, 9, "lange", "PC-SAL-04")
ws(70, 9, "", "PC-SAL-05")
obj("printer", 78, 11, printer="PR-SAL")
obj("plant_big", 63, 1)
obj("plant_small", 78, 1)
obj("water_cooler", 76, 14)

# North corridor
obj("plant_big", 1, 16)
obj("plant_big", 78, 16)
obj("extinguisher", 20, 16)
obj("extinguisher", 60, 16)
obj("water_cooler", 45, 16)
obj("trash_bin", 46, 16)

# IT department
obj("ticket_dashboard", 17, 20)
obj("whiteboard", 21, 20)
obj("access_point", 2, 20, device="AP-MITTE")
ws(3, 22, "player", "PC-IT-01", "white", phone=True, dual=True)
ws(8, 22, "zimmermann", "PC-IT-02", "white", dual=True)
ws(14, 22, "koch", "PC-IT-03", "white", dual=True)
ws(3, 27, "", "PC-IT-04", "white")
ws(8, 27, "", "PC-IT-05", "white")
obj("printer", 24, 22, printer="PR-IT")
obj("table", 18, 26)
obj("armchair", 17, 26)
obj("armchair", 20, 26)
obj("storage_shelf", 13, 30)
obj("coffee_machine", 24, 31)
obj("plant_big", 1, 31)
obj("ewaste_bin", 23, 31)
obj("shredder", 22, 31)
obj("cabinet", 1, 22)

# Hardware storage
obj("storage_shelf", 26, 20, shelf="hw_main")
obj("storage_shelf", 33, 20, shelf="hw_main")
obj("storage_shelf", 26, 24, shelf="hw_main")
obj("storage_shelf", 26, 28, shelf="hw_main")
obj("delivery_point", 33, 27)
obj("crate", 35, 30)
obj("crate", 36, 30)
obj("crate", 36, 29)
obj("box_small", 31, 24)

# Development
obj("whiteboard", 56, 20)
obj("access_point", 43, 20, device="AP-MITTE")
ws(44, 23, "neumann", "PC-DEV-01", "white", dual=True)
ws(49, 23, "chen", "PC-DEV-02", "white", dual=True)
ws(54, 23, "schmitt", "PC-DEV-03", "white", dual=True)
ws(44, 28, "popescu", "PC-DEV-04", "white", dual=True)
ws(49, 28, "", "PC-DEV-05", "white", dual=True)
obj("printer", 61, 22, printer="PR-DEV")
obj("beanbag", 58, 27)
obj("beanbag", 60, 28)
obj("plant_big", 42, 31)
obj("plant_big", 61, 31)
obj("couch", 55, 30)

# Meeting room
obj("meeting_display", 64, 20, display="MR-DISPLAY")
obj("meeting_table", 65, 24)
obj("plant_big", 63, 31)
obj("plant_small", 70, 31)

# Lager
obj("storage_shelf", 72, 22)
obj("crate", 78, 22)
obj("crate", 77, 22)
obj("crate", 72, 26)
obj("crate", 72, 27)
obj("box_small", 76, 27)
obj("ewaste_bin", 78, 31)
obj("crate", 78, 25)

# South corridor
obj("plant_big", 1, 33)
obj("plant_big", 78, 33)
obj("corkboard", 42, 33, notice=True)
obj("extinguisher", 14, 33)
obj("extinguisher", 64, 33)
obj("vending", 37, 33)

# Server room
for i, sid in enumerate(["DC01", "FS01", "DB01", "MAIL01"]):
    obj("server_rack", 2 + i, 40, server=sid)
for i, sid in enumerate(["WEB01", "APP01", "MON01", "PRT01"]):
    obj("server_rack", 8 + i, 40, server=sid)
obj("ac_unit", 12, 38, unit="AC-1")
obj("ac_unit", 12, 44, unit="AC-2")
obj("ups", 2, 46)
obj("ups", 3, 46)
obj("ups", 4, 46)
obj("crate", 10, 48)
obj("extinguisher", 2, 37)

# Backup room
obj("server_rack", 15, 40, server="BKP01")
obj("tape_library", 17, 40)
obj("cabinet", 20, 44)
obj("ups", 15, 46)

# Network room
obj("network_rack", 23, 40, device="RT01")
obj("network_rack", 24, 40, device="FW01")
obj("network_rack", 25, 40, device="SW-CORE")
obj("network_rack", 23, 44, device="SW-NORD")
obj("network_rack", 24, 44, device="SW-MITTE")
obj("network_rack", 25, 44, device="SW-SUED")
obj("ups", 28, 46)

# SOC
obj("soc_wall", 30, 37)
obj("soc_wall", 36, 37)
ws(31, 41, "", "PC-SOC-01", "white", dual=True, soc=True)
ws(36, 41, "", "PC-SOC-02", "white", dual=True, soc=True)
obj("plant_small", 30, 49)
obj("access_point", 38, 37, device="AP-SUED")

# Reception
ws(45, 41, "schneider", "PC-REC-01", "reception", desk_w=3)
obj("couch", 42, 46)
obj("couch", 51, 46)
obj("plant_big", 41, 37)
obj("plant_big", 53, 37)
obj("plant_small", 41, 49)
obj("plant_small", 53, 49)
obj("table_small", 44, 46)
obj("picture", 42, 37)

# Break room
obj("kitchen_counter", 55, 37)
obj("coffee_machine", 58, 37)
obj("fridge", 61, 37)
obj("vending", 62, 37)
obj("water_cooler", 64, 37)
obj("table", 57, 42)
obj("table", 61, 42)
obj("couch", 57, 47)
obj("armchair", 60, 47)
obj("plant_big", 65, 49)
obj("trash_bin", 55, 42)

# Toilets
obj("toilet", 68, 38)
obj("toilet", 70, 38)
obj("toilet", 76, 38)
obj("toilet", 78, 38)
obj("sink", 68, 46)
obj("sink", 70, 46)
obj("sink", 76, 46)
obj("plant_small", 78, 49)

# --------------------------------------------------------------------------
# Validation
# --------------------------------------------------------------------------
W, H = BW + 2 * M, BH + 2 * M
grid = [["void"] * W for _ in range(H)]
for y in range(M, M + BH):
    for x in range(M, M + BW):
        grid[y][x] = "wall"
room_at = {}
for r in rooms:
    x0, y0, w, h = r["rect"]
    for y in range(y0, y0 + h):
        for x in range(x0, x0 + w):
            grid[y][x] = "floor"
            room_at[(x, y)] = r["id"]
for d in doors:
    for i in range(d["w"]):
        grid[d["y"]][d["x"] + i] = "door"

solid = set()
errors = []
for o in objects:
    w, h = SIZES[o["type"]]
    if o["type"] == "workstation":
        w = o.get("w", 2)
    tiles = [(o["x"] + i, o["y"] + j) for j in range(h) for i in range(w)]
    if h == 0:
        t = (o["x"], o["y"])
        if grid[t[1]][t[0]] != "floor":
            errors.append(f"wall object {o} not on floor")
        if grid[t[1] - 1][t[0]] != "wall":
            errors.append(f"wall object {o['type']} at {t} has no wall above")
    rid = room_at.get((o["x"], o["y"]))
    o["room"] = rid
    for t in tiles:
        if grid[t[1]][t[0]] != "floor":
            errors.append(f"{o['type']} at {(o['x']-M, o['y']-M)} overlaps non-floor {t}")
        if room_at.get(t) != rid:
            errors.append(f"{o['type']} at {(o['x']-M, o['y']-M)} crosses rooms")
        if t in solid:
            errors.append(f"{o['type']} at {(o['x']-M, o['y']-M)} overlaps another object")
        solid.add(t)
    if o["type"] == "workstation":
        chair = (o["x"] + (1 if w == 3 else 0), o["y"] + 1)
        o["seat"] = [chair[0], chair[1]]
        if chair in solid:
            errors.append(f"seat blocked for {o}")

# chairs are walkable but must not hold other furniture
seats = {tuple(o["seat"]) for o in objects if o["type"] == "workstation"}
for o in objects:
    if o["type"] != "workstation":
        w, h = SIZES[o["type"]]
        for j in range(h):
            for i in range(w):
                if (o["x"] + i, o["y"] + j) in seats:
                    errors.append(f"{o['type']} placed on a seat")


def walkable(x, y):
    return grid[y][x] in ("floor", "door") and (x, y) not in solid


start = (47 + M, 48 + M)
seen = {start}
q = deque([start])
while q:
    x, y = q.popleft()
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        n = (x + dx, y + dy)
        if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and walkable(*n):
            seen.add(n)
            q.append(n)

for o in objects:
    w, h = SIZES[o["type"]]
    if o["type"] == "workstation":
        if tuple(o["seat"]) not in seen:
            errors.append(f"seat unreachable: {o['hostname']}")
        continue
    # an interaction spot = any walkable neighbour of the footprint
    tiles = [(o["x"] + i, o["y"] + j) for j in range(max(h, 1)) for i in range(w)]
    ok = False
    for (tx, ty) in tiles:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (tx + dx, ty + dy) in seen:
                ok = True
    if not ok:
        errors.append(f"object unreachable: {o['type']} at {(o['x']-M, o['y']-M)}")
for d in doors:
    if d["kind"] == "exit":
        continue
    if (d["x"], d["y"]) not in seen:
        errors.append(f"door unreachable: {d['id']}")
for r in rooms:
    x0, y0, w, h = r["rect"]
    if not any((x, y) in seen for y in range(y0, y0 + h) for x in range(x0, x0 + w)):
        errors.append(f"room unreachable: {r['id']}")

if errors:
    print("\n".join(errors))
    raise SystemExit(1)

layout = {
    "width": W, "height": H, "margin": M,
    "building": [M, M, BW, BH],
    "player_spawn": [47 + M, 47 + M],
    "npc_spawn": [47 + M, 48 + M],
    "rooms": rooms, "doors": doors, "objects": objects,
}
with open(os.path.join(ROOT, "data/world/office_layout.json"), "w") as f:
    json.dump(layout, f, indent=1, ensure_ascii=False)

# ASCII preview for humans
chars = {"void": " ", "wall": "#", "floor": ".", "door": "+"}
lines = []
for y in range(H):
    row = ""
    for x in range(W):
        c = chars[grid[y][x]]
        if (x, y) in solid:
            c = "o"
        if (x, y) in seats:
            c = "c"
        row += c
    lines.append(row)
with open(os.path.join(ROOT, "data/world/office_layout_preview.txt"), "w") as f:
    f.write("\n".join(lines) + "\n")
print(f"Layout OK: {len(rooms)} rooms, {len(doors)} doors, {len(objects)} objects")
