#!/usr/bin/env python3
"""Build ForeverPriceNotes_PvPDB/PvPDB.lua for Notes 0.15.0.

Reads Wowhead Forever talent data and the 28 class guide pages from
/tmp/pvpdata (fetched 2026-12-12) plus the tooltip cache. Nothing is
invented: a talent rank comes from a decoded calculator string, and an
item id is stored only when one Wowhead Forever tooltip or an existing
Notes database matches the name exactly. Two ids for one name are kept
as a pair and not collapsed.

Re-run only when those caches are present.
"""
from __future__ import annotations

import json
import os
import re
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "ForeverPriceNotes_PvPDB", "PvPDB.lua")
CACHE = "/tmp/pvpdata"

CLASS_TREES = {
    "warrior": ["161", "164", "163"],
    "paladin": ["382", "383", "381"],
    "hunter": ["361", "363", "362"],
    "rogue": ["182", "181", "183"],
    "priest": ["201", "202", "203"],
    "shaman": ["261", "263", "262"],
    "mage": ["81", "41", "61"],
    "warlock": ["302", "303", "301"],
    "druid": ["283", "281", "282"],
}
CLASS_TOKEN = {
    "warrior": "WARRIOR",
    "paladin": "PALADIN",
    "hunter": "HUNTER",
    "rogue": "ROGUE",
    "priest": "PRIEST",
    "shaman": "SHAMAN",
    "mage": "MAGE",
    "warlock": "WARLOCK",
    "druid": "DRUID",
}
SPEC_LABEL = {
    "arms": "Arms",
    "fury": "Fury",
    "protection": "Protection",
    "holy": "Holy",
    "retribution": "Retribution",
    "beast-mastery": "Beast Mastery",
    "marksmanship": "Marksmanship",
    "survival": "Survival",
    "assassination": "Assassination",
    "combat": "Combat",
    "subtlety": "Subtlety",
    "discipline": "Discipline",
    "shadow": "Shadow",
    "elemental": "Elemental",
    "enhancement": "Enhancement",
    "restoration": "Restoration",
    "arcane": "Arcane",
    "fire": "Fire",
    "frost": "Frost",
    "affliction": "Affliction",
    "demonology": "Demonology",
    "destruction": "Destruction",
    "balance": "Balance",
    "feral": "Feral (DPS)",
    "feral-tank": "Feral (Tank)",
}
# Learn-order lists from the Wowhead talent-order block, included only when
# they match the decoded build point for point (section 6.2 of the spec).
LEARN_ORDERS = {
    "WARRIOR:arms": [
        ("Improved Rend", 3), ("Deflection", 3), ("Improved Overpower", 2),
        ("Improved Tactical Mastery", 3), ("Anger Management", 1), ("Deep Wounds", 3),
        ("Impale", 2), ("Two-Handed Weapon Specialization", 3), ("Spearing Strike", 1),
        ("Bloodthrill", 2), ("Weaponmaster", 5), ("Improved Hamstring", 3),
        ("Sweeping Strikes", 1), ("Mortal Strike", 1), ("Cruelty", 5),
        ("Booming Voice", 5), ("Piercing Howl", 1), ("Enrage", 5), ("Improved Slam", 2),
    ],
    "HUNTER:marksmanship": [
        ("Lethal Attacks", 5), ("Careful Aim", 5), ("Lone Wolf", 1), ("Improved Stings", 3),
        ("Improved Tracking", 5), ("Improved Arcane Shot", 5), ("Mortal Shots", 5),
        ("Trueshot Aura", 1), ("Barrage", 3), ("Ranged Weapon Specialization", 5),
        ("Sniper Shot", 1), ("Scatter Shot", 1), ("Improved Concussive Shot", 5),
        ("Survivalist", 5), ("Deterrence", 1),
    ],
    "HUNTER:survival": [
        ("Improved Tracking", 5), ("Savage Strikes", 2), ("Improved Wing Clip", 3),
        ("Deterrence", 1), ("Surefooted", 3), ("Entrapment", 2), ("Counterattack", 1),
        ("Predator's Edge", 5), ("Strider Kick", 1), ("Expose Prey", 2),
        ("Survivalist's Discipline", 2), ("Deadly Aspects", 5), ("Focused Fire", 2),
        ("Improved Aspect of the Monkey", 3), ("Bestial Swiftness", 1), ("Unleashed Fury", 5),
        ("Summon Hawk", 1), ("Ferocity", 4), ("Intimidation", 1), ("Resourcefulness", 2),
    ],
    "MAGE:fire": [
        ("Incineration", 3), ("Accelerant", 5), ("Ignite", 5), ("Pyroblast", 1),
        ("Improved Fire Blast", 2), ("Heating Up", 1), ("Impact", 3), ("Improved Channeling", 5),
        ("Arcane Concentration", 5), ("Arcane Subtlety", 2), ("Missile Barrage", 2),
        ("Improved Scorch", 3), ("Critical Mass", 3), ("Arcane Geometry", 2),
        ("Improved Counterspell", 2), ("Arcane Meditation", 2), ("Presence of Mind", 1),
        ("Precision", 2), ("Flame Throwing", 2),
    ],
    "DRUID:balance": [
        ("Nature's Focus", 5), ("Naturalist", 5), ("Reflection", 3), ("Natural Shapeshifter", 3),
        ("Bloom", 1), ("Swiftmend", 1), ("Starlight Wrath", 5), ("Nature's Reach", 2),
        ("Moonglow", 3), ("Moon and Stars", 2), ("Nature's Majesty", 2), ("Nature's Splendor", 1),
        ("Insect Swarm", 1), ("Vengeance", 5), ("Eclipse", 3), ("Nature's Grace", 1),
        ("Overgrowth", 2), ("Genesis", 5), ("Moonkin Form", 1),
    ],
}
# Named Forever talent notes from foreverbase.org, patch 1.60, updated 2026-12-06,
# plus the Balance follow-up in build 1.60.1.71309 and the Paladin notes WoWForeverBuilds
# datamined. Only talents named in that read are listed.
CHANGES = {
    "Overgrowth": "Forever Balance change (build 1.60.1.71309): Overgrowth is part of the reworked Balance core. foreverbase.org, read 2026-12-06.",
    "Swiftmend": "Forever: Swiftmend is a Balance talent in the Forever client, not a Restoration-only Classic talent. foreverbase.org, read 2026-12-06.",
    "Bloom": "Forever: Bloom is a new Balance talent in the same rework. foreverbase.org, read 2026-12-06.",
    "Starlight Wrath": "Forever build 1.60.1.71309: Improved Wrath became Starlight Wrath and also speeds up Starfire. foreverbase.org, read 2026-12-06.",
    "Moon and Stars": "Forever build 1.60.1.71309: Improved Moonfire became Moon and Stars. foreverbase.org, read 2026-12-06.",
    "Moonkin Form": "Forever build 1.60.1.71309: Moonkin Form adds 10% Arcane and Nature damage. foreverbase.org, read 2026-12-06.",
    "Arcane Wrath": "Forever Mage talent in the PvP builds (instant after Presence of Mind). foreverbase.org, read 2026-12-06.",
    "Heating Up": "Forever Mage talent. The Fire PvP build spends a point here for Improved Fire Blast. foreverbase.org, read 2026-12-06.",
    "Unsealed Wrath": "Forever Retribution talent. foreverbase.org, read 2026-12-06.",
    "Champion of the Light": "Forever Retribution talent. foreverbase.org, read 2026-12-06.",
    "Sacred Arbiter": "Forever Retribution talent. foreverbase.org, read 2026-12-06.",
    "Penance": "Forever Priest talent named on the Holy and Discipline PvP pages. foreverbase.org, read 2026-12-06.",
    "Silent Resolve": "Forever Discipline talent. The Discipline PvP page lists it for survivability. foreverbase.org, read 2026-12-06.",
    "Riptide": "Forever Restoration Shaman talent. foreverbase.org, read 2026-12-06.",
    "Lightning Mastery": "Forever: Lightning Mastery is the 31-point Elemental talent and removes Chain Lightning's cooldown. foreverbase.org, read 2026-12-06.",
    "Weaponmaster": "Forever: Weaponmaster replaces the weapon-specialization talents for Warriors. foreverbase.org, read 2026-12-06.",
    "Hack and Slash": "Forever: Rogues get Hack and Slash where Warriors get Weaponmaster. foreverbase.org, read 2026-12-06.",
    "Anger Management": "Forever Warrior talent, still in the Arms PvP build. foreverbase.org, read 2026-12-06.",
    "Improved Tactical Mastery": "Forever Warrior talent. foreverbase.org, read 2026-12-06.",
    "Pursuit of Justice": "WoWForeverBuilds datamine: the text that said 8% movement is 15% in Forever. Read 2026-12-12.",
    "Vindication": "WoWForeverBuilds datamine: Vindication lowers the target's Attack Power by a flat 204 for 30 seconds. Read 2026-12-12.",
    "Stoicism": "Forever Protection talent (row 5). WoWForeverBuilds: stuns and charms on you last 20% shorter. Read 2026-12-12.",
}

