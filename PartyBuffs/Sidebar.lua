-- PartyBuffs sidebar: small list of party names, one toggle icon per buff (lit = remind me, grey = off).
-- Shown in a party AND in raids (raids: columns of 10 sorted by raid group). Hidden solo.
-- /pb raid toggles the raid view. Shift+drag to move.
local ADDON, ns = ...
local ROWH, NAMEW, ICON = 20, 84, 18
local function getDB() return ns.getDB and ns.getDB() end   -- nil until PartyBuffs has loaded its saved data
local function secret(v) return issecretvalue and v ~= nil and issecretvalue(v) end

local f = CreateFrame("Frame", "PartyBuffsSidebar", UIParent, "BackdropTemplate")
f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
f:SetBackdropColor(0, 0, 0, 0.45); f:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.8)
f:SetScript("OnDragStart", function(s) if IsShiftKeyDown() then s:StartMoving() end end)
f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing()
  local p, _, rp, x, y = s:GetPoint(); local DB = getDB(); if DB and p then DB.sidePos = { p, rp, x, y } end end)
f:Hide()
local function placeSide(DB)
  f:ClearAllPoints()
  local p = DB.sidePos
  if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string"
    and pcall(f.SetPoint, f, p[1], UIParent, p[2], tonumber(p[3]) or 0, tonumber(p[4]) or 0) then return end
  f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 200, -220)
end

-- minimize: small - / + button in the corner; minimized = just a tiny tab with the buff icon
local minB = CreateFrame("Button", nil, f)
minB:SetSize(16, 16); minB:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1); minB:SetFrameLevel(f:GetFrameLevel() + 5)
minB.t = minB:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); minB.t:SetPoint("CENTER", 0, 1)
minB:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
minB:SetScript("OnClick", function() local DB = getDB(); if not DB then return end; DB.sideMin = not DB.sideMin; ns.uiRefresh() end)
minB:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
  local DB = getDB(); GameTooltip:AddLine(DB and DB.sideMin and "Expand buff list" or "Minimize buff list", 1, 1, 1); GameTooltip:Show() end)
minB:SetScript("OnLeave", function() GameTooltip:Hide() end)
local minIcon = f:CreateTexture(nil, "ARTWORK"); minIcon:SetSize(16, 16); minIcon:SetPoint("LEFT", f, "LEFT", 3, 0)
minIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local rows = {}

local function sideBuffs(DB)
  if type(DB.sideBuffs) ~= "table" then
    -- default column only for druids (Thorns); other classes add their own with /pb col <buff>
    DB.sideBuffs = select(2, UnitClass("player")) == "DRUID" and { "Thorns" } or {}
  end
  for i = #DB.sideBuffs, 1, -1 do if type(DB.sideBuffs[i]) ~= "string" then table.remove(DB.sideBuffs, i) end end
  return DB.sideBuffs
end
local function has(DB, who, buff)
  local l = DB.assign and DB.assign[who]
  for _, b in ipairs(type(l) == "table" and l or {}) do if b == buff then return true end end
end
local function toggle(who, buff)
  local DB = ns.getDB()
  if not (DB and who and buff) then return end
  if has(DB, who, buff) then
    local l = DB.assign[who]
    for i = #l, 1, -1 do if l[i] == buff then table.remove(l, i) end end
    if #l == 0 then DB.assign[who] = nil end
  else
    DB.assign[who] = DB.assign[who] or {}; table.insert(DB.assign[who], buff)
  end
  ns.layout(); ns.uiRefresh()
end

local function paint(btn, on)
  btn.tex:SetDesaturated(not on); btn.tex:SetAlpha(on and 1 or 0.35)
end

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, f); r:SetHeight(ROWH)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.name:SetPoint("LEFT", 6, 0); r.name:SetWidth(NAMEW - 6); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r.btns = {}
  rows[i] = r; return r
end
local function rowBtn(r, j)
  if r.btns[j] then return r.btns[j] end
  local b = CreateFrame("Button", nil, r); b:SetSize(ICON, ICON)
  b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
  b:SetScript("OnClick", function(s) toggle(r.who, s.buff) end)
  b:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    local DB = getDB(); if not (DB and s.buff and r.who) then return end
    GameTooltip:SetText(s.buff .. " on " .. ns.short(r.who) .. ": " .. (has(DB, r.who, s.buff) and "|cff44ff44remind ON|r" or "|cff999999off|r"))
    GameTooltip:AddLine("Click to toggle. Shift+drag the bar to move.", 0.8, 0.8, 0.8); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.btns[j] = b; return b
