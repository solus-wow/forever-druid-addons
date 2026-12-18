-- Innervate Follow: [partner mana bar][Innervate button] - the button glows + pulses while the
-- partner's mana is under 20% and Innervate is ready; click = Innervate them (works in combat).
-- Pop-out panel (arrow button, minimizable, remembered): every mana user in your group, class coloured, by group -
-- click a name to follow them (out of combat).
-- Other players' mana is SECRET in combat on this client: values go straight into the bar, and the glow uses
-- UnitPowerPercent + a C_CurveUtil step curve -> SetAlpha (same trick as EnhanceQoL). No numbers are compared.
--   /if set [Name]   follow your target / Name      /if pct 20   threshold
--   /if test         flash for 5s (shift-drag the bar to move)     /if on | off | reset
InnervateFollowDB = InnervateFollowDB or {}
local SPELL = "Innervate"
local function DB() InnervateFollowDB = InnervateFollowDB or {}; return InnervateFollowDB end
local function say(m) print("|cff66ddffInnervate Follow|r: " .. m) end
local function secret(v) return issecretvalue and v ~= nil and issecretvalue(v) end

-- layout : [ partner mana bar ][Innervate]; button glows + pulses while their mana < threshold
local anchor = CreateFrame("Frame", "InnervateFollowAnchor", UIParent)
anchor:SetSize(206, 36); anchor:SetMovable(true); anchor:SetClampedToScreen(true); anchor:EnableMouse(true)
anchor:RegisterForDrag("LeftButton")
anchor:SetScript("OnDragStart", function(s) if IsShiftKeyDown() and not InCombatLockdown() then s:StartMoving() end end)
anchor:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, rp, x, y = s:GetPoint(); DB().pos = { p, rp, x, y } end)

local bar = CreateFrame("StatusBar", nil, anchor)
bar:SetSize(160, 18); bar:SetPoint("LEFT", anchor, "LEFT", 4, -4)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar"); bar:SetStatusBarColor(0.15, 0.45, 1)
bar.bg = bar:CreateTexture(nil, "BACKGROUND"); bar.bg:SetAllPoints(); bar.bg:SetColorTexture(0, 0, 0, 0.6)
bar.low = bar:CreateTexture(nil, "ARTWORK", nil, 2); bar.low:SetAllPoints(); bar.low:SetColorTexture(0.9, 0.15, 0.15, 0.55)
bar.border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
bar.border:SetPoint("TOPLEFT", -4, 4); bar.border:SetPoint("BOTTOMRIGHT", 4, -4); bar.border:SetFrameLevel(bar:GetFrameLevel() + 2)
bar.border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 12 })
bar.text = bar.border:CreateFontString(nil, "OVERLAY"); bar.text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE"); bar.text:SetPoint("CENTER")
local nameFS = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); nameFS:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 3)

local b = CreateFrame("Button", "InnervateFollowButton", anchor, "SecureActionButtonTemplate")
b:SetSize(32, 32); b:SetPoint("LEFT", bar, "RIGHT", 8, 2)
b:RegisterForClicks("AnyUp", "AnyDown")
b:SetAttribute("type", "spell"); b:SetAttribute("spell", SPELL)
b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
b.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(SPELL)) or 136048)
local fr = b:CreateTexture(nil, "OVERLAY"); fr:SetTexture("Interface\\Buttons\\UI-Quickslot2"); fr:SetSize(56, 56); fr:SetPoint("CENTER", 0, -1)
b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
-- glow: holder alpha = mana curve (secret-safe), inner texture pulses; holder hidden while Innervate is on cooldown
local glowHolder = CreateFrame("Frame", nil, b); glowHolder:SetAllPoints(); glowHolder:SetFrameLevel(b:GetFrameLevel() + 3)
local glow = glowHolder:CreateTexture(nil, "OVERLAY"); glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
glow:SetBlendMode("ADD"); glow:SetSize(64, 64); glow:SetPoint("CENTER"); glow:SetVertexColor(0.4, 0.8, 1)
local pulse = glow:CreateAnimationGroup(); pulse:SetLooping("BOUNCE")
local al = pulse:CreateAnimation("Alpha"); al:SetFromAlpha(1); al:SetToAlpha(0.25); al:SetDuration(0.5); pulse:Play()
glowHolder:SetAlpha(0)
b.name = nameFS   -- (kept for findUnit)