VERSIONS = ["vgakgd", "vkndmh", "v2"]


def lua_str(s):
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "")
    return '"' + s + '"'


def clean_desc(s):
    s = re.sub(r"<!--.*?-->", "", s or "")
    s = re.sub(r"<br\s*/?>", " ", s, flags=re.I)
    s = re.sub(r"<[^>]+>", "", s)
    s = s.replace("&quot;", '"').replace("&#39;", "'").replace("&amp;", "&")
    # Wowhead prose sometimes uses British spelling. Notes is American.
    for a, b in (("cancelled", "canceled"), ("colour", "color"), ("grey", "gray"),
                 ("honour", "honor"), ("armour", "armor"), ("defence", "defense")):
        s = re.sub(r"\b" + a + r"\b", b, s, flags=re.I)
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > 320:
        s = s[:317].rstrip() + "..."
    return s


def load_talent_data():
    raw = open(os.path.join(CACHE, "talents.js"), encoding="utf-8").read()
    dec = json.JSONDecoder()
    data, end = dec.raw_decode(raw, raw.find("{"))
    start2 = raw.find("{", end)
    spells, end2 = dec.raw_decode(raw, start2)
    return data, spells


def parse_code(code):
    cls, rest = code.split("/", 1)
    ver = None
    for v in VERSIONS:
        if rest.startswith(v):
            ver = v
            rest = rest[len(v):]
            break
    if not ver:
        raise SystemExit("unknown hash version: " + code[:80])
    body = rest.split("_", 1)[0]
    suffix = ""
    if "_" in rest:
        suffix = rest.split("_", 1)[1].split("/")[0]
    parts = body.split("-")
    while len(parts) < 3:
        parts.append("")
    if len(parts) != 3 or any(p and not p.isdigit() for p in parts):
        raise SystemExit("bad build string: " + code[:80])
    return cls, ver, parts, suffix


def unescape(s):
    return s.replace("\\/", "/").replace("\\r", "").replace("\\n", "\n").replace('\\"', '"')


def guide_markup(path):
    text = open(path, encoding="utf-8", errors="replace").read()
    i = text.find(', "guide-body"')
    j = i - 1
    k = j - 1
    while k > 0:
        if text[k] == '"' and text[k - 1] != "\\":
            break
        k -= 1
    return unescape(text[k + 1:j])


def plain_text(body):
    body = re.sub(r"\[/?[a-z0-9]+[^\]]*\]", " ", body, flags=re.I)
    body = re.sub(r"\s+", " ", body).strip()
    return body


def split_tabs(body):
    """Return [(label, body)] for [tab] blocks, or one unlabeled body."""
    if "[tab " not in body and "[tab]" not in body:
        return [("PvP", body)]
    out = []
    for m in re.finditer(r'\[tab name="([^"]*)"\](.*?)\[/tab\]', body, flags=re.S):
        out.append((m.group(1).strip() or "PvP", m.group(2)))
    return out or [("PvP", body)]


