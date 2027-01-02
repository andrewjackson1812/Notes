#!/usr/bin/env python3
"""Notes 0.17.0 copy chat check: runs notes_chat_copy_sim.lua on the addon and
proves each red mutant fails with the expected finding kind."""
import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.join(HERE, "notes_chat_copy_sim.lua")
LUA = "lua5.1"
CL, CC, CO, LP = "ChatCopyLogic.lua", "ChatCopy.lua", "Core.lua", "LayoutPlan.lua"
MUTANTS = [
    ("no_secret_guard_event", [(CL, "  if isSecret(text) then return ns.CHAT_COPY_SECRET_LINE, true end\n  local plainText = ns.ChatCopy_Plain(text)\n", "  local plainText = text\n")], "secret"),
    ("no_secret_guard_history", [(CL, "    if isSecret(text) then\n      lines[#lines + 1] = ns.CHAT_COPY_SECRET_LINE\n      hidden = hidden + 1\n    else\n      local plain = ns.ChatCopy_Plain(text)", "    if false then\n      lines[#lines + 1] = ns.CHAT_COPY_SECRET_LINE\n      hidden = hidden + 1\n    else\n      local plain = text")], "secret"),
    ("strip_keeps_links", [(CL, "            out[#out + 1] = s:sub(h1 + 2, h2 - 1)\n", "            out[#out + 1] = s:sub(i, h2 + 1)\n")], "strip"),
    ("ring_uncapped", [(CL, "  while #lines > cap do\n", "  while false do\n")], "ring"),
    ("history_oldest_first_wrong", [(CL, "  local first = math.max(1, n - cap + 1)\n  local lines, hidden = {}, 0\n  for i = first, n do", "  local first = math.max(1, n - cap + 1)\n  local lines, hidden = {}, 0\n  for i = 1, math.min(n, cap) do")], "source"),
    ("no_ring_fallback", [(CL, '  return out, (type(ring) == "table" and ring.hidden) or 0, "captured"', '  return {}, 0, "captured"')], "source"),
    ("autofocus_default", [(CC, "  edit:SetAutoFocus(false)\n", "")], "autofocus"),
    ("select_all_no_mouseup", [(CC, '  C.selectAll:SetScript("OnMouseUp", function(_, btn)', '  C.selectAll:SetScript("OnClick", function(_, btn)')], "focus"),
    ("no_escape_list", [(CC, '    if not present then UISpecialFrames[#UISpecialFrames + 1] = "ForeverPriceNotesChatCopy" end\n', "")], "close"),
    ("insert_line_number_dropped", [(CC, "local pos = C.edit and plainNumber(C.edit:GetCursorPosition()) or #t", "local pos = C.edit and tonumber(plain(C.edit:GetCursorPosition())) or #t")], "insert"),
    ("calls_copy_to_clipboard", [(CC, "  local okIns, room = api.insertNote(piece)\n", "  local okIns, room = api.insertNote(piece)\n  if CopyToClipboard then CopyToClipboard(piece) end\n")], "clipboard"),
    ("close_over_grip", [(CL, '  add("close", w - 22 - 64, by, 64, 22, "Close")', '  add("close", w - 12 - 64, by, 64, 22, "Close")')], "plan"),
    ("chat_btn_on_share", [(LP, "x = r.x - 4 - ns.LAYOUT_SHARE_BTN_W - 4 - ns.LAYOUT_CHAT_BTN_W,", "x = r.x - 4 - ns.LAYOUT_SHARE_BTN_W,")], "button"),
    ("ignores_selected_chat_frame",
     [("ChatCopy.lua",
       "ns.ChatCopy_PickFrame(_G.SELECTED_CHAT_FRAME, _G.ChatFrame1)",
       "ns.ChatCopy_PickFrame(nil, _G.ChatFrame1)")],
     "source"),
    ("ignores_overflow_return",
     [("ChatCopy.lua",
       "if okIns == false then",
       "if false then")],
     "insert"),
    ("text_emote_duplicates_sender",
     [("ChatCopyLogic.lua",
       'if event == "CHAT_MSG_TEXT_EMOTE" then return plainText, false end',
       'if false then return plainText, false end')],
     "format"),
    ("insert_without_loaded_guard", [(CO, "  if not tab or S.loadedTabId == nil or tab.id ~= S.loadedTabId then return false end\n  local text = S.edit.GetText and safe(S.edit:GetText())\n  return type(text)", "  local text = S.edit.GetText and safe(S.edit:GetText())\n  return type(text)")], "insert"),
    # Claude round 2
    ("core_chat_wrapper_returns_true",
     [(CO, "        if not ns.Note_ReadyForInsert() then return false end\n        return ns.Note_InsertAtCursor(text)\n",
       "        if not ns.Note_ReadyForInsert() then return false end\n        ns.Note_InsertAtCursor(text)\n        return true\n")], "insert"),
    ("core_calc_wrapper_drops_return",
     [(CO, "      insertNote = function(text)\n        -- 0.17.0: pass back false, room when the note would go over 20000 letters.\n        return ns.Note_InsertAtCursor(text)\n",
       "      insertNote = function(text)\n        -- 0.17.0: pass back false, room when the note would go over 20000 letters.\n        ns.Note_InsertAtCursor(text)\n")], "calc"),
    ("insert_no_box_returns_nil", [(CO, "  if not edit then return false end\n", "  if not edit then return end\n")], "insert"),
    ("insert_no_helpers_returns_nil",
     [(CO, "  if not ns.noteInsertAt or not ns.noteInsertPadding then\n    return false\n",
       "  if not ns.noteInsertAt or not ns.noteInsertPadding then\n    return\n")], "insert"),
    ("calc_no_note_full_message", [("Calc.lua", '    say("Note is full")\n', "")], "calc"),
    ("empty_selected_tab_skips_general",
     [(CC, '  if C.source ~= "chat" and frame ~= _G.ChatFrame1 then\n', '  if false then\n')], "source"),
    # 0.17.0 in-game fixes: popup under Notes, no click-and-drag selection
    ("popup_strata_dialog", [(CC, '  f:SetFrameStrata("FULLSCREEN_DIALOG")\n  if f.SetToplevel', '  f:SetFrameStrata("DIALOG")\n  if f.SetToplevel')], "strata"),
    ("popup_no_toplevel", [(CC, '  if f.SetToplevel then f:SetToplevel(true) end\n', '')], "strata"),
    ("popup_no_raise_on_open", [(CC, '  if f.Raise then f:Raise() end\n', '')], "strata"),
    ("drag_setfocus_when_focused",
     [(CC, '    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then self:SetFocus() end\n    local cx, cy\n',
       '    self:SetFocus()\n    local cx, cy\n')], "focus"),
    ("drag_no_live_highlight", [(CC, '    d.moved = true\n    applyDragSelection(false, d)\n', '    d.moved = true\n')], "drag"),
    ("drag_no_final_highlight", [(CC, '    if wasDrag then applyDragSelection(true, d) end\n', '')], "drag"),
    ("drag_no_onupdate", [(CC, '    if f.SetScript then f:SetScript("OnUpdate", dragTick) end\n', '')], "drag"),
    ("drag_onupdate_left_on_mouseup",
     [(CC, '    if btn ~= "LeftButton" then return end\n    if f.SetScript then f:SetScript("OnUpdate", nil) end\n',
       '    if btn ~= "LeftButton" then return end\n')], "drag"),
    ("drag_onupdate_left_on_hide",
     [(CC, '  f:SetScript("OnHide", function()\n    C.drag = nil\n    if f.SetScript then f:SetScript("OnUpdate", nil) end\n',
       '  f:SetScript("OnHide", function()\n    C.drag = nil\n')], "drag"),
    ("drag_onupdate_left_outside_release",
     [(CC, '    C.drag = nil\n    if f and f.SetScript then f:SetScript("OnUpdate", nil) end\n    return\n  end\n',
       '    C.drag = nil\n    return\n  end\n')], "drag"),
    ("drag_no_dragwriting_guard", [(CC, '    if d and not C.dragWriting then\n', '    if d then\n')], "drag"),
    ("drag_anchor_never_updated", [(CC, '          d.anchor = now\n          d.pending = false\n', '          d.pending = false\n')], "drag"),
    ("drag_backwards_unordered", [(CC, '  if b < a then a, b = b, a end\n  local key = a .. ":" .. b\n', '  local key = a .. ":" .. b\n')], "drag"),
    ("drag_sel_not_recorded",
     [(CC, '  C.sel = (b > a) and { text = boxText(), a = a, b = b } or nil\nend\n', 'end\n')], "drag"),
    # 0.20.11: Forever 1.60.1 resize loop and fast-drag anchor
    ("no_unchanged_text_guard",
     [(CC, "    if text == C.lastSeenText and userInput ~= true then\n      return\n    end\n", "")], "resize"),
    ("fit_compares_getheight",
     [(CC, "  if C.editSetH ~= want then\n", "  if plainNumber(edit:GetHeight()) ~= want then\n")], "resize"),
    ("no_pin_to_bottom",
     [(CC, "    if atBottom then scrollToBottom() end\n", "")], "scroll"),
]


