-- ManaDock: a mana bar under your party/raid frames (where your eyes are while healing) with a row of
-- click buttons next to it. Each button is either a MACRO (by name, edit it in game) or an ITEM LIST
-- (first one you own is used, e.g. Demonic Rune before Dark Rune). Adaptive: Innervate only for druids, the trinket
-- button only when an equipped trinket gives mana, the racial only for Skyborne; hidden buttons leave no gap.
--   /md                       status + slots
--   /md set <n> macro <Name>  slot n runs your macro <Name>
--   /md set <n> items A, B    slot n uses the first owned of A, B (item names)
--   /md clear <n>             empty slot n
--   /md always                also show when solo (default: only in a party/raid)
--   /md reset                 back under the group frames (shift+drag the bar to move it)
-- Buttons only change what they do out of combat (WoW rule); they refresh when combat ends.
local ADDON = ...
local DB
local SLOTS = 5
local BTN, GAP, BAR_H = 26, 9, 14
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local CLASS = select(2, UnitClass("player"))
local IS_DRUID = CLASS == "DRUID"
local NO_MANA = ({ WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, DEMONHUNTER = true })[CLASS or ""]  -- dock stays hidden
local DEFAULTS = {
  IS_DRUID and { kind = "macro", macro = "MD Innervate" } or { kind = "none" },  -- self Innervate (made for you)
  { kind = "macro", macro = "ManaPot" },  -- drink out of combat, mana potion in combat (made for you)
  { kind = "items", items = { "Demonic Rune", "Dark Rune" } },  -- Demonic first: soulbound
  { kind = "manatrinket" },  -- whichever EQUIPPED trinket has a 'Use:' that gives mana (Mindtap etc.); hidden if none
  { kind = "racial" },  -- Skyborne 'Read Ley Line' if you know it; hidden for everyone else
}

local function say(m) print("|cff4fa3ffManaDock|r " .. m) end
local function deepCopy(t) local o = {}; for k, v in pairs(t) do o[k] = type(v) == "table" and deepCopy(v) or v end; return o end
local CopyTable = CopyTable or deepCopy
local function safe(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

-- API wrappers: C_Item / C_Spell / C_Container may be missing on some clients -> legacy globals, else nil
local CI = C_Item or {}
local function itemCount(x) local f = CI.GetItemCount or GetItemCount; return (x and f and f(x)) or 0 end
local function itemInstant(x) local f = CI.GetItemInfoInstant or GetItemInfoInstant; if x and f then return f(x) end end
local function itemIcon(id) local f = CI.GetItemIconByID or GetItemIcon; return (id and f and f(id)) or nil end
local function itemName(id)
  if not id then return nil end
  if CI.GetItemNameByID then return CI.GetItemNameByID(id) end
  return GetItemInfo and (GetItemInfo(id)) or nil
end
local function itemSpell(id) local f = CI.GetItemSpell or GetItemSpell; if id and f then return f(id) end end
local function isEquipped(id) local f = CI.IsEquippedItem or IsEquippedItem; return id and f and f(id) or false end
local function itemCooldown(id)
  local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not (id and f) then return end
  local ok, s, d = pcall(f, id); if ok then return s, d end
end
local function spellCooldown(sid)
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, sid)
    if ok and info then return info.startTime, info.duration end
    return
  end
  if GetSpellCooldown then local ok, s, d = pcall(GetSpellCooldown, sid); if ok then return s, d end end
end
local function spellName(sid)
  if not sid then return nil end
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(sid) end
  if C_Spell and C_Spell.GetSpellInfo then local i = C_Spell.GetSpellInfo(sid); return i and i.name end
  return GetSpellInfo and (GetSpellInfo(sid)) or nil
end
local function knowsSpell(id, name)
  if IsPlayerSpell and IsPlayerSpell(id) then return true end
  if C_Spell and C_Spell.GetSpellInfo then return C_Spell.GetSpellInfo(name) ~= nil end
  return GetSpellInfo and GetSpellInfo(name) ~= nil or false
end
local function linkID(link)  -- item id from a link; nil for secret / non-string
  if not safe(link) or type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

-- ---------- frames ----------
local anchor = CreateFrame("Frame", "ManaDockAnchor", UIParent, "SecureHandlerStateTemplate")
anchor:SetSize(200, BAR_H); anchor:SetMovable(true); anchor:SetClampedToScreen(true)
if NO_MANA and not InCombatLockdown() then anchor:Hide() end

local bar = CreateFrame("StatusBar", nil, anchor)
bar:SetAllPoints(anchor)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.15, 0.45, 1)
bar.bg = bar:CreateTexture(nil, "BACKGROUND"); bar.bg:SetAllPoints(); bar.bg:SetColorTexture(0, 0, 0, 0.6)
-- gold Blizzard-style border (sits just outside the bar)
bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
bar.border:SetPoint("TOPLEFT", -4, 4); bar.border:SetPoint("BOTTOMRIGHT", 4, -4)
bar.border:SetFrameLevel(bar:GetFrameLevel() + 2)
bar.border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 12 })
bar.text = bar.border:CreateFontString(nil, "OVERLAY"); bar.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
bar.text:SetPoint("CENTER")
bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
bar:SetScript("OnDragStart", function() if IsShiftKeyDown() and not InCombatLockdown() then anchor:StartMoving() end end)
bar:SetScript("OnDragStop", function()
  anchor:StopMovingOrSizing()
  local p, _, rp, x, y = anchor:GetPoint(); if DB and p then DB.pos = { p, rp, x, y } end
end)

