-- Innervate Follow: [partner mana bar][Innervate button] - the button glows + pulses while the
-- partner's mana is under 10% and Innervate is ready; click = Innervate them (works in combat).
-- Pop-out panel (arrow button, minimizable, remembered): every mana user in your group, class coloured, by group -
-- click a name to follow them (out of combat).
-- Other players' mana is SECRET in combat on this client: values go straight into the bar, and the glow uses
-- UnitPowerPercent + a C_CurveUtil step curve -> SetAlpha (same trick as EnhanceQoL). No numbers are compared.
--   /if set [Name]   follow your target / Name      /if pct 20   threshold
--   /if test         flash for 5s (shift-drag the bar to move)     /if on | off | reset
local SPELL = "Innervate"
local IS_DRUID = select(2, UnitClass("player")) == "DRUID"   -- other classes: the addon stays hidden and idle
local function DB() if type(InnervateFollowDB) ~= "table" then InnervateFollowDB = {} end; return InnervateFollowDB end
local function say(m) print("|cff66ddffInnervate Follow|r: " .. m) end
local function secret(v) return issecretvalue and v ~= nil and issecretvalue(v) end
local function knowsInnervate()
  if IsPlayerSpell and IsPlayerSpell(29166) then return true end
  if C_Spell and C_Spell.GetSpellInfo then return C_Spell.GetSpellInfo(SPELL) ~= nil end
  return GetSpellInfo and GetSpellInfo(SPELL) ~= nil or false
end
local function spellCD()   -- startTime, duration (may be secret) or nil
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, info = pcall(C_Spell.GetSpellCooldown, SPELL)
    if ok and info then return info.startTime, info.duration end
  elseif GetSpellCooldown then
    local ok, st, du = pcall(GetSpellCooldown, SPELL)
    if ok then return st, du end
  end
end

-- layout : [ partner mana bar ][Innervate]; button glows + pulses while their mana < threshold
local anchor = CreateFrame("Frame", "InnervateFollowAnchor", UIParent)
anchor:SetSize(206, 36); anchor:SetMovable(true); anchor:SetClampedToScreen(true); anchor:EnableMouse(true)
anchor:RegisterForDrag("LeftButton")
anchor:SetScript("OnDragStart", function(s) if IsShiftKeyDown() and not InCombatLockdown() then s:StartMoving() end end)
anchor:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, rp, x, y = s:GetPoint(); if p then DB().pos = { p, rp, x, y } end end)
if not IS_DRUID and not InCombatLockdown() then anchor:Hide() end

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
b.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(SPELL)) or (GetSpellTexture and GetSpellTexture(SPELL)) or 136048)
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
b.name = nameFS