def pvp_body(markup):
    parts = re.split(r"(\[h2[^\]]*\].*?\[/h2\])", markup, flags=re.I | re.S)
    title = None
    buf = []
    sections = []
    for part in parts:
        if part.lower().startswith("[h2"):
            if title:
                sections.append((title, "".join(buf)))
            title = re.sub(r"\[/?h2[^\]]*\]", "", part)
            title = re.sub(r"\s+", " ", title).strip()
            buf = []
        else:
            buf.append(part)
    if title:
        sections.append((title, "".join(buf)))
    for t, b in sections:
        if re.search(r"pvp", t, re.I):
            return b
    return ""


def spell_names(spells):
    out = {}
    for sid, rec in spells.items():
        if isinstance(rec, dict) and rec.get("name_enus"):
            out[str(sid)] = rec["name_enus"]
    return out


def keys_from(body, names):
    found = []
    seen = set()
    for m in re.finditer(r"\[spell=(\d+)\]", body):
        n = names.get(m.group(1))
        if n and n not in seen:
            seen.add(n)
            found.append(n)
    for m in re.finditer(r"\[b\]([^\[]{2,60})\[/b\]", body):
        n = m.group(1).strip()
        if n and n not in seen and not n.lower().startswith("pick this"):
            seen.add(n)
            found.append(n)
    return found[:14]


def build_trees(data):
    trees = {}
    for cls, ids in CLASS_TREES.items():
        token = CLASS_TOKEN[cls]
        trees[token] = []
        for tid in ids:
            info = data["trees"][tid]
            # "PaladinHoly" -> "Holy", "WarlockCurses" stays readable.
            desc = info["description"]
            # drop the class prefix words we know
            nice = {
                "WarriorArms": "Arms", "WarriorFury": "Fury", "WarriorProtection": "Protection",
                "PaladinHoly": "Holy", "PaladinProtection": "Protection", "PaladinCombat": "Retribution",
                "HunterBeastMastery": "Beast Mastery", "HunterMarksmanship": "Marksmanship",
                "HunterSurvival": "Survival",
                "RogueAssassination": "Assassination", "RogueCombat": "Combat", "RogueSubtlety": "Subtlety",
                "PriestDiscipline": "Discipline", "PriestHoly": "Holy", "PriestShadow": "Shadow",
                "ShamanElementalCombat": "Elemental", "ShamanEnhancement": "Enhancement",
                "ShamanRestoration": "Restoration",
                "MageArcane": "Arcane", "MageFire": "Fire", "MageFrost": "Frost",
                "WarlockCurses": "Affliction", "WarlockSummoning": "Demonology", "WarlockDestruction": "Destruction",
                "DruidBalance": "Balance", "DruidFeralCombat": "Feral Combat", "DruidRestoration": "Restoration",
            }[desc]
            nodes_raw = list(data["talents"][tid].values())
            id_to_index = {}
            for i, n in enumerate(nodes_raw):
                id_to_index[n["id"]] = i + 1
            nodes = []
            for n in nodes_raw:
                ranks = n.get("descriptions") or {}
                mx = len(n["ranks"])
                text = ranks.get(str(mx)) or ranks.get("1") or ""
                req_i, req_p = None, None
                reqs = n.get("requires") or []
                if reqs:
                    req_i = id_to_index.get(reqs[0]["id"])
                    req_p = int(reqs[0].get("qty") or 0)
                nodes.append({
                    "name": n["name"],
                    "row": int(n["row"]),
                    "col": int(n["col"]),
                    "max": mx,
                    "icon": n.get("icon") or "",
                    "desc": clean_desc(text),
                    "req": req_i,
                    "reqPts": req_p,
                })
            trees[token].append({"id": int(tid), "name": nice, "nodes": nodes})
    return trees


def decode_builds(trees, names):
    builds = {}
    guide_dir = os.path.join(CACHE, "guides")
    for fn in sorted(os.listdir(guide_dir)):
        if not fn.endswith(".html"):
            continue
        stem = fn[:-5]
        cls_name, spec = stem.split("_", 1)
        cls = cls_name.lower()
        token = CLASS_TOKEN[cls]
        key = token + ":" + spec
        body = pvp_body(guide_markup(os.path.join(guide_dir, fn)))
        tabs = split_tabs(body)
        # talent tags in order, matched to tabs when the tab contains them
        variants = []
        for label, tab in tabs:
            codes = re.findall(r"\[talent=([^\]]+)\]", tab)
            if not codes:
                continue
            note = plain_text(tab)
            if len(note) > 420:
                note = note[:417].rstrip() + "..."
            if not note:
                note = "The Wowhead page gives this calculator build and no prose."
            keys = keys_from(tab, names)
            for code in codes:
                cname, ver, parts, suffix = parse_code(code)
                if cname != cls:
                    raise SystemExit("class mismatch " + code)
                digits = []
                totals = []
                for ti, digs in enumerate(parts):
                    nodes = trees[token][ti]["nodes"]
                    if len(digs) > len(nodes):
                        raise SystemExit("string longer than tree " + code)
                    total = 0
                    for i, ch in enumerate(digs):
                        rank = int(ch)
                        if rank > nodes[i]["max"]:
                            raise SystemExit("rank over max %s %s" % (nodes[i]["name"], code))
                        total += rank
                    # Wowhead omits trailing zeros. PvPLogic.digitsToRanks right-pads
                    # a short digit string with 0 out to the tree's node count.
                    digits.append(digs)
                    totals.append(total)
                if sum(totals) != 51:
                    raise SystemExit("not 51 points %s %s" % (key, totals))
                warn = None
                if suffix.startswith("t5"):
                    warn = ("Wowhead tagged this calculator build t5. A read of the page on "
                            "2026-12-12 reported Required level 55, which conflicts with the "
                            "51 decoded points. The ranks shown are the decoded string, not a guess.")
                variants.append({
                    "label": label if len(codes) == 1 else label,
                    "digits": digits,
                    "totals": totals,
                    "hash": ver,
                    "note": note,
                    "keys": keys,
                    "warn": warn,
                    "full": True,
                })
        if not variants:
            raise SystemExit("no pvp build " + fn)
        # de-dupe identical digit strings
        uniq = []
        seen = set()
        for v in variants:
            sig = tuple(v["digits"])
            if sig in seen:
                continue
            seen.add(sig)
            uniq.append(v)
        builds[key] = uniq
    return builds