end

function ns.uiRefresh()
  local DB = getDB(); if not DB then return end
  local raid = IsInRaid()
  local buffs = sideBuffs(DB)
  -- no buff columns (e.g. a class without one set up) = nothing to toggle -> stay hidden
  if DB.sideHidden or not IsInGroup() or (raid and DB.noRaid) or #buffs == 0 then f:Hide(); return end
  if DB.sideMin then
    for i = 1, #rows do rows[i]:Hide() end
    minIcon:SetTexture(ns.spellTex(buffs[1] or "Thorns")); minIcon:Show()
    minB.t:SetText("+")
    f:SetSize(40, 20)
    placeSide(DB)
    f:Show(); return
  end
  minIcon:Hide(); minB.t:SetText("-")
  local order = { "player", "party1", "party2", "party3", "party4" }
  local perCol = 5
  if raid then
    -- raid members sorted by raid group, then roster index
    local list = {}
    for i = 1, 40 do
      local u = "raid" .. i
      if UnitExists(u) then
        local _, _, sub = GetRaidRosterInfo(i)
        if type(sub) ~= "number" or secret(sub) then sub = 9 end
        list[#list + 1] = { u = u, g = sub, i = i }
      end
    end
    table.sort(list, function(a, b) if a.g ~= b.g then return a.g < b.g end return a.i < b.i end)
    order = {}
    for _, x in ipairs(list) do order[#order + 1] = x.u end
    perCol = 10
  end
  local colW = NAMEW + #buffs * (ICON + 4) + 4
  local n = 0
  for _, u in ipairs(order) do
    local who = UnitExists(u) and UnitName(u)
    if who and not (issecretvalue and issecretvalue(who)) then
      n = n + 1
      local r = row(n); r.who = who
      local col, rr = math.floor((n - 1) / perCol), (n - 1) % perCol
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", col * colW, -4 - rr * ROWH)
      r:SetWidth(NAMEW + #buffs * (ICON + 4) + 4)
      local _, cls = UnitClass(u)
      local c = cls and not secret(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
      r.name:SetText(ns.short(who))
      if c then r.name:SetTextColor(c.r, c.g, c.b) else r.name:SetTextColor(1, 1, 1) end
      for j, buff in ipairs(buffs) do
        local b = rowBtn(r, j); b.buff = buff
        b.tex:SetTexture(ns.spellTex(buff))
        b:ClearAllPoints(); b:SetPoint("LEFT", r, "LEFT", NAMEW + (j - 1) * (ICON + 4), 0)
        paint(b, has(DB, who, buff)); b:Show()
      end
      for j = #buffs + 1, #r.btns do r.btns[j]:Hide() end
      r:Show()
    end
  end
  for i = n + 1, #rows do rows[i]:Hide() end
  local cols = math.max(1, math.ceil(n / perCol))
  f:SetSize(cols * colW + 18, math.min(n, perCol) * ROWH + 8)
  placeSide(DB)
  f:Show()
end

function ns.toggleUI()
  local DB = getDB(); if not DB then return end
  DB.sideHidden = not DB.sideHidden
  ns.say(DB.sideHidden and "sidebar hidden (/pb to show)" or "sidebar shown (in a party or raid)")
  ns.uiRefresh()
end

-- extra buff columns: /pb col Mark of the Wild  (toggle a column on/off)
function ns.toggleColumn(name)
  local DB = getDB(); if not (DB and type(name) == "string") then return end
  local list = sideBuffs(DB); name = ns.properBuff(name)
  for i = #list, 1, -1 do if list[i] == name then table.remove(list, i); ns.say("column removed: " .. name); return ns.uiRefresh() end end
  table.insert(list, name); ns.say("column added: " .. name); ns.uiRefresh()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() C_Timer.After(1, ns.uiRefresh) end)

-- /pb raid: show/hide the sidebar while in a raid (default shown)
function ns.toggleRaid()
  local DB = getDB(); if not DB then return end
  DB.noRaid = not DB.noRaid
  ns.say(DB.noRaid and "raid view OFF (party only)" or "raid view ON")
  ns.uiRefresh()
end
