-- Hurricane Staff: one macro puts your Hurricane staff (high spell damage) in your hands, casts Hurricane, and
-- puts your normal weapons back the moment the channel ends (finished, moved, interrupted or failed).
-- Weapon swaps are allowed in combat. No aura reads, no clicks done for you: the swap runs from your own macro press.
--
-- Macro:
--   #showtooltip Hurricane
--   /run HurricaneStaff_Swap()
--   /cast Hurricane
--
-- /hstaff set        - wield the staff, then type this to remember it
-- /hstaff set <item> - or give its name / shift-click its link
-- /hstaff            - status | /hstaff spell <name> - other channel spell (default Hurricane)
-- druids only: other classes get a do-nothing stub so a shared macro can't error
local _, CLASS = UnitClass("player")
if CLASS and CLASS ~= "DRUID" then function HurricaneStaff_Swap() end return end

local DB
local saved -- { [16] = id, [17] = id } weapons to put back
local active = false

local function say(m) print("|cff66ccffHurricane Staff|r " .. m) end
local function equip(id, slot)
  local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
  if f and id then pcall(f, id, slot) end
end
local function itemName(id)
  if not id then return "?" end
  local n = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
  return n or ("item " .. id) -- not cached yet
end
local function initDB()
  if type(HurricaneStaffDB) ~= "table" then HurricaneStaffDB = {} end
  DB = HurricaneStaffDB
  if type(DB.spell) ~= "string" or DB.spell == "" then DB.spell = "Hurricane" end
  if type(DB.staff) ~= "number" then DB.staff = tonumber(DB.staff) end
end
local function spellKnown(name)
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, name); return not ok or info ~= nil -- unsure = assume known
  elseif GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, name); return not ok or n ~= nil
  end
  return true
end
local function count(id)
  return id and ((C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0) or 0
end
local function locked()
  for _, s in ipairs({ 16, 17 }) do if IsInventoryItemLocked(s) then return true end end
  return CursorHasItem and CursorHasItem()
end

local function putBack(try)
  try = try or 1
  if not saved then return end
  if locked() and try < 8 then C_Timer.After(0.3, function() putBack(try + 1) end) return end
  local mh, oh = saved[16], saved[17]
  saved = nil
  if mh and GetInventoryItemID("player", 16) ~= mh then equip(mh, 16) end
  if oh then C_Timer.After(0.35, function() if GetInventoryItemID("player", 17) ~= oh then equip(oh, 17) end end) end
end

-- safety net: cancelling the ground-target cursor (or a cast that never starts) fires no stop event -> put the
-- weapons back once we're neither targeting, casting nor channeling
local function watch(t0)
  if not active then return end
  local ok, busy = pcall(function()
    return (SpellIsTargeting and SpellIsTargeting()) or (UnitChannelInfo and UnitChannelInfo("player"))
      or (UnitCastingInfo and UnitCastingInfo("player")) or false
  end)
  if not ok then busy = true end -- unreadable: leave it to the stop events
  if GetTime() - t0 > 1 and (not busy or GetTime() - t0 > 60) then active = false; putBack(); return end
  C_Timer.After(0.5, function() watch(t0) end)
end

function HurricaneStaff_Swap()
  if not DB then initDB() end
  local staff = DB.staff
  if not staff then say("no staff set - wield it and type /hstaff set") return end
  if not spellKnown(DB.spell) then say("you don't know " .. DB.spell .. " yet") return end
  if count(staff) == 0 then say(itemName(staff) .. " isn't in your bags") return end
  if GetInventoryItemID("player", 16) == staff then active = true return end
  if not saved then saved = { [16] = GetInventoryItemID("player", 16), [17] = GetInventoryItemID("player", 17) } end
  active = true
  equip(staff, 16)
  local t0 = GetTime(); C_Timer.After(0.5, function() watch(t0) end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
f:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
f:SetScript("OnEvent", function(_, ev, _, _, spellID)
  if ev == "PLAYER_LOGIN" then initDB() return end
  if not active or not DB then return end
  local ok, name = pcall(function()
    if issecretvalue and issecretvalue(spellID) then return nil end
    local n = spellID and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)) or (GetSpellInfo and GetSpellInfo(spellID)))
    if issecretvalue and issecretvalue(n) then return nil end
    return n
  end)
  if ok and name and name ~= DB.spell then return end -- some other spell
  active = false
  C_Timer.After(0.1, putBack)
end)

SLASH_HURRICANESTAFF1 = "/hstaff"
SlashCmdList.HURRICANESTAFF = function(msg)
  if not DB then initDB() end
  msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "set" then
    local id
    if rest ~= "" then
      local gii = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
      id = tonumber(rest:match("item:(%d+)") or "") or (gii and gii(rest))
    else
      id = GetInventoryItemID("player", 16)
    end
    if not id then say("couldn't find that item - wield it and type /hstaff set") return end
    DB.staff = id; say("Hurricane staff = " .. itemName(id))
  elseif cmd == "spell" and rest ~= "" then
    DB.spell = rest; say("swaps for: " .. rest)
  else
    say("staff: " .. (DB.staff and itemName(DB.staff) or "not set") .. " | spell: " .. DB.spell)
    say("macro: /run HurricaneStaff_Swap()  then  /cast " .. DB.spell)
  end
end