local buttons = {}
for i = 1, SLOTS do
  local b = CreateFrame("Button", "ManaDockButton" .. i, anchor, "SecureActionButtonTemplate")
  b:SetSize(BTN, BTN)
  b:SetPoint("LEFT", anchor, "RIGHT", 10 + (i - 1) * (BTN + GAP), 0)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
  b.border = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.border:SetPoint("TOPLEFT", -4, 4); b.border:SetPoint("BOTTOMRIGHT", 4, -4)
  b.border:SetFrameLevel(b.cd:GetFrameLevel() + 2)
  b.border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 12 })
  b.count = b.border:CreateFontString(nil, "OVERLAY"); b.count:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
  b.count:SetPoint("BOTTOMRIGHT", -5, 5)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.itemID then GameTooltip:SetItemByID(self.itemID)
    elseif self.label then GameTooltip:SetText(self.label) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buttons[i] = b
end

-- ---------- placement: under the visible party/raid frames, as wide as them ----------
local function groupFramesBox()
  local uiS = UIParent:GetEffectiveScale()
  local left, right, bottom
  local f = EnumerateFrames()
  while f do
    pcall(function()
      if f:IsForbidden() or not f:IsVisible() then return end
      local u = f:GetAttribute("unit")
      if type(u) ~= "string" or not (u == "player" or u:match("^raid%d+$") or u:match("^party%d$")) then return end
      local w, l, r, b = f:GetWidth(), f:GetLeft(), f:GetRight(), f:GetBottom()
      if not (safe(w) and safe(l) and safe(r) and safe(b)) or w <= 30 or f:GetAlpha() < 0.05 then return end
      local sc = f:GetEffectiveScale() / uiS
      l, r, b = l * sc, r * sc, b * sc
      if not left or l < left then left = l end
      if not right or r > right then right = r end
      if not bottom or b < bottom then bottom = b end
    end)
    f = EnumerateFrames(f)
  end
  return left, right, bottom
end

local function place()
  if InCombatLockdown() then return end
  anchor:ClearAllPoints()
  local l, r, b = groupFramesBox()
  local w = ((l and r and (r - l) > 60) and math.min(r - l, 400) or 200) / 2  -- half the group frames' width
  anchor:SetWidth(w)
  local p = DB.pos
  if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string" then  -- old/partial saves: fall through
    if pcall(anchor.SetPoint, anchor, p[1], UIParent, p[2], tonumber(p[3]) or 0, tonumber(p[4]) or 0) then return end
    anchor:ClearAllPoints()
  end
  if l and b then anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, b - 10)
  else anchor:SetPoint("CENTER", UIParent, "CENTER", -200, -150) end
end

local function visibility()
  if InCombatLockdown() or not DB then return end
  if not RegisterStateDriver then anchor:SetShown(not NO_MANA); return end
  RegisterStateDriver(anchor, "visibility", NO_MANA and "hide" or (DB.always and "show" or "[group] show; hide"))
end

-- ---------- mana (secret-safe: values go straight into widgets, math only when readable) ----------
local function updateMana()
  local okM, max = pcall(UnitPowerMax, "player", MANA)
  local okN, now = pcall(UnitPower, "player", MANA)
  if okM then pcall(bar.SetMinMaxValues, bar, 0, max) end
  if okN then pcall(bar.SetValue, bar, now) end
  -- text: current mana points (a secret value can still go straight into the font string)
  local shown = okN and okM and (pcall(bar.text.SetFormattedText, bar.text, "%d / %d", now, max)
    or pcall(bar.text.SetFormattedText, bar.text, "%s / %s", now, max))
  if not shown and okN then shown = pcall(bar.text.SetFormattedText, bar.text, "%s", now) end
  if not shown then bar.text:SetText("") end
  -- colour: red under 20%, only when the numbers are readable (out of combat); blue otherwise
  if okN and okM and safe(now) and safe(max) and max > 0 and now / max < 0.2 then bar:SetStatusBarColor(0.9, 0.2, 0.2)
  else bar:SetStatusBarColor(0.15, 0.45, 1) end
end

-- ---------- buttons ----------
local function firstOwned(list)
  if type(list) ~= "table" then return nil, nil, 0 end
  for _, name in ipairs(list) do
    local n = itemCount(name)
    if n > 0 then return name, (itemInstant(name)), n end
  end
  local name = list[1]
  return name, (itemInstant(name)), 0  -- id nil if not cached yet; GET_ITEM_INFO_RECEIVED refreshes
end

-- equipped trinket whose 'Use:' line gives mana (Mindtap Talisman, Second Wind, ...)
local function manaTrinket()
  for _, slot in ipairs({ 13, 14 }) do
    local id = GetInventoryItemID("player", slot)
    if id and C_TooltipInfo and C_TooltipInfo.GetItemByID then
      local ok, d = pcall(C_TooltipInfo.GetItemByID, id)
      if ok and d and type(d.lines) == "table" then
        for _, l in ipairs(d.lines) do
          local t = l.leftText
          if safe(t) and type(t) == "string" and t:find("^Use:") and t:lower():find("mana") then return id end
        end
      end
    end
  end