-- ---------------------------------------------------------------- pop-out panel: pick who to follow
local MANACLASS = { PRIEST = 1, DRUID = 1, SHAMAN = 1, PALADIN = 1, MAGE = 2, WARLOCK = 2, HUNTER = 2 }
local panel = CreateFrame("Frame", "InnervateFollowPanel", anchor, "BackdropTemplate")
panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 } })
panel:SetBackdropColor(0, 0, 0, 0.75); panel:Hide()
local ptitle = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); ptitle:SetPoint("TOPLEFT", 8, -7)
ptitle:SetText("Follow who?  |cff888888(healers first)|r")
local prow = {}
local findUnit -- forward
local function refreshPanel()
  if not panel:IsShown() then return end
  local list = {}
  local n = IsInRaid() and 40 or 4
  for i = 1, n do
    local u = IsInRaid() and ("raid" .. i) or ("party" .. i)
    if UnitExists(u) then
      local nm = GetUnitName(u, true)
      local _, cls = UnitClass(u)
      if nm and not secret(nm) and cls and MANACLASS[cls] then
        list[#list + 1] = { u = u, n = nm, c = cls, pr = MANACLASS[cls] }
      end
    end
  end
  table.sort(list, function(x, y) if x.pr ~= y.pr then return x.pr < y.pr end return x.n < y.n end)
  local COLS, W, H = 2, 100, 18
  for i, e in ipairs(list) do
    local r = prow[i]
    if not r then
      r = CreateFrame("Button", nil, panel); r:SetSize(W, H)
      r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.2, 0.6, 1, 0.35)
      r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.t:SetPoint("LEFT", 4, 0); r.t:SetWidth(W - 6)
      r.t:SetJustifyH("LEFT"); r.t:SetWordWrap(false)
      r:SetScript("OnClick", function(self)
        if InCombatLockdown() then say("pick out of combat.") return end
        DB().partner = self.who; findUnit(); refreshPanel(); say("following " .. self.who:match("^[^-]+") .. ".")
      end)
      prow[i] = r
    end
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", panel, "TOPLEFT", 6 + col * (W + 2), -22 - row * H)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.c]
    r.t:SetText(e.n:match("^[^-]+")); if cc then r.t:SetTextColor(cc.r, cc.g, cc.b) end
    r.who = e.n; r.sel:SetShown(DB().partner == e.n); r:Show()
  end
  for i = #list + 1, #prow do prow[i]:Hide() end
  local rows = math.max(1, math.ceil(#list / COLS))
  panel:SetSize(6 + COLS * (W + 2) + 4, 28 + rows * H)
  if #list == 0 then ptitle:SetText("Follow who?  |cff888888(join a group)|r") else ptitle:SetText("Follow who?  |cff888888(healers first)|r") end
end
-- arrow button on the bar: open / minimize the panel
local pop = CreateFrame("Button", nil, anchor)
pop:SetSize(18, 18); pop:SetPoint("LEFT", b, "RIGHT", 6, 0)
pop:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up"); pop:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
local function setPanel(open)
  DB().panel = open and true or nil
  if InCombatLockdown() then return end
  panel:SetShown(open)
  pop:SetNormalTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
  refreshPanel()
end
pop:SetScript("OnClick", function() setPanel(not panel:IsShown()) end)
pop:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(panel:IsShown() and "Minimize" or "Pick who to follow", 1, 1, 1); GameTooltip:Show() end)
pop:SetScript("OnLeave", function() GameTooltip:Hide() end)
anchor:SetWidth(232)

local curve
local function makeCurve()
  if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
  curve = C_CurveUtil.CreateCurve()
  if Enum and Enum.LuaCurveType then curve:SetType(Enum.LuaCurveType.Step) end
  curve:AddPoint(0, 1)                                   -- under the threshold: fully visible
  curve:AddPoint((DB().pct or 20) / 100, 0)              -- at/above: invisible
  return curve
end

-- find the partner's unit token (raidN / partyN) - only possible out of combat
local unit
function findUnit()
  local want = DB().partner; unit = nil
  if not want then
    b.name:SetText("|cff999999pick who to follow ->|r")
    if not InCombatLockdown() then b:SetAttribute("unit", nil); if IsInGroup() then anchor:Show() else anchor:Hide() end end
    return
  end
  local function check(u)
    if UnitExists(u) then
      local n = GetUnitName(u, true)
      if n and not secret(n) and (n == want or n:match("^[^-]+") == want:match("^[^-]+")) then unit = u; return true end
    end
  end
  if IsInRaid() then for i = 1, 40 do if check("raid" .. i) then break end end
  else for i = 1, 4 do if check("party" .. i) then break end end end
  if not InCombatLockdown() then
    b:SetAttribute("unit", unit)
    if IsInGroup() or DB().testing then anchor:Show() else anchor:Hide() end
  end
  b.name:SetText(unit and want:match("^[^-]+") or "")
end

local testUntil = 0
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
local function onCD()   -- true/false when readable, nil when secret
  if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
  local ok, info = pcall(C_Spell.GetSpellCooldown, SPELL)
  if not ok or not info then return nil end
  local st, du = info.startTime, info.duration
  if secret(st) or secret(du) then return nil end
  return st > 0 and du > 1.6 and (st + du - GetTime()) > 0
end
local function tick()
  if DB().off then anchor:SetAlpha(0) return end
  anchor:SetAlpha(1)
  if GetTime() < testUntil then glowHolder:SetAlpha(1); bar.low:SetAlpha(1); glowHolder:Show() return end
  if not (unit and UnitExists(unit)) then glowHolder:SetAlpha(0); bar.low:SetAlpha(0) return end
  local okM, max = pcall(UnitPowerMax, unit, MANA)
  local okN, now = pcall(UnitPower, unit, MANA)
  if okM then pcall(bar.SetMinMaxValues, bar, 0, max) end
  if okN then pcall(bar.SetValue, bar, now) end
  -- "now / max" (secret-safe: values go straight into SetFormattedText); fall back to "now" alone, then blank
  if not ((okN and okM and pcall(bar.text.SetFormattedText, bar.text, "%s / %s", now, max))
       or (okN and pcall(bar.text.SetFormattedText, bar.text, "%s", now))) then bar.text:SetText("") end
  local a
  if UnitPowerPercent and curve then
    local ok, v = pcall(UnitPowerPercent, unit, MANA, false, curve); if ok then a = v end
  end
  if a == nil and okN and okM and not secret(now) and not secret(max) and max > 0 then
    a = (now / max < (DB().pct or 20) / 100) and 1 or 0
  end
  if a ~= nil then pcall(glowHolder.SetAlpha, glowHolder, a); pcall(bar.low.SetAlpha, bar.low, a) end
  local c = onCD()
  if c == true then glowHolder:Hide() else glowHolder:Show() end   -- only flash when Innervate is ready
end
local function cooldown()
  if C_Spell and C_Spell.GetSpellCooldownDuration and b.cd.SetCooldownFromDurationObject then
    local ok, d = pcall(C_Spell.GetSpellCooldownDuration, SPELL)
    if ok and d then pcall(b.cd.SetCooldownFromDurationObject, b.cd, d) end
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then
    local p = DB().pos
    anchor:ClearAllPoints()
    if p then anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else anchor:SetPoint("CENTER", 0, -120) end
    makeCurve(); findUnit(); setPanel(DB().panel); C_Timer.NewTicker(0.2, tick)
  elseif e == "SPELL_UPDATE_COOLDOWN" then cooldown()
  else if not InCombatLockdown() then findUnit(); refreshPanel() end end
end)

