-- Cast Swap: pick a spell and an ItemRack set. Press the macro it makes: the set's items go on, the spell casts,
-- and when the cast / channel ends (finished, moved, interrupted, failed, or you cancel the targeting cursor)
-- the items you had on come straight back. Any class.
-- In combat WoW only lets weapons (main hand, off-hand, ranged / idol / relic) change, so in combat only those
-- slots swap; out of combat every slot of the set swaps.
--   /cswap         settings: ONE casting set + your spell list. Drag a spell in (or "Add my cast spells"), then drag
--                  a spell's icon from the list to your action bar = its macro:
--                  #showtooltip <spell>  /run CastSwap_Go("<spell>")  /cast <spell>
-- No clicks or casts are done for you: the swap runs from your own macro press.
local ADDON = ...
local DB
local MAX = 8
local COMBAT_SLOTS = { [16] = true, [17] = true, [18] = true }
local function say(m) print("|cff66ccffCast Swap|r " .. m) end

-- ---------- ItemRack ----------
local function rackSets()
  local U = _G.ItemRackUser; local t = {}
  if type(U) == "table" and type(U.Sets) == "table" then
    for n in pairs(U.Sets) do if type(n) == "string" and not n:match("^~") then t[#t + 1] = n end end
  end
  table.sort(t); return t
end
local function rackSet(n)
  local U = _G.ItemRackUser
  local s = n and type(U) == "table" and type(U.Sets) == "table" and U.Sets[n]
  return type(s) == "table" and type(s.equip) == "table" and s or nil
end
local function baseID(v)
  if type(v) == "number" then return v end
  if type(v) == "string" then return tonumber(v:match("^(-?%d+)")) end
end
local function count(id) return (id and C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or 0 end
local function equip(id, slot) local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName; if f and id then pcall(f, id, slot) end end
local function inCombat() return InCombatLockdown() or UnitAffectingCombat("player") end

-- ---------- swap ----------
local saved, activeSpell -- saved = { [slot] = itemID } to put back
local function locked()
  if CursorHasItem and CursorHasItem() then return true end
  if saved then for s in pairs(saved) do if IsInventoryItemLocked(s) then return true end end end
  return false
end
local dbg = false
local function D(m)
  if dbg then print("|cff66ccffCast Swap|r |cff999999" .. m .. "|r") end
  -- Dec 20: always keep the last 80 debug lines in the SV (CastSwapDB.log) so Claude can read a failed swap after /reload
  if DB then DB.log = DB.log or {}; table.insert(DB.log, string.format("%s %.1f %s", date("%H:%M:%S"), GetTime() % 1000, m)); while #DB.log > 80 do table.remove(DB.log, 1) end end
end
local function putBack(try)
  try = try or 1
  if not saved then return end
  D("putting gear back (try " .. try .. ")")
  if locked() and try < 10 then C_Timer.After(0.3, function() putBack(try + 1) end) return end
  local back = saved; saved = nil
  local combat = inCombat()
  -- Dec 22 FIX (user: staff stuck on mid-run, always after INSTANT Moonfire): the put-back ran before the staff
  -- swap had landed -> slot still showed the old weapon -> skipped -> staff arrived after and stayed. Now re-check
  -- at 0.6/1.5/3/5s and re-equip any slot that isn't back, unless a new Cast Swap started meanwhile.
  for _, d in ipairs({ 0.6, 1.5, 3, 5 }) do
    C_Timer.After(d, function()
      if saved then return end
      for slot, id in pairs(back) do
        if id and id > 0 and GetInventoryItemID("player", slot) ~= id and count(id) > 0
          and (not inCombat() or COMBAT_SLOTS[slot]) and not IsInventoryItemLocked(slot) then
          D(("re-check %.1fs: slot %d not back, equip %d"):format(d, slot, id))
          if slot == 17 then C_Timer.After(0.35, function() if not saved then equip(id, 17) end end) else equip(id, slot) end
        end
      end
    end)
  end
  for slot, id in pairs(back) do
    if id and id > 0 and GetInventoryItemID("player", slot) ~= id and (not combat or COMBAT_SLOTS[slot]) then
      D("equip back slot " .. slot .. " id " .. id .. (combat and " (combat)" or ""))
      if slot == 17 then C_Timer.After(0.35, function() equip(id, 17) end) else equip(id, slot) end
    else D("skip slot " .. slot .. " saved " .. tostring(id) .. " worn " .. tostring((GetInventoryItemID("player", slot))) .. (combat and " (combat)" or "")) end
  end
  C_Timer.After(1, function() D("after putback: MH " .. tostring((GetInventoryItemID("player", 16))) .. " OH " .. tostring((GetInventoryItemID("player", 17)))) end)
end
-- Dec 20 FIX (user: not swapping back): UnitChannelInfo/UnitCastingInfo are SECRET in combat on this client ->
-- busyCasting() always said "busy" -> nothing ever went back. Now cast/channel state comes from our own START/STOP
-- events (events still fire, only their values are hidden); SpellIsTargeting is plain.
local casting, channeling = false, false
local function busyCasting()
  local tg = false
  pcall(function() tg = SpellIsTargeting and SpellIsTargeting() and true or false end)
  if issecretvalue and issecretvalue(tg) then tg = false end
  return tg or casting or channeling
end
-- safety net: a cancelled targeting cursor or a cast that never starts fires no stop event
-- Dec 20 (user): hard TIMEOUT = the swap spell's cast time (or learned channel length, default 10s) + 4s for
-- aiming/latency -> gear goes back no matter what the cast state says.
-- Dec 20b (user: "cast time plus .5s, we can't have bad heals that long"): the clock starts when the cast /
-- channel actually STARTS (aiming a Hurricane circle doesn't count; cast not started within 1s and not aiming = back).
local limit, startedAt = 60, nil
local function watch(t0)
  if not activeSpell then return end
  local now = GetTime()
  local function back(why) D(why); activeSpell = nil; casting, channeling = false, false; startedAt = nil; putBack() end
  if startedAt then
    if now - startedAt > limit then return back(string.format("timeout %.1fs", limit)) end
  else
    local aiming = false; pcall(function() aiming = SpellIsTargeting and SpellIsTargeting() and true or false end)
    if issecretvalue and issecretvalue(aiming) then aiming = false end
    if now - t0 > 15 or (now - t0 > 1 and not aiming) then return back("cast never started") end
  end
  C_Timer.After(0.1, function() watch(t0) end)
end
local function timeoutFor(spell)
  local ct
  pcall(function() local i = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell); ct = i and i.castTime end)
  if issecretvalue and issecretvalue(ct) then ct = nil end
  local base = (ct and ct > 0) and (ct / 1000) or ((DB.dur and DB.dur[spell]) or 10)
  return base + 0.5
end

-- Dec 19 (user: staff didn't switch back): independent backstop - once you've been NOT casting / channeling /
-- targeting for 2 checks in a row (1s apart), whatever is still swapped goes back, even if a stop event was missed
local idleTicks = 0
C_Timer.NewTicker(1, function()
  if not saved then idleTicks = 0; return end
  if busyCasting() then idleTicks = 0; return end
  idleTicks = idleTicks + 1
  if idleTicks >= 2 then D("backstop: not casting any more"); activeSpell = nil; idleTicks = 0; putBack() end
end)
function CastSwap_Busy() return saved ~= nil end -- GearModes: don't fight the casting swap
function CastSwap_Go(spell)
  if not DB then return end
  if type(spell) == "number" then spell = DB.spells[spell] end -- old index macros
  local s = rackSet(DB.set)
  if not s then say("pick your casting ItemRack set first - /cswap") return end
  local combat = inCombat()
  local plan = {}
  for slot, v in pairs(s.equip) do
    local id = baseID(v)
    if type(slot) == "number" and id and id > 0 and (not combat or COMBAT_SLOTS[slot])
      and GetInventoryItemID("player", slot) ~= id and count(id) > 0 then plan[slot] = id end
  end
  if not saved then saved = {} end
  for slot in pairs(plan) do if saved[slot] == nil then saved[slot] = GetInventoryItemID("player", slot) or 0 end end
  if plan[16] and saved[17] == nil then saved[17] = GetInventoryItemID("player", 17) or 0 end -- a 2H knocks the off-hand off
  activeSpell = type(spell) == "string" and spell or "?"
  limit = timeoutFor(activeSpell)
  idleTicks = -2 -- give the cast a moment to start
  local n = 0; for _ in pairs(plan) do n = n + 1 end
  D("go: " .. activeSpell .. ", swapping " .. n .. " slot(s)" .. (combat and " (combat: weapons only)" or ""))
  for slot, id in pairs(plan) do
    if slot == 17 then C_Timer.After(0.35, function() equip(id, 17) end) else equip(id, slot) end
  end
  startedAt = nil
  local t0 = GetTime(); C_Timer.After(0.1, function() watch(t0) end)
end
-- old Hurricane Staff macros keep working
function HurricaneStaff_Swap() CastSwap_Go("Hurricane") end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
for _, x in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_FAILED",
  "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START" }) do ev:RegisterUnitEvent(x, "player") end

local function spellNameOf(id)
  local ok, n = pcall(function()
    if issecretvalue and issecretvalue(id) then return nil end
    local nm = id and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)))
    if issecretvalue and issecretvalue(nm) then return nil end
    return nm
  end)
  return ok and n or nil