end
-- Skyborne racial (Forever): Read Ley Line - only if this character knows it
local function racialSpell()
  for _, nm in ipairs({ "Read Ley Line", "Read Leyline" }) do
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(nm)
    local sid = info and info.spellID
    if sid and (not IsPlayerSpell or IsPlayerSpell(sid)) then return info.name end
  end
end
local function setupButtons()
  if InCombatLockdown() or not DB then return end
  for i, b in ipairs(buttons) do
    local s = DB.slots[i]
    if type(s) ~= "table" then s = nil end
    b.itemID, b.label, b.macroIndex, b.macroItem = nil, nil, nil, nil
    b:SetAttribute("type", nil); b:SetAttribute("item", nil); b:SetAttribute("macro", nil)
    b.count:SetText(""); b.icon:SetDesaturated(false)
    if s and s.kind == "macro" and type(s.macro) == "string" then
      local idx = GetMacroIndexByName(s.macro)
      if idx and idx > 0 then
        local _, icon = GetMacroInfo(idx)
        -- #showtooltip macros (EQoL rewrites its body): show what it will actually use
        local _, itemLink
        if GetMacroItem then _, itemLink = GetMacroItem(idx) end
        local mid = linkID(itemLink)
        if mid then icon = itemIcon(mid) or icon end
        if not mid and GetMacroSpell then
          local sid = GetMacroSpell(idx)
          if sid and C_Spell and C_Spell.GetSpellTexture then icon = C_Spell.GetSpellTexture(sid) or icon
          elseif sid and GetSpellTexture then icon = GetSpellTexture(sid) or icon end
        end
        b:SetAttribute("type", "macro"); b:SetAttribute("macro", s.macro)
        b.icon:SetTexture(icon or 134400); b.label = "Macro: " .. s.macro; b.macroIndex = idx
        b.macroItem = mid
        if mid then b.count:SetText(itemCount(mid)) end
      else
        b.icon:SetTexture(134400); b.icon:SetDesaturated(true); b.label = "Missing macro: " .. s.macro
      end
      b:Show()
    elseif s and s.kind == "items" then
      local name, id, n = firstOwned(s.items)
      b:SetAttribute("type", "item"); b:SetAttribute("item", id and ("item:" .. id) or name)
      b.itemID = id
      b.icon:SetTexture(itemIcon(id) or 134400)
      b.icon:SetDesaturated(n == 0); b.count:SetText(n > 0 and n or "0")
      -- trinkets (Mindtap) only show while EQUIPPED (a click on one in bags would equip it)
      local loc = id and select(4, itemInstant(id))
      -- Dec 19 (Solomon): none in your bags = hidden (no '?' icon); comes back when you get some
      if n == 0 or (loc == "INVTYPE_TRINKET" and not isEquipped(id)) then b:Hide() else b:Show() end
    elseif s and s.kind == "manatrinket" then
      local id = manaTrinket()
      if id then
        b:SetAttribute("type", "item"); b:SetAttribute("item", "item:" .. id); b.itemID = id
        b.icon:SetTexture(itemIcon(id) or 134400); b:Show()
      else b:Hide() end
    elseif s and s.kind == "racial" then
      local nm = racialSpell()
      if nm then
        b:SetAttribute("type", "spell"); b:SetAttribute("spell", nm); b.label = nm
        local tx = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(nm)) or (GetSpellTexture and GetSpellTexture(nm))
        b.icon:SetTexture(tx or 134400); b:Show()
      else b:Hide() end
    else
      b:Hide()
    end
  end
  -- adaptive layout: visible buttons sit side by side, no gaps for hidden ones
  local x = 0
  for _, b in ipairs(buttons) do
    if b:IsShown() then b:ClearAllPoints(); b:SetPoint("LEFT", anchor, "RIGHT", 10 + x * (BTN + GAP), 0); x = x + 1 end
  end
end

local mpPot, mpDrink  -- ManaPot macro's current potion / drink (set by buildManaPot)
local function updateCooldowns()
  for _, b in ipairs(buttons) do
    if b:IsShown() then
      -- macro icon follows its conditionals (EQoL: drink out of combat, potion in combat); texture is not secure
      if b.macroIndex and GetMacroItem then
        local ok, _, link = pcall(GetMacroItem, b.macroIndex)
        local mid = ok and linkID(link) or nil
        -- ManaPot: pick the icon ourselves (GetMacroItem still says 'drink' at the instant combat starts)
        if b.label == "Macro: ManaPot" and mpPot then
          mid = (InCombatLockdown() or UnitAffectingCombat("player")) and mpPot or mpDrink
        end
        if mid and mid ~= b.macroItem then
          b.macroItem = mid
          b.icon:SetTexture(itemIcon(mid) or 134400)
        end
        if b.macroItem then b.count:SetText(itemCount(b.macroItem)) end
      end
      local start, dur
      if b.itemID then
        start, dur = itemCooldown(b.itemID)
      elseif b.macroItem then
        start, dur = itemCooldown(b.macroItem)
      elseif b.macroIndex and GetMacroSpell then
        local ok, sid = pcall(GetMacroSpell, b.macroIndex)
        if ok and sid then start, dur = spellCooldown(sid) end
      end
      local readable = start and dur and safe(start) and safe(dur)
      if readable and dur > 2 then
        b.lockUntil = start + dur
        if b.lockKey then DB.cd[b.lockKey] = dur end  -- learn the real length for next time
      elseif readable and b.lockUntil then
        -- FIX : the game says it's READY (no cooldown or only the
        -- GCD) -> drop our own guessed timer and forget the wrong learned length
        if b.lockKey and b.lockDur and DB.cd[b.lockKey] == b.lockDur and GetTime() < b.lockUntil - 3 then DB.cd[b.lockKey] = nil end
        b.lockUntil = nil
      end
      if b.lockUntil and b.lockUntil > GetTime() then
        -- our own timer (works even when the game hides cooldowns from addons in combat)
        b.cd:SetCooldown(b.lockUntil - (b.lockDur or 0), b.lockDur or (b.lockUntil - GetTime()))
        b.icon:SetDesaturated(true)
      else
        b.lockUntil = nil
        if start and dur then
          if not pcall(b.cd.SetCooldown, b.cd, start, dur) then b.cd:Clear() end
        end
        if not b.itemID then b.icon:SetDesaturated(false) end
      end
      if b.itemID then
        local n = itemCount(b.itemID)
        b.count:SetText(n); b.icon:SetDesaturated(n == 0 or (b.lockUntil and b.lockUntil > GetTime()) or false)
      end
    end
  end