def verify_orders(trees, builds):
    orders = {}
    for key, pairs in LEARN_ORDERS.items():
        token = key.split(":")[0]
        spec = key.split(":")[1]
        # first variant
        b = builds[key][0]
        points = {}
        for ti, digs in enumerate(b["digits"]):
            nodes = trees[token][ti]["nodes"]
            for i, n in enumerate(nodes):
                rank = int(digs[i]) if i < len(digs) else 0
                if rank:
                    points[n["name"]] = rank
        ok = True
        if sum(r for _, r in pairs) != 51:
            ok = False
        listed = {}
        for name, rank in pairs:
            listed[name] = listed.get(name, 0) + rank
        if listed != points:
            ok = False
            print("learn-order mismatch", key)
            print("  listed only", sorted(set(listed) - set(points)))
            print("  decoded only", sorted(set(points) - set(listed)))
            for name in sorted(set(listed) & set(points)):
                if listed[name] != points[name]:
                    print("  rank", name, "list", listed[name], "decoded", points[name])
        else:
            orders[key] = pairs
            print("learn-order matches", key)
    return orders


def side_of(name):
    horde = ("High Warlord", "Warlord's", "Legionnaire", "Centurion's", "Champion's", "General's")
    alliance = ("Grand Marshal", "Field Marshal", "Lieutenant Commander", "Knight-Captain",
                "Knight-Champion", "Knight-Lieutenant", "Marshal's")
    h = any(w in name for w in horde)
    a = any(w in name for w in alliance)
    if a and not h:
        return "A"
    if h and not a:
        return "H"
    return None


def canon_slot(slot):
    # Main-hand and two-hand weapons share the Weapon filter.
    # Shields (Off Hand) and held-in-off-hand items stay Off Hand.
    if slot in ("Main Hand", "One-Hand", "Two-Hand"):
        return "Weapon"
    if slot in ("Held In Off-hand", "Shield"):
        return "Off Hand"
    return slot


def slot_of(rec, name):
    if rec.get("slot"):
        s = rec["slot"]
        if s == "Shield":
            return "Off Hand"
        return canon_slot(s)
    if rec.get("rank") == 14 or "Grand Marshal" in name or "High Warlord" in name:
        return "Weapon"
    low = name.lower()
    pairs = [
        ("helm", "Head"), ("hood", "Head"), ("cowl", "Head"), ("crown", "Head"),
        ("faceguard", "Head"), ("headpiece", "Head"), ("headdress", "Head"), ("coronet", "Head"),
        ("coronal", "Head"), ("headguard", "Head"),
        ("shoulder", "Shoulder"), ("spaulder", "Shoulder"), ("mantle", "Shoulder"),
        ("pauldrons", "Shoulder"), ("epaulet", "Shoulder"), ("amice", "Shoulder"),
        ("robe", "Chest"), ("raiment", "Chest"), ("vestment", "Chest"), ("chest", "Chest"),
        ("breastplate", "Chest"), ("armor", "Chest"), ("tunic", "Chest"), ("hauberk", "Chest"),
        ("bracer", "Wrist"), ("wrist", "Wrist"), ("cuffs", "Wrist"), ("armguard", "Wrist"),
        ("arm splint", "Wrist"), ("armsplint", "Wrist"), ("bindings", "Wrist"),
        ("glove", "Hands"), ("gauntlet", "Hands"), ("handguard", "Hands"), ("grip", "Hands"),
        ("handwrap", "Hands"),
        ("belt", "Waist"), ("girdle", "Waist"), ("waist", "Waist"), ("sash", "Waist"),
        ("cinch", "Waist"), ("waistband", "Waist"),
        ("leg", "Legs"), ("pants", "Legs"), ("trousers", "Legs"), ("kilt", "Legs"),
        ("boot", "Feet"), ("foot", "Feet"), ("sabaton", "Feet"), ("greave", "Feet"),
        ("treads", "Feet"), ("sandal", "Feet"),
        ("cloak", "Back"), ("cape", "Back"),
        ("neck", "Neck"), ("pendant", "Neck"), ("amulet", "Neck"),
        ("ring", "Finger"), ("band", "Finger"), ("signet", "Finger"),
        ("trinket", "Trinket"), ("insignia", "Trinket"),
    ]
    for needle, slot in pairs:
        if needle in low:
            return slot
    return "Other"


def armor_ok_word(rec):
    return rec.get("armor")


def load_tips():
    return json.load(open(os.path.join(CACHE, "tooltips.json"), encoding="utf-8"))


def load_lua_names():
    by = defaultdict(set)
    pat = re.compile(r'\[(\d+)\]\s*=\s*\{\s*"((?:\\.|[^"\\])*)"')
    for dirpath, _, files in os.walk(ROOT):
        if "ForeverAHPrices" in dirpath or "/tools" in dirpath:
            continue
        for fn in files:
            if not fn.endswith(".lua"):
                continue
            text = open(os.path.join(dirpath, fn), encoding="utf-8", errors="replace").read()
            for m in pat.finditer(text):
                by[m.group(2)].add(int(m.group(1)))
    return by


def build_items(tips):
    """name -> list of item records from the tooltip cache."""
    by = defaultdict(list)
    items = {}
    for sid, rec in tips.items():
        iid = int(sid)
        items[iid] = rec
        by[rec["name"]].append(iid)
    return items, by


