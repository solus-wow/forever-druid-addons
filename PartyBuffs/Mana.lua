-- PartyBuffs mana icons (was the LeylinePop addon): share the buff-reminder row so everything lines up.
--   Ley Line : mana < ley% (default 80) and Read Ley Line ready. In AND out of combat.
--   Drink    : mana < drink% (default 40), OUT OF COMBAT ONLY -> your 'ManaPot' macro (ManaDock) or EnhanceQoL's drink macro.
-- Secure buttons can't move/show in combat: at combat start the Ley Line button gets a slot in the row and is
-- only faded (alpha 0 = invisible but still clickable). Secret mana/CD reads keep the last state.
-- /llp = status | ley N | drink N | test | on | off.  Position = the PartyBuffs row (/pb move).
local ADDON, ns = ...
local NAMES = { "Read Leyline", "Read Ley Line" }
local DRINK_MACROS = { "ManaPot", "EnhanceQoLDrinkMacro" }  -- first one that exists
local DRINK_MACRO = DRINK_MACROS[1]
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local function safe(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local spellID, spellName
local testUntil = 0
local hasDrink = false   -- true once one of DRINK_MACROS exists (no macro = no Drink icon)
local last = { ley = false, drink = false, ready = false }
local M = { combat = false }
ns.mana = M

local function cfg()
  local DB = ns.getDB and ns.getDB()
  if not DB then return nil end
  if type(DB.mana) ~= "table" then DB.mana = {} end
  local c = DB.mana
  if type(c.on) ~= "boolean" then c.on = true end
  if type(c.ley) ~= "number" then c.ley = 80 end
  if type(c.drink) ~= "number" then c.drink = 40 end
  return c
end

local function mk(name, label, r, g, b)
  local f = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  f:SetSize(44, 44); f:SetFrameStrata("HIGH")
  f:RegisterForClicks("AnyUp", "AnyDown")
  f.tex = f:CreateTexture(nil, "ARTWORK"); f.tex:SetAllPoints()
  f.border = f:CreateTexture(nil, "BACKGROUND")
  f.border:SetPoint("TOPLEFT", -3, 3); f.border:SetPoint("BOTTOMRIGHT", 3, -3); f.border:SetColorTexture(r, g, b, 0.8)
  f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.label:SetPoint("TOP", f, "BOTTOM", 0, -2)
  f.label:SetText(label)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f:Hide()
  return f
end

local ley = mk("PartyBuffsLeyLine", "Ley Line", 0.2, 0.6, 1)
ley:SetAttribute("type1", "spell")
ley:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP")
  GameTooltip:SetText("Cast " .. (spellName or "Read Ley Line")); GameTooltip:Show() end)
local drink = mk("PartyBuffsDrink", "Drink", 0.3, 0.9, 0.4)
drink:SetAttribute("type1", "macro"); drink:SetAttribute("macro1", DRINK_MACRO)
drink:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP")
  GameTooltip:SetText("Drink"); GameTooltip:Show() end)

local function spellInfo(n)   -- name, spellID, icon (C_Spell or the old GetSpellInfo)
  if C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(n)
    if info then return info.name, info.spellID, info.iconID end
  elseif GetSpellInfo then
    local name, _, icon, _, _, _, id = GetSpellInfo(n)
    return name, id, icon
  end
end
local function resolve()   -- only the race with the Ley Line racial finds it; everyone else: no icon
  for _, n in ipairs(NAMES) do
    local name, id, icon = spellInfo(n)
    if name and id then
      spellID, spellName = id, name
      ley.tex:SetTexture(icon or 134400)
      if not InCombatLockdown() then ley:SetAttribute("spell1", name) end
      return true
    end
  end
end
local function drinkIcon()
  for _, n in ipairs(DRINK_MACROS) do
    local i = GetMacroIndexByName and GetMacroIndexByName(n)
    if i and i > 0 then
      if n ~= DRINK_MACRO and not InCombatLockdown() then DRINK_MACRO = n; drink:SetAttribute("macro1", n) end
      break
    end
  end
  local idx = GetMacroIndexByName and GetMacroIndexByName(DRINK_MACRO)
  hasDrink = (idx and idx > 0) or false
  if hasDrink then local _, icon = GetMacroInfo(idx); if icon then drink.tex:SetTexture(icon); return end end
  drink.tex:SetTexture(134712)
