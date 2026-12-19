#!/usr/bin/env python3
"""Notes 0.18.0 BG Tracker check: runs bg_tracker_sim.lua on the addon and proves
each red mutant fails (exit 1 with at least one FAIL line)."""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.join(HERE, "bg_tracker_sim.lua")
ADDON = sys.argv[1] if len(sys.argv) > 1 else "ForeverPriceNotes"
REPO = os.path.dirname(os.path.abspath(ADDON.rstrip("/")))
L, U, C, S = "BGTrackerLogic.lua", "BGTracker.lua", "Core.lua", "SettingsLogic.lua"

MUTANTS = [
    ("av_counted", [(L, 'if map == B.AV.map or ui == B.AV.ui or name == B.AV.name:lower() then return "av", nil, "av" end',
                    'if false then return "av", nil, "av" end')]),
    ("av_row_kept", [(L, 'if type(key) == "string" and key ~= "av" and type(r) == "table" then', 'if type(key) == "string" and type(r) == "table" then')]),
    ("no_reload_dedupe", [(U, '  if t.counted then\n    logSnapshot("match:dup")\n    return\n  end', '  if false then\n    return\n  end')]),
    ("loss_counts_win", [(U, 'and win == true then\n    B.AddWin', 'and win ~= nil then\n    B.AddWin')]),
    ("rp_ignores_rank_base", [(L, '    before = plainNumber(callPlain(totalForLevel, B.RANK_FACTION_ID, level))', '    before = 0')]),
    ("late_rp_never_expires", [(U, '(not t.leftAt or clock() - t.leftAt <= B.PENDING_SECONDS)', 'true')]),
    ("secret_not_guarded", [(L, 'function B.Plain(v)\n  if B.IsSecret(v) then return nil end', 'function B.Plain(v)')]),
    ("unreadable_result_final", [(U, '  if win == nil and (kind == "ranked" or kind == "other") then', '  if false then')]),
    ("off_keeps_events", [(U, '  if t and t.shown then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end', '  if t then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end')]),
    ("no_day_rollover", [(L, '  t.rows = {}\n  t.day = dayKey\n  return true', '  t.day = dayKey\n  return true')]),
    ("locked_takes_mouse", [(U, '  local passThrough = (t and t.locked) or inCombat()', '  local passThrough = false')]),
    ("background_always_shown", [(U, '  fill(hoverBG, 0, 0, 0, 0.35)\n  hoverBG:Hide()', '  fill(hoverBG, 0, 0, 0, 0.35)')]),
    ("pos_not_saved", [(U, '  if type(point) == "string" and x and y then t.pos = { point', '  if false then t.pos = { point')]),
    ("unknown_bg_as_number", [(L, '  return "bg:unknown", "Other BG", "other"', '  return "bg:" .. tostring(map), tostring(map), "other"')]),
    ("log_uncapped", [(L, '  while #l.log > max do table.remove(l.log, 1) end', '')]),
    ("no_settings_entry", [(S, 'id = "pn_bgtracker"', 'id = "pn_bgtracker_x"')]),
    ("no_slash", [(C, 'elseif cmd == "bgtracker" or cmd == "bg" then', 'elseif cmd == "bgtracker_x" then')]),
]

def run(addon):
    p = subprocess.run(["lua5.1", SIM, "--addon", addon], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr

def stage(tmp):
    dst = os.path.join(tmp, "repo")
    shutil.copytree(REPO, dst, ignore=shutil.ignore_patterns(".git"))
    return os.path.join(dst, os.path.basename(ADDON.rstrip("/")))

def main():
    rc, out = run(ADDON)
    print(out.strip())
    bad = 0
    if rc != 0:
        print("bg_tracker_check: FAIL (clean addon)")
        return 1
    for name, edits in MUTANTS:
        tmp = tempfile.mkdtemp(prefix="bgt_")
        try:
            addon = stage(tmp)
            applied = True
            for fn, a, b in edits:
                p = os.path.join(addon, fn)
                s = open(p, encoding="utf-8").read()
                if a not in s:
                    applied = False
                    break
                open(p, "w", encoding="utf-8").write(s.replace(a, b, 1))
            if not applied:
                print(f"red mutant {name}: NOT APPLIED (pattern missing)")
                bad += 1
                continue
            rc, out = run(addon)
            kinds = sorted({line.split("]")[0][6:] for line in out.splitlines() if line.startswith("FAIL [")})
            if rc != 0 and kinds:
                print(f"red mutant {name} -> [{', '.join(kinds)}] fails as expected")
            else:
                print(f"red mutant {name}: NOT CAUGHT (rc={rc})")
                bad += 1
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    n = len(MUTANTS)
    print(f"bg_tracker_check: {'PASS' if bad == 0 else 'FAIL'} ({n - bad}/{n} red mutants fail as expected)")
    return 0 if bad == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