SLASH_INNERVATEFOLLOW1 = "/if"; SLASH_INNERVATEFOLLOW2 = "/innervatefollow"
SlashCmdList.INNERVATEFOLLOW = function(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$"); cmd = cmd:lower()
  if InCombatLockdown() and (cmd == "set" or cmd == "reset") then say("out of combat only.") return end
  if cmd == "set" then
    local n = rest ~= "" and rest or (UnitIsPlayer("target") and GetUnitName("target", true))
    if not n or secret(n) then say("target your partner first, or /if set Name.") return end
    DB().partner = n; findUnit()
    say("partner = " .. n .. (unit and "" or " (not in your group right now)") .. ". Icon shows when their mana < " .. (DB().pct or 20) .. "%.")
  elseif cmd == "pct" then
    local n = tonumber(rest); if not n then say("/if pct 20") return end
    DB().pct = math.max(1, math.min(99, n)); makeCurve(); say("threshold " .. DB().pct .. "%.")
  elseif cmd == "test" then testUntil = GetTime() + 5; anchor:Show(); say("showing the glow for 5s - shift-drag the bar to move it (out of combat).")
  elseif cmd == "off" then DB().off = true; say("off.")
  elseif cmd == "on" then DB().off = nil; say("on.")
  elseif cmd == "reset" then DB().pos = nil; anchor:ClearAllPoints(); anchor:SetPoint("CENTER", 0, -120); say("position reset.")
  else
    say(string.format("partner %s%s, threshold %d%%, %s.  /if set | pct N | test | on | off | reset",
      DB().partner or "none", (DB().partner and not unit) and " (not in group)" or "", DB().pct or 20, DB().off and "OFF" or "ON"))
  end
end