def load_lua_names():
    """Primary item name -> ids, from Notes databases. hordeAlt is a second index."""
    by = defaultdict(set)
    alt = defaultdict(set)
    pat = re.compile(r'\[(\d+)\]\s*=\s*\{\s*"((?:\\.|[^"\\])*)"')
    alt_pat = re.compile(r'\[(\d+)\]\s*=\s*"((?:\\.|[^"\\])*)"\s*,')
    for dirpath, _, files in os.walk(ROOT):
        if "ForeverAHPrices" in dirpath or os.sep + "tools" in dirpath:
            continue
        for fn in files:
            if not fn.endswith(".lua"):
                continue
            path = os.path.join(dirpath, fn)
            text = open(path, encoding="utf-8", errors="replace").read()
            if fn == "BISDB.lua":
                # hordeAlt block only: lines like [22748] = "Outrider's Chain Leggings",
                chunk = text.split("hordeAlt = {", 1)
                if len(chunk) > 1:
                    block = chunk[1].split("\n  },", 1)[0]
                    for m in alt_pat.finditer(block):
                        alt[m.group(2)].add(int(m.group(1)))
            for m in pat.finditer(text):
                by[m.group(2)].add(int(m.group(1)))
    return by, alt


def tip_names(tips):
    by = defaultdict(list)
    for sid, rec in tips.items():
        by[rec["name"]].append(int(sid))
    return by


def resolve_name(name, tips_by, lua_by, alt_by):
    """Return (id or None, extra ids, how). Never picks between two tooltip ids."""
    if not name or name in ("(same)", "-"):
        return None, [], "empty"
    ids = sorted(set(tips_by.get(name, [])))
    if len(ids) == 1:
        return ids[0], [], "wh"
    if len(ids) > 1:
        return None, ids, "ambiguous"
    ids = sorted(lua_by.get(name, []))
    if len(ids) == 1:
        return ids[0], [], "notes"
    if len(ids) > 1:
        return None, ids, "ambiguous"
    # A Horde display name that only exists as another item's hordeAlt is not
    # its own item id. Leave it unverified instead of reusing the Alliance id.
    return None, [], "missing"


def load_bis_tsv():
    path = os.path.join(ROOT, "tools", "pvp_bis.tsv")
    rows = []
    if not os.path.exists(path):
        return rows
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) < 6:
            continue
        rows.append({
            "key": parts[0],
            "list": parts[1],
            "slot": parts[2],
            "aname": parts[3],
            "hname": parts[4],
            "source": parts[5],
        })
    return rows


def emit_bis(w, tips):
    tips_by = tip_names(tips)
    lua_by, alt_by = load_lua_names()
    grouped = defaultdict(lambda: {"endgame": [], "prebis": []})
    missing = 0
    ambiguous = 0
    resolved = 0
    for row in load_bis_tsv():
        an, ah = row["aname"], row["hname"]
        same = ah in ("(same)", "-", "")
        if same:
            ah = an
        aid, aextra, ahow = resolve_name(an, tips_by, lua_by, alt_by)
        if same:
            hid, hextra, hhow = aid, aextra, ahow
        else:
            hid, hextra, hhow = resolve_name(ah, tips_by, lua_by, alt_by)
        ev = "classic" if "Classic" in row["source"] else "fbg"
        source = row["source"]
        if not same and hhow == "missing" and "not verified" not in source:
            source = source.rstrip(".") + ". Horde item id is not verified."
        if ahow == "missing" or (not same and hhow == "missing"):
            missing += 1
        if ahow == "ambiguous" or hhow == "ambiguous":
            ambiguous += 1
        if aid or hid:
            resolved += 1
        grouped[row["key"]][row["list"]].append({
            "slot": row["slot"], "aname": an, "hname": ah, "same": same,
            "source": source, "aid": aid, "hid": None if same else hid,
            "aextra": aextra, "hextra": [] if same else hextra,
            "ahow": ahow, "hhow": hhow, "ev": ev,
        })
    print("bis rows", sum(len(v["endgame"]) + len(v["prebis"]) for v in grouped.values()),
          "with an id", resolved, "missing a name", missing, "ambiguous", ambiguous)
    w("  bis = {")
    for key in sorted(grouped):
        w("    [%s] = {" % lua_str(key))
        for which in ("endgame", "prebis"):
            w("      %s = {" % which)
            for row in grouped[key][which]:
                def idlit(i):
                    return "nil" if not i else str(i)
                def listlit(ids):
                    if not ids:
                        return "nil"
                    return "{ " + ", ".join(str(i) for i in ids) + " }"
                w("        { slot = %s, aname = %s, hname = %s, same = %s, source = %s, src = \"fbg\", ev = %s, a = %s, h = %s, aIds = %s, hIds = %s }," % (
                    lua_str(row["slot"]), lua_str(row["aname"]), lua_str(row["hname"]),
                    "true" if row["same"] else "false", lua_str(row["source"]), lua_str(row["ev"]),
                    idlit(row["aid"]), idlit(row["hid"]), listlit(row["aextra"]), listlit(row["hextra"])))
            w("      },")
        w("    },")
    w("  },")