end
ev:SetScript("OnEvent", function(_, e, a1, _, spellID)
  if e == "ADDON_LOADED" then
    if a1 ~= ADDON then return end
    if type(CastSwapDB) ~= "table" then CastSwapDB = {} end
    DB = CastSwapDB
    if type(DB.spells) ~= "table" then DB.spells = {} end
    if type(DB.set) ~= "string" then DB.set = nil end
    if type(DB.list) == "table" then -- v1 rows (spell + set each) -> one set + spell list
      for _, x in ipairs(DB.list) do
        if type(x) == "table" then
          if type(x.spell) == "string" then DB.spells[#DB.spells + 1] = x.spell end
          if not DB.set and type(x.set) == "string" then DB.set = x.set end
        end
      end
      DB.list = nil
    end
    if not DB.migrated then -- one-time move from the old Hurricane Staff addon
      DB.migrated = true
      if type(HurricaneStaffDB) == "table" and #DB.spells == 0 then
        DB.spells[1] = type(HurricaneStaffDB.spell) == "string" and HurricaneStaffDB.spell or "Hurricane"
        if not DB.set and rackSet("Hurricane") then DB.set = "Hurricane" end
      end
    end
    return
  end
  if e == "UNIT_SPELLCAST_START" then casting = true; if activeSpell and not startedAt then startedAt = GetTime() end; return
  elseif e == "UNIT_SPELLCAST_CHANNEL_START" then channeling = true; DB.chT = GetTime(); if activeSpell then startedAt = GetTime() end; return
  elseif e == "UNIT_SPELLCAST_STOP" then casting = false
  elseif e == "UNIT_SPELLCAST_INTERRUPTED" then casting = false; channeling = false
  elseif e == "UNIT_SPELLCAST_CHANNEL_STOP" then
    channeling = false
    if activeSpell and activeSpell ~= "?" and DB.chT then   -- learn the channel length (timeout base)
      local d = GetTime() - DB.chT
      if d > 2 and d < 30 then DB.dur = DB.dur or {}; DB.dur[activeSpell] = math.max(d, (DB.dur[activeSpell] or 0)) end
    end
  end
  if not activeSpell then return end
  local nm = spellNameOf(spellID)
  D(e:gsub("UNIT_SPELLCAST_", "") .. " " .. tostring(nm or "?"))
  if nm and activeSpell ~= "?" and nm:lower() ~= activeSpell:lower() then
    -- Dec 20 (user): casting any spell that is NOT one of your Cast Swap spells = put the gear back now
    local reg = false
    for _, sp in ipairs(DB.spells or {}) do if sp:lower() == nm:lower() then reg = true end end
    if not reg and (e == "UNIT_SPELLCAST_SUCCEEDED" or e == "UNIT_SPELLCAST_STOP") then
      D("other spell " .. nm .. " - gear back"); activeSpell = nil; putBack()
    end
    return
  end
  -- finished? (instant casts: SUCCEEDED only; cast-time: STOP; channels: CHANNEL_STOP)
  C_Timer.After(0.2, function()
    if not activeSpell then return end
    -- still casting / channeling / aiming = not finished: a channel just started (SUCCEEDED), or a FAILED from a
    -- second press while the first cast is still going ("another action is in progress") - Dec 19 Starfire bug
    if busyCasting() then return end
    activeSpell = nil; putBack()
  end)
end)

-- ---------- spells + macros ----------
local function spellInfo(name)
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, i = pcall(C_Spell.GetSpellInfo, name)
    if ok and type(i) == "table" then return i.name, i.iconID, i.castTime, i.spellID end
  elseif GetSpellInfo then
    local ok, n, _, ic, ct, _, _, id = pcall(GetSpellInfo, name)
    if ok and n then return n, ic, ct, id end
  end
end
local function macroName(spell) return ("CS " .. spell):sub(1, 16) end
local function makeMacro(spell, pickup)
  if inCombat() then say("can't make macros in combat") return end
  local body = ('#showtooltip %s\n/run CastSwap_Go("%s")\n/cast %s'):format(spell, spell:gsub('"', ''), spell)
  local name = macroName(spell)
  local idx = GetMacroIndexByName(name)
  if idx and idx > 0 then EditMacro(idx, name, "INV_Misc_QuestionMark", body)
  else
    local ok, r = pcall(CreateMacro, name, "INV_Misc_QuestionMark", body, true)
    if not ok or not r then say("couldn't make the macro - your character macro slots may be full") return end
  end
  if pickup then PickupMacro(name) end
  return true
end
local function addSpell(name)
  if type(name) ~= "string" or name == "" then return end
  for _, n in ipairs(DB.spells) do if n:lower() == name:lower() then return end end
  DB.spells[#DB.spells + 1] = name; return true
end
-- spellbook scan: every known spell with a cast time (channels like Hurricane have 0 - drag those in)
local function scanCasts()
  local added = 0
  local function try(name) local n, _, ct = spellInfo(name); if n and ct and ct > 0 and addSpell(n) then added = added + 1 end end
  if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemName then
    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    for l = 1, C_SpellBook.GetNumSpellBookSkillLines() do
      local info = C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookSkillLineInfo(l)
      if info and not info.isGuild and not info.shouldHide then
        for k = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
          local ok, n = pcall(C_SpellBook.GetSpellBookItemName, k, bank); if ok and n then try(n) end
        end
      end
    end
  elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
    for t = 1, GetNumSpellTabs() do
      local _, _, off, num = GetSpellTabInfo(t)
      for k = off + 1, off + num do local n = GetSpellBookItemName(k, BOOKTYPE_SPELL or "spell"); if n then try(n) end end
    end
  end
  return added
end

-- ---------- settings window ----------
local opt, picker
local function openPicker(anchor, title, entries, onPick)
  if not picker then
    picker = CreateFrame("Frame", "CastSwapPicker", UIParent, "BasicFrameTemplateWithInset")
    picker:SetFrameStrata("FULLSCREEN_DIALOG"); picker:SetToplevel(true); picker:EnableMouse(true)
    picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); picker.title:SetPoint("TOP", 0, -5)
    picker.items = {}
    tinsert(UISpecialFrames, "CastSwapPicker")
  end
  for _, it in ipairs(picker.items) do it:Hide() end
  picker.title:SetText(title)
  for k, en in ipairs(entries) do
    local b = picker.items[k]
    if not b then b = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate"); b:SetSize(180, 22); picker.items[k] = b end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 12, -28 - (k - 1) * 24)
    b:SetText(en.text); b:Show()
    b:SetScript("OnClick", function() picker:Hide(); onPick(en.value) end)
  end
  picker:SetSize(204, 40 + #entries * 24)
  picker:ClearAllPoints(); picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  picker:Show()
end

local COLS, CELL = 6, 64
local refresh
local function dropSpell()
  local t, a1, a2, a3 = GetCursorInfo()
  if t ~= "spell" then return end
  local id = a3 or a2
  local n = (C_Spell and C_Spell.GetSpellName and type(id) == "number" and C_Spell.GetSpellName(id))
  if not n and GetSpellBookItemName and type(a1) == "number" then n = GetSpellBookItemName(a1, a2) end
  ClearCursor()
  if n and addSpell(n) then refresh() end
end
local function build()
  opt = CreateFrame("Frame", "CastSwapOptions", UIParent, "BasicFrameTemplateWithInset")
  opt:SetSize(COLS * CELL + 28, 200); opt:SetPoint("CENTER"); opt:SetMovable(true); opt:EnableMouse(true)
  opt:RegisterForDrag("LeftButton"); opt:SetScript("OnDragStart", opt.StartMoving); opt:SetScript("OnDragStop", opt.StopMovingOrSizing)
  opt:SetFrameStrata("DIALOG"); opt:SetToplevel(true); opt:Hide()
  tinsert(UISpecialFrames, "CastSwapOptions")
  opt.title = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); opt.title:SetPoint("TOP", 0, -5); opt.title:SetText("Cast Swap")
  local l = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); l:SetPoint("TOPLEFT", 16, -34); l:SetText("Casting set:")
  opt.set = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate"); opt.set:SetSize(200, 22); opt.set:SetPoint("LEFT", l, "RIGHT", 8, 0)
  opt.set:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine("Casting set")
    GameTooltip:AddLine("This ItemRack set goes on while you cast any spell below, then your gear comes back.", 1, 1, 1, true)
    GameTooltip:AddLine("In combat only weapons / idol can swap (WoW rule).", 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
  opt.set:SetScript("OnLeave", function() GameTooltip:Hide() end)
  opt.hint = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); opt.hint:SetPoint("TOPLEFT", 16, -62)
  opt.hint:SetWidth(COLS * CELL); opt.hint:SetJustifyH("LEFT")
  opt.hint:SetText("Drag a spell from your spellbook into the box. Then drag a spell's icon to your action bar - that's its macro.")
  opt.drop = CreateFrame("Button", nil, opt, BackdropTemplateMixin and "BackdropTemplate" or nil)
  opt.drop:SetPoint("TOPLEFT", 12, -92)
  if opt.drop.SetBackdrop then
    opt.drop:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    opt.drop:SetBackdropColor(0.05, 0.05, 0.05, 0.8)
  end
  opt.drop:SetScript("OnReceiveDrag", dropSpell); opt.drop:SetScript("OnClick", dropSpell)
  opt.drop.empty = opt.drop:CreateFontString(nil, "OVERLAY", "GameFontDisable"); opt.drop.empty:SetPoint("CENTER"); opt.drop.empty:SetText("drag spells here")
  opt.cells = {}
  opt.scan = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate"); opt.scan:SetSize(160, 22); opt.scan:SetPoint("BOTTOMLEFT", 14, 12)
  opt.scan:SetText("Add my cast spells")
  opt.scan:SetScript("OnClick", function() local n = scanCasts(); say(n > 0 and ("added " .. n .. " spells with a cast time") or "nothing new (channels like Hurricane: drag them in)"); refresh() end)
