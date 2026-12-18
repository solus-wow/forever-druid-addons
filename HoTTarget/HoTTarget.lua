-- HoTTarget: keep one NPC (e.g. Ala'ro) HoTed - big Rejuv/Regrowth countdowns + a BLOOM flash when a HoT runs out.
-- The macros call HoTTarget_Mark("<spell>") before casting; when that spell's cast SUCCEEDS within 2s we start our own
-- timer (no aura reads -> nothing secret in combat). Durations = HoTWatch's learned ones (Rejuv 15 / Regrowth 27) or defaults.
-- When a HoT runs out (= Bloom fires) the icon flashes 'BLOOM - recast' + a soft sound. Shift-drag to move.
-- /hott test | move | reset | sound | name <npc>
HoTTargetDB = HoTTargetDB or {}
local DB
local SPELLS = { "Rejuvenation", "Regrowth" }
local DEF = { Rejuvenation = 15, Regrowth = 27 }
-- fixed icon files (spell info isn't loaded yet when the addon loads -> '?' icons)
local ICON = { Rejuvenation = "Interface\\Icons\\Spell_Nature_Rejuvenation", Regrowth = "Interface\\Icons\\Spell_Nature_ResistNature" }
local function dur(sp) return (HoTWatchDB and HoTWatchDB.dur and HoTWatchDB.dur[sp]) or DEF[sp] end
local function say(m) print("|cff33ff99HoTTarget|r " .. m) end

local F = CreateFrame("Frame", "HoTTargetFrame", UIParent)
F:SetSize(150, 90); F:SetMovable(true); F:EnableMouse(false); F:SetClampedToScreen(true); F:Hide()
F:RegisterForDrag("LeftButton")
F:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
F:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, rp, x, y = s:GetPoint(); DB.pos = { p, rp, x, y } end)
local title = F:CreateFontString(nil, "OVERLAY", "GameFontNormal"); title:SetPoint("BOTTOM", F, "TOP", 0, 2)

local icons = {}
for i, sp in ipairs(SPELLS) do
  local b = CreateFrame("Frame", nil, F); b:SetSize(64, 64); b:SetPoint("LEFT", (i - 1) * 76, 0)
  b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
  b.tex:SetTexture(ICON[sp]); b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.num = b:CreateFontString(nil, "OVERLAY"); b.num:SetFont(STANDARD_TEXT_FONT, 30, "THICKOUTLINE"); b.num:SetPoint("CENTER")
  b.lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.lbl:SetPoint("TOP", b, "BOTTOM", 0, -2)
  b.glow = b:CreateTexture(nil, "OVERLAY"); b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); b.glow:SetBlendMode("ADD")
  b.glow:SetSize(118, 118); b.glow:SetPoint("CENTER"); b.glow:SetVertexColor(0.3, 1, 0.3); b.glow:Hide()
  b.sp = sp; icons[sp] = b
end

local expires, mark, bloomAt = {}, nil, {}
function HoTTarget_Mark(sp) mark = { sp = sp, t = GetTime() } end   -- called by the macros

local function show() F:Show() end
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:RegisterEvent("PLAYER_REGEN_ENABLED"); ev:RegisterEvent("PLAYER_DEAD")
ev:SetScript("OnEvent", function(_, e, a1, _, spellID)
  if e == "ADDON_LOADED" and a1 == "HoTTarget" then
    DB = HoTTargetDB; DB.name = DB.name or "Ala'ro"
    local p = DB.pos or { "CENTER", "CENTER", 0, -170 }
    F:SetPoint(p[1], UIParent, p[2], p[3], p[4]); title:SetText(DB.name)
    C_Timer.After(3, function()
      for sp, b in pairs(icons) do
        local ok, info = pcall(C_Spell.GetSpellInfo, sp)
        if ok and info and info.iconID then b.tex:SetTexture(info.iconID) end
      end
    end)
  elseif e == "UNIT_SPELLCAST_SUCCEEDED" and mark then
    local ok, nm = pcall(function() return C_Spell.GetSpellName(spellID) end)
    if ok and nm == mark.sp and GetTime() - mark.t < 2.5 then
      expires[nm] = GetTime() + dur(nm); bloomAt[nm] = nil; mark = nil; show()
    end
  elseif e == "PLAYER_DEAD" then wipe(expires)
  end
end)

local acc = 0
F:SetScript("OnUpdate", function(_, el)
  acc = acc + el; if acc < 0.1 then return end; acc = 0
  local now, any = GetTime(), false
  for sp, b in pairs(icons) do
    local x = expires[sp]
    if x and x > now then
      any = true
      local left = x - now
      b.num:SetText(math.ceil(left)); b.tex:SetDesaturated(false); b.glow:Hide()
      if left <= 3 then b.num:SetTextColor(1, 0.25, 0.25) elseif left <= 6 then b.num:SetTextColor(1, 0.85, 0.2) else b.num:SetTextColor(1, 1, 1) end
      b.lbl:SetText("")
    elseif x then
      -- just ran out: Bloom went off -> flash for 4s
      expires[sp] = nil; bloomAt[sp] = now
      if DB.sound ~= false then PlaySound(SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3 or 12867, "Master") end
    end
    if not expires[sp] then
      local bt = bloomAt[sp]
      if bt and now - bt < 4 then
        any = true
        b.num:SetText(""); b.tex:SetDesaturated(false); b.glow:Show(); b.glow:SetAlpha(0.5 + 0.5 * math.abs(math.sin((now - bt) * 6)))
        b.lbl:SetText("|cff33ff33BLOOM - recast|r")
      else
        b.num:SetText(""); b.tex:SetDesaturated(true); b.glow:Hide(); b.lbl:SetText("|cff888888not on|r")
      end
    end
  end
  if not any and not F.test and not InCombatLockdown() then F:Hide() end
end)

SLASH_HOTTARGET1 = "/hott"
SlashCmdList.HOTTARGET = function(m)
  local cmd, rest = (m or ""):match("^(%S*)%s*(.-)$")
  if cmd == "test" then
    F.test = not F.test; F:EnableMouse(F.test); F:Show()
    if F.test then expires.Rejuvenation = GetTime() + 5; expires.Regrowth = GetTime() + 9 end
    say(F.test and "test ON (shift-drag to move, /hott test again to stop)" or "test off")
  elseif cmd == "name" and rest ~= "" then DB.name = rest; title:SetText(rest); say("watching " .. rest)
  elseif cmd == "sound" then DB.sound = DB.sound == false; say("sound " .. (DB.sound == false and "off" or "on"))
  elseif cmd == "reset" then DB.pos = nil; F:ClearAllPoints(); F:SetPoint("CENTER", 0, -170); say("position reset")
  else say("Rejuv " .. dur("Rejuvenation") .. "s, Regrowth " .. dur("Regrowth") .. "s. /hott test | name <npc> | sound | reset") end
end