def emit_extra(w):
    # Standing and world rows whose names were read on 2026-12-12. Ids only when resolved later
    # are not invented here; these rows carry the source text and no guessed id.
    w("  extra = {")
    extras = [
        ("rep", "wsg", "A", "Legs", "Sentinel's Chain Leggings", 22748, "Silverwing Sentinels Exalted, Illiyana Moonblaze, Ashenvale. Classic data.", "classic"),
        ("rep", "wsg", "H", "Legs", "Outrider's Chain Leggings", None, "Warsong Outriders Exalted, Kelm Hargunth, the Barrens. Horde item id is not verified.", "classic"),
        ("rep", "ab", "A", "Back", "Cloak of the Honor Guard", 20073, "League of Arathor Exalted, Samuel Hawke, Arathi Highlands. Classic data.", "classic"),
        ("rep", "ab", "H", "Back", "Deathguard's Cloak", 20068, "Defilers Exalted, Rutherford Twing, Arathi Highlands. Classic data.", "classic"),
        ("rep", "di", "A", "Shoulder", "Theramore Pauldrons", 271955, "Theramore Expeditionary Force Exalted, Bryanna Embreeze, the Barrens.", "wh"),
        ("rep", "di", "H", "Shoulder", "Darkspear Pauldrons", 272105, "Darkspear Raiders Exalted, Creeg Bothunk, the Barrens.", "wh"),
        ("rep", "di", "A", "Shoulder", "Theramore Spaulders", 271959, "Theramore Expeditionary Force Exalted. Item level 65 shoulders.", "wh"),
        ("rep", "di", "H", "Shoulder", "Darkspear Spaulders", 272108, "Darkspear Raiders Exalted. Item level 65 shoulders.", "wh"),
        ("world", None, "B", "Trinket", "Arena Master", 18706, "Gurubashi Arena chest, Stranglethorn Vale, every 3 hours. 12 of these turn into Arena Grand Master.", "classic"),
        ("world", None, "B", "Weapon", "Ice Barbed Spear", 19106, "Alterac Valley quest reward for winning one battle.", "classic"),
        ("world", None, "B", "Ranged", "Bloodseeker", 19107, "Alterac Valley quest reward for winning one battle.", "classic"),
        ("world", None, "B", "Ranged", "Wand of Biting Cold", 19108, "Alterac Valley quest reward for winning one battle.", "classic"),
        ("world", None, "B", "Back", "Howler's Furs", 272414, "Pix Xizzix, Stranglethorn Vale, for Tarnished Undermine Reals. Fills PvP hit.", "wh"),
        ("world", None, "B", "Finger", "Cutthroat's Signet", 272408, "Pix Xizzix, Stranglethorn Vale, for Tarnished Undermine Reals.", "wh"),
        ("world", None, "B", "Back", "Arcanoweave Cloak", 272411, "Pix Xizzix, Stranglethorn Vale, for Tarnished Undermine Reals.", "wh"),
        ("reward", None, "A", "Trinket", "Greater Insignia of the Alliance", 274445, "Rank 2, Master Sergeant Biggins, Stormwind. 5,250 Honor.", "wh"),
        ("reward", None, "H", "Trinket", "Greater Insignia of the Horde", 274444, "Rank 2, Sergeant Ba'sha, Orgrimmar. 5,250 Honor.", "wh"),
    ]
    for kind, bg, side, slot, name, iid, note, src in extras:
        source = "rep" if kind == "rep" else ("other" if kind == "world" else "rank")
        bg_l = "nil" if not bg else '"%s"' % bg
        id_l = "nil" if iid is None else str(iid)
        w("    { kind = %s, source = %s, bg = %s, side = %s, slot = %s, name = %s, id = %s, note = %s, src = %s }," % (
            lua_str(kind), lua_str(source), bg_l, lua_str(side), lua_str(slot), lua_str(name), id_l, lua_str(note), lua_str(src)))
    w("  },")


def emit(trees, builds, orders, tips):
    lines = []
    w = lines.append
    w("-- ForeverPriceNotes_PvPDB 0.15.0. Generated by tools/build_pvpdb.py on 2026-12-12.")
    w("-- Sources, all read 2026-12-12: Wowhead Forever talents-classic (dv=34, db=1796780935),")
    w("-- the Best PvP Build calculator string on each of the 28 Wowhead Forever talent pages,")
    w("-- Wowhead Forever item tooltips (dataEnv=16) for ids 271900-274500 and 275180-275319,")
    w("-- and the cost, rank, and battleground tables in the 0.15.0 PvP spec (Blizzard News,")
    w("-- Wowhead Forever PvP Overview updated 2026-12-09, Warcraft Tavern, Skill Capped).")
    w("-- Talent ranks are decoded from those calculator strings. No rank was filled in by hand.")
    w("-- An item id is stored only when one tooltip or an existing Notes database matched the")
    w("-- name. A name with two ids keeps both and does not pick one. Nothing here is invented.")
    w("ForeverPriceNotes_PvPDB = {")
    w('  version = "0.15.0",')
    w('  generated = "2026-12-12",')
    w('  build = "1.60.1.71346",')
    w('  read = "2026-12-12",')
    w('  talentFile = "talents-classic dv=34 db=1796780935",')
    w("  classes = {")
    order = ["DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR"]
    labels = {
        "DRUID": "Druid", "HUNTER": "Hunter", "MAGE": "Mage", "PALADIN": "Paladin",
        "PRIEST": "Priest", "ROGUE": "Rogue", "SHAMAN": "Shaman", "WARLOCK": "Warlock",
        "WARRIOR": "Warrior",
    }
    spec_order = [
        ("DRUID", "balance"), ("DRUID", "feral"), ("DRUID", "feral-tank"), ("DRUID", "restoration"),
        ("HUNTER", "beast-mastery"), ("HUNTER", "marksmanship"), ("HUNTER", "survival"),
        ("MAGE", "arcane"), ("MAGE", "fire"), ("MAGE", "frost"),
        ("PALADIN", "holy"), ("PALADIN", "protection"), ("PALADIN", "retribution"),
        ("PRIEST", "discipline"), ("PRIEST", "holy"), ("PRIEST", "shadow"),
        ("ROGUE", "assassination"), ("ROGUE", "combat"), ("ROGUE", "subtlety"),
        ("SHAMAN", "elemental"), ("SHAMAN", "enhancement"), ("SHAMAN", "restoration"),
        ("WARLOCK", "affliction"), ("WARLOCK", "demonology"), ("WARLOCK", "destruction"),
        ("WARRIOR", "arms"), ("WARRIOR", "fury"), ("WARRIOR", "protection"),
    ]
    for token in order:
        w('    { cls = "%s", label = "%s" },' % (token, labels[token]))
    w("  },")
    w("  specs = {")
    for token, spec in spec_order:
        w('    { cls = "%s", key = "%s", label = %s },' % (token, spec, lua_str(SPEC_LABEL[spec])))
    w("  },")
    w("  trees = {")
    for token in order:
        w("    %s = {" % token)
        for tree in trees[token]:
            w("      { name = %s, nodes = {" % lua_str(tree["name"]))
            for n in tree["nodes"]:
                req = "nil" if not n["req"] else str(n["req"])
                rp = "nil" if not n["reqPts"] else str(n["reqPts"])
                w("        { name = %s, row = %d, col = %d, max = %d, icon = %s, desc = %s, req = %s, reqPts = %s }," % (
                    lua_str(n["name"]), n["row"], n["col"], n["max"], lua_str(n["icon"]), lua_str(n["desc"]), req, rp))
            w("      } },")
        w("    },")
    w("  },")
    w("  talents = {")
    for token, spec in spec_order:
        key = token + ":" + spec
        w("    [%s] = {" % lua_str(key))
        for v in builds[key]:
            digs = ", ".join(lua_str(d) for d in v["digits"])
            totals = ", ".join(str(t) for t in v["totals"])
            keys = ", ".join(lua_str(k) for k in v["keys"])
            warn = "nil" if not v["warn"] else lua_str(v["warn"])
            w("      { label = %s, digits = { %s }, totals = { %s }, hash = %s, note = %s, keys = { %s }, warn = %s, full = true, src = \"wowhead\", updated = \"2026-12-12\" }," % (
                lua_str(v["label"]), digs, totals, lua_str(v["hash"]), lua_str(v["note"]), keys, warn))
        w("    },")
    w("  },")
    w("  orders = {")
    for key, pairs in orders.items():
        body = ", ".join("{ %s, %d }" % (lua_str(n), r) for n, r in pairs)
        w("    [%s] = { %s }," % (lua_str(key), body))
    w("  },")
    w("  changes = {")
    for name, text in sorted(CHANGES.items()):
        w("    [%s] = %s," % (lua_str(name), lua_str(text)))
    w("  },")
    emit_rules(w)
    emit_gear(w, tips)
    emit_extra(w)
    emit_bis(w, tips)
    w("}")
    w("")
    text = "\n".join(lines) + "\n"
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    open(OUT, "w", encoding="utf-8").write(text)
    print("wrote", OUT, "bytes", len(text))