end
local function cell(i)
  local c = opt.cells[i]; if c then return c end
  c = CreateFrame("Button", nil, opt.drop); c:SetSize(40, 40)
  c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetAllPoints()
  c:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  c.lbl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.lbl:SetPoint("TOP", c, "BOTTOM", 0, -1); c.lbl:SetWidth(CELL - 2); c.lbl:SetWordWrap(false)
  c.del = CreateFrame("Button", nil, c, "UIPanelCloseButton"); c.del:SetSize(18, 18); c.del:SetPoint("TOPRIGHT", 8, 8)
  c:RegisterForDrag("LeftButton"); c:RegisterForClicks("LeftButtonUp")
  c:SetScript("OnReceiveDrag", dropSpell)
  opt.cells[i] = c; return c
end
refresh = function()
  if not opt then return end
  local sets = rackSets()
  opt.set:SetText(DB.set or (#sets > 0 and "pick a set" or "no ItemRack sets")); opt.set:SetEnabled(#sets > 0)
  opt.set:SetScript("OnClick", function(s)
    local list = {}; for _, n in ipairs(sets) do list[#list + 1] = { text = n, value = n } end
    openPicker(s, "Casting set", list, function(v) DB.set = v; refresh() end)
  end)
  for _, c in ipairs(opt.cells) do c:Hide() end
  local n = #DB.spells
  local rows = math.max(1, math.ceil((n + 1) / COLS))
  opt.drop:SetSize(COLS * CELL + 4, rows * CELL + 10)
  opt.drop.empty:SetShown(n == 0)
  for i, sp in ipairs(DB.spells) do
    local c = cell(i)
    local _, icon = spellInfo(sp)
    c.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    c.lbl:SetText(sp)
    c:ClearAllPoints(); c:SetPoint("TOPLEFT", 12 + ((i - 1) % COLS) * CELL, -8 - math.floor((i - 1) / COLS) * CELL)
    c:SetScript("OnDragStart", function() makeMacro(sp, true) end)
    c:SetScript("OnClick", function() if GetCursorInfo() then dropSpell() else if makeMacro(sp, true) then say("macro for " .. sp .. " on your cursor - drop it on a bar") end end end)
    c:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(sp)
      GameTooltip:AddLine("Drag to your action bar = macro (swaps in your casting set)", 1, 1, 1); GameTooltip:Show() end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    c.del:SetScript("OnClick", function() table.remove(DB.spells, i); refresh() end)
    c:Show()
  end
  opt:SetHeight(92 + rows * CELL + 10 + 44)
end

function CastSwap_Options()
  if not DB then return end
  if not opt then build() end
  if opt:IsShown() then opt:Hide() else opt:Show(); refresh() end
end

SLASH_CASTSWAP1 = "/cswap"; SLASH_CASTSWAP2 = "/castswap"
SlashCmdList.CASTSWAP = function(m)
  if (m or ""):lower() == "debug" then dbg = not dbg; say("debug " .. (dbg and "ON - cast once and paste me the grey lines" or "off")) return end
  CastSwap_Options()
end


-- entry in the addons list by the minimap (registered at load: works after a /reload, no toc caching)
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function()
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
      pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
        text = "Cast Swap", icon = "Interface\\Icons\\Spell_Nature_Cyclone", notCheckable = true,
        func = function() if CastSwap_Options then CastSwap_Options() end end,
        funcOnEnter = function(btn) GameTooltip:SetOwner(btn, "ANCHOR_LEFT"); GameTooltip:AddLine("Cast Swap"); GameTooltip:AddLine("Click: open", 1, 1, 1); GameTooltip:Show() end,
        funcOnLeave = function() GameTooltip:Hide() end,
      })
    end
  end)
end