end

-- ---------- grey a button the moment its spell/item goes off ----------
local DEFAULT_CD = { ["Innervate"] = 360, ["Read Leyline"] = 120, ["Read Ley Line"] = 120 }
local function itemSpellID(id)
  if not id then return nil end
  local _, sid = itemSpell(id)
  return sid
end
local function buttonSpell(b)
  -- returns spellID, cooldown key, default length
  local id = b.itemID or b.macroItem
  if id then
    local name = itemName(id) or ""
    local def = (name:find("Potion") or name:find("Rune")) and 120 or nil  -- drinks/food: no cooldown
    return itemSpellID(id), "item:" .. id, def
  end
  if b.macroIndex and GetMacroSpell then
    local sid = GetMacroSpell(b.macroIndex)
    if sid then
      local name = spellName(sid) or ""
      return sid, "spell:" .. sid, DEFAULT_CD[name]
    end
  end
end
local function onCast(spellID)
  if not DB then return end
  local now = GetTime()
  for _, b in ipairs(buttons) do
    if b:IsShown() then
      local okB, sid, key, def = pcall(buttonSpell, b)  -- spell ids/names can be secret in combat
      local ok, match = pcall(function() return okB and sid and spellID == sid end)
      if ok and match then
        local dur = (key and tonumber(DB.cd[key])) or def
        if dur and dur > 0 then
          b.lockKey, b.lockDur, b.lockUntil = key, dur, now + dur
          b.icon:SetDesaturated(true); b.cd:SetCooldown(now, dur)
          C_Timer.After(dur + 0.1, updateCooldowns)
        end
      end
    end
  end
end

-- ---------- events ----------
local pending
local function refreshSoon()
  if pending then return end
  pending = true
  C_Timer.After(0.5, function() pending = nil; if not InCombatLockdown() then place(); setupButtons() end; updateCooldowns() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, e, arg, ...)
  if e == "ADDON_LOADED" then
    if arg ~= ADDON then return end
    if type(ManaDockDB) ~= "table" then ManaDockDB = {} end
    DB = ManaDockDB
    if type(DB.slots) ~= "table" then DB.slots = CopyTable(DEFAULTS) end
    if not DB.adaptV then   -- adaptive slots: Mindtap-only slot -> any mana trinket, empty slot 5 -> racial
      DB.adaptV = 1
      local s4, s5 = DB.slots[4], DB.slots[5]
      if type(s4) == "table" and s4.kind == "items" and type(s4.items) == "table" and #s4.items == 1 and s4.items[1] == "Mindtap Talisman" then DB.slots[4] = { kind = "manatrinket" } end
      if type(s5) ~= "table" or s5.kind == "none" then DB.slots[5] = { kind = "racial" } end
    end
    if type(DB.cd) ~= "table" then DB.cd = {} end
    if DB.mtDrop and not tonumber(DB.mtDrop) then DB.mtDrop = nil end
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    for _, x in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED",
      "UPDATE_MACROS", "PLAYER_EQUIPMENT_CHANGED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
      "GET_ITEM_INFO_RECEIVED" }) do  -- item info arrives late on a cold cache -> refresh icons/ids
      pcall(ev.RegisterEvent, ev, x)
    end
    ev:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    return
  end
  if e == "UNIT_POWER_FREQUENT" or e == "UNIT_MAXPOWER" or e == "UNIT_DISPLAYPOWER" then updateMana(); return end
  if e == "UNIT_SPELLCAST_SUCCEEDED" then onCast((select(2, ...))); return end  -- unit, castGUID, spellID
  if e == "PLAYER_REGEN_DISABLED" then updateCooldowns(); C_Timer.After(0.2, updateCooldowns); return end
  if e == "SPELL_UPDATE_COOLDOWN" or e == "BAG_UPDATE_COOLDOWN" then updateCooldowns(); return end
  if e == "PLAYER_ENTERING_WORLD" then visibility(); updateMana() end
  refreshSoon()
end)