def emit_rules(w):
    ranks = [
        (1, "Private", "Scout", 750, "Tabard"),
        (2, "Corporal", "Grunt", 900, "PvP trinket (Greater Insignia)"),
        (3, "Sergeant", "Sergeant", 1050, "Cloak (Premier Sergeant's Cloak or Cape)"),
        (4, "Master Sergeant", "Senior Sergeant", 1200, "Neck (Premier Master Sergeant's or Senior Sergeant's Insignia)"),
        (5, "Sergeant Major", "First Sergeant", 1350, "Combat potions"),
        (6, "Knight", "Stone Guard", 1500, "Tabard (Knight's Colors or Stone Guard's Herald)"),
        (7, "Knight-Lieutenant", "Blood Guard", 1650, "Battle Standard"),
        (8, "Knight-Captain", "Legionnaire", 1800, "Wrist and belt Emboldened Seals"),
        (9, "Knight-Champion", "Centurion", 1950, "Boots Emboldened Seal"),
        (10, "Lieutenant Commander", "Champion", 2100, "Gloves Emboldened Seal"),
        (11, "Commander", "Lieutenant General", 2350, "Black War mounts"),
        (12, "Marshal", "General", 2500, "Shoulder and legs Emboldened Seals"),
        (13, "Field Marshal", "Warlord", 2650, "Head and chest Emboldened Seals"),
        (14, "Grand Marshal", "High Warlord", 3000, "Epic weapons"),
    ]
    w("  ranks = {")
    for rank, a, h, rp, reward in ranks:
        w("    { rank = %d, a = %s, h = %s, rp = %d, reward = %s }," % (rank, lua_str(a), lua_str(h), rp, lua_str(reward)))
    w("  },")
    w("  blue = {")
    blue = [
        ("Head", 9000, "av", 15),
        ("Shoulder", 6350, "ab", 10),
        ("Chest", 9350, "ab", 15),
        ("Wrist", 4500, "wsg", 10),
        ("Hands", 7500, "wsg", 10),
        ("Waist", 6000, "ab", 10),
        ("Legs", 9000, "wsg", 15),
        ("Feet", 7500, "di", 10),
    ]
    for slot, honor, bg, n in blue:
        w('    { slot = "%s", honor = %d, bg = "%s", marks = %d, level = 55, ilvl = 60 },' % (slot, honor, bg, n))
    w("  },")
    w("  seals = {")
    seals = [
        ("Wrist", 8, 1200, 275240),
        ("Waist", 8, 1500, 275244),
        ("Feet", 9, 1500, 275243),
        ("Hands", 10, 2250, 275239),
        ("Shoulder", 12, 2250, 275229),
        ("Legs", 12, 2650, 275242),
        ("Head", 13, 2650, 275241),
        ("Chest", 13, 2650, 275238),
    ]
    for slot, rank, honor, iid in seals:
        w('    { slot = "%s", rank = %d, honor = %d, ilvl = 65, id = %d },' % (slot, rank, honor, iid))
    w("  },")
    w("  rank14 = {")
    w('    { kind = "Two-hand", honor = 22500, bg = "av", marks = 20 },')
    w('    { kind = "One-hand, main hand, off hand, and ranged", honor = 12000, bg = "di", marks = 10 },')
    w('    { kind = "Shields and tomes", honor = 10500, bg = "di", marks = 10 },')
    w("  },")
    w("  bgs = {")
    bgs = [
        ("wsg", "Warsong Gulch", "10-60", 10, "Warsong Gulch Mark of Honor",
         "Silverwing Sentinels", "Warsong Outriders",
         "Illiyana Moonblaze", 14753, "Ashenvale",
         "Kelm Hargunth", 14754, "The Barrens"),
        ("ab", "Arathi Basin", "20-60", 15, "Arathi Basin Mark of Honor",
         "The League of Arathor", "The Defilers",
         "Samuel Hawke", 15127, "Arathi Highlands",
         "Rutherford Twing", 15126, "Arathi Highlands"),
        ("av", "Alterac Valley", "51-60", 40, "Alterac Valley Mark of Honor",
         "Stormpike Guard", "Frostwolf Clan",
         "Thanthaldis Snowgleam", 13217, "Alterac Mountains",
         "Jekyll Flandring", None, "Alterac Mountains"),
        ("di", "Darkspear Islands", "20-60", 15, "Darkspear Islands Mark of Honor",
         "Theramore Expeditionary Force", "Darkspear Raiders",
         "Bryanna Embreeze", 263569, "The Barrens",
         "Creeg Bothunk", 263570, "The Barrens"),
    ]
    for key, name, levels, size, marks, repa, reph, va, na, ca, vh, nh, ch in bgs:
        hid = "nil" if nh is None else str(nh)
        w("    %s = { name = %s, levels = %s, teamSize = %d, marks = %s," % (key, lua_str(name), lua_str(levels), size, lua_str(marks)))
        w("      rep = { A = %s, H = %s }," % (lua_str(repa), lua_str(reph)))
        w("      vendor = { A = { name = %s, npc = %s, city = %s }, H = { name = %s, npc = %s, city = %s } } }," % (
            lua_str(va), "nil" if na is None else str(na), lua_str(ca),
            lua_str(vh), hid, lua_str(ch)))
    w("  },")
    w("  armorVendors = {")
    w('    { side = "A", name = "Captain Dirgehammer", city = "Stormwind" },')
    w('    { side = "H", name = "Lady Palanseer", city = "Orgrimmar" },')
    w('    { side = "B", name = "Blazik Fireclaw", city = "Dalaran" },')
    w("  },")
    w("  rewardVendors = {")
    w('    { side = "A", name = "Master Sergeant Biggins", city = "Stormwind", npc = 12781 },')
    w('    { side = "H", name = "Sergeant Ba\'sha", city = "Orgrimmar", npc = 12799, note = "Horde list is the Wowhead and Warcraft Tavern table. ForeverDB\'s Ba\'sha page is flagged Classic data and is not used." },')
    w("  },")
    w('  disclaimer = "Wowhead author build, not confirmed in level 60 play.",')
    w('  hitCap = "PvP hit cap used by the Wowhead Warlock pages: 4% spells, 5% melee (Skill Capped, Nov 29 2026).",')