-- big mid-screen call-out (Dec 19): Innervate icon + "Innervate <Name>", pulsing, same low-mana rule as the glow.
-- Display only (click the bar button to cast). Shift-drag it during /if test to move it.
local alert = CreateFrame("Frame", "InnervateFollowAlert", UIParent)
alert:SetSize(260, 64); alert:SetFrameStrata("HIGH"); alert:SetMovable(true); alert:SetClampedToScreen(true)
alert:RegisterForDrag("LeftButton")
alert:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)   -- shift-drag (mouse is only on while it is visibly up)
alert:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local a1, _, a2, x, y = s:GetPoint(); DB().alertPos = { a1, a2, x, y } end)
-- the pulse runs on an INNER frame: 'alert' itself carries the mana alpha (0 = gone once they're back above the threshold)
local aInner = CreateFrame("Frame", nil, alert); aInner:SetAllPoints()
local aIcon = aInner:CreateTexture(nil, "ARTWORK"); aIcon:SetSize(56, 56); aIcon:SetPoint("LEFT")
aIcon:SetTexture("Interface\\Icons\\Spell_Nature_Lightning"); aIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
local aText = aInner:CreateFontString(nil, "OVERLAY"); aText:SetFont(STANDARD_TEXT_FONT, 22, "THICKOUTLINE")
aText:SetPoint("LEFT", aIcon, "RIGHT", 10, 0); aText:SetTextColor(0.45, 0.85, 1)
local aPulse = aInner:CreateAnimationGroup(); aPulse:SetLooping("BOUNCE")
local ap = aPulse:CreateAnimation("Alpha"); ap:SetFromAlpha(1); ap:SetToAlpha(0.4); ap:SetDuration(0.5)
alert:SetAlpha(0); alert:EnableMouse(false)
local function placeAlert()
  alert:ClearAllPoints()
  local p = DB().alertPos
  if type(p) == "table" and type(p[1]) == "string" and pcall(alert.SetPoint, alert, p[1], UIParent, p[2], tonumber(p[3]) or 0, tonumber(p[4]) or 0) then return end
  alert:ClearAllPoints(); alert:SetPoint("CENTER", 0, 140)
end
local function alertName() local n = DB().partner; return type(n) == "string" and n:match("^[^-]+") or "partner" end   -- (kept for findUnit)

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
      if nm and not secret(nm) and cls and not secret(cls) and MANACLASS[cls] then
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
  local ok, c = pcall(function()
    local c = C_CurveUtil.CreateCurve()
    if Enum and Enum.LuaCurveType and c.SetType then c:SetType(Enum.LuaCurveType.Step) end
    c:AddPoint(0, 1)                                   -- under the threshold: fully visible
    c:AddPoint((tonumber(DB().pct) or 10) / 100, 0)    -- at/above: invisible
    return c
  end)
  curve = ok and c or nil
  return curve
end

-- find the partner's unit token (raidN / partyN) - only possible out of combat
local unit
function findUnit()
  local want = DB().partner; unit = nil
  if type(want) ~= "string" then want = nil; DB().partner = nil end
  -- not a druid / Innervate not learned yet: stay hidden
  if not IS_DRUID or not knowsInnervate() then
    if not InCombatLockdown() then b:SetAttribute("unit", nil); anchor:Hide() end
    return
  end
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
  local st, du = spellCD()
  if st == nil or du == nil or secret(st) or secret(du) then return nil end
  return st > 0 and du > 1.6 and (st + du - GetTime()) > 0
end
local function tick()
  if DB().off then anchor:SetAlpha(0) return end
  anchor:SetAlpha(1)
  if GetTime() < testUntil then
    glowHolder:SetAlpha(1); bar.low:SetAlpha(1); glowHolder:Show()
    aText:SetText("Innervate " .. alertName()); alert:SetAlpha(1); alert:Show(); alert:EnableMouse(true); if not aPulse:IsPlaying() then aPulse:Play() end
    return
  end
  alert:EnableMouse(false)
  if not (unit and UnitExists(unit)) then glowHolder:SetAlpha(0); bar.low:SetAlpha(0); alert:SetAlpha(0) return end
  local okM, max = pcall(UnitPowerMax, unit, MANA)
  local okN, now = pcall(UnitPower, unit, MANA)
  if okM then pcall(bar.SetMinMaxValues, bar, 0, max) end
  if okN then pcall(bar.SetValue, bar, now) end
  -- "now / max" (secret-safe: values go straight into SetFormattedText); fall back to "now" alone, then blank
  if not ((okN and okM and pcall(bar.text.SetFormattedText, bar.text, "%s / %s", now, max))
       or (okN and pcall(bar.text.SetFormattedText, bar.text, "%s", now))) then bar.text:SetText("") end
  local a, have   -- 'have' flag: never compare the (possibly secret) curve result itself
  if UnitPowerPercent and curve then
    local ok, v = pcall(UnitPowerPercent, unit, MANA, false, curve); if ok then a, have = v, true end
  end
  if not have and okN and okM and not secret(now) and not secret(max) and type(max) == "number" and max > 0 then
    a, have = (now / max < (tonumber(DB().pct) or 10) / 100) and 1 or 0, true
  end
  if have then pcall(glowHolder.SetAlpha, glowHolder, a); pcall(bar.low.SetAlpha, bar.low, a); pcall(alert.SetAlpha, alert, a) end
  -- draggable only when we KNOW it's showing (readable numbers, out of combat): an invisible frame must not eat clicks
  local vis = have and not secret(a) and type(a) == "number" and a > 0.5
  alert:EnableMouse(vis and not InCombatLockdown() and true or false)
  local c = onCD()
  if c == true then glowHolder:Hide(); alert:Hide() else glowHolder:Show(); alert:Show() end   -- only flash when Innervate is ready
  if DB().noAlert then alert:Hide() end
  aText:SetText("Innervate " .. alertName())
  if alert:IsShown() and not aPulse:IsPlaying() then aPulse:Play() end
end
local function cooldown()
  if C_Spell and C_Spell.GetSpellCooldownDuration and b.cd.SetCooldownFromDurationObject then
    local ok, d = pcall(C_Spell.GetSpellCooldownDuration, SPELL)
    if ok and d then pcall(b.cd.SetCooldownFromDurationObject, b.cd, d) end
  else   -- older API: plain numbers (skip if secret)
    local st, du = spellCD()
    if st ~= nil and du ~= nil and not secret(st) and not secret(du) then pcall(b.cd.SetCooldown, b.cd, st, du) end
  end
end

local ev = CreateFrame("Frame")
-- position (the bar holds a secure button -> only out of combat; a /reload in combat waits for combat end)
local placed = false
local function placeAnchor()
  if InCombatLockdown() then return end
  placed = true
  local p = DB().pos
  anchor:ClearAllPoints()
  if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
    and pcall(anchor.SetPoint, anchor, p[1], UIParent, p[2], tonumber(p[3]) or 0, tonumber(p[4]) or 0) then return end
  anchor:ClearAllPoints(); anchor:SetPoint("CENTER", 0, -120)
end
for _, e in ipairs({ "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN", "SPELLS_CHANGED" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, e)
  if not IS_DRUID then  -- nothing to do for other classes
    ev:UnregisterAllEvents()
    if not InCombatLockdown() then anchor:Hide() end
    return
  end
  if e == "PLAYER_LOGIN" then
    placeAnchor()
    makeCurve(); findUnit(); setPanel(DB().panel); placeAlert(); C_Timer.NewTicker(0.2, tick)
  elseif e == "SPELL_UPDATE_COOLDOWN" then cooldown()
  else
    if not InCombatLockdown() then
      if not placed then placeAnchor() end
      findUnit(); refreshPanel()
    end
  end
end)

SLASH_INNERVATEFOLLOW1 = "/if"; SLASH_INNERVATEFOLLOW2 = "/innervatefollow"
SlashCmdList.INNERVATEFOLLOW = function(msg)
  if not IS_DRUID then say("Innervate is a druid spell - nothing to do on this character.") return end
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$"); cmd = (cmd or ""):lower(); rest = rest or ""
  if InCombatLockdown() and (cmd == "set" or cmd == "reset") then say("out of combat only.") return end
  if cmd == "set" then
    local n = rest ~= "" and rest or (UnitIsPlayer("target") and GetUnitName("target", true))
    if not n or secret(n) then say("target your partner first, or /if set Name.") return end
    DB().partner = n; findUnit()
    say("partner = " .. n .. (unit and "" or " (not in your group right now)") .. ". Icon shows when their mana < " .. (DB().pct or 10) .. "%.")
  elseif cmd == "pct" then
    local n = tonumber(rest); if not n then say("/if pct 20") return end
    DB().pct = math.max(1, math.min(99, n)); makeCurve(); say("threshold " .. DB().pct .. "%.")
  elseif cmd == "test" then testUntil = GetTime() + 8; if not InCombatLockdown() then anchor:Show() end; say("showing the glow + call-out for 8s - shift-drag either to move it.")
  elseif cmd == "alert" then DB().noAlert = not DB().noAlert or nil; say("big 'Innervate <name>' call-out " .. (DB().noAlert and "OFF" or "ON") .. ".")
  elseif cmd == "off" then DB().off = true; say("off.")
  elseif cmd == "on" then DB().off = nil; say("on.")
  elseif cmd == "reset" then DB().pos = nil; anchor:ClearAllPoints(); anchor:SetPoint("CENTER", 0, -120); say("position reset.")
  else
    say(string.format("partner %s%s, threshold %d%%, %s.  /if set | pct N | test | alert | on | off | reset",
      tostring(DB().partner or "none"), (DB().partner and not unit) and " (not in group)" or "", tonumber(DB().pct) or 10, DB().off and "OFF" or "ON"))
  end
end
