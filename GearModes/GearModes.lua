-- GearModes: a small bar of mode buttons (Tank / DPS / Heal / Farm ... you name them). One click on a mode:
--   1) checks your talents against that mode's spec (Spec 1 / Spec 2): a red bar lights up - click it to switch,
--   2) equips its ItemRack set, and
--   3) picks its Trinketeer profile.
-- The lit button = the mode whose ItemRack set you are actually wearing. A slim bar under the buttons lights up
-- when your talents don't match the picked mode (click it to switch).
-- SOLO/PARTY SPLIT (checkbox per mode): a Solo set layered on top of the Party set, used while the SOLO toggle on top
--   of the bar is on and you're not grouped (joining a group switches to Party gear by itself). /gm solo toggles.
-- MOUSEOVER column: Blizzard Mouseover Cast ON/OFF per mode (druids: per form).
-- OFF-SPEC WARNING: big red text when the gear you wear is a mode for your other talent spec (toggle in /gm).
-- Any class. ItemRack and Trinketeer are optional (each part is skipped if the addon isn't there).
--   /gm         options window (add modes, pick icon / spec / ItemRack set / Trinketeer profile)
--   /gm 1..6    activate mode N        /gm lock    lock / unlock the bar (unlocked: shift-drag to move)
--   /gm reset   bar back to the middle Keybinds: Options > Keybindings > AddOns > GearModes
-- DRUID TRICKS (checkbox in /gm, druids only): each mode gets a Form (Caster / Cat / Bear):
--   - the mode's KEYBIND also shifts you into that form (Caster = cancels your form), works in combat
--   - weapons + idol follow your form: shifting into Cat / Bear / caster puts on the main hand, off-hand and
--     idol of the mode with that form (the picked mode first), e.g. healing staff in caster, 2H in bear
local ADDON = ...
local MAXM = 6
local DB
local say = function(m) print("|cff8fd14fGearModes|r " .. m) end
-- Dec 20 (user): GEAR LOCK = side padlock button; while on GearModes changes nothing (no sets, trinket profiles,
-- weapons, fixes, off-spec warning, mouseover setting, druid key forms) - more or less the addon switched off.
local function gearLocked() return DB and DB.gearLock and true or false end

local ICONS = {
  "Ability_Racial_BearForm", "Ability_Druid_CatForm", "Spell_Nature_HealingTouch", "Spell_Nature_StarFall",
  "Ability_Druid_TravelForm", "Ability_Warrior_DefensiveStance", "Ability_Warrior_BattleStance", "Ability_Warrior_BerserkerStance",
  "Spell_Holy_HolyBolt", "Spell_Holy_AuraOfLight", "Spell_Holy_SealOfMight", "Spell_Shadow_ShadowWordPain",
  "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity", "Spell_Fire_FlameBolt", "Spell_Frost_FrostBolt02",
  "Ability_Rogue_Eviscerate", "Ability_Hunter_RunningShot", "Spell_Shadow_ShadowBolt", "INV_Shield_06",
  "INV_Sword_27", "INV_Staff_13", "INV_Misc_Herb_19", "INV_Pick_02", "INV_Misc_Fish_02", "Ability_Mount_RidingHorse",
  "INV_Misc_Bag_10", "INV_Misc_QuestionMark",
  "INV_Misc_Coin_02", -- money (farming)
  "Ability_Druid_Maul", "Ability_Druid_Rake", "Ability_Druid_Mangle2", "Spell_Nature_Regeneration", "Spell_Nature_Rejuvenation",
  "Spell_Nature_ResistNature", "Spell_Nature_Tranquility", "Spell_Nature_ForceOfNature", "Spell_Nature_Thorns", "Spell_Arcane_StarFire",
  "Ability_Druid_AquaticForm", "Ability_Warrior_ShieldWall", "Ability_Warrior_Sunder", "Ability_Defend", "INV_Shield_04",
  "Spell_Holy_Heal", "Spell_Holy_FlashHeal", "Spell_Holy_Renew", "Spell_Holy_PowerWordShield", "Spell_Holy_DivineSpirit",
  "Spell_Nature_HealingWaveGreater", "Spell_Fire_FireBolt02", "Spell_Fire_SelfDestruct", "Spell_Frost_IceStorm", "Spell_Arcane_Blast",
  "Spell_Shadow_DeathCoil", "Spell_Shadow_SummonVoidWalker", "Ability_BackStab", "Ability_Stealth", "Ability_Hunter_AspectOfTheMonkey",
  "Ability_Hunter_Pet_Wolf", "INV_Weapon_Bow_07", "INV_Axe_09", "INV_Mace_01", "INV_Helmet_08", "INV_Chest_Plate06", "INV_Boots_05",
  "INV_Misc_Pelt_Wolf_01", "INV_Ore_Mithril_02", "Trade_Engraving", "Trade_Alchemy", "Trade_BlackSmithing", "INV_Misc_Gem_Pearl_06",
  "Ability_Mount_JungleTiger", "Spell_Nature_Swiftness", "Ability_Racial_Cannibalize", "INV_Drink_07", "INV_Misc_Food_15",
  "INV_BannerPVP_02", "Spell_Holy_PrayerOfHealing02", "Spell_Holy_SealOfWrath",
}
local function tex(name)
  if type(name) == "number" then return name end
  if type(name) ~= "string" or name == "" then return nil end
  if name:find("\\") then return name end
  return "Interface\\Icons\\" .. name end

-- ---------- ItemRack / Trinketeer / talents ----------
-- both are optional third-party addons: every read is type-checked, every call pcall'd
local function rackTable()
  local U = _G.ItemRackUser
  return type(U) == "table" and type(U.Sets) == "table" and U.Sets or nil
end
local function rackSet(n) local S = n and rackTable(); local s = S and S[n]; return type(s) == "table" and s or nil end
local function rackSets()
  local t, S = {}, rackTable()
  if S then
    for n in pairs(S) do if type(n) == "string" and not n:match("^~") then t[#t + 1] = n end end
  end
  table.sort(t); return t
end
local function setIcon(n) local s = rackSet(n); return s and s.icon end
-- worn check (own, not ItemRack.IsSetEquipped): trinkets (13/14) are skipped - Trinketeer picks them - and with
-- Druid tricks on, main hand / off-hand / idol (16-18) too, because they follow your form. Rings may be swapped.
local function baseID(v)
  if type(v) == "number" then return v end
  if type(v) == "string" then return tonumber(v:match("^(-?%d+)")) end
end
-- names: one ItemRack set name, or a list layered in order (later sets override the slots they cover)
local function setWorn(names)
  if type(names) ~= "table" then names = { names } end
  local merged, found = {}, false
  for _, n in ipairs(names) do
    local st = rackSet(n)
    if st and type(st.equip) == "table" then
      found = true
      for slot, v in pairs(st.equip) do if type(slot) == "number" then merged[slot] = v end end
    end
  end
  if not found then return nil end
  local skip = { [13] = true, [14] = true }
  if (DB and DB.druid) or _G.DruidSpecModeDB then skip[16], skip[17], skip[18] = true, true, true end -- form weapon swaps
  local any = false
  for slot, v in pairs(merged) do
    if not skip[slot] then
      local want = baseID(v)
      if want then
        any = true
        local have = GetInventoryItemID("player", slot) or 0
        if have ~= want then
          local other = (slot == 11 and 12) or (slot == 12 and 11)
          if not (other and want ~= 0 and (GetInventoryItemID("player", other) or 0) == want) then return false end
        end
      end
    end
  end
  return any
end
local function trinkProfiles()
  local T, t = _G.Trinketeer, {}
  if type(T) == "table" and type(T.char) == "table" and type(T.char.profiles) == "table" then
    for _, p in ipairs(T.char.profiles) do if type(p) == "table" and type(p.name) == "string" then t[#t + 1] = p.name end end
  end
  return t
end
local function trinkPick(name)
  local T = _G.Trinketeer
  if not (name and type(T) == "table" and type(T.char) == "table" and type(T.ProfileByName) == "function") then return end
  local okP, p = pcall(T.ProfileByName, T, name)
  if not okP or type(p) ~= "table" then say("Trinketeer has no profile '" .. tostring(name) .. "'"); return end
  -- "Leave trinkets not in the list alone" would keep the OLD profile's trinkets on -> off for mode profiles
  local fixed = false
  if type(p.slots) == "table" then
    for _, sc in pairs(p.slots) do if type(sc) == "table" and sc.keepForeign ~= false then sc.keepForeign = false; fixed = true end end
  end
  if fixed then say("turned off 'Leave trinkets not in the list alone' in Trinketeer profile " .. name .. " (so switching swaps trinkets)") end
  if T.char.pickedProfile ~= p.id or fixed then
    T.char.pickedProfile = p.id
    if type(T.UpdateProfile) == "function" then pcall(T.UpdateProfile, T, GetTime(), true) end
    if type(T.AfterSettingChange) == "function" then pcall(T.AfterSettingChange, T) end
  end
end
local getSpec = GetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)
local setSpec = SetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.SetActiveSpecGroup)
local function curSpec() local ok, s = pcall(getSpec or function() end); return ok and type(s) == "number" and s or nil end

-- ---------- bar ----------
local bar, btns, specBar, soloBtn, lockBtn = nil, {}, nil, nil, nil
local show, bindNames

-- SOLO/PARTY SPLIT: a mode with "split" has a Party config (its normal set + profile) and a Solo config.
-- The SOLO toggle on top of the bar (on + not in a group) uses the Solo config: the Party set goes on first,
-- then the Solo set on top - the Solo set only needs the slots that differ (ItemRack sets equip only their own
-- slots), everything else falls through to the Party set. Joining a group switches back by itself.
local function grouped() return (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) or false end
-- Dec 19 (user): the SOLO button always wins (solo dungeon farming uses a fake group); joining / leaving a group
-- flips it (join = off, leave = on), and a click after that is respected until the next group change
local function soloActive() return DB and DB.soloOn and true or false end
local function hasSplit() for _, m in ipairs(DB.modes) do if m.split then return true end end return false end
local function cfg(m)   -- { sets = {layered set names}, trink = profile, solo = bool }
  if m and m.split and soloActive() and type(m.solo) == "table" then
    local t = {}
    if m.set then t[#t + 1] = m.set end
    if m.solo.set and m.solo.set ~= m.set then t[#t + 1] = m.solo.set end
    return { sets = t, trink = m.solo.trink or m.trink, solo = true }
  end
  return { sets = { m and m.set }, trink = m and m.trink }
end
local layerTimer
-- in combat armor can't change (ItemRack queues it), but weapons + idol can: put them on right away
local function weaponsNow(sets)
  if gearLocked() then return end
  local E = {}
  for _, n in ipairs(sets) do
    local st = rackSet(n)
    if st and type(st.equip) == "table" then for sl = 16, 18 do if st.equip[sl] ~= nil then E[sl] = st.equip[sl] end end end
  end
  local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName; if not f then return end
  for _, sl in ipairs({ 16, 18, 17 }) do
    local id = baseID(E[sl])
    if id and id > 0 and GetInventoryItemID("player", sl) ~= id then
      local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or 0
      if n > 0 then if sl == 17 then C_Timer.After(0.35, function() pcall(f, id, 17) end) else pcall(f, id, sl) end end
    end
  end
end
-- Dec 19 (user: clicking the mode I'm already in must fix my gear): after ItemRack's swap, any slot still not
-- matching the mode's (layered) sets gets its item put on directly - ItemRack sometimes thinks a set is already on.
-- Trinkets are left to Trinketeer; weapons/idol to the Druid form rule when that's on.
local fixTimer
local function fillGear(sets, tries)
  if gearLocked() then return end
  if InCombatLockdown() or UnitAffectingCombat("player") then return end
  local want = {}
  for _, n in ipairs(sets) do
    local st = rackSet(n)
    if st and type(st.equip) == "table" then for sl, v in pairs(st.equip) do if type(sl) == "number" then want[sl] = baseID(v) end end end
  end
  local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName; if not f then return end
  local left = 0
  for sl, id in pairs(want) do
    if id and id > 0 and sl ~= 13 and sl ~= 14 then   -- the clicked mode's weapons/idol count too
      local have = GetInventoryItemID("player", sl)
      local other = (sl == 11 and 12) or (sl == 12 and 11)
      if have ~= id and not (other and GetInventoryItemID("player", other) == id) then
        if (C_Item.GetItemCount and C_Item.GetItemCount(id) or 0) > 0 then pcall(f, id, sl); left = left + 1 end
      end
    end
  end
  if left > 0 and (tries or 1) < 3 then fixTimer = C_Timer.NewTimer(1.5, function() fillGear(sets, (tries or 1) + 1) end) end
end
local function activate(i)
  local m = DB and i and DB.modes[i]; if type(m) ~= "table" then return end
  if gearLocked() then say("gear is LOCKED - click the padlock (or /gm gearlock) to unlock"); return end
  DB.active = i
  local combat = InCombatLockdown() or UnitAffectingCombat("player")
  -- never switch talents on a mode click - the red bar under the buttons lights up instead
  local cs = curSpec()
  local specNote = (m.spec and m.spec > 0 and cs and cs ~= m.spec) and (" - switch spec") or ""
  local IR = _G.ItemRack
  local c = cfg(m)
  if layerTimer then layerTimer:Cancel(); layerTimer = nil end
  if type(IR) == "table" and type(IR.EquipSet) == "function" then
    for k, n in ipairs(c.sets) do
      if not rackSet(n) then say("no ItemRack set '" .. n .. "'")
      elseif k == 1 then pcall(IR.EquipSet, n)
      else layerTimer = C_Timer.NewTimer(1.2 * (k - 1), function() layerTimer = nil; pcall(IR.EquipSet, n) end) end -- after the base swap lands
    end
  end
  trinkPick(c.trink)
  if fixTimer then fixTimer:Cancel() end
  fixTimer = C_Timer.NewTimer(1.2 * #c.sets + 1, function() fillGear(c.sets) end)   -- after ItemRack (and the solo layer)
  -- Dec 19 (user: "if I hit a button to load a gear spec, load the spec"): a click puts on THIS mode's weapons too;
  -- the Druid form rule only kicks in when you actually change form afterwards (never right after a click)
  weaponsNow(c.sets)
  if GearModes_FormWant then GearModes_FormWant(nil) end -- a click wins over a pending form-weapon retry
  if GearModes_Mouseover then GearModes_Mouseover() end
  say(("|cffffffff%s|r%s%s%s"):format(m.name or ("Mode " .. i), c.solo and " |cff66ff66(solo)|r" or "",
    combat and " (gear swaps after combat)" or "", specNote))
  if show then show() end
end
function GearModes_Activate(i) if DB and bar then activate(tonumber(i)) end end
function GearModes_ToggleLock()
  if not DB then return end
  DB.gearLock = (not DB.gearLock) or nil
  if DB.gearLock then
    if layerTimer then layerTimer:Cancel(); layerTimer = nil end
    if fixTimer then fixTimer:Cancel(); fixTimer = nil end
  end
  say(DB.gearLock and "gear |cffff5555LOCKED|r - nothing will swap until you unlock" or "gear |cff66ff66unlocked|r")
  if GearModes_DruidRefresh then GearModes_DruidRefresh() end
  if not DB.gearLock and GearModes_Mouseover then GearModes_Mouseover() end
  if show then show() end
end

-- ---------- Mouseover Cast (folded in from MouseoverSpec) ----------
-- Per-mode checkbox: CVar enableMouseoverCast follows the mode you're in. With the Druid box ticked, your FORM
-- decides (the mode whose Form matches, picked mode first) - same rule as the form weapons. If no mode is ticked
-- GearModes leaves the setting alone. Retries after combat if the game blocks it.
local MO_CVAR = "enableMouseoverCast"
function GearModes_ManagesMouseover()
  if not DB or DB.gearLock then return false end
  for _, m in ipairs(DB.modes) do if m.mo then return true end end
  return false
end
local function formName()
  local id = GetShapeshiftFormID and GetShapeshiftFormID()
  if id == 1 then return "Cat" elseif id == 5 or id == 8 then return "Bear" end
  return "Caster"
end
local moPending
function GearModes_Mouseover()
  if not GearModes_ManagesMouseover() then return end
  local okc, cur = pcall(GetCVar, MO_CVAR); if not okc or cur == nil then return end -- client without the setting
  local m = DB.active and DB.modes[DB.active]
  if DB.druid and select(2, UnitClass("player")) == "DRUID" then
    local f = formName()
    if not (m and m.form == f) then for _, mm in ipairs(DB.modes) do if mm.form == f then m = mm; break end end end
  end
  local val = (m and m.mo) and "1" or "0"
  if cur == val then moPending = nil; return end
  local ok = pcall(SetCVar, MO_CVAR, val)
  moPending = not (ok and GetCVar(MO_CVAR) == val) or nil
end
do
  local mf = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do mf:RegisterEvent(e) end
  mf:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_REGEN_ENABLED" and not moPending then return end
    GearModes_Mouseover()
  end)
end

-- ---------- SOLO toggle ----------
local wasGrouped
local function reapplySplit()
  local m = DB.active and DB.modes[DB.active]
  if m and m.split then activate(DB.active) elseif show then show() end
end
function GearModes_ToggleSolo()
  if not DB then return end
  DB.soloOn = (not DB.soloOn) or nil
  say("SOLO " .. (DB.soloOn and "|cff66ff66ON|r" or "|cffaaaaaaOFF|r"))
  reapplySplit()
end
local function groupCheck()
  if not DB or not bar then return end
  local g = grouped()
  local changed = wasGrouped ~= nil and g ~= wasGrouped
  wasGrouped = g
  if changed and hasSplit() then
    DB.soloOn = (not g) or nil
    say(g and "joined a group - SOLO off (click it to keep solo gear)" or "left the group - SOLO on"); reapplySplit()
  end
end

local function iconOf(m) return tex(m.icon) or setIcon(m.set) or "Interface\\Icons\\INV_Misc_QuestionMark" end

local function place()
  bar:ClearAllPoints()
  local p = DB.pos
  if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string" and tonumber(p[3]) and tonumber(p[4]) then bar:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else bar:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end
end

local function buildBar()
  bar = CreateFrame("Frame", "GearModesBar", UIParent)
  bar:SetSize(200, 60); bar:SetMovable(true); bar:SetClampedToScreen(true); bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function(s) if not DB.locked and IsShiftKeyDown() then s:StartMoving() end end)
  bar:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local a, _, b, x, y = s:GetPoint(); DB.pos = { a, b, x, y } end)
  for i = 1, MAXM do
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(34, 34); b:RegisterForClicks("LeftButtonUp", "RightButtonUp"); b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if not DB.locked and IsShiftKeyDown() then bar:StartMoving() end end)
    b:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.frame = b:CreateTexture(nil, "OVERLAY"); b.frame:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    b.frame:SetPoint("TOPLEFT", -15, 15); b.frame:SetPoint("BOTTOMRIGHT", 15, -15)
    b.glow = b:CreateTexture(nil, "OVERLAY", nil, 1); b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD"); b.glow:SetSize(66, 66); b.glow:SetPoint("CENTER"); b.glow:SetVertexColor(0.55, 1, 0.35)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); b.lbl:SetPoint("TOP", b, "BOTTOM", 0, -3); b.lbl:SetWidth(40); b.lbl:SetWordWrap(false)
    b.pend = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.pend:SetPoint("CENTER"); b.pend:SetText("...")
    b:SetScript("OnClick", function(_, btn) if btn == "RightButton" then GearModes_Options() else activate(i) end end)
    b:SetScript("OnEnter", function(s)
      local m = DB.modes[i]; if not m then return end
      GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine(m.name or ("Mode " .. i))
      GameTooltip:AddLine("Talents: " .. ((m.spec and m.spec > 0) and ("Spec " .. m.spec) or "any"), 1, 1, 1)
      if m.split then
        local so = type(m.solo) == "table" and m.solo or {}
        GameTooltip:AddLine("Party: " .. (m.set or "none") .. " / " .. (m.trink or "no profile"), 1, 1, 1)
        GameTooltip:AddLine("Solo: " .. (m.set or "none") .. (so.set and (" + " .. so.set) or "") .. " / " .. (so.trink or m.trink or "no profile"), 0.5, 1, 0.5)
        GameTooltip:AddLine("Now: " .. (soloActive() and "solo" or "party"), 0.8, 0.8, 0.8)
      else
        GameTooltip:AddLine("ItemRack set: " .. (m.set or "none"), 1, 1, 1)
        GameTooltip:AddLine("Trinketeer: " .. (m.trink or "none"), 1, 1, 1)
      end
      GameTooltip:AddLine("Click = switch | right-click = options | shift-drag = move", 0.6, 0.6, 0.6)
      GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btns[i] = b
  end
  soloBtn = CreateFrame("Button", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
  soloBtn:SetHeight(14)
  if soloBtn.SetBackdrop then
    soloBtn:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
  end
  soloBtn.t = soloBtn:CreateFontString(nil, "OVERLAY"); soloBtn.t:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE"); soloBtn.t:SetPoint("CENTER")
  soloBtn:SetScript("OnClick", function() GearModes_ToggleSolo() end)
  soloBtn:RegisterForDrag("LeftButton")
  soloBtn:SetScript("OnDragStart", function() if not DB.locked and IsShiftKeyDown() then bar:StartMoving() end end)
  soloBtn:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
  soloBtn:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine("SOLO")
    GameTooltip:AddLine("On: modes with a solo/party split use their Solo gear - even in a group.", 1, 1, 1, true)
    GameTooltip:AddLine("Joining a group turns it off, leaving turns it on; click to override any time.", 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
  soloBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  lockBtn = CreateFrame("Button", nil, bar)
  lockBtn:SetSize(16, 34)
  lockBtn.bg = lockBtn:CreateTexture(nil, "BACKGROUND"); lockBtn.bg:SetAllPoints(); lockBtn.bg:SetColorTexture(0, 0, 0, 0.55)
  lockBtn.icon = lockBtn:CreateTexture(nil, "ARTWORK"); lockBtn.icon:SetSize(16, 16); lockBtn.icon:SetPoint("CENTER")
  lockBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  lockBtn:SetScript("OnClick", function() GearModes_ToggleLock() end)
  lockBtn:RegisterForDrag("LeftButton")
  lockBtn:SetScript("OnDragStart", function() if not DB.locked and IsShiftKeyDown() then bar:StartMoving() end end)
  lockBtn:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
  lockBtn:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:AddLine(DB.gearLock and "Gear LOCKED" or "Gear lock")
    GameTooltip:AddLine("Locked: GearModes swaps nothing - no sets, trinket profiles, weapons or warnings.", 1, 1, 1, true)
    GameTooltip:AddLine("Click to " .. (DB.gearLock and "unlock" or "lock"), 0.6, 0.6, 0.6); GameTooltip:Show() end)
  lockBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  specBar = CreateFrame("Button", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
  specBar:SetHeight(14)
  if specBar.SetBackdrop then
    specBar:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    specBar:SetBackdropColor(0.6, 0.15, 0.1, 0.9)
  end
  specBar.t = specBar:CreateFontString(nil, "OVERLAY"); specBar.t:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE"); specBar.t:SetPoint("CENTER")
  specBar:SetScript("OnClick", function(s)
    if not s.want then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then say("can't change talents in combat"); return end
    if not setSpec then say("this client can't switch talents from an addon"); return end
    pcall(setSpec, s.want); say("switching to Spec " .. s.want)
  end)
  place()
end

-- ---------- off-spec warning (folded in from GearSpecCheck) ----------
-- Big red "GEAR IS OFF-SPEC" mid-screen when the gear you WEAR belongs to a mode for the other talent spec
-- (modes set to "Any" never warn). Shows after 3s (swaps take a moment), silent, shift-drag to move,
-- click = equip the first mode for your current spec (out of combat). Toggle in /gm.
local warnF, mismatchSince
local function buildWarn()
  warnF = CreateFrame("Button", "GearModesWarn", UIParent)
  warnF:SetSize(420, 70); warnF:SetFrameStrata("HIGH"); warnF:SetMovable(true); warnF:SetClampedToScreen(true)
  warnF:RegisterForDrag("LeftButton")
  warnF:SetScript("OnDragStart", function(f) if IsShiftKeyDown() then f:StartMoving() end end)
  warnF:SetScript("OnDragStop", function(f) f:StopMovingOrSizing(); local a, _, r, x, y = f:GetPoint(); DB.warnPos = { a, r, x, y } end)
  warnF.t = warnF:CreateFontString(nil, "OVERLAY"); warnF.t:SetFont(STANDARD_TEXT_FONT, 30, "THICKOUTLINE")
  warnF.t:SetPoint("TOP"); warnF.t:SetTextColor(1, 0.15, 0.1); warnF.t:SetText("GEAR IS OFF-SPEC")
  warnF.s = warnF:CreateFontString(nil, "OVERLAY"); warnF.s:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
  warnF.s:SetPoint("TOP", warnF.t, "BOTTOM", 0, -4); warnF.s:SetTextColor(1, 0.85, 0.6)
  local ag = warnF:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0.35); a:SetDuration(0.6)
  warnF.ag = ag
  warnF:SetScript("OnClick", function(f)
    if not f.fix then return end
    if InCombatLockdown() or UnitAffectingCombat("player") then say("armor can't be swapped in combat - it'll be fine after the fight"); return end
    activate(f.fix)
  end)
  warnF:Hide()
end
local function checkWarn(worn)
  if not DB or DB.noWarn or DB.gearLock then if warnF then warnF:Hide() end return end
  local m, cs = worn and DB.modes[worn], curSpec()
  local bad = m and m.spec and m.spec > 0 and cs and m.spec ~= cs
  if not bad then mismatchSince = nil; if warnF then warnF.ag:Stop(); warnF:Hide() end return end
  mismatchSince = mismatchSince or GetTime()
  if GetTime() - mismatchSince < 3 then return end
  if not warnF then buildWarn() end
  local fix
  for i, mm in ipairs(DB.modes) do if mm.spec == cs then fix = i; break end end
  warnF.fix = fix
  warnF.s:SetText(fix and ("click for " .. (DB.modes[fix].name or ("Mode " .. fix)) .. " gear") or "")
  warnF:ClearAllPoints()
  local p = DB.warnPos
  if p then warnF:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else warnF:SetPoint("CENTER", 0, 180) end
  if not warnF:IsShown() then warnF:Show(); warnF.ag:Play() end
end

show = function()
  if not bar or not DB then return end
  local n = #DB.modes
  if n == 0 then bar:Hide(); return end
  bar:Show()
  local W, G = 34, 6 -- same spacing as DruidSpecMode
  bar:SetSize(n * W + (n - 1) * G, 36 + 14 + 22)
  local worn
  for i = 1, MAXM do
    local b, m = btns[i], DB.modes[i]
    if m then
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", (i - 1) * (W + G), 0); b:Show()
      b.icon:SetTexture(iconOf(m)); b.lbl:SetText(m.name or ("Mode " .. i))
      local w = setWorn(cfg(m).sets)
      if w == nil then w = (DB.active == i) end -- no set: lit = last picked
      if w and (not worn or DB.active == i) then worn = i end -- several sets worn: the picked one wins
    else b:Hide() end
  end
  local L = gearLocked()
  lockBtn:ClearAllPoints(); lockBtn:SetPoint("TOPRIGHT", bar, "TOPLEFT", -6, 0)
  lockBtn.icon:SetTexture(L and "Interface\\Buttons\\LockButton-Locked-Up" or "Interface\\Buttons\\LockButton-Unlocked-Up")
  lockBtn.bg:SetColorTexture(L and 0.6 or 0, L and 0.1 or 0, L and 0.1 or 0, L and 0.85 or 0.55)
  lockBtn:SetAlpha(L and 1 or 0.6)
  for i = 1, n do
    local b = btns[i]
    local lit = (worn == i)
    b.icon:SetDesaturated(not lit); b:SetAlpha(lit and 1 or 0.6); b.glow:SetShown(lit)
    b.pend:SetShown(DB.active == i and not lit and not L)
    if L then b:SetAlpha(lit and 0.55 or 0.3) end
  end
  -- talents vs the picked mode
  local m = DB.active and DB.modes[DB.active]
  local cs = curSpec()
  local want = m and m.spec and m.spec > 0 and cs and cs ~= m.spec and m.spec or nil
  specBar.want = want
  specBar:ClearAllPoints(); specBar:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -36 - 18); specBar:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -36 - 18)
  if want then specBar.t:SetText("Switch spec"); specBar:Show() else specBar:Hide() end
  -- SOLO toggle on top (only when a mode has a split)
  if hasSplit() then
    soloBtn:ClearAllPoints(); soloBtn:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 4); soloBtn:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 4)
    local on, act = DB.soloOn, soloActive()
    soloBtn.t:SetText("SOLO")
    if soloBtn.SetBackdropColor then
      if act then soloBtn:SetBackdropColor(0.15, 0.55, 0.15, 0.95) elseif on then soloBtn:SetBackdropColor(0.5, 0.4, 0.1, 0.9) else soloBtn:SetBackdropColor(0.15, 0.15, 0.15, 0.8) end
    end
    soloBtn.t:SetTextColor(on and 1 or 0.55, on and 1 or 0.55, on and 1 or 0.55)
    soloBtn:Show()
  else soloBtn:Hide() end
  checkWarn(worn)