-- ---------- slash ----------
SLASH_MANADOCK1 = "/md"; SLASH_MANADOCK2 = "/manadock"
SlashCmdList.MANADOCK = function(msg)
  if not DB then say("still loading - try again in a moment"); return end
  msg = strtrim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.*)$"); cmd = (cmd or ""):lower(); rest = rest or ""
  if cmd == "set" then
    local n, kind, arg = rest:match("^(%d)%s+(%a+)%s+(.+)$"); n = tonumber(n)
    if not n or n < 1 or n > SLOTS then say("usage: /md set <1-5> macro <Name>  |  /md set <1-5> items A, B"); return end
    if kind == "macro" then DB.slots[n] = { kind = "macro", macro = strtrim(arg) }
    elseif kind == "items" then
      local list = {}
      for raw in arg:gmatch("[^,]+") do
        local it = strtrim(raw); local linkName = it:match("%[(.-)%]"); list[#list + 1] = linkName or it
      end
      DB.slots[n] = { kind = "items", items = list }
    else say("kind must be macro or items"); return end
    if InCombatLockdown() then say("saved; applies when combat ends") end
    setupButtons(); updateCooldowns(); say("slot " .. n .. " set")
  elseif cmd == "clear" then
    local n = tonumber(rest); if n and n >= 1 and n <= SLOTS then DB.slots[n] = { kind = "none" }; setupButtons() end
  elseif cmd == "always" then DB.always = not DB.always; visibility(); say("show when solo: " .. (DB.always and "ON" or "off"))
  elseif cmd == "reset" then DB.pos = nil; place(); say("placed under your group frames")
  elseif cmd == "glow" then if ManaDock_GlowDebug then ManaDock_GlowDebug() end
  elseif cmd == "shout" then ManaDock_ShoutCmd(rest)
  elseif cmd == "defaults" then DB.slots = CopyTable(DEFAULTS); setupButtons(); say("default slots restored")
  else
    say("slots (shift+drag the bar to move; /md set|clear|always|reset|defaults):")
    for i = 1, SLOTS do
      local s = type(DB.slots[i]) == "table" and DB.slots[i] or {}
      local items = {}
      if type(s.items) == "table" then for _, it in ipairs(s.items) do items[#items + 1] = tostring(it) end end
      local d = s.kind == "macro" and ("macro " .. tostring(s.macro)) or s.kind == "items" and ("items " .. table.concat(items, ", "))
        or s.kind == "manatrinket" and "auto: equipped mana trinket" or s.kind == "racial" and "auto: Skyborne Read Ley Line" or "empty"
      say(("  %d: %s"):format(i, d))
    end
  end
end

-- ---------- ManaPot macro ----------
-- Keeps a character macro 'ManaPot' up to date (out of combat) so its icon shows what it will use:
--   in combat + raid group -> Major Mana Potion only; in combat otherwise -> Superior (then Greater);
--   out of combat -> best drink you HAVE: Conjured Crystal Water > Conjured Sparkling Water > Morning Glory Dew.
-- One /use line so #showtooltip follows the conditions. Put it on ManaDock: /md set 2 macro ManaPot
local POT_RAID = { 13444, 13443 }            -- Major, then Superior when out of Majors
local POT_OTHER = { 13443, 6149 }           -- Superior, Greater Mana Potion
local DRINKS = { 8079, 8078, 8766 }         -- Conjured Crystal Water, Conjured Sparkling Water, Morning Glory Dew
local RAIDS = { "Barrow Deeps", "Hyjal Summit", "Onyxia" }   -- Major Mana Potions only in these raids (save them)
local function count(id) return itemCount(id) end
local function firstOwned(list) for _, id in ipairs(list) do if count(id) > 0 then return id end end return list[1] end
local lastBody, warnedFull
-- create or update a character macro (out of combat); false if it couldn't (e.g. all 18 character slots used)
local function makeMacro(name, body)
  if not (GetMacroIndexByName and CreateMacro and EditMacro) then return false end
  local idx = GetMacroIndexByName(name) or 0
  if idx == 0 then
    pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
    if (GetMacroIndexByName(name) or 0) > 0 then return true, true end
    if not warnedFull then warnedFull = true; say("couldn't create macro '" .. name .. "' - your character macro slots are probably full") end
    return false
  end
  return (pcall(EditMacro, idx, name, "INV_MISC_QUESTIONMARK", body))
end
local function buildManaPot()
  if InCombatLockdown() or not DB or NO_MANA then return end
  -- self-Innervate macro, once Innervate is learned
  if IS_DRUID and knowsSpell(29166, "Innervate") and (GetMacroIndexByName("MD Innervate") or 0) == 0 then
    if makeMacro("MD Innervate", "#showtooltip Innervate\n/cast [@player] Innervate") then setupButtons() end
  end
  -- Majors only in the real raids - UBRS etc. are raid groups too, so go by instance name
  local iname = GetInstanceInfo and GetInstanceInfo() or ""
  if type(iname) ~= "string" then iname = "" end
  local realRaid = false
  for _, r in ipairs(RAIDS) do if iname:find(r, 1, true) then realRaid = true end end
  local pot = realRaid and firstOwned(POT_RAID) or firstOwned(POT_OTHER)
  mpPot, mpDrink = pot, firstOwned(DRINKS)
  local body = ("#showtooltip\n/use [combat] item:%d; item:%d"):format(pot, mpDrink)
  if body == lastBody then return end
  local ok, created = makeMacro("ManaPot", body)
  if created then say("made character macro 'ManaPot' - drag it to a bar, or /md set 2 macro ManaPot") end
  if ok then lastBody = body end
  setupButtons()  -- refresh the dock icon to the new pot/drink
end
local mp = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE",
  "SPELLS_CHANGED" }) do mp:RegisterEvent(e) end
mp:SetScript("OnEvent", function() C_Timer.After(0.5, buildManaPot) end)


