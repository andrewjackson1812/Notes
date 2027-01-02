#!/usr/bin/env python3
"""Notes 0.19.0 BG Tracker check (daily W-L and Call to Arms added): runs bg_tracker_sim.lua on the addon and proves
each red mutant fails (exit 1 with at least one FAIL line). Also runs
minimap_menu_sim.lua (right-click menu on the Notes minimap button) and its red mutants."""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.join(HERE, "bg_tracker_sim.lua")
ADDON = sys.argv[1] if len(sys.argv) > 1 else "ForeverPriceNotes"
REPO = os.path.dirname(os.path.abspath(ADDON.rstrip("/")))
L, U, C, S = "BGTrackerLogic.lua", "BGTracker.lua", "Core.lua", "SettingsLogic.lua"

MUTANTS = [
    ("av_counted", [(L, 'then return nil, nil, "untracked" end -- Alterac Valley', 'then return "av", "AV", "ranked" end -- Alterac Valley'),
                    (U, '  if S.curKind == "ranked" then\n    key, label = S.curKey, S.curLabel', '  if S.curKind == "ranked" or S.curKind == "untracked" then\n    key, label = "wsg", "WSG"')]),
    ("av_row_kept", [(L, '      if B.IsRanked(key) and type(r) == "table" then', '      if type(key) == "string" and type(r) == "table" then')]),
    ("no_reload_dedupe", [(U, '  if c.counted then\n    logSnapshot("match:dup")\n    return false\n  end', '  if false then\n    return false\n  end')]),
    ("loss_counts_win", [(U, 'and win == true then\n    changed = B.AddWin', 'and win ~= nil then\n    changed = B.AddWin')]),
    ("rp_ignores_rank_base", [(L, '    before = plainNumber(callPlain(totalForLevel, B.RANK_FACTION_ID, level))', '    before = 0')]),
    ("late_rp_never_expires", [(U, 'clock() - c.leftAt <= B.PENDING_SECONDS', 'true')]),
    ("secret_not_guarded", [(L, 'function B.Plain(v)\n  if B.IsSecret(v) then return nil end', 'function B.Plain(v)')]),
    ("unreadable_result_final", [(U, '  if win == nil and (kind == "ranked") then', '  if false then')]),
    ("off_keeps_events", [(U, '  if t and t.shown then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end', '  if t then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end')]),
    ("no_day_rollover", [(L, '  t.rows = {}\n  t.day = dayKey\n  return true', '  t.day = dayKey\n  return true')]),
    ("locked_takes_mouse", [(U, '  local passThrough = (t and t.locked) or inCombat()', '  local passThrough = false')]),
    ("background_always_shown", [(U, '  fill(hoverBG, 0, 0, 0, 0.35)\n  hoverBG:Hide()', '  fill(hoverBG, 0, 0, 0, 0.35)')]),
    ("pos_not_saved", [(U, '  if type(point) == "string" and x and y then t.pos = { point', '  if false then t.pos = { point')]),
    ("other_bg_ranked", [(L, '    return nil, nil, "untracked"\n  end\n  return nil, nil, "none"', '    return "bg:other", "Other BG", "ranked"\n  end\n  return nil, nil, "none"')]),
    ("log_uncapped", [(L, '  while #l.log > max do table.remove(l.log, 1) end', '')]),
    ("no_settings_entry", [(S, 'id = "pn_bgtracker"', 'id = "pn_bgtracker_x"')]),
    ("no_slash", [(C, 'elseif cmd == "bgtracker" or cmd == "bg" then', 'elseif cmd == "bgtracker_x" then')]),
    # Review fixes (Claude, PR #6)
    ('shared_character_state', [(U, '  return B.Char(t, key)\n', '  return B.Char(t, "shared")\n')]),
    ('credit_after_switch', [(U, '  if newVisit then\n    -- Credit anything earned since the last read to the previous place first,\n    -- while S.cur* and c.lastBG still describe it.\n    forgetAfterUntracked()\n    creditDelta(c, "enter", { freshOnly = freshOnly })\n  elseif freshOnly then\n    creditDelta(c, how, { freshOnly = true })\n  end\n', '  if false then\n  elseif freshOnly then\n    creditDelta(c, how, { freshOnly = true })\n  end\n'), (U, '  c.visitKey = key\n  c.lastBG, c.lastBGLabel, c.leftAt = key, label, nil\n', '  c.visitKey = key\n  if newVisit then creditDelta(c, "enter", { freshOnly = freshOnly }) end\n  c.lastBG, c.lastBGLabel, c.leftAt = key, label, nil\n')]),
    ('off_keeps_visit_state', [(U, '    if wasShown then clearVisit(c) end\n', '')]),
    ('no_stale_baseline_guard', [(U, '  if opts.freshOnly then\n    local at', '  if false then\n    local at')]),
    ('no_jump_cap', [(U, '  if total - jumpRef > jumpCap(t) then', '  if false then')]),
    ('joined_is_new_visit', [(U, '  local sameVisit = wasIn and prevKey == key', '  local sameVisit = wasIn and prevKey == key and how ~= "joined"')]),
    ('no_relog_finished_count', [(U, '  else\n    countFinishedIfNeeded(c)\n  end', '  end')]),
    ('no_resetpos', [(U, '  elseif arg == "resetpos" then', '  elseif arg == "resetpos_x" then')]),
    ('score_log_unthrottled', [(U, '    if sig == S.scoreSig then return end', '')]),
    ("av_clears_previous", [(U, '    if wasIn and c.lastBG and B.IsRanked(prevKey) then c.leftAt = c.leftAt or clock() end', '    c.lastBG, c.lastBGLabel, c.leftAt = nil, nil, nil')]),
    # Round 2 review fixes (Claude, PR #6 R2)
    ('off_keeps_last_bg', [(U, '  c.lastBG, c.lastBGLabel, c.leftAt = nil, nil, nil\n  c.otherAt, c.otherDone = nil, nil\nend\n', '  c.otherAt, c.otherDone = nil, nil\nend\n')]),
    ('left_at_nil_counts_as_recent', [(U, 'elseif c.lastBG and c.leftAt and clock() - c.leftAt >= 0 and clock() - c.leftAt <= B.PENDING_SECONDS then', 'elseif c.lastBG and (not c.leftAt or clock() - c.leftAt <= B.PENDING_SECONDS) then')]),
    ('init_before_guid_uses_name_realm', [(U, '    S.loginPending = true\n', '    S.loginPending = false\n')]),
    ('no_name_realm_merge', [(U, '  if guid and nr then B.MergeNameRealm(t, guid, nr) end\n', ''), (L, '  B.MergeNameRealm(t, guid, nr)\n', '')]),
    ('other_bg_no_two_minute_cutoff', [(U, 'if c.otherDone or not since or since < 0 or since > B.OTHER_BG_GRACE then', 'if c.otherDone then')]),
    ('other_bg_no_match_complete_cutoff', [(U, 'if c.otherDone or not since or since < 0 or since > B.OTHER_BG_GRACE then', 'if not since or since < 0 or since > B.OTHER_BG_GRACE then')]),
    ('low_read_taken_at_once', [(U, '  if delta < 0 then\n', '  if false then\n')]),
    ('idle_timer_while_off', [(U, '  if not t0 or not t0.shown then return end -- off: no idle timer\n', '')]),
    ('jump_cap_not_configurable', [(U, '  local v = t and tonumber(t.rpJumpCap)\n', '  local v = nil\n')]),
    # Round 3 review fixes (Claude, PR #6 R3)
    ('leaving_untracked_keeps_last_bg', [(U, '  local function forgetAfterUntracked()\n    if prevUntracked then', '  local function forgetAfterUntracked()\n    if false then')]),
    ('drop_rebase_forgets_high_water', [(U, '    if not dropFrom or base > dropFrom then c.dropFrom = base end\n', '')]),
    ('drop_return_credited_in_full', [(U, '  if dropFrom then\n    if total <= dropFrom then', '  if false then\n    if total <= dropFrom then')]),
    ('no_cap_slash', [(U, '  elseif arg == "cap" then\n', '  elseif arg == "cap_x" then\n')]),
    ('cap_slash_accepts_bad_input', [(U, 'n > 0 and n < math.huge and n == math.floor(n) then', 'n ~= nil then')]),
    # 0.19.0: daily W-L record and Call to Arms highlight
    ("loss_not_counted", [(U, '  elseif (kind == "ranked") and outcome == "loss" then', '  elseif false then')]),
    ("draw_counts_loss", [(L, '  if winner == 0 or winner == 1 then return "loss" end\n  return "draw"', '  return "loss"')]),
    ("legacy_losses_nil", [(L, 'losses = num(r.losses, 0), rp = num(r.rp, 0) }', 'losses = r.losses, rp = num(r.rp, 0) }')]),
    ("total_losses_not_summed", [(L, '    tl = tl + (tonumber(r.losses) or 0)\n', '')]),
    ("no_thousands_comma", [(L, '  return string.format("%s: %d-%d, %s Rank"', '  return string.format("%s: %d-%d, %d Rank"')]),
    ("cta_start_ignores_hour", [(L, '    if st then return now >= st and (not en or now < en) end', '    if st then return true end')]),
    ("cta_end_ignores_hour", [(L, '    if en then return now < en and (not st or now >= st) end', '    if en then return true end')]),
    ("cta_fallback_shift", [(L, 'ab  = B.DaysFromCivil(2026, 4, 28) * 1440 + 8 * 60,', 'ab  = B.DaysFromCivil(2026, 4, 27) * 1440 + 8 * 60,')]),
    ("cta_fallback_preferred", [(U, '  if calKey then\n    S.ctaKey, S.ctaSource = calKey, "calendar"', '  if false then\n    S.ctaKey, S.ctaSource = calKey, "calendar"')]),
    ("cta_rows_never_reset", [(U, '  else\n    fontObject(fs, "GameFontHighlight")\n    if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end\n  end\nend', '  end\nend')]),
    ("cta_no_outline", [(U, 'if path and fs.SetFont then pcall(fs.SetFont, fs, path, size or 12, "OUTLINE") end', '')]),
    ("cta_month_offset_ignored", [(U, 'if vm and vy then offset = (now.year - vy) * 12 + (now.month - vm) end', 'if vm and vy then offset = 0 end')]),
    ("cta_rejects_unopened_month", [(U, 'if offset < -24 or offset > 400 then return nil, "calendar month offset out of range" end', 'if math.abs(offset) > 1 then return nil, "viewed month far from today" end')]),
    ("cta_secret_title_used", [(U, '      local title = field(e, "title")', '      local okT, title = pcall(function() return e.title end)'),
                            (L, 'function B.CtAKeyFromTitle(title)\n  title = plainString(title)', 'function B.CtAKeyFromTitle(title)')]),
    ("cta_nonholiday_counted", [(U, '      if not (type(calType) == "string" and calType ~= "HOLIDAY") then', '      if true then')]),
    ("cta_end_timer_tuesday_only", [(U, '    if endDelay < delay then delay = endDelay end', '    if false then delay = endDelay end')]),
    ("cta_pew_after_login_pending", [(U, '  if event == "PLAYER_ENTERING_WORLD" and t.shown and not S.calPewRetry then\n    S.calPewRetry = true\n    if S.calLoads < 8 then openCalendar(_G.C_Calendar or {}) end\n  end\n  if S.loginPending and (event == "PLAYER_LOGIN" or B.PlayerGUID() or event == "PLAYER_ENTERING_WORLD") then', '  if S.loginPending and (event == "PLAYER_LOGIN" or B.PlayerGUID() or event == "PLAYER_ENTERING_WORLD") then')]),
    ("cta_event_registered_when_off", [(U, '  if l and l.on then for _, e in ipairs(LOG_EVENTS) do want[e] = true end end', '  if l and l.on then for _, e in ipairs(LOG_EVENTS) do want[e] = true end end\n  want["CALENDAR_UPDATE_EVENT_LIST"] = true')]),
]