end

-- ---------- popup picker ----------
-- openPicker(anchor, title, entries, onPick, grid): entries = { {text=, icon=, value=, tip=, current=}, ... }
local picker
local function openPicker(anchor, title, entries, onPick, grid)
  if not picker then
    picker = CreateFrame("Frame", "GearModesPicker", UIParent, "BasicFrameTemplateWithInset")
    picker:SetFrameStrata("FULLSCREEN_DIALOG"); picker:SetToplevel(true); picker:EnableMouse(true)
    picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); picker.title:SetPoint("TOP", 0, -5)
    picker.items = {}
    tinsert(UISpecialFrames, "GearModesPicker")
  end
  for _, it in ipairs(picker.items) do it:Hide() end
  picker.title:SetText(title)
  local COLS = grid and 9 or 1
  local W = grid and 38 or 220
  local H = grid and 38 or 24
  for n, e in ipairs(entries) do
    local it = picker.items[n]
    if not it then
      it = CreateFrame("Button", nil, picker)
      it.sel = it:CreateTexture(nil, "BACKGROUND"); it.sel:SetAllPoints(); it.sel:SetColorTexture(0.3, 0.8, 0.3, 0.35)
      it.ic = it:CreateTexture(nil, "ARTWORK"); it.tx = it:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      it:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
      picker.items[n] = it
    end
    it:SetSize(W - 2, H - 2)
    local col, row = (n - 1) % COLS, math.floor((n - 1) / COLS)
    it:ClearAllPoints(); it:SetPoint("TOPLEFT", 12 + col * W, -30 - row * H)
    it.ic:ClearAllPoints(); it.tx:ClearAllPoints()
    if grid then it.ic:SetPoint("TOPLEFT", 2, -2); it.ic:SetPoint("BOTTOMRIGHT", -2, 2); it.tx:SetText("")
    else
      it.ic:SetSize(20, 20); it.ic:SetPoint("LEFT", 2, 0)
      it.tx:SetPoint("LEFT", e.icon and 26 or 6, 0); it.tx:SetWidth(W - 34); it.tx:SetJustifyH("LEFT"); it.tx:SetText(e.text or "")
    end
    it.ic:SetTexture(e.icon); it.ic:SetShown(e.icon ~= nil); it.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    it.sel:SetShown(e.current and true or false)
    it:SetScript("OnClick", function() picker:Hide(); onPick(e.value, e) end)
    it:SetScript("OnEnter", function(s) if e.tip or grid then GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(e.tip or e.text or "", 1, 1, 1, true); GameTooltip:Show() end end)
    it:SetScript("OnLeave", function() GameTooltip:Hide() end)
    it:Show()
  end
  local rows = math.max(1, math.ceil(#entries / COLS))
  picker:SetSize(24 + COLS * W, 44 + rows * H)
  picker:ClearAllPoints(); picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2); picker:SetClampedToScreen(true)
  picker:Show(); picker:Raise()
end

-- keybind capture: click the Key button, press a key (with
-- shift/ctrl/alt), Esc cancels, right-click clears. Saved as a normal WoW binding (same as Keybindings > AddOns).
local capture
local function bindText(i) local k = GetBindingKey("GEARMODES_" .. i); return k and GetBindingText(k, "KEY_") or "Set key" end
local function startCapture(i, btn, done)
  if InCombatLockdown() then say("can't change keys in combat"); return end
  if not capture then
    capture = CreateFrame("Frame", nil, UIParent); capture:SetAllPoints(UIParent); capture:EnableKeyboard(true)
    if capture.SetPropagateKeyboardInput then capture:SetPropagateKeyboardInput(false) end
    capture:SetFrameStrata("FULLSCREEN_DIALOG")
  end
  btn:SetText("|cffffd200press a key|r")
  capture:Show()
  capture:SetScript("OnKeyDown", function(self, key)
    if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" or key == "LMETA" or key == "RMETA" then return end
    self:Hide(); self:SetScript("OnKeyDown", nil)
    if key == "ESCAPE" then done() return end
    if InCombatLockdown() then say("can't change keys in combat"); done() return end
    local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
    for _, k in ipairs({ GetBindingKey("GEARMODES_" .. i) }) do SetBinding(k) end
    local old = GetBindingAction(combo)
    SetBinding(combo, "GEARMODES_" .. i)
    SaveBindings(GetCurrentBindingSet())
    say(("%s -> %s%s"):format(GetBindingText(combo, "KEY_"), (DB.modes[i] and DB.modes[i].name) or ("Mode " .. i),
      (old and old ~= "" and old ~= "GEARMODES_" .. i) and (" (was bound to " .. old .. ")") or ""))
    done()
  end)
end
local function clearBind(i)
  if InCombatLockdown() then return end
  for _, k in ipairs({ GetBindingKey("GEARMODES_" .. i) }) do SetBinding(k) end
  SaveBindings(GetCurrentBindingSet())
end

-- ---------- options window ----------
local opt
local function cycle(list, cur, dir, allowNone)
  local all = {}
  if allowNone then all[1] = false end
  for _, v in ipairs(list) do all[#all + 1] = v end
  if #all == 0 then return nil end
  local idx = 1
  for k, v in ipairs(all) do if v == (cur or false) then idx = k end end
  idx = ((idx - 1 + dir) % #all) + 1
  return all[idx] or nil
end

local function buildOptions()
  opt = CreateFrame("Frame", "GearModesOptions", UIParent, "BasicFrameTemplateWithInset")
  opt:SetSize(770, 90 + MAXM * 44); opt:SetPoint("CENTER"); opt:SetMovable(true); opt:EnableMouse(true)
  opt:RegisterForDrag("LeftButton"); opt:SetScript("OnDragStart", opt.StartMoving); opt:SetScript("OnDragStop", opt.StopMovingOrSizing)
  opt:SetFrameStrata("DIALOG"); opt:SetToplevel(true)
  tinsert(UISpecialFrames, "GearModesOptions")
  opt.title = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); opt.title:SetPoint("TOP", 0, -5); opt.title:SetText("GearModes")
  local hdr = { { "Icon", 56 }, { "Name", 106 }, { "Talents", 222 }, { "ItemRack set", 296 }, { "Trinketeer profile", 430 }, { "Key", 564 }, { "Form", 690 } }
  for _, h in ipairs(hdr) do
    local f = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f:SetPoint("TOPLEFT", h[2], -32); f:SetText(h[1])
    if h[1] == "Form" then opt.formHdr = f end
  end
  local sh = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); sh:SetPoint("TOPLEFT", 8, -24); sh:SetWidth(46)
  sh:SetJustifyH("CENTER"); sh:SetText("Solo/\nparty split")
  local mh = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); mh:SetPoint("TOPLEFT", 642, -24); mh:SetWidth(46)
  mh:SetJustifyH("CENTER"); mh:SetText("Mouse-\nover")
  opt.rows = {}
  local function mkBtn(parent, w, x)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate"); b:SetSize(w, 22); b:SetPoint("LEFT", x, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp"); return b
  end
  for i = 1, MAXM do
    local r = CreateFrame("Frame", nil, opt); r:SetSize(750, 40); r:SetPoint("TOPLEFT", 10, -46 - (i - 1) * 44)
    r.split = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"); r.split:SetSize(26, 26); r.split:SetPoint("LEFT", 8, 0)
    r.split:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine("Solo/party split")
      GameTooltip:AddLine("Adds a Solo row: its set goes on TOP of the Party set while SOLO is on and you're not grouped.", 1, 1, 1, true)
      GameTooltip:AddLine("The Solo set only needs the slots that differ - the rest come from the Party set.", 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
    r.split:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.icon = CreateFrame("Button", nil, r); r.icon:SetSize(34, 34); r.icon:SetPoint("LEFT", 44, 0)
    r.icon.t = r.icon:CreateTexture(nil, "ARTWORK"); r.icon.t:SetAllPoints()
    r.icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Click: pick an icon"); GameTooltip:AddLine("Shift-click: type an icon name (e.g. Ability_Racial_BearForm)", 1, 1, 1)
      GameTooltip:Show() end)
    r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.name = CreateFrame("EditBox", nil, r, "InputBoxTemplate"); r.name:SetSize(110, 22); r.name:SetPoint("LEFT", 96, 0); r.name:SetAutoFocus(false)
    r.name:SetMaxLetters(14)
    r.spec = mkBtn(r, 70, 212); r.set = mkBtn(r, 130, 286); r.trink = mkBtn(r, 130, 420); r.key = mkBtn(r, 82, 554)
    r.form = mkBtn(r, 70, 680)
    r.mo = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"); r.mo:SetSize(26, 26); r.mo:SetPoint("LEFT", 642, 0)
    r.mo:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine("Mouseover Cast")
      GameTooltip:AddLine("Ticked: Blizzard's Mouseover Cast is ON while this mode is on (healing mouseover, bear taunts...). Unticked: OFF.", 1, 1, 1, true)
      GameTooltip:AddLine("With the Druid box, your form decides (the mode with that Form). Untick every mode to leave the setting alone.", 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
    r.mo:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.del = CreateFrame("Button", nil, r, "UIPanelCloseButton"); r.del:SetSize(26, 26); r.del:SetPoint("LEFT", 716, 0)
    r.iconBox = CreateFrame("EditBox", nil, r, "InputBoxTemplate"); r.iconBox:SetSize(200, 22); r.iconBox:SetPoint("LEFT", 96, 0)
    -- Solo sub-row (shown when split)
    r.sub = CreateFrame("Frame", nil, opt); r.sub:SetSize(750, 24)
    r.sub.lbl = r.sub:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); r.sub.lbl:SetPoint("LEFT", 96, 0)
    r.sub.lbl:SetText("|cff66ff66Solo|r  (on top of Party)")
    r.sub.set = mkBtn(r.sub, 130, 286); r.sub.trink = mkBtn(r.sub, 130, 420)
    r.iconBox:SetAutoFocus(true); r.iconBox:Hide()
    opt.rows[i] = r
  end
  opt.add = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate"); opt.add:SetSize(110, 22); opt.add:SetPoint("BOTTOMLEFT", 14, 12)
  opt.add:SetText("+ Add mode")
  opt.lock = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate"); opt.lock:SetSize(110, 22); opt.lock:SetPoint("LEFT", opt.add, "RIGHT", 8, 0)
  opt.warn = CreateFrame("CheckButton", nil, opt, "UICheckButtonTemplate"); opt.warn:SetSize(24, 24)
  opt.warn:SetPoint("BOTTOMRIGHT", -150, 11)
  opt.warn.t = opt.warn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); opt.warn.t:SetPoint("LEFT", opt.warn, "RIGHT", 2, 0)
  opt.warn.t:SetText("Off-spec warning")
  opt.warn:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Big red warning when the gear you wear is a mode for your other talent spec"); GameTooltip:AddLine("Modes set to Any never warn. Shift-drag the warning to move it.", 1, 1, 1); GameTooltip:Show() end)
  opt.warn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  opt.druid = CreateFrame("CheckButton", nil, opt, "UICheckButtonTemplate"); opt.druid:SetSize(24, 24)
  opt.druid:SetPoint("LEFT", opt.lock, "RIGHT", 12, 0)
  opt.druid.t = opt.druid:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); opt.druid.t:SetPoint("LEFT", opt.druid, "RIGHT", 2, 0)
  opt.druid.t:SetText("Druid (changing spec casts form)")
  opt.druid:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Druid tricks"); GameTooltip:AddLine("Each mode gets a Form. Its keybind also shifts you into that form,", 1, 1, 1)
    GameTooltip:AddLine("and your weapons + idol follow your form (from the mode with that form).", 1, 1, 1); GameTooltip:Show() end)
  opt.druid:SetScript("OnLeave", function() GameTooltip:Hide() end)
  opt.hint = opt:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); opt.hint:SetPoint("BOTTOMLEFT", 16, 42)
  opt.hint:SetText("Click a button to pick from a list. Key: click, then press a key (right-click clears).")