-- ---------- "right time" glow  ----------
-- Gold pulse on a mana button when using it now would NOT overfill: missing mana >= what it restores
-- (potions/runes: the HIGH end of 'Restores X to Y mana'; Mindtap Talisman: its mana + the max mana you lose
-- from the -Intellect while it's up). Mana is secret in combat on this client -> no numbers are compared:
-- a C_CurveUtil step curve on UnitPowerPercent drives the glow's alpha (same trick as InnervateFollow).
-- Buttons stay clickable; drinks (restore 'over N sec') and anything on cooldown never glow.
local MINDTAP = 18371
local FALLBACK = { [13444] = 2250, [13443] = 1500, [6149] = 900, [3827] = 450, [20520] = 1500, [12662] = 1500 }
local restoreCache = {}
local function tipLines(id)
  local out = {}
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local ok, d = pcall(C_TooltipInfo.GetItemByID, id)
    if ok and d and type(d.lines) == "table" then
      for _, l in ipairs(d.lines) do if safe(l.leftText) and type(l.leftText) == "string" then out[#out + 1] = l.leftText end end
    end
  end
  return out
end
local function restoreOf(id)
  if restoreCache[id] ~= nil then return restoreCache[id] or nil end
  local val
  for _, t in ipairs(tipLines(id)) do
    if t:find("[Mm]ana") and not t:find(" over ") and not t:find(" per ") then
      local a, b2 = t:match("(%d[%d,]*) to (%d[%d,]*) mana")
      if b2 then val = tonumber((b2:gsub(",", ""))) break end
      local one = t:match("[Rr]estores (%d[%d,]*) mana")
      if one then val = tonumber((one:gsub(",", ""))) break end
    end
  end
  val = val or FALLBACK[id]
  if #tipLines(id) > 0 or val then restoreCache[id] = val or false end
  return val
end
local function mindtapNeed()
  local int, gain = 60, 0
  for _, t in ipairs(tipLines(MINDTAP)) do
    if t:find("^Use:") then
      int = tonumber(t:match("(%d+) Intellect")) or int
      gain = tonumber(((t:match("(%d[%d,]*) mana") or "0"):gsub(",", ""))) or 0
    end
  end
  return ((DB and tonumber(DB.mtDrop)) or int * 15) + gain
end

local lastMax
local function readMax()
  local ok, m = pcall(UnitPowerMax, "player", MANA)
  if ok and safe(m) and m > 0 then lastMax = m end
  return lastMax
end

-- learn the real max-mana drop from Mindtap (talents can scale Intellect) when max mana is readable
local learn = CreateFrame("Frame")
learn:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
learn:SetScript("OnEvent", function(_, _, _, _, sid)
  local _, msid = itemSpell(MINDTAP)
  if not msid or not safe(sid) or sid ~= msid then return end
  local before = lastMax
  C_Timer.After(0.4, function()
    local ok, m = pcall(UnitPowerMax, "player", MANA)
    if before and ok and safe(m) and before - m > 100 and DB then DB.mtDrop = before - m end
  end)
end)

local function makeGlow(b)
  local g = CreateFrame("Frame", nil, b)
  g:SetPoint("TOPLEFT", -7, 7); g:SetPoint("BOTTOMRIGHT", 7, -7); g:SetFrameLevel(b.border:GetFrameLevel() + 1)
  local t = g:CreateTexture(nil, "OVERLAY")
  t:SetAllPoints(); t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); t:SetBlendMode("ADD")
  t:SetTexCoord(0.2, 0.8, 0.2, 0.8); t:SetVertexColor(1, 0.85, 0.2)
  local ag = t:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0.3); a:SetDuration(0.6)
  ag:Play()
  g:Hide()
  b.glow = g
end
for _, b in ipairs(buttons) do makeGlow(b) end

local function stepCurve(th)
  if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
  local ok, c = pcall(function()
    local c = C_CurveUtil.CreateCurve()
    if Enum and Enum.LuaCurveType and c.SetType then c:SetType(Enum.LuaCurveType.Step) end
    c:AddPoint(0, 1); c:AddPoint(th, 0)
    return c
  end)
  return ok and c or nil
end

-- Glow only IN COMBAT (you never pot out of combat). In combat mana is secret -> step curve on UnitPowerPercent.
-- /md glow prints what each button sees (out of combat it shows the math it would use).
local glowDebug
local function glowTick()
  local max = readMax()
  local okc, curM = pcall(UnitPower, "player", MANA)
  local plain = okc and safe(curM) and max
  for _, b in ipairs(buttons) do
    local id = b.itemID or b.macroItem
    local need, why
    if not b:IsShown() then why = "hidden" elseif not id then why = "no item" elseif b.icon:IsDesaturated() then why = "greyed (cooldown / none in bags)"
    else need = (id == MINDTAP) and mindtapNeed() or restoreOf(id); if not need then why = "unknown restore amount" end end
    if need and max and need >= max then why = "restores more than your max mana"; need = nil end
    if not need or not max then
      b.glow:Hide()
    elseif plain then   -- out of combat: never glow (nobody pots out of combat) - the debug line still shows the math
      local on = (max - curM) >= need
      b.glow:Hide(); why = ("out of combat (no glow) - missing %d, restores %d -> %s in combat"):format(max - curM, need, on and "would glow" or "wouldn't glow")
    elseif UnitPowerPercent then
      local th = math.floor((max - need) / max * 100 + 0.5) / 100
      if th ~= b.glowTh then b.glowTh = th; b.glowCurve = stepCurve(th + 0.001) end
      local ok, v = pcall(UnitPowerPercent, "player", MANA, false, b.glowCurve)
      if ok and b.glowCurve and pcall(b.glow.SetAlpha, b.glow, v) then b.glow:Show(); why = "combat curve (glow below " .. math.floor(th * 100) .. "%)"
      else b.glow:Hide(); why = "combat curve FAILED" end
    else b.glow:Hide(); why = "no UnitPowerPercent" end
    if glowDebug then print(("|cff66ccffManaDock|r glow %d: %s - %s"):format(_ or 0, id and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or id) or "-", why or "?")) end
  end
  glowDebug = nil
