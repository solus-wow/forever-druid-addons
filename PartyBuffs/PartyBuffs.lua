-- PartyBuffs: display-only buff reminders for assigned party members.
-- One click on an icon = one cast of that buff on that person (secure button).
local ADDON, ns = ...
local DB
local MAXB = 10
local ALIAS = { ["mark of the wild"] = { "Gift of the Wild" } }   -- also counts as having the buff
local buttons, warn = {}, {}
local pendingLayout = false
local testUntil = 0

local function safe(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local function say(m) print("|cff66ccffPartyBuffs|r: " .. m) end
local function short(n) return n and n:match("^[^-]+") or n end

local function spellTex(name)
  if C_Spell and C_Spell.GetSpellTexture then local t = C_Spell.GetSpellTexture(name); if t then return t end end
  return (GetSpellTexture and GetSpellTexture(name)) or 134400
end
local function knownSpell(name)
  if type(name) ~= "string" then return false end
  if C_Spell and C_Spell.GetSpellInfo then return C_Spell.GetSpellInfo(name) ~= nil end
  return GetSpellInfo and GetSpellInfo(name) ~= nil or false
end

-- group units by short name
local function roster()
  local out = {}
  local function add(u) local n = UnitName(u); if safe(n) and n then out[n] = u end end
  add("player")
  if IsInRaid() then for i = 1, 40 do if UnitExists("raid" .. i) then add("raid" .. i) end end
  elseif IsInGroup() then for i = 1, 4 do if UnitExists("party" .. i) then add("party" .. i) end end end
  return out
end

-- returns secondsLeft (math.huge if no expiry), false if missing, nil if unreadable
local function buffLeft(unit, buff)
  local want = { buff:lower() }
  for _, a in ipairs(ALIAS[buff:lower()] or {}) do want[#want + 1] = a:lower() end
  for i = 1, 40 do
    local name, exp
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
      if not ok then return nil end
      if not a then break end
      name, exp = a.name, a.expirationTime
    elseif UnitBuff then
      local n, _, _, _, _, x = UnitBuff(unit, i)
      if not n then break end
      name, exp = n, x
    else return nil end
    if not safe(name) then return nil end
    local ln = name:lower()
    for _, w in ipairs(want) do
      if ln == w then
        if not safe(exp) then return math.huge end
        if not exp or exp == 0 then return math.huge end
        return exp - GetTime()
      end
    end
  end
  return false
end

-------------------------------------------------------------------- frames
local anchor = CreateFrame("Frame", "PartyBuffsAnchor", UIParent)
anchor:SetSize(40, 40); anchor:SetMovable(true); anchor:SetClampedToScreen(true)
local handle = anchor:CreateTexture(nil, "OVERLAY"); handle:SetAllPoints(); handle:SetColorTexture(0.4, 0.8, 1, 0.5); handle:Hide()
anchor:EnableMouse(false)
anchor:RegisterForDrag("LeftButton")
-- the secure icons are anchored here, so it can't move in combat
anchor:SetScript("OnDragStart", function(s) if not InCombatLockdown() then s:StartMoving() end end)
anchor:SetScript("OnDragStop", function(s) s:StopMovingOrSizing()
  local p, _, rp, x, y = s:GetPoint(); if DB and p then DB.pos = { p, rp, x, y } end end)

-- non-secure text line for buffs that drop during combat (secure icons can't appear in combat)
local combatText = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
combatText:SetPoint("TOP", anchor, "BOTTOM", 0, -34); combatText:SetTextColor(1, 0.5, 0.2)

for i = 1, MAXB do
  local b = CreateFrame("Button", "PartyBuffsButton" .. i, UIParent, "SecureActionButtonTemplate")
  b:SetSize(44, 44); b:SetFrameStrata("HIGH")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type1", "spell")
  b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
  b.border = b:CreateTexture(nil, "BACKGROUND")
  b.border:SetPoint("TOPLEFT", -3, 3); b.border:SetPoint("BOTTOMRIGHT", 3, -3)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
  b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); b.time:SetPoint("CENTER")
  b:SetScript("OnEnter", function(s) if s.who then GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText("Cast " .. s.buff .. " on " .. s.who); GameTooltip:Show() end end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Hide()
  buttons[i] = b
end

local pendingPlace = false
local function place()
  if InCombatLockdown() then pendingPlace = true; return end
  pendingPlace = false
  anchor:ClearAllPoints()
  local p = DB.pos
  if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
    and pcall(anchor.SetPoint, anchor, p[1], UIParent, p[2], tonumber(p[3]) or 0, tonumber(p[4]) or 0) then return end
  anchor:ClearAllPoints(); anchor:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
end

-- the list of (name, unit, buff) that currently need a reminder
local function needs()
  local out, units = {}, roster()
  local test = GetTime() < testUntil
  if not (IsInGroup() or test) then return out end
  for who, list in pairs(DB.assign) do
    local unit = units[who]
    if test and not unit then unit = "player" end
    if type(list) == "table" and unit and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit) then
      for _, buff in ipairs(list) do
        -- buffs you can't cast (other class, not learned yet) never get an icon
        if type(buff) == "string" and knownSpell(buff) then
          local left = buffLeft(unit, buff)
          if test then left = false end
          if left ~= nil and (left == false or left <= DB.warn) then
            out[#out + 1] = { who = who, unit = unit, buff = buff, left = left }
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.who .. a.buff < b.who .. b.buff end)
  return out
end

-- out of combat (or at combat start): rebuild the secure icons. Mana icons (Mana.lua) go first in the same row.
local manaKey
local function layout()
  if InCombatLockdown() then pendingLayout = true; return end
  pendingLayout = false
  local list = needs()
  local extras = {}
  if ns.mana then ns.mana.hideAll(); extras = ns.mana.list(); manaKey = ns.mana.key() end
  local nb = math.min(#list, MAXB)
  local n = nb + #extras
  for i, x in ipairs(extras) do
    x:ClearAllPoints(); x:SetPoint("TOP", anchor, "BOTTOM", (i - (n + 1) / 2) * 52, -4); x:Show()
  end
  for i, b in ipairs(buttons) do
    local d = list[i]
    if d and i <= nb then
      b:SetAttribute("spell1", d.buff); b:SetAttribute("unit1", d.unit)
      b.who, b.buff, b.unit = d.who, d.buff, d.unit
      b.tex:SetTexture(spellTex(d.buff))
      b.label:SetText(short(d.who))
      b:ClearAllPoints()
      b:SetPoint("TOP", anchor, "BOTTOM", (i + #extras - (n + 1) / 2) * 52, -4)
      b:Show()
    else
      b.who = nil; b:Hide()
    end
  end
end

-- any time (also in combat): colours, timers, the combat text line
local function refresh()
  local list = needs()
  local key = {}
  for _, d in ipairs(list) do key[d.who .. "|" .. d.buff] = d end
  local shownKeys = {}
  for _, b in ipairs(buttons) do
    if b:IsShown() and b.who then
      local d = key[b.who .. "|" .. b.buff]
      shownKeys[b.who .. "|" .. b.buff] = true
      if d then
        b:SetAlpha(1)
        if d.left == false then b.border:SetColorTexture(1, 0.2, 0.2, 0.8); b.time:SetText("")
        else b.border:SetColorTexture(1, 0.8, 0.1, 0.8); b.time:SetText(math.floor(d.left) .. "s") end
        local inRange = UnitInRange and select(1, UnitInRange(b.unit))
        if b.unit ~= "player" and safe(inRange) and inRange == false then b.tex:SetVertexColor(0.5, 0.5, 0.5) else b.tex:SetVertexColor(1, 1, 1) end
      else
        b:SetAlpha(0.25); b.border:SetColorTexture(0.3, 1, 0.3, 0.6); b.time:SetText("")   -- fixed; hides after combat
      end
    end
  end
  local missingNew = {}
  for k, d in pairs(key) do if not shownKeys[k] then missingNew[#missingNew + 1] = d.buff .. " -> " .. short(d.who) end end
  if InCombatLockdown() then
    if ns.mana then ns.mana.tick() end
    combatText:SetText(#missingNew > 0 and ("Missing: " .. table.concat(missingNew, ", ")) or "")
  else
    combatText:SetText("")
    -- out of combat: re-layout when the set changed
    local want = #list
    local have = 0; for _, b in ipairs(buttons) do if b:IsShown() then have = have + 1 end end
    if #missingNew > 0 or have ~= want or pendingLayout or (ns.mana and ns.mana.key() ~= manaKey) then layout() end
  end
end

-- shared with Config.lua
ns.getDB, ns.roster, ns.layout, ns.knownSpell, ns.spellTex, ns.short, ns.say = function() return DB end, roster, layout, knownSpell, spellTex, short, say
ns.properBuff = function(b) return (b:gsub("(%a)([%w']*)", function(a, c) return a:upper() .. c:lower() end):gsub(" Of ", " of "):gsub(" The ", " the ")) end

-------------------------------------------------------------------- slash
local function targetName()
  local n = UnitName("target"); if safe(n) and n and UnitIsPlayer("target") then return n end
end
local function addAssign(buff, who)
  DB.assign[who] = DB.assign[who] or {}
  for _, b in ipairs(DB.assign[who]) do if b:lower() == buff:lower() then return say(buff .. " already assigned to " .. who) end end
  table.insert(DB.assign[who], buff)
  say("assigned " .. buff .. " -> " .. who .. (knownSpell(buff) and "" or " |cffff8800(you don't know a spell by that name - check spelling)|r"))
  layout()
end
local function delAssign(buff, who)
  local l = DB.assign[who]; if not l then return say(who .. " has no assignments") end
  for i = #l, 1, -1 do if not buff or l[i]:lower() == buff:lower() then table.remove(l, i) end end
  if #l == 0 then DB.assign[who] = nil end
  say("removed " .. (buff or "all buffs") .. " from " .. who); layout()
end

-- "/pb add Thorns" (target) or "/pb add Thorns Bob" ; multi-word buffs: "/pb add Mark of the Wild Bob"
local function splitBuffWho(rest)
  local words = {}; for w in rest:gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then return end
  -- last word is a name if it's a current group member's name or the spell without it is known
  if #words > 1 then
    local last = words[#words]
    local buff = table.concat(words, " ", 1, #words - 1)
    local cap = last:sub(1, 1):upper() .. last:sub(2):lower()
    if roster()[cap] or DB.assign[cap] or knownSpell(buff) then return buff, cap end
  end
  return rest, nil
end
local function properBuff(buff)   -- capitalise like the spell name
  return (buff:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b:lower() end):gsub(" Of ", " of "):gsub(" The ", " the "))
end

SLASH_PARTYBUFFS1 = "/pb"; SLASH_PARTYBUFFS2 = "/partybuffs"
SlashCmdList.PARTYBUFFS = function(msg)
  if not DB then return say("still loading - try again in a moment") end
  msg = msg or ""
  local cmd, rest = msg:match("^(%S*)%s*(.-)$"); cmd = (cmd or ""):lower(); rest = rest or ""
  if cmd == "add" or cmd == "remove" or cmd == "del" then
    local buff, who = splitBuffWho(rest)
    if cmd ~= "add" and (not buff or buff == "") then who = targetName(); buff = nil
    elseif not buff then return say("usage: /pb add <buff> [name]  (no name = your target)") end
    who = who or targetName()
    if not who then return say("target the player or add their name at the end") end
    if buff then buff = properBuff(buff) end
    if cmd == "add" then addAssign(buff, who) else delAssign(buff, who) end
  elseif cmd == "" or cmd == "ui" then if ns.toggleUI then ns.toggleUI() end
  elseif cmd == "list" then
    local any
    for who, l in pairs(DB.assign) do any = true; say(who .. ": " .. table.concat(l, ", ")) end
    if not any then say("no assignments. /pb add Thorns (with the tank targeted)") end
    say("warn at " .. DB.warn .. "s left | /pb = show/hide sidebar, /pb col <buff> = add/remove a column, /pb raid = raid view on/off, /pb add|remove <buff> [name], /pb clear, /pb warn N, /pb move, /pb test")
  elseif cmd == "clear" then wipe(DB.assign); say("all assignments cleared"); layout()
  elseif cmd == "warn" then local n = tonumber(rest); if n then DB.warn = n; say("warn at " .. n .. "s left") end
  elseif cmd == "move" then
    local on = not anchor:IsMouseEnabled(); anchor:EnableMouse(on); handle:SetShown(on)
    say(on and "drag the blue square, /pb move again to lock" or "locked")
  elseif cmd == "test" then testUntil = GetTime() + 10; say("test for 10s (shows every assignment on you)"); layout()
  elseif cmd == "col" and rest ~= "" then if ns.toggleColumn then ns.toggleColumn(rest) end
  elseif cmd == "raid" then if ns.toggleRaid then ns.toggleRaid() end
  elseif cmd == "reset" then DB.pos = nil; DB.sidePos = nil; place(); if ns.uiRefresh then ns.uiRefresh() end
  else say("unknown command; /pb for help") end
end

-------------------------------------------------------------------- events
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("GROUP_ROSTER_UPDATE"); ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD"); ev:RegisterEvent("UNIT_AURA"); ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:SetScript("OnEvent", function(_, e, arg)
  if e == "ADDON_LOADED" and arg == ADDON then
    if type(PartyBuffsDB) ~= "table" then PartyBuffsDB = {} end
    DB = PartyBuffsDB
    if type(DB.assign) ~= "table" then DB.assign = {} end
    if type(DB.warn) ~= "number" then DB.warn = 60 end
    for who, l in pairs(DB.assign) do  -- drop broken entries from old/edited saves
      if type(who) ~= "string" or type(l) ~= "table" then DB.assign[who] = nil
      else for i = #l, 1, -1 do if type(l[i]) ~= "string" then table.remove(l, i) end end end
    end
    place()
  elseif not DB then return
  elseif e == "PLAYER_REGEN_DISABLED" then
    -- last moment before combat lockdown: give the Ley Line button its in-combat slot
    if ns.mana then ns.mana.combat = true; layout() end
  elseif e == "GROUP_ROSTER_UPDATE" or e == "PLAYER_REGEN_ENABLED" or e == "PLAYER_ENTERING_WORLD" then
    if ns.mana then ns.mana.combat = false end
    if pendingPlace then place() end
    layout(); refresh()
    if e == "GROUP_ROSTER_UPDATE" and ns.uiRefresh then ns.uiRefresh() end
  end
end)
local acc = 0
ev:SetScript("OnUpdate", function(_, dt)
  acc = acc + dt; if acc < 0.5 or not DB then return end
  acc = 0; refresh()
end)

-- addon compartment (addons button by the minimap): click = show / hide the sidebar, same as /pb
function PartyBuffs_Compartment() SlashCmdList.PARTYBUFFS("") end


-- entry in the addons list by the minimap (registered at load: works after a /reload, no toc caching)
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function()
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
      pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
        text = "PartyBuffs", icon = "Interface\\Icons\\Spell_Nature_Thorns", notCheckable = true,
        func = function() if PartyBuffs_Compartment then PartyBuffs_Compartment() end end,
        funcOnEnter = function(btn) GameTooltip:SetOwner(btn, "ANCHOR_LEFT"); GameTooltip:AddLine("PartyBuffs"); GameTooltip:AddLine("Click: open", 1, 1, 1); GameTooltip:Show() end,
        funcOnLeave = function() GameTooltip:Hide() end,
      })
    end
  end)
end