end

local function refreshOptions()
  if not opt or not opt:IsShown() then return end
  local sets, profs = rackSets(), trinkProfiles()
  local yy = -46
  local df = (DB.druid and select(2, UnitClass("player")) == "DRUID") and true or false
  opt:SetWidth(df and 810 or 736); opt.formHdr:SetShown(df) -- Form column only with the Druid box ticked
  for i = 1, MAXM do
    local r, m = opt.rows[i], DB.modes[i]
    if m then
      r:Show(); r.iconBox:Hide(); r.name:Show()
      r.icon.t:SetTexture(iconOf(m))
      r.icon:SetScript("OnClick", function(_, btn)
        if IsShiftKeyDown() then
          r.name:Hide(); r.iconBox:SetText(type(m.icon) == "string" and m.icon or ""); r.iconBox:Show()
          r.iconBox:SetScript("OnEnterPressed", function(s) local v = strtrim(s:GetText()); m.icon = (v ~= "") and v or nil; refreshOptions(); show() end)
          r.iconBox:SetScript("OnEscapePressed", function() refreshOptions() end)
          return
        end
        local list, seen = {}, {}
        list[1] = { icon = tex(setIcon(m.set)) or "Interface\\Icons\\INV_Misc_QuestionMark", value = false, tip = "Use the ItemRack set's icon", current = m.icon == nil }
        for _, n in ipairs(rackSets()) do
          local si = setIcon(n)
          if si and not seen[si] then seen[si] = true; list[#list + 1] = { icon = tex(si), value = si, tip = "ItemRack set: " .. n, current = m.icon == si } end
        end
        for _, n in ipairs(ICONS) do if not seen[n] then seen[n] = true; list[#list + 1] = { icon = tex(n), value = n, tip = n, current = m.icon == n } end end
        openPicker(r.icon, "Icon for " .. (m.name or "mode"), list, function(v) m.icon = v or nil; refreshOptions(); show() end, true)
      end)

      r.name:SetText(m.name or "")
      r.name:SetScript("OnTextChanged", function(s, user) if user then m.name = s:GetText(); show(); bindNames() end end)
      r.name:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
      r.spec:SetText((m.spec and m.spec > 0) and ("Spec " .. m.spec) or "Any")
      r.spec:SetScript("OnClick", function(s)
        openPicker(s, "Talents", {
          { text = "Any", value = 0, current = (m.spec or 0) == 0, tip = "Don't check talents for this mode" },
          { text = "Spec 1", value = 1, current = m.spec == 1, tip = "Primary talents" .. (curSpec() == 1 and " (active now)" or "") },
          { text = "Spec 2", value = 2, current = m.spec == 2, tip = "Secondary talents" .. (curSpec() == 2 and " (active now)" or "") },
        }, function(v) m.spec = v; refreshOptions(); show() end)
      end)

      r.set:SetText((m.split and "Party: " or "") .. (m.set or (#sets > 0 and "none" or "no ItemRack sets"))); r.set:SetEnabled(#sets > 0)
      r.set:SetScript("OnClick", function(s)
        local list = { { text = "none", value = false, current = m.set == nil } }
        for _, n in ipairs(sets) do list[#list + 1] = { text = n, icon = tex(setIcon(n)), value = n, current = m.set == n } end
        openPicker(s, "ItemRack set", list, function(v) m.set = v or nil; refreshOptions(); show() end)
      end)

      r.trink:SetText((m.split and "Party: " or "") .. (m.trink or (#profs > 0 and "none" or "no Trinketeer"))); r.trink:SetEnabled(#profs > 0)
      r.trink:SetScript("OnClick", function(s)
        local list = { { text = "none", value = false, current = m.trink == nil } }
        for _, n in ipairs(profs) do list[#list + 1] = { text = n, icon = "Interface\\Icons\\INV_Jewelry_Talisman_07", value = n, current = m.trink == n } end
        openPicker(s, "Trinketeer profile", list, function(v) m.trink = v or nil; refreshOptions() end)
      end)
      r.key:SetText(bindText(i))
      r.key:SetScript("OnClick", function(s, b)
        if b == "RightButton" then clearBind(i); refreshOptions(); if GearModes_DruidRefresh then GearModes_DruidRefresh() end return end
        startCapture(i, s, function() refreshOptions(); if GearModes_DruidRefresh then GearModes_DruidRefresh() end end)
      end)
      r.key:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine("Keybind for this mode", 1, 1, 1)
        GameTooltip:AddLine("Click, then press a key (shift / ctrl / alt combos work). Esc cancels, right-click clears.", 0.8, 0.8, 0.8, true); GameTooltip:Show() end)
      r.key:SetScript("OnLeave", function() GameTooltip:Hide() end)

      local FORMS = { "Caster", "Cat", "Bear" }
      r.form:SetShown(df)
      r.del:ClearAllPoints(); r.del:SetPoint("LEFT", df and 756 or 682, 0)
      r.mo:SetChecked(m.mo and true or false)
      r.mo:SetScript("OnClick", function(c) m.mo = c:GetChecked() and true or nil; if GearModes_Mouseover then GearModes_Mouseover() end end)
      r.form:SetText(m.form or "none")
      r.form:SetScript("OnClick", function(s)
        local FI = { Caster = "Spell_Nature_HealingTouch", Cat = "Ability_Druid_CatForm", Bear = "Ability_Racial_BearForm" }
        local list = { { text = "none", value = false, current = m.form == nil } }
        for _, n in ipairs(FORMS) do list[#list + 1] = { text = n, icon = tex(FI[n]), value = n, current = m.form == n } end
        openPicker(s, "Form (keybind shifts into it)", list, function(v) m.form = v or nil; refreshOptions(); if GearModes_DruidRefresh then GearModes_DruidRefresh() end end)
      end)

      r.split:SetChecked(m.split and true or false)
      r.split:SetScript("OnClick", function(c) m.split = c:GetChecked() and true or nil; if m.split and not m.solo then m.solo = {} end; refreshOptions(); show() end)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 10, yy); yy = yy - 44
      if m.split then
        local so = m.solo or {}; m.solo = so
        r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", 10, yy + 8); yy = yy - 26; r.sub:Show()
        r.sub.set:SetText("Solo: " .. (so.set or "none")); r.sub.set:SetEnabled(#sets > 0)
        r.sub.set:SetScript("OnClick", function(s)
          local list = { { text = "none", value = false, current = so.set == nil, tip = "Solo uses the Party set as is" } }
          for _, n in ipairs(sets) do list[#list + 1] = { text = n, icon = tex(setIcon(n)), value = n, current = so.set == n } end
          openPicker(s, "Solo set (goes on top of the Party set)", list, function(v) so.set = v or nil; refreshOptions(); show() end)
        end)
        r.sub.trink:SetText("Solo: " .. (so.trink or "same")); r.sub.trink:SetEnabled(#profs > 0)
        r.sub.trink:SetScript("OnClick", function(s)
          local list = { { text = "same as Party", value = false, current = so.trink == nil } }
          for _, n in ipairs(profs) do list[#list + 1] = { text = n, icon = "Interface\\Icons\\INV_Jewelry_Talisman_07", value = n, current = so.trink == n } end
          openPicker(s, "Solo Trinketeer profile", list, function(v) so.trink = v or nil; refreshOptions() end)
        end)
      else r.sub:Hide() end

      -- X deletes the mode at once; /gm undo brings the last deleted mode back
      local nt = r.del.GetNormalTexture and r.del:GetNormalTexture(); if nt then nt:SetVertexColor(1, 1, 1) end; r.del.armed = nil
      r.del:SetScript("OnClick", function(s)
        DB.lastDeleted = { pos = i, mode = table.remove(DB.modes, i) }
        if DB.active == i then DB.active = nil elseif DB.active and DB.active > i then DB.active = DB.active - 1 end
        say("deleted '" .. (DB.lastDeleted.mode.name or "mode") .. "' - /gm undo brings it back")
        refreshOptions(); show(); bindNames()
      end)
      r.del:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine("Delete this mode", 1, 1, 1)
        GameTooltip:AddLine("/gm undo restores it.", 0.8, 0.8, 0.8); GameTooltip:Show() end)
      r.del:SetScript("OnLeave", function() GameTooltip:Hide() end)
    else r:Hide(); r.sub:Hide() end
  end
  opt:SetHeight(-yy + 76) -- rows + hint line + bottom buttons
  opt.add:SetEnabled(#DB.modes < MAXM)
  opt.add:SetScript("OnClick", function()
    local n = #DB.modes + 1
    DB.modes[n] = { name = "Mode " .. n, spec = 0 }
    refreshOptions(); show()
  end)
  opt.lock:SetText(DB.locked and "Unlock bar" or "Lock bar")
  opt.lock:SetScript("OnClick", function() DB.locked = not DB.locked; refreshOptions() end)
  opt.warn:SetChecked(not DB.noWarn)
  opt.warn:SetScript("OnClick", function(c) DB.noWarn = (not c:GetChecked()) or nil; show() end)
  local isDruid = select(2, UnitClass("player")) == "DRUID"
  opt.druid:SetShown(isDruid)
  opt.druid:SetChecked(DB.druid and true or false)
  opt.druid:SetScript("OnClick", function(s) DB.druid = s:GetChecked() and true or nil; refreshOptions()
    if GearModes_DruidRefresh then GearModes_DruidRefresh() end end)
end

-- addon compartment (the addons button by the minimap): click = options
function GearModes_Compartment() GearModes_Options() end
function GearModes_CompartmentEnter(_, btn)
  GameTooltip:SetOwner(btn or UIParent, "ANCHOR_LEFT"); GameTooltip:AddLine("GearModes")
  GameTooltip:AddLine("Click: settings (/gm)", 1, 1, 1); GameTooltip:Show()
end
function GearModes_CompartmentLeave() GameTooltip:Hide() end

function GearModes_Options()
  if not DB then return end -- before ADDON_LOADED
  if not opt then buildOptions(); opt:Hide() end -- new frames start shown: hide so the first /gm opens it
  if opt:IsShown() then opt:Hide() else opt:Show(); refreshOptions() end
end

-- ---------- events ----------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, e, arg)
  if e == "ADDON_LOADED" then
    if arg ~= ADDON then return end
    if type(GearModesDB) ~= "table" then GearModesDB = {} end
    DB = GearModesDB
    -- saved data from older versions / hand edits: keep only well-formed modes
    local clean = {}
    if type(DB.modes) == "table" then
      for _, m in ipairs(DB.modes) do
        if type(m) == "table" and #clean < MAXM then
          m.spec = tonumber(m.spec) or 0
          if type(m.name) ~= "string" then m.name = nil end
          if type(m.set) ~= "string" then m.set = nil end
          if type(m.trink) ~= "string" then m.trink = nil end
          if m.form ~= "Caster" and m.form ~= "Cat" and m.form ~= "Bear" then m.form = nil end
          m.group = nil
          m.mo = m.mo and true or nil
          m.split = m.split and true or nil
          if type(m.solo) ~= "table" then m.solo = nil else
            if type(m.solo.set) ~= "string" then m.solo.set = nil end
            if type(m.solo.trink) ~= "string" then m.solo.trink = nil end
          end
          clean[#clean + 1] = m
        end
      end
    end
    DB.modes = clean
    if type(DB.active) ~= "number" or not DB.modes[DB.active] then DB.active = nil end
    if type(DB.lastDeleted) ~= "table" or type(DB.lastDeleted.mode) ~= "table" or type(DB.lastDeleted.pos) ~= "number" then DB.lastDeleted = nil end
    buildBar(); bindNames()
    for _, x in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
      "PLAYER_TALENT_UPDATE", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, x) end
    C_Timer.NewTicker(1, function() if bar and bar:IsShown() then show() end end) -- ItemRack swaps land over a moment
    return
  end
  C_Timer.After(0.3, show)
  if e == "GROUP_ROSTER_UPDATE" or e == "PLAYER_ENTERING_WORLD" then C_Timer.After(0.5, groupCheck) end
  if e == "PLAYER_ENTERING_WORLD" and #DB.modes == 0 and not DB.hinted then
    DB.hinted = true; say("type /gm to set up your modes")
  end
end)

BINDING_HEADER_GEARMODES = "GearModes"
for i = 1, MAXM do _G["BINDING_NAME_GEARMODES_" .. i] = "Mode " .. i end
BINDING_NAME_GEARMODES_SOLO = "Toggle SOLO (solo/party split)"
BINDING_NAME_GEARMODES_LOCK = "Toggle gear lock (no swaps)"
bindNames = function() for i = 1, MAXM do local m = DB and DB.modes[i]; _G["BINDING_NAME_GEARMODES_" .. i] = "Mode " .. i .. ((m and m.name) and (": " .. m.name) or "") end end

SLASH_GEARMODES1 = "/gm"; SLASH_GEARMODES2 = "/gearmodes"
SlashCmdList.GEARMODES = function(msg)
  if not DB or not bar then say("still loading - try again in a moment"); return end
  msg = strtrim((msg or ""):lower())
  local n = tonumber(msg)
  if n then activate(n)
  elseif msg == "solo" then GearModes_ToggleSolo()
  elseif msg == "gearlock" or msg == "freeze" then GearModes_ToggleLock()
  elseif msg == "lock" then DB.locked = not DB.locked; say(DB.locked and "bar locked" or "bar unlocked (shift-drag to move)")
  elseif msg == "reset" then DB.pos = nil; place()
  elseif msg == "undo" then
    local d = DB.lastDeleted
    if d and #DB.modes < MAXM then table.insert(DB.modes, math.min(d.pos, #DB.modes + 1), d.mode); DB.lastDeleted = nil; say("restored '" .. (d.mode.name or "mode") .. "'"); show(); refreshOptions(); bindNames()
    else say("nothing to undo") end
  else GearModes_Options() end
end

-- ======================================================================================================
-- DRUID TRICKS (DB.druid, druids only)
-- ======================================================================================================
if select(2, UnitClass("player")) == "DRUID" then
  local FORMSPELL = { Cat = { "Cat Form" }, Bear = { "Dire Bear Form", "Bear Form" } }
  local function known(names)
    for _, n in ipairs(names or {}) do
      local name, id
      if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, n)
        if ok and type(info) == "table" then name, id = info.name, info.spellID end
      elseif GetSpellInfo then
        local ok, nm, _, _, _, _, _, sid = pcall(GetSpellInfo, n)
        if ok then name, id = nm, sid end
      end
      if name and id and (not IsPlayerSpell or IsPlayerSpell(id)) then return name end
    end
  end
  local function formMacro(m)
    if not (DB and DB.druid and m and m.form) then return "" end
    if m.form == "Caster" then return "/dismount [mounted]\n/cancelform [form]" end
    local sp = known(FORMSPELL[m.form])
    return sp and ("/dismount [mounted]\n/cast " .. sp) or ""   -- no "!": pressing it again in that form drops to caster (Dec 20)
  end

  -- keys: a hidden secure button per mode; keys bound to 'Mode N' click it (PreClick = gear, click = form)
  local owner, keyBtn = CreateFrame("Frame"), {}
  local function setupKeys()
    if InCombatLockdown() then owner.pending = true; return end
    owner.pending = nil
    ClearOverrideBindings(owner)
    for i = 1, MAXM do
      local b = keyBtn[i]
      if not b then
        b = CreateFrame("Button", "GearModesKey" .. i, UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyDown"); b:SetAttribute("type", "macro")
        b:SetScript("PreClick", function(_, _, down) if down and DB and not DB.gearLock then activate(i) end end) -- locked: form only
        keyBtn[i] = b
      end
      b:SetAttribute("macrotext", formMacro(DB and DB.modes[i]))
      if DB and DB.druid and DB.modes[i] then
        for _, k in ipairs({ GetBindingKey("GEARMODES_" .. i) }) do SetOverrideBindingClick(owner, true, k, b:GetName(), "LeftButton") end
      end
    end
  end

  -- form weapons: main hand / off-hand / idol (16, 17, 18) from the mode whose Form matches your form
  local function curForm()
    local id = GetShapeshiftFormID and GetShapeshiftFormID()
    if id == 1 then return "Cat" elseif id == 5 or id == 8 then return "Bear" end
    return "Caster" -- caster, travel, aquatic, moonkin
  end
  local function itemId(v) return type(v) == "string" and tonumber(v:match("^(%d+)")) or (type(v) == "number" and v > 0 and v) or nil end
  local function owned(id)
    if not id then return false end
    local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
    return n > 0
  end
  local function busy()
    if CursorHasItem and CursorHasItem() then return true end
    for i = 16, 18 do if IsInventoryItemLocked(i) then return true end end
    if InCombatLockdown() or UnitAffectingCombat("player") then return false end -- in combat ItemRack only queues armor: swap weapons anyway
    local IR = _G.ItemRack
    if type(IR) ~= "table" then return false end
    return (IR.SetSwapping or (type(IR.SetsWaiting) == "table" and #IR.SetsWaiting > 0)) and true or false
  end
  local function equip(id, slot) local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName; if f then pcall(f, id, slot) end end
  -- Dec 21 (user: cat -> caster in raid, resto weapon never came back): equips fail while casting / item locked,
  -- and the old 4 tries ended after 3s. Now a form change sets 'want' and we keep retrying (every 0.5s, after each
  -- cast stops, when combat ends) until the weapons match, up to 30s. A mode click or Cast Swap cancels/pauses it.
  local want, wantUntil = nil, 0
  function GearModes_FormWant(f) want = f; wantUntil = f and (GetTime() + 30) or 0 end
  local function swapWeapons()
    if not (DB and DB.druid) or DB.gearLock or UnitIsDeadOrGhost("player") or IsMounted() or UnitOnTaxi("player") then return end
    if CastSwap_Busy and CastSwap_Busy() then return end
    if busy() then return end
    local f, pick = curForm(), nil
    local a = DB.active and DB.modes[DB.active]
    if a and a.form == f then pick = a else for _, m in ipairs(DB.modes) do if m.form == f then pick = m; break end end end
    if not pick then return end
    local E, found = {}, false
    for _, n in ipairs(cfg(pick).sets) do
      local S = rackSet(n)
      if S and type(S.equip) == "table" then found = true; for sl = 16, 18 do if S.equip[sl] ~= nil then E[sl] = S.equip[sl] end end end
    end
    if not found then return end
    local mh, oh, idol = itemId(E[16]), itemId(E[17]), itemId(E[18])
    if owned(mh) and GetInventoryItemID("player", 16) ~= mh then equip(mh, 16) end
    if owned(idol) and GetInventoryItemID("player", 18) ~= idol then equip(idol, 18) end
    if owned(oh) and GetInventoryItemID("player", 17) ~= oh then C_Timer.After(0.35, function() equip(oh, 17) end) end
    return mh, oh, idol
  end
  local function matches(mh, oh, idol)
    return (not owned(mh) or GetInventoryItemID("player", 16) == mh) and (not owned(oh) or GetInventoryItemID("player", 17) == oh)
      and (not owned(idol) or GetInventoryItemID("player", 18) == idol)
  end
  local retry = CreateFrame("Frame"); local acc = 0
  retry:RegisterEvent("UNIT_SPELLCAST_STOP"); retry:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP"); retry:RegisterEvent("PLAYER_REGEN_ENABLED")
  local function tryWant()
    if not want then return end
    if GetTime() > wantUntil or curForm() ~= want then want = nil; return end
    local mh, oh, idol = swapWeapons()
    if mh ~= nil or oh ~= nil or idol ~= nil then C_Timer.After(0.5, function() if want and matches(mh, oh, idol) then want = nil end end) end
  end
  retry:SetScript("OnEvent", function(_, e, unit) if e ~= "PLAYER_REGEN_ENABLED" and unit ~= "player" then return end; C_Timer.After(0.1, tryWant) end)
  retry:SetScript("OnUpdate", function(_, dt) acc = acc + dt; if acc >= 0.5 then acc = 0; tryWant() end end)
  local function weaponsSoon() for _, d in ipairs({ 0.05, 0.6, 1.5, 3 }) do C_Timer.After(d, swapWeapons) end end

  function GearModes_DruidRefresh() setupKeys() end   -- Dec 19: keys only - weapons change on a real form change, not on settings edits

  owner:RegisterEvent("PLAYER_LOGIN"); owner:RegisterEvent("PLAYER_REGEN_ENABLED"); owner:RegisterEvent("SPELLS_CHANGED")
  owner:RegisterEvent("UPDATE_BINDINGS"); owner:RegisterEvent("UPDATE_SHAPESHIFT_FORM"); owner:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
  owner:SetScript("OnEvent", function(_, e)
    -- only a REAL form change swaps weapons (UPDATE_SHAPESHIFT_FORM also fires on zoning / buffs; mounting never does)
    if e == "UPDATE_SHAPESHIFT_FORM" then
      local f = curForm()
      if f ~= owner.lastForm then owner.lastForm = f; GearModes_FormWant(f); weaponsSoon() end
      return
    end
    if e == "PLAYER_MOUNT_DISPLAY_CHANGED" then return end
    if e == "PLAYER_REGEN_ENABLED" and not owner.pending then return end
    if e == "UPDATE_BINDINGS" and GetTime() - (owner.last or 0) < 1 then return end -- our own override binds fire it too
    C_Timer.After(0.2, function() owner.last = GetTime(); setupKeys() end)
  end)
end


-- entry in the addons list by the minimap (registered at load: works after a /reload, no toc caching)
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function()
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
      pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
        text = "GearModes", icon = "Interface\\Icons\\INV_Misc_Gear_01", notCheckable = true,
        func = function() if GearModes_Options then GearModes_Options() end end,
        funcOnEnter = function(btn) GameTooltip:SetOwner(btn, "ANCHOR_LEFT"); GameTooltip:AddLine("GearModes"); GameTooltip:AddLine("Click: open", 1, 1, 1); GameTooltip:Show() end,
        funcOnLeave = function() GameTooltip:Hide() end,
      })
    end
  end)
end