end
function ManaDock_GlowDebug() glowDebug = true; glowTick() end
-- event-driven : glow alpha refreshes when your mana changes; cutoffs
-- are rebuilt when max mana, gear, bags, cooldowns or combat state change. A slow 2s backstop catches the rest.
local gf = CreateFrame("Frame")
gf:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player"); gf:RegisterUnitEvent("UNIT_MAXPOWER", "player")
gf:RegisterUnitEvent("UNIT_AURA", "player")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN",
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do gf:RegisterEvent(e) end
local pending_
gf:SetScript("OnEvent", function()
  if pending_ or not DB then return end
  pending_ = true
  C_Timer.After(0.1, function() pending_ = false; glowTick() end)   -- coalesce bursts of events
end)
C_Timer.NewTicker(2, function() if DB then glowTick(); if not InCombatLockdown() then updateCooldowns() end end end)  -- also re-check cooldowns out of combat (stale timers)

-- ---------- party shouts ----------
-- 1) Self-Innervate -> party/raid: "Innervating myself - full mana regen for 20s"
-- 2) OOM call: in combat, in a group, every mana button is on a cooldown of at least DB.shout.min (30s) and your mana
--    is under DB.shout.pct (10%; if the game hides your mana in combat it goes by the cooldowns alone) ->
--    "Solus is totally OOM - either kill the thing or run!!!". Once per fight; re-arms only when your mana is back above 50% (or the fight ends).
-- /md shout on|off | /md shout min <sec> | /md shout pct <n> | /md shout innervate <text> | /md shout oom <text>
--   placeholders in the OOM text: {player} {time} {item}; /md shout test = print both to yourself
local SH_DEF = { on = true, min = 30, pct = 10,
  innervate = "Innervating myself - full mana regen for 20s",
  oom = "{player} is totally OOM - either kill the thing or run!!!" }
local function sh()
  if not DB then return SH_DEF end
  if type(DB.shout) ~= "table" then DB.shout = {} end
  for k, v in pairs(SH_DEF) do if type(DB.shout[k]) ~= type(v) then DB.shout[k] = v end end  -- nil or wrong-type saves
  if not DB.shout.v2 then   -- Dec 19: new defaults (10%, "totally OOM" line) replace the old untouched ones
    DB.shout.v2 = true
    if DB.shout.pct == 25 then DB.shout.pct = 10 end
    if DB.shout.oom == "OOM - no mana for {time} ({item})" then DB.shout.oom = SH_DEF.oom end
  end
  if DB.shout.oom == "{player} is totally OOM - either kill the thing or run" then DB.shout.oom = SH_DEF.oom
  end
  return DB.shout
end
local function chan()
  if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
end
local function shout(msg, test)
  if not safe(msg) or type(msg) ~= "string" then return end  -- never send/concat secret text
  local c = chan()
  if test or not c then say("|cffffd040[shout]|r " .. msg); return end
  if SendChatMessage then pcall(SendChatMessage, msg, c) end
end
local function fmtTime(s)
  s = math.ceil(s)
  if s >= 60 then local m = math.floor(s / 60); local r = s % 60; return r > 0 and (m .. "m " .. r .. "s") or (m .. "m") end
  return s .. "s"
end
local function btnName(b)
  local id = b.itemID or b.macroItem
  if b.label == "Macro: ManaPot" and mpPot then id = mpPot end
  if id then return itemName(id) or "item" end
  if b.macroIndex and GetMacroSpell then
    local sid = GetMacroSpell(b.macroIndex)
    local n = sid and spellName(sid)
    if n then return n end
  end
  return b.label or "?"
end
local function usable(b)
  if not b:IsShown() then return false end
  local id = b.itemID or b.macroItem
  if b.label == "Macro: ManaPot" and mpPot then id = mpPot end
  if id then return itemCount(id) > 0 end
  return b.macroIndex ~= nil
end
-- soonest a mana button is ready: seconds, name (0 = something is ready now)
local function soonest()
  local best, name, any = nil, nil, false
  local now = GetTime()
  for _, b in ipairs(buttons) do
    if usable(b) then
      any = true
      local left = (b.lockUntil and b.lockUntil > now) and (b.lockUntil - now) or 0
      if not best or left < best then best, name = left, btnName(b) end
    end
  end
  if not any then return nil end
  return best, name
