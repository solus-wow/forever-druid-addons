-- Ala'ro Timer (was HoTTarget): keep one NPC (e.g. Ala'ro) HoTed - big Rejuv/Regrowth countdowns + a BLOOM flash when a HoT runs out.
-- The macros call HoTTarget_Mark("<spell>") before casting; when that spell's cast SUCCEEDS within 2s we start our own
-- timer (no aura reads -> nothing secret in combat). Durations = HoTWatch's learned ones (Rejuv 15 / Regrowth 27) or defaults.
-- When a HoT runs out (= Bloom fires) the icon flashes 'BLOOM - recast' + a soft sound. Shift-drag to move.
-- /hott test | move | reset | sound | name <npc>
-- druids only: other classes get a do-nothing stub so a shared macro can't error
local ADDON = ...
local _, CLASS = UnitClass("player")
if CLASS and CLASS ~= "DRUID" then function HoTTarget_Mark() end return end
local DB
local SPELLS = { "Rejuvenation", "Regrowth" }
local DEF = { Rejuvenation = 15, Regrowth = 27 }
-- fixed icon files (spell info isn't loaded yet when the addon loads -> '?' icons)
local ICON = { Rejuvenation = "Interface\\Icons\\Spell_Nature_Rejuvenation", Regrowth = "Interface\\Icons\\Spell_Nature_ResistNature" }
local function dur(sp)
  local H = _G.HoTWatchDB -- optional: durations learned by a separate HoT tracker
  local d = type(H) == "table" and type(H.dur) == "table" and tonumber(H.dur[sp])
  return (d and d > 0 and d) or DEF[sp]
end
local function say(m) print("|cff33ff99Ala'ro Timer|r " .. m) end

local F = CreateFrame("Frame", "HoTTargetFrame", UIParent)
F:SetSize(150, 90); F:SetMovable(true); F:EnableMouse(false); F:SetClampedToScreen(true); F:Hide()
F:RegisterForDrag("LeftButton")
F:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
F:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, rp, x, y = s:GetPoint(); if DB then DB.pos = { p, rp, x, y } end end)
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
function HoTTarget_Mark(sp) if DB and type(sp) == "string" then mark = { sp = sp, t = GetTime() } end end   -- called by the macros

local function show() F:Show() end
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:RegisterEvent("PLAYER_REGEN_ENABLED"); ev:RegisterEvent("PLAYER_DEAD")
ev:SetScript("OnEvent", function(_, e, a1, _, spellID)
  if e == "ADDON_LOADED" and a1 == ADDON then
    if type(HoTTargetDB) ~= "table" then HoTTargetDB = {} end
    DB = HoTTargetDB
    if type(DB.name) ~= "string" or DB.name == "" then DB.name = "Ala'ro" end
    local p = DB.pos
    if not (type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string" and tonumber(p[3]) and tonumber(p[4])) then
      p = { "CENTER", "CENTER", 0, -170 }; DB.pos = nil
    end
    F:SetPoint(p[1], UIParent, p[2], p[3], p[4]); title:SetText(DB.name)
    C_Timer.After(3, function()
      if not (C_Spell and C_Spell.GetSpellInfo) then return end -- keep the fixed icon files
      for sp, b in pairs(icons) do
        local ok, info = pcall(C_Spell.GetSpellInfo, sp)
        if ok and type(info) == "table" and info.iconID then b.tex:SetTexture(info.iconID) end
      end
    end)
  elseif e == "UNIT_SPELLCAST_SUCCEEDED" and mark and DB then
    local ok, nm = pcall(function()
      if issecretvalue and issecretvalue(spellID) then return nil end
      local n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)) or (GetSpellInfo and GetSpellInfo(spellID))
      if issecretvalue and issecretvalue(n) then return nil end
      return n
    end)
    if ok and nm and nm == mark.sp and DEF[nm] and GetTime() - mark.t < 2.5 then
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
      if DB and DB.sound ~= false and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3) or 12867, "Master") end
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

-- ---------- settings: NPC name + the two macros (drag the icons to your bar) ----------
local function macroBody(sp)
  return ("#showtooltip %s\n/run HoTTarget_Mark(\"%s\")\n/targetexact %s\n/cast %s\n/targetlasttarget"):format(sp, sp, DB.name, sp)
end
local MACRO = { Rejuvenation = "Alaro Rejuv", Regrowth = "Alaro Regrowth" }
local function makeMacro(sp, pickup)
  if InCombatLockdown() then say("can't make macros in combat"); return end
  local name, body = MACRO[sp], macroBody(sp)
  local idx = GetMacroIndexByName(name)
  if idx and idx > 0 then EditMacro(idx, name, "INV_Misc_QuestionMark", body)
  else
    local ok, r = pcall(CreateMacro, name, "INV_Misc_QuestionMark", body, true)
    if not ok or not r then say("couldn't make the macro - your character macro slots may be full"); return end
  end
  if pickup then PickupMacro(name) end
  return true