def run(folder):
    r = subprocess.run([LUA, SIM, "--addon", folder], capture_output=True, text=True, timeout=600)
    out = (r.stdout or "") + (r.stderr or "")
    kinds = set(re.findall(r"^FAIL \[([^\]]+)\]", out, re.M))
    return r.returncode, out, kinds


def main():
    addon = sys.argv[1]
    code, out, kinds = run(addon)
    print(out.strip())
    bad = False
    m = re.search(r"notes_chat_copy: TOTAL (\d+) passed, (\d+) failed", out)
    if m:
        print(f"chat_copy_check sim total: {m.group(1)} passed, {m.group(2)} failed")
    else:
        print("FAIL [sim_total] notes_chat_copy did not print a TOTAL pass count")
        bad = True
    if code != 0:
        bad = True
    parent = os.path.dirname(os.path.abspath(addon))
    red = 0
    for mid, edits, kind in MUTANTS:
        tmp = tempfile.mkdtemp(prefix="chatcopy_")
        try:
            dst = os.path.join(tmp, os.path.basename(addon))
            shutil.copytree(addon, dst)
            missing = False
            for fname, old, new in edits:
                t = os.path.join(dst, fname)
                s = open(t, encoding="utf-8").read()
                if old not in s:
                    print(f"FAIL [red_mutant] {mid}: mutation text not found in {fname}")
                    missing = True
                    break
                open(t, "w", encoding="utf-8").write(s.replace(old, new, 1))
            if missing:
                bad = True
                continue
            c, o, k = run(dst)
            if c != 0 and kind in k:
                red += 1
                print(f"red mutant {mid} -> [{kind}] fails as expected")
            else:
                bad = True
                print(f"FAIL [red_mutant] {mid}: expected [{kind}], got {sorted(k) or 'none'}")
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    print(f"chat_copy_check: {'FAIL' if bad else 'PASS'} ({red}/{len(MUTANTS)} red mutants fail as expected)")
    if m:
        print(f"chat_copy_check TOTAL: sim {m.group(1)} passed, {m.group(2)} failed; mutants {red}/{len(MUTANTS)}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