end
-- last readable mana % (out of combat) + 'used a mana tool this fight' flag, for the hidden-mana case
local lastPct, usedThisFight = nil, false
do
  local lp = CreateFrame("Frame")
  lp:RegisterEvent("PLAYER_REGEN_ENABLED"); lp:RegisterEvent("PLAYER_REGEN_DISABLED"); lp:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
  lp:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_REGEN_ENABLED" then usedThisFight = false end
    if e == "PLAYER_REGEN_DISABLED" then usedThisFight = false end
    local okM, m = pcall(UnitPowerMax, "player", MANA); local okN, n = pcall(UnitPower, "player", MANA)
    if okM and okN and safe(m) and safe(n) and m > 0 then lastPct = n / m * 100 end
  end)
end
local function manaLow(pct)
  local okM, max = pcall(UnitPowerMax, "player", MANA)
  local okN, now = pcall(UnitPower, "player", MANA)
  if okM and okN and safe(max) and safe(now) and max > 0 then return now / max * 100 < pct end
  -- hidden in combat (Dec 19, Solomon: it shouted at full mana the next pull with tools still on cooldown): only
  -- trust "all tools on cooldown" if you used a mana tool THIS fight, or you started the fight under half mana
  return usedThisFight or (lastPct ~= nil and lastPct < 50)
end
local dry = false
local oomHoldUntil = 0   -- Dec 19 (Solomon): no OOM call while a mana tool is still refilling you (Innervate 20s, pots/runes)
local function oomCheck()
  if GetTime() < oomHoldUntil then return end
  local c = sh()
  if dry then   -- re-arm only once your mana is back above 50% (readable numbers only)
    local okM, m = pcall(UnitPowerMax, "player", MANA); local okN, n = pcall(UnitPower, "player", MANA)
    if okM and okN and safe(m) and safe(n) and m > 0 and n / m > 0.5 then dry = false end
  end
  if NO_MANA or not c.on or not chan() or not (InCombatLockdown() or UnitAffectingCombat("player")) then dry = false; return end
  local ok, left, name = pcall(soonest)
  if not ok or not left or left < c.min then return end   -- Dec 19: a button coming back does NOT re-arm (only mana > 50% / combat end)
  if dry or not manaLow(c.pct) then return end
  dry = true
  if not safe(name) then name = nil end
  local okM, msg = pcall(function()  -- function replacements: no '%' surprises from item names / custom text
    return (c.oom:gsub("{time}", function() return fmtTime(left) end):gsub("{item}", function() return name or "?" end):gsub("{player}", function() return UnitName("player") or "I" end))
  end)
  if okM then shout(msg) end
end

local shF = CreateFrame("Frame")
shF:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
shF:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
shF:RegisterEvent("PLAYER_REGEN_ENABLED")
local innSelfAt = 0
shF:SetScript("OnEvent", function(_, e, unit, a2, a3, a4)
  if e == "PLAYER_REGEN_ENABLED" then dry = false; return end
  if e == "UNIT_SPELLCAST_SENT" then  -- unit, target name, castGUID, spellID
    local ok, isSelf = pcall(function()
      local name = spellName(a4)
      if name ~= "Innervate" then return false end
      return a2 == nil or a2 == "" or a2 == UnitName("player")
    end)
    if ok and isSelf then innSelfAt = GetTime() elseif not ok then innSelfAt = GetTime() end   -- target unreadable (combat): treat as self for the OOM hold
    return
  end
  -- UNIT_SPELLCAST_SUCCEEDED: unit, castGUID, spellID
  local ok, isInn = pcall(function() return spellName(a3) == "Innervate" end)
  if ok and isInn and GetTime() - innSelfAt < 3 and sh().on and chan() then shout(sh().innervate) end
  if ok and isInn and GetTime() - innSelfAt < 3 then oomHoldUntil = math.max(oomHoldUntil, GetTime() + 22); usedThisFight = true end
  local okN, nm = pcall(function() local n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(a3)); if issecretvalue and issecretvalue(n) then return nil end; return n end)
  if okN and type(nm) == "string" and (nm:find("Mana") or nm:find("Rune") or nm:find("Mindtap")) then oomHoldUntil = math.max(oomHoldUntil, GetTime() + 12); usedThisFight = true end
  C_Timer.After(0.4, oomCheck) -- after onCast/updateCooldowns started the button's timer
end)
C_Timer.NewTicker(2, function() if DB and (InCombatLockdown() or UnitAffectingCombat("player")) then oomCheck() end end)

function ManaDock_ShoutCmd(rest)
  if not DB then return end
  local c = sh()
  local k, v = (rest or ""):match("^(%S*)%s*(.-)$")
  k = (k or ""):lower()
  if k == "on" or k == "off" then c.on = (k == "on")
  elseif k == "min" and tonumber(v) then c.min = tonumber(v)
  elseif k == "pct" and tonumber(v) then c.pct = tonumber(v)
  elseif k == "innervate" and v ~= "" then c.innervate = v
  elseif k == "oom" and v ~= "" then c.oom = v
  elseif k == "test" then
    shout(c.innervate, true)
    local left, name = soonest(); if not safe(name) then name = nil end
    shout((c.oom:gsub("{time}", function() return fmtTime(math.max(left or 105, c.min)) end)
      :gsub("{item}", function() return name or "Major Mana Potion" end):gsub("{player}", function() return UnitName("player") or "I" end)), true)
    return
  end
  say(("shouts %s | OOM call when every mana button is %ds+ away and mana < %d%% | /md shout on|off|min N|pct N|innervate <text>|oom <text>|test")
    :format(c.on and "|cff00ff00ON|r" or "|cffff5555OFF|r", c.min, c.pct))
  say("Innervate: " .. c.innervate); say("OOM: " .. c.oom)
end
