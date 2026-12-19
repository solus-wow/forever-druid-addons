-- MouseoverSpec: Blizzard's Mouseover Cast (CVar enableMouseoverCast) follows your Druid spec and form:
--   Resto (out of cat form) = ON, Bear form = ON, Cat form = OFF, Feral caster form = OFF, unknown spec = OFF.
-- Spec is read from your learned talents. Re-applies on every shapeshift, after combat, and every 2s out of combat.
-- /mos = status | /mos resto|feral|bear on|off | /mos debug
local _, CLASS = UnitClass("player")
if CLASS and CLASS ~= "DRUID" then return end
local function say(m) print("|cff66ccffMouseoverSpec:|r " .. m) end
local CVAR = "enableMouseoverCast"

-- signature talents per spec
local FERAL_TALENTS = { "Rend and Tear", "Predatory Strikes", "Leader of the Pack", "Heart of the Wild",
  "Feral Instinct", "Sharpened Claws", "Savage Fury", "Blood Frenzy", "Feral Charge", "Primal Fury" }
local RESTO_TALENTS = { "Swiftmend", "Tree of Life", "Nature's Swiftness", "Improved Rejuvenation",
  "Gift of Nature", "Tranquil Spirit", "Empowered Rejuvenation", "Living Spirit", "Improved Regrowth", "Nature's Grace" }

local function learnedNames()
  local names = {}
  if not (C_ClassTalents and C_Traits and C_ClassTalents.GetActiveConfigID) then return names end
  local configID = C_ClassTalents.GetActiveConfigID()
  if not configID then return names end
  local info = C_Traits.GetConfigInfo(configID)
  for _, treeID in ipairs((info and info.treeIDs) or {}) do
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
      local node = C_Traits.GetNodeInfo(configID, nodeID)
      if node and (node.activeRank or node.currentRank or 0) > 0 then
        local entryID = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
        local e = entryID and C_Traits.GetEntryInfo(configID, entryID)
        local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
        local sid = def and (def.spellID or def.overriddenSpellID)
        local n = def and def.overrideName
        if (not n or n == "") and sid then n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid)) or (GetSpellInfo and GetSpellInfo(sid)) end
        if n then names[n] = true end
      end
    end
  end
  return names
end

local function specRead()
  local ok, names = pcall(learnedNames)
  if not ok or not names then return nil, "talents unreadable" end
  local f, r = 0, 0
  for _, n in ipairs(FERAL_TALENTS) do if names[n] then f = f + 1 end end
  for _, n in ipairs(RESTO_TALENTS) do if names[n] then r = r + 1 end end
  if r >= f + 2 then return "resto", ("talents %d resto/%d feral"):format(r, f) end
  if f >= r + 2 then return "feral", ("talents %d feral/%d resto"):format(f, r) end
  return nil, ("talents unclear %d/%d"):format(f, r)
end
-- other addons can ask: MouseoverSpec_CurrentSpec() -> 'resto' | 'feral' | nil
function MouseoverSpec_CurrentSpec() local s = specRead(); return s end

local function inCatOrBear()
  local id = GetShapeshiftFormID and GetShapeshiftFormID()
  return id == 1 or id == 5 or id == 8, id   -- 1 cat, 5 bear, 8 dire bear
end

local function initDB()
  if type(MouseoverSpecDB) ~= "table" then MouseoverSpecDB = {} end
  local db = MouseoverSpecDB
  if db.feral == nil then db.feral = false end
  if db.resto == nil then db.resto = true end
  return db
end
-- nil = this client has no Mouseover Cast setting -> the addon does nothing
local function supported() local ok, v = pcall(GetCVar, CVAR); return ok and v ~= nil end

local function wanted()
  local db = initDB()
  local catbear, id = inCatOrBear()
  -- bear: mouseover Growl / Feral Charge / Faerie Fire on hovered targets; cat stays OFF
  if id == 5 or id == 8 then return db.bear ~= false, "bear form" end
  if catbear then return false, "cat form" end
  local sp, how = specRead()
  if sp == "resto" then return db.resto, "Resto (" .. how .. ")" end
  if sp == "feral" then return db.feral, "Feral (" .. how .. ")" end
  return false, "spec unknown -> safe OFF"   -- unknown = OFF (a wrong mouseover cast is the bad case)
end

local pending, lastSet = false, 0
local function apply(quiet)
  initDB()
  if not supported() then pending = false; return end
  local want, why = wanted()
  local val = want and "1" or "0"
  if GetCVar(CVAR) == val then pending = false; return end
  local ok = pcall(SetCVar, CVAR, val)          -- try even in combat; if blocked, retry after combat
  if not ok or GetCVar(CVAR) ~= val then pending = true; return end
  pending = false; lastSet = GetTime()
  if not quiet then say(("Mouseover Cast %s (%s)"):format(want and "|cff00ff00ON|r" or "|cffff5555OFF|r", why)) end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
                     "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS",
                     "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "CVAR_UPDATE" }) do
  pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, e, name)
  if e == "CVAR_UPDATE" then
    if issecretvalue and issecretvalue(name) then return end
    if type(name) == "string" and name:lower() == CVAR:lower() and GetTime() - lastSet > 1 then
      if type(MouseoverSpecDB) == "table" and MouseoverSpecDB.debug then say("something else changed Mouseover Cast -> " .. tostring(GetCVar(CVAR))) end
      C_Timer.After(0.2, function() apply(false) end)
    end
    return
  end
  if e == "UPDATE_SHAPESHIFT_FORM" or e == "PLAYER_REGEN_DISABLED" then apply(true); return end  -- instant on shift / pull
  C_Timer.After(0.3, function() apply(e == "PLAYER_LOGIN" or e == "PLAYER_ENTERING_WORLD") end)
end)
C_Timer.NewTicker(2, function() if type(MouseoverSpecDB) == "table" then apply(true) end end)

SLASH_MOUSEOVERSPEC1 = "/mos"
SlashCmdList.MOUSEOVERSPEC = function(msg)
  initDB()
  if not supported() then say("this game client has no Mouseover Cast setting - nothing to do"); return end
  local which, onoff = (msg or ""):lower():match("^(%a+)%s+(%a+)")
  if (which == "feral" or which == "resto" or which == "bear") and (onoff == "on" or onoff == "off") then
    MouseoverSpecDB[which] = (onoff == "on"); apply()
  elseif (msg or ""):lower() == "debug" then
    MouseoverSpecDB.debug = not MouseoverSpecDB.debug; say("debug " .. tostring(MouseoverSpecDB.debug))
  end
  apply(true)
  local sp, how = specRead()
  local catbear, id = inCatOrBear()
  local want, why = wanted()
  say(("Mouseover Cast now %s | should be %s (%s) | form id %s | spec %s (%s)%s"):format(
    GetCVar(CVAR) == "1" and "|cff00ff00ON|r" or "|cffff5555OFF|r", want and "ON" or "OFF", why,
    tostring(id), tostring(sp), how, pending and " | |cffffd040change blocked in combat, retrying|r" or ""))
end