MENU_SIM = os.path.join(HERE, "minimap_menu_sim.lua")
B = "BGTracker.lua"

MENU_MUTANTS = [
    ("right_click_still_hides", [(C, 'if not (ns.MinimapMenu_Toggle and ns.MinimapMenu_Toggle(self)) then self.fpnHideSelf() end', 'self.fpnHideSelf()')]),
    ("menu_toggle_noop", [(B, '    ns.BGTracker_Slash("")\n  elseif id == "bgedit" then', '  elseif id == "bgedit" then')]),
    ("menu_sets_shown_directly", [(B, '    ns.BGTracker_Slash("")\n  elseif id == "bgedit" then', '    local t = state()\n    if t then t.shown = not t.shown end\n  elseif id == "bgedit" then')]),
    ("state_label_fixed", [(B, 'label = "BG Tracker: " .. (mmShown() and "On" or "Off")', 'label = "BG Tracker: On"')]),
    ("pick_keeps_menu_open", [(B, '  local owner = mmOwner\n  mmClose()\n', '  local owner = mmOwner\n')]),
    ("no_outside_close", [(B, '    if mmOverMenu(f) then return end\n    -- A right press', '    if true then return end\n    -- A right press')]),
    ("dismiss_uses_mmOver", [(B, '    if mmOverMenu(f) then return end\n    -- A right press', '    if mmOver(f) then return end\n    -- A right press')]),
    ("overmenu_skips_cursor", [(B, '  return mmCursorIn(f)\nend', '  return false\nend')]),
    ("second_right_reopens", [(B, '    if mmClosedByOwnerActive() then\n      mmClearClosedByOwner()', '    if false then\n      mmClearClosedByOwner()'),
                              (B, '  if mm and mm:IsShown() then\n    mmMarkClosedByOwner()', '  if false then\n    mmMarkClosedByOwner()')]),
    ("hide_option_removed", [(B, '    { id = "hide", label = "Hide minimap button" },\n', '')]),
    ("not_in_special_frames", [(B, '    if not present then _G.UISpecialFrames[#_G.UISpecialFrames + 1] = MM_NAME end\n', '')]),
    ("no_screen_clamp", [(B, '    if sw and cx + w > sw then cx = math.max(0, sw - w) end\n', ''),
                         (B, '    if cy - h < 0 then cy = h end\n', '')]),
    ("uses_blizzard_dropdown", [(B, 'local mm, mmRows, mmDismiss, mmOwner, mmClosedByOwner = nil, {}, nil, nil, false\n', 'local mm, mmRows, mmDismiss, mmOwner, mmClosedByOwner = nil, {}, nil, nil, false\nlocal _dd = _G.UIDropDownMenu\n')]),
    ("tooltip_old_hint", [(C, 'GameTooltip:AddLine("Right-click: menu (BG Tracker on/off)", 1, 1, 1)', 'GameTooltip:AddLine("Right-click: hide (/pnotes minimap to show)", 1, 1, 1)')]),
]

def run(addon, sim=SIM):
    p = subprocess.run(["lua5.1", sim, "--addon", addon], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr

def mutants(lst, sim, label):
    bad = 0
    for name, edits in lst:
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
                print(f"{label} red mutant {name}: NOT APPLIED (pattern missing)")
                bad += 1
                continue
            rc, out = run(addon, sim)
            kinds = sorted({line.split("]")[0][6:] for line in out.splitlines() if line.startswith("FAIL [")})
            if rc != 0 and kinds:
                print(f"{label} red mutant {name} -> [{', '.join(kinds)}] fails as expected")
            else:
                print(f"{label} red mutant {name}: NOT CAUGHT (rc={rc})")
                bad += 1
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    return bad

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
    rc, out = run(ADDON, MENU_SIM)
    print(out.strip())
    mbad = 0
    if rc != 0:
        print("minimap_menu_check: FAIL (clean addon)")
        mbad += 1
    mbad += mutants(MENU_MUTANTS, MENU_SIM, "minimap")
    m = len(MENU_MUTANTS)
    print(f"minimap_menu_check: {'PASS' if mbad == 0 else 'FAIL'} ({m - mbad}/{m} red mutants fail as expected)")
    return 0 if bad == 0 and mbad == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