end
local function refreshMacros() for sp in pairs(MACRO) do if (GetMacroIndexByName(MACRO[sp]) or 0) > 0 then makeMacro(sp) end end end
local opt
local function buildOpt()
  opt = CreateFrame("Frame", "AlaroTimerOptions", UIParent, "BasicFrameTemplateWithInset")
  opt:SetSize(330, 190); opt:SetPoint("CENTER"); opt:SetMovable(true); opt:EnableMouse(true)
  opt:RegisterForDrag("LeftButton"); opt:SetScript("OnDragStart", opt.StartMoving); opt:SetScript("OnDragStop", opt.StopMovingOrSizing)
  opt:SetFrameStrata("DIALOG"); opt:SetToplevel(true); opt:Hide()
  tinsert(UISpecialFrames, "AlaroTimerOptions")
  local t = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("TOP", 0, -5); t:SetText("Ala'ro Timer")
  local l = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); l:SetPoint("TOPLEFT", 16, -36); l:SetText("Heal this NPC:")
  opt.name = CreateFrame("EditBox", nil, opt, "InputBoxTemplate"); opt.name:SetSize(150, 22); opt.name:SetPoint("LEFT", l, "RIGHT", 10, 0); opt.name:SetAutoFocus(false)
  opt.name:SetScript("OnEnterPressed", function(s) local v = strtrim(s:GetText()); if v ~= "" then DB.name = v; title:SetText(v); refreshMacros() end; s:ClearFocus() end)
  local h = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); h:SetPoint("TOPLEFT", 16, -66); h:SetWidth(300); h:SetJustifyH("LEFT")
  h:SetText("Drag an icon to your action bar - that's the macro. It heals the NPC and puts your old target back.")
  local x = 40
  for _, sp in ipairs({ "Rejuvenation", "Regrowth" }) do
    local b = CreateFrame("Button", nil, opt); b:SetSize(44, 44); b:SetPoint("TOPLEFT", x, -96)
    local tx = b:CreateTexture(nil, "ARTWORK"); tx:SetAllPoints()
    tx:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sp)) or (sp == "Rejuvenation" and "Interface\\Icons\\Spell_Nature_Rejuvenation" or "Interface\\Icons\\Spell_Nature_ResistNature"))
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local fl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); fl:SetPoint("LEFT", b, "RIGHT", 6, 0); fl:SetText(sp)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() makeMacro(sp, true) end)
    b:SetScript("OnClick", function() if makeMacro(sp, true) then say(sp .. " macro on your cursor - drop it on a bar") end end)
    b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:AddLine(sp .. " on " .. DB.name); GameTooltip:AddLine("Drag to your action bar", 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    x = x + 140
  end
  opt.snd = CreateFrame("CheckButton", nil, opt, "UICheckButtonTemplate"); opt.snd:SetSize(24, 24); opt.snd:SetPoint("BOTTOMLEFT", 14, 12)
  local sl = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); sl:SetPoint("LEFT", opt.snd, "RIGHT", 2, 0); sl:SetText("Sound on Bloom")
  opt.snd:SetScript("OnClick", function(c) DB.sound = c:GetChecked() and true or false end)
  local tb = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate"); tb:SetSize(90, 22); tb:SetPoint("BOTTOMRIGHT", -14, 12); tb:SetText("Test / move")
  tb:SetScript("OnClick", function() SlashCmdList.HOTTARGET("test") end)
end
function AlaroTimer_Options()
  if not DB then return end
  if not opt then buildOpt() end
  if opt:IsShown() then opt:Hide() return end
  opt.name:SetText(DB.name); opt.snd:SetChecked(DB.sound ~= false); opt:Show()
end
do  -- entry in the addons list by the minimap
  local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function()
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
      pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, { text = "Ala'ro Timer", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation",
        notCheckable = true, func = function() AlaroTimer_Options() end })
    end
  end)
end

SLASH_HOTTARGET1 = "/alaro"; SLASH_HOTTARGET2 = "/hott"
SlashCmdList.HOTTARGET = function(m)
  if not DB then say("still loading - try again in a moment"); return end
  local cmd, rest = (m or ""):match("^(%S*)%s*(.-)$")
  if cmd == "test" then
    F.test = not F.test; F:EnableMouse(F.test); F:Show()
    if F.test then expires.Rejuvenation = GetTime() + 5; expires.Regrowth = GetTime() + 9 end
    say(F.test and "test ON (shift-drag to move, /hott test again to stop)" or "test off")
  elseif cmd == "name" and rest ~= "" then DB.name = rest; title:SetText(rest); refreshMacros(); say("watching " .. rest)
  elseif cmd == "sound" then DB.sound = DB.sound == false; say("sound " .. (DB.sound == false and "off" or "on"))
  elseif cmd == "reset" then DB.pos = nil; F:ClearAllPoints(); F:SetPoint("CENTER", 0, -170); say("position reset")
  elseif cmd == "" then AlaroTimer_Options()
  else say("Rejuv " .. dur("Rejuvenation") .. "s, Regrowth " .. dur("Regrowth") .. "s. /alaro (settings + macros) | test | name <npc> | sound | reset") end
end