end

local function leyReady()   -- true/false, nil = unreadable
  if not spellID then resolve() end
  if not spellID then return false end
  if IsPlayerSpell and not IsPlayerSpell(spellID) then return false end
  local dur
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, cd = pcall(C_Spell.GetSpellCooldown, spellID)
    if not ok then return nil end
    if not cd then return true end
    dur = cd.duration
  elseif GetSpellCooldown then
    local ok, _, d = pcall(GetSpellCooldown, spellID)
    if not ok then return nil end
    dur = d
  end
  if dur == nil then return true end
  if not safe(dur) then return nil end
  return dur <= 1.5
end
local function manaPct()
  local cur, max = UnitPower("player", MANA), UnitPowerMax("player", MANA)
  if not safe(cur) or not safe(max) then return nil end
  if max == 0 then return 1 end
  return cur / max
end

local function wants()
  local c = cfg(); if not c then return false, false end
  if GetTime() < testUntil then return true, true end
  if not c.on or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return false, false end
  local m = manaPct()
  if m == nil then return last.ley, last.drink end
  local r = leyReady(); if r == nil then r = last.ready end
  last.ready = r
  return (m < c.ley / 100 and r), (hasDrink and m < c.drink / 100)
end

-- buttons PartyBuffs should put in the row (first), in order
function M.list()
  local wl, wd = wants(); last.ley, last.drink = wl, wd
  if M.combat then
    local c = cfg()
    drink:Hide()
    if c and c.on then ley:SetAlpha(wl and 1 or 0); return { ley } end
    return {}
  end
  local out = {}
  -- spell found while in combat: give the button its spell now
  if spellName and not InCombatLockdown() and ley:GetAttribute("spell1") ~= spellName then ley:SetAttribute("spell1", spellName) end
  if wl then out[#out + 1] = ley end
  if wd then out[#out + 1] = drink end
  for _, b in ipairs({ ley, drink }) do b:SetAlpha(1) end
  return out
end
function M.hideAll() ley:Hide(); drink:Hide() end
function M.key() local wl, wd = wants(); return (wl and "L" or "") .. (wd and "D" or "") end
function M.tick()   -- in combat: fade the Ley Line button by need
  local wl = wants(); last.ley = wl
  if ley:IsShown() then ley:SetAlpha(wl and 1 or 0) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("SPELLS_CHANGED"); ev:RegisterEvent("UPDATE_MACROS")
ev:SetScript("OnEvent", function(_, e)
  if e == "UPDATE_MACROS" then drinkIcon()
  elseif not InCombatLockdown() then resolve(); drinkIcon() end
end)

SLASH_PBMANA1 = "/llp"
SlashCmdList.PBMANA = function(msg)
  local c = cfg(); if not c then return end
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  local say = ns.say or print
  if cmd == "ley" and tonumber(arg) then c.ley = tonumber(arg); say("Ley Line below " .. c.ley .. "% mana")
  elseif cmd == "drink" and tonumber(arg) then c.drink = tonumber(arg); say("Drink below " .. c.drink .. "% mana")
  elseif cmd == "test" then testUntil = GetTime() + 8; say("mana icons for 8s")
  elseif cmd == "on" then c.on = true; say("mana icons on")
  elseif cmd == "off" then c.on = false; say("mana icons off")
  else
    local m = manaPct()
    say(("mana icons %s | spell %s (%s) | ready %s | mana %s | Ley Line < %d%%, Drink < %d%% (out of combat) | position: /pb move"):format(
      c.on and "on" or "off", tostring(spellName), tostring(spellID), tostring(leyReady()),
      m and (math.floor(m * 100) .. "%") or "SECRET", c.ley, c.drink))
  end
end