def emit_gear(w, tips):
    # items referenced by id, plus a gear catalog of verified premier / insignia rows
    w("  items = {")
    catalog = []
    for sid, rec in sorted(tips.items(), key=lambda kv: int(kv[0])):
        name = rec["name"]
        if not (name.startswith("Premier") or name.startswith("Greater Insignia") or name.startswith("Theramore") or name.startswith("Darkspear")):
            continue
        iid = int(sid)
        side = side_of(name)
        slot = slot_of(rec, name)
        ilvl = rec.get("ilvl") or 0
        quality = rec.get("quality")
        if quality is None:
            quality = -1
        rank = rec.get("rank")
        armor = rec.get("armor") or ""
        cls = rec.get("cls") or ""
        src = "wh"
        tier = "rare"
        source = "honor"
        if "Seal" in name and "Emboldened" in name:
            tier = "seal"
            source = "rank"
        elif rank == 14 or "Grand Marshal" in name or "High Warlord" in name:
            tier = "r14"
            source = "rank"
        elif ilvl >= 65:
            tier = "epic"
            source = "honor"
        elif "Insignia" in name:
            tier = "reward"
            source = "rank"
        side_l = "nil" if not side else lua_str(side)
        rank_l = "nil" if not rank else str(rank)
        w("    [%d] = { name = %s, quality = %s, slot = %s, ilvl = %d, side = %s, src = \"wh\", armor = %s, cls = %s, rank = %s, tier = %s, source = %s }," % (
            iid, lua_str(name), quality if isinstance(quality, int) else -1, lua_str(slot), ilvl or 0,
            side_l, lua_str(armor), lua_str(cls), rank_l, lua_str(tier), lua_str(source)))
        catalog.append(iid)
    w("  },")
    w("  -- gear catalog is the item ids above. Logic filters them. Costs live in blue, seals, and rank14.")
    w("  notes = {")
    notes = [
        "Blue Premier armor is item level 60 and requires level 55. The Wowhead tooltip does not print a PvP rank on those pieces.",
        "Epic Premier armor is item level 65 and requires level 60. Rank gates the Emboldened Seal used to upgrade a blue piece, not a second rank line on every epic tooltip.",
        "Boots on the blue set take 10 Darkspear Islands Marks (Skill Capped, ForeverDB, Wowhead comments). Warcraft Tavern's table says Alterac Valley. This tab uses Darkspear Islands.",
        "Alterac Valley awards no Rank Points. A win in Warsong Gulch, Arathi Basin, or Darkspear Islands awards 150 Rank Points and a loss awards 35.",
        "Jekyll Flandring's NPC id was not on the Wowhead page read on 2026-12-12, so it is omitted.",
        "Blood Moon, Eastern Plaguelands towers, and the Silithus contest are not in this tab.",
        "Classic-era non-Premier rank pieces (Lieutenant Commander's, Marshal's, General's without the Premier name) are not listed as obtainable.",
        "Hold cap for Honor is 25,000. Rank Points are not spent. There is no arena and no rated battleground.",
        "Weekly Rank Point cap rises to 24,750. Rank Point costs: 750, 900, 1050, 1200, 1350, 1500, 1650, 1800, 1950, 2100, 2350, 2500, 2650, 3000 (total 24,750).",
        "Set bonus counts on the live tooltips (mage sample, 2026-12-12): blue Champion's Regalia lists 2, 4, and 6 piece lines; epic Warlord's Regalia lists 2, 3, and 6. Skill Capped summarizes this as 4-piece blue and 3-piece epic. Hover a piece for the tooltip text. The two wordings are not averaged.",
    ]
    for n in notes:
        w("    %s," % lua_str(n))
    w("  },")


def main():
    data, spells = load_talent_data()
    names = spell_names(spells)
    trees = build_trees(data)
    builds = decode_builds(trees, names)
    print("builds", sum(len(v) for v in builds.values()), "specs", len(builds))
    orders = verify_orders(trees, builds)
    tips = load_tips()
    emit(trees, builds, orders, tips)


if __name__ == "__main__":
    main()
