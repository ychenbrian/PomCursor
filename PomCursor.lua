local _, ns = ...
local L = ns.L

-- Everything is set in game: Options > AddOns > PomCursor, or /pom
-- preview: show the grey icon for the last N seconds of the cooldown
-- hold: hide the icon N seconds after the spell is ready, 0 = keep showing it
local DEFAULTS = { size = 32, x = 24, y = 24, gap = 8, preview = 3, hold = 0 }

local POM_ID, POM_CD = 401859, 10
local isKnown = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
local db
local state = {}   -- [tracker] = { name, icon, known, castID, startedAt, readyAt, testing }
local icons = {}
local panel   -- canvas shown inside the game's own settings window

local function StyleIcon(f)
    f:SetSize(db.size, db.size)
    f.glow:SetSize(db.size * 1.9, db.size * 1.9)
    f.text:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(db.size * 0.6)), "OUTLINE")
end

local function Say(msg) print("|cffffd34dPomCursor|r: " .. msg) end
local function Secret(v) return issecretvalue and issecretvalue(v) end

local function GetIcon(i)
    if icons[i] then return icons[i] end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("TOOLTIP")
    f:Hide()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.glow = f:CreateTexture(nil, "OVERLAY")
    f.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    f.glow:SetBlendMode("ADD")
    f.glow:SetVertexColor(1, 0.85, 0.3)
    f.glow:SetPoint("CENTER")
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetPoint("CENTER")
    StyleIcon(f)
    icons[i] = f
    return f
end

-- Calls func(item) for every castable spell the player has learned
local function EachLearnedSpell(func)
    if not (C_SpellBook and C_SpellBook.GetSpellBookItemInfo and Enum.SpellBookItemType) then return end
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if info and not info.offSpecID then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
                if item and item.itemType == Enum.SpellBookItemType.Spell and item.spellID
                    and not item.isPassive and not item.isOffSpec then
                    func(item)
                end
            end
        end
    end
end

-- Pick up a cooldown that is already running, for example after a reload
local function Resume(t, s, spellID)
    local info = C_Spell.GetSpellCooldown(spellID)
    if not info or not info.isActive or info.isEnabled == false then return end
    if Secret(info.startTime) or Secret(info.duration) or info.duration <= 2 then return end
    s.castID, s.learned = spellID, true
    s.startedAt = info.startTime + info.duration - t.cd
end

-- Spells are matched by name so that every rank counts as the same spell
local function Refresh()
    if not db then return end
    local learned = {}
    EachLearnedSpell(function(item) learned[item.name] = true end)
    for _, t in ipairs(db.spells) do
        local s = state[t] or {}
        state[t] = s
        local base = C_Spell.GetSpellInfo(t.id)
        s.name = base and base.name or s.name
        s.icon = base and base.iconID or s.icon
        local current = s.name and C_Spell.GetSpellInfo(s.name)
        s.known = isKnown(t.id) or (s.name and learned[s.name])
            or (current and isKnown(current.spellID)) or false
        if s.known and not s.startedAt then Resume(t, s, current and current.spellID or t.id) end
    end
end

local function Remaining(t, s, now)
    if not s.startedAt then return 0 end
    local elapsed = now - s.startedAt
    if not s.testing and s.castID and elapsed > 1 then
        local info = C_Spell.GetSpellCooldown(s.castID)
        if info then
            -- isEnabled and isActive stay readable in combat
            if info.isEnabled == false then
                s.startedAt = now   -- cooldown only starts once the buff is used
                return t.cd
            elseif info.isActive == false then
                elapsed = t.cd      -- cooldown was reset or is shorter
            elseif not s.learned and not t.fixed and not Secret(info.duration)
                and info.duration and info.duration > 2 then
                t.cd = info.duration -- real value, including talents
                s.learned = true
            end
        end
    end
    if elapsed >= t.cd then
        s.startedAt, s.testing, s.readyAt = nil, false, now
        return 0
    end
    return t.cd - elapsed
end

local RegisterPanel   -- defined below

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
    if not db then return end
    local now, shown = GetTime(), 0
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    local configuring = panel and panel:IsVisible()
    local visible = configuring or not db.combatOnly or InCombatLockdown()

    for _, t in ipairs(db.spells) do
        local s = state[t]
        if s then
            local left = Remaining(t, s, now)
            s.left = left
            local expired = left <= 0 and db.hold > 0 and not configuring
                and (not s.readyAt or now - s.readyAt > db.hold)
            if (s.testing or ((s.known or configuring) and visible)) and left <= db.preview and not expired then
                shown = shown + 1
                local f = GetIcon(shown)
                f:ClearAllPoints()
                f:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
                    x / scale + db.x + (shown - 1) * (db.size + db.gap), y / scale + db.y)
                f.icon:SetTexture(s.icon)
                f.icon:SetDesaturated(left > 0)
                if left > 0 then
                    f.glow:Hide()
                    f.text:SetText(math.ceil(left))
                else
                    f.text:SetText("")
                    f.glow:SetAlpha(0.65 + 0.35 * math.sin(now * 5))
                    f.glow:Show()
                end
                f:Show()
            end
        end
    end
    for i = shown + 1, #icons do icons[i]:Hide() end
end)

driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("SPELLS_CHANGED")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")   -- cooldown times are readable again after combat
driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
driver:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not db or Secret(spellID) then return end
        local info = C_Spell.GetSpellInfo(spellID)
        for _, t in ipairs(db.spells) do
            local s = state[t]
            if s and (t.id == spellID or (info and info.name == s.name)) then
                s.castID, s.startedAt, s.testing, s.learned = spellID, GetTime(), false, false
            end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        PomCursorDB = PomCursorDB or {}
        PomCursorDB.language = PomCursorDB.language or "enUS"
        ns.SetLanguage(PomCursorDB.language)
        PomCursorCharDB = PomCursorCharDB or {}
        db = PomCursorCharDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        if not db.spells then
            db.spells = {}
            local _, class = UnitClass("player")
            if class == "PRIEST" then
                db.spells[1] = { id = POM_ID, cd = POM_CD }
            end
        end
        RegisterPanel()
        if not PomCursorDB.welcomed then
            PomCursorDB.welcomed = true
            Say(L.WELCOME)
        end
    end
    Refresh()
end)

-- Accepts a spell name, a spell ID or a spell link
local function FindSpell(text)
    local id = text:match("|Hspell:(%d+)") or text:match("^(%d+)$")
    if id and #id > 9 then return end   -- too large for a spell ID
    return C_Spell.GetSpellInfo(tonumber(id) or text)
end

local function FindTracker(id, name)
    for i, t in ipairs(db.spells) do
        if t.id == id or (name and state[t] and state[t].name == name) then return i, t end
    end
end

local function Seconds(cd) return string.format("%g", cd) end
local function NameOf(t) return state[t] and state[t].name or tostring(t.id) end

-- Add and Remove return success and a message for the user.
-- Adding a spell that is already tracked updates its cooldown.
local function Add(text, cdText)
    text, cdText = strtrim(text), strtrim(cdText)
    local info = text ~= "" and FindSpell(text)
    if not info then return false, L.NOT_FOUND end

    local cd
    local fixed = cdText ~= ""
    if fixed then
        cdText = cdText:gsub(",", ".")
        cd = cdText:match("^%d+%.?%d*$") and tonumber(cdText)
        if not cd or cd <= 0 then return false, L.BAD_CD end
    else
        local ms = GetSpellBaseCooldown and GetSpellBaseCooldown(info.spellID)
        if ms and not Secret(ms) and ms > 0 then cd = ms / 1000 end
        if not cd and info.spellID == POM_ID then cd = POM_CD end
        if not cd then return false, L.NEED_CD:format(info.name) end
    end

    local _, t = FindTracker(info.spellID, info.name)
    if not t then
        t = { id = info.spellID, added = true }
        table.insert(db.spells, t)
    end
    t.cd, t.fixed = cd, fixed
    Refresh()
    return true, L.ADDED:format(info.name, Seconds(cd))
end

-- Learned spells that have a cooldown and are not tracked yet, sorted by name
local function SpellChoices()
    local byName, choices = {}, {}
    EachLearnedSpell(function(item)
        if FindTracker(item.spellID, item.name) then return end
        local ms = GetSpellBaseCooldown and GetSpellBaseCooldown(item.spellID)
        if ms and not Secret(ms) and ms > 0 then
            if not byName[item.name] then table.insert(choices, item.name) end
            byName[item.name] = { id = item.spellID, icon = item.iconID, cd = ms / 1000 }
        end
    end)
    table.sort(choices)
    for i, name in ipairs(choices) do
        local c = byName[name]
        c.name = name
        choices[i] = c
    end
    return choices
end

local function AddPom()
    if not FindTracker(POM_ID) then
        table.insert(db.spells, { id = POM_ID, cd = POM_CD })
        Refresh()
    end
    local _, t = FindTracker(POM_ID)
    return true, L.ADDED:format(NameOf(t), Seconds(t.cd))
end

local function Remove(t)
    for i, other in ipairs(db.spells) do
        if other == t then
            local name = NameOf(t)
            table.remove(db.spells, i)
            state[t] = nil
            return true, L.REMOVED:format(name)
        end
    end
end

local function StartTest()
    for _, t in ipairs(db.spells) do
        local s = state[t]
        -- start 2s before the icon shows, so long cooldowns are quick to test
        s.startedAt, s.testing = GetTime() - math.max(0, t.cd - db.preview - 2), true
    end
    if #db.spells == 0 then return false, L.EMPTY end
    return true, L.TEST_STARTED
end

-- Settings page
local SLIDERS = {
    { key = "size", label = "SIZE", min = 16, max = 96 },
    { key = "gap", label = "GAP", min = 0, max = 40 },
    { key = "x", label = "OFFSET_X", min = -200, max = 200 },
    { key = "y", label = "OFFSET_Y", min = -200, max = 200 },
    { key = "preview", label = "PREVIEW", min = 0, max = 10 },
    { key = "hold", label = "HOLD", min = 0, max = 30 },
}
local COLUMN, ROW = 285, 28

local function BuildPanel(p)
    local texts = {}   -- functions that set every translated text again
    local sliders, rows = {}, {}
    local RefreshList

    local function Label(parent, key, font)
        local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        if key then table.insert(texts, function() fs:SetText(L[key]) end) end
        return fs
    end

    local function Button(parent, getText, onClick)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetHeight(24)
        b:SetScript("OnClick", onClick)
        b.Update = function()
            b:SetText(getText())
            b:SetWidth(math.max(80, b:GetFontString():GetStringWidth() + 28))
        end
        return b
    end

    local message = Label(p)
    message:SetPoint("TOPLEFT", 10, -308)
    message:SetPoint("RIGHT", -10, 0)
    local function Report(ok, text)
        message:SetText(text or "")
        if ok then message:SetTextColor(0.4, 1, 0.4) else message:SetTextColor(1, 0.4, 0.4) end
        RefreshList()
        return ok
    end

    -- Title and language
    local title = Label(p, nil, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 10, -14)
    title:SetText("PomCursor")

    local language = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
    language:SetPoint("TOPRIGHT", -10, -8)
    language:SetWidth(170)
    local languageLabel = Label(p, "LANGUAGE")
    languageLabel:SetPoint("RIGHT", language, "LEFT", -10, 0)

    local function RefreshTexts()
        for _, update in ipairs(texts) do update() end
        language:GenerateMenu()
        RefreshList()
    end

    language:SetupMenu(function(_, root)
        local function IsSelected(code) return PomCursorDB.language == code end
        local function Select(code)
            PomCursorDB.language = code
            ns.SetLanguage(code)
            message:SetText("")
            C_Timer.After(0, RefreshTexts)   -- after the menu has finished its click
        end
        root:CreateRadio(L.LANGUAGE_AUTO, IsSelected, Select, "auto")
        for _, lang in ipairs(ns.LANGUAGES) do
            root:CreateRadio(lang[2], IsSelected, Select, lang[1])
        end
    end)

    -- Sliders, two per row
    for i, o in ipairs(SLIDERS) do
        local left = 10 + ((i - 1) % 2) * (COLUMN + 30)
        local top = -52 - math.floor((i - 1) / 2) * 46
        local value = Label(p, nil, "GameFontNormal")
        value:SetPoint("TOPRIGHT", p, "TOPLEFT", left + COLUMN, top)
        local label = Label(p, o.label)
        label:SetPoint("TOPLEFT", left, top)
        label:SetWidth(COLUMN - 40)

        local sl = CreateFrame("Slider", nil, p)
        sl:SetOrientation("HORIZONTAL")
        sl:SetPoint("TOPLEFT", left, top - 18)
        sl:SetSize(COLUMN, 16)
        sl:EnableMouse(true)
        local track = sl:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT")
        track:SetPoint("RIGHT")
        track:SetHeight(4)
        track:SetColorTexture(0.35, 0.35, 0.4, 1)
        sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        sl:SetMinMaxValues(o.min, o.max)
        sl:SetValueStep(1)
        sl:SetObeyStepOnDrag(true)
        sl:SetValue(db[o.key])
        value:SetText(db[o.key])
        sl:SetScript("OnValueChanged", function(_, v)
            v = math.floor(v + 0.5)
            db[o.key] = v
            value:SetText(v)
            for _, f in ipairs(icons) do StyleIcon(f) end
        end)
        sl:EnableMouseWheel(true)
        sl:SetScript("OnMouseWheel", function(self, delta) self:SetValue(db[o.key] + delta) end)
        sliders[o.key] = sl
    end

    local function ResetLayout()
        for k, v in pairs(DEFAULTS) do sliders[k]:SetValue(v) end
    end
    p.OnDefault = ResetLayout   -- the "Defaults" button of the settings window

    -- Combat only, test, reset
    local combat = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    combat:SetPoint("TOPLEFT", 6, -190)
    combat:SetSize(26, 26)
    combat:SetChecked(db.combatOnly)
    combat:SetScript("OnClick", function(self) db.combatOnly = self:GetChecked() and true or false end)
    local combatLabel = Label(p, "COMBAT_ONLY")
    combatLabel:SetPoint("LEFT", combat, "RIGHT", 4, 0)

    local reset = Button(p, function() return L.RESET end, ResetLayout)
    reset:SetPoint("TOPRIGHT", -10, -191)
    local test = Button(p, function() return L.TEST end, function() Report(StartTest()) end)
    test:SetPoint("RIGHT", reset, "LEFT", -8, 0)

    -- Add a spell
    local header = Label(p, "SPELLS", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", 10, -232)

    local nameBox = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    nameBox:SetPoint("TOPLEFT", 16, -276)
    nameBox:SetSize(190, 22)
    nameBox:SetAutoFocus(false)
    local nameLabel = Label(p, "SPELL_INPUT", "GameFontHighlightSmall")
    nameLabel:SetPoint("BOTTOMLEFT", nameBox, "TOPLEFT", -4, 3)

    local cdBox = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    cdBox:SetPoint("LEFT", nameBox, "RIGHT", 18, 0)
    cdBox:SetSize(100, 22)
    cdBox:SetAutoFocus(false)
    local cdLabel = Label(p, "CD_INPUT", "GameFontHighlightSmall")
    cdLabel:SetPoint("BOTTOMLEFT", cdBox, "TOPLEFT", -4, 3)

    local function Submit()
        if Report(Add(nameBox:GetText(), cdBox:GetText())) then
            nameBox:SetText("")
            cdBox:SetText("")
            nameBox:ClearFocus()
            cdBox:ClearFocus()
        end
    end
    for box, other in pairs({ [nameBox] = cdBox, [cdBox] = nameBox }) do
        box:SetScript("OnEnterPressed", Submit)
        box:SetScript("OnTabPressed", function() other:SetFocus() end)
        box:SetScript("OnEscapePressed", box.ClearFocus)
    end

    local add = Button(p, function() return L.ADD end, Submit)
    add:SetPoint("LEFT", cdBox, "RIGHT", 10, 0)
    for _, b in ipairs({ reset, test, add }) do table.insert(texts, b.Update) end

    -- Pick a spell from the spellbook
    local picker = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
    picker:SetPoint("TOPRIGHT", -10, -226)
    picker:SetWidth(230)
    picker:SetupMenu(function(_, root)
        root:SetScrollMode(400)
        local choices = SpellChoices()
        if #choices == 0 then root:CreateTitle(L.NO_CHOICES) end
        for _, c in ipairs(choices) do
            root:CreateButton(("|T%s:16|t %s (%s)"):format(c.icon, c.name, L.SECONDS:format(Seconds(c.cd))),
                function() Report(Add(tostring(c.id), "")) end)
        end
    end)
    table.insert(texts, function() picker:SetDefaultText(L.PICK) end)

    -- One-click button for Prayer of Mending, priests only
    local pom
    local _, class = UnitClass("player")
    if class == "PRIEST" then
        pom = Button(p, function()
            local info = C_Spell.GetSpellInfo(POM_ID)
            return "+ " .. (info and info.name or "Prayer of Mending")
        end, function() Report(AddPom()) end)
        pom:SetPoint("LEFT", add, "RIGHT", 8, 0)
    end

    -- List of tracked spells
    local scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -330)
    scroll:SetPoint("BOTTOMRIGHT", -32, 10)
    local list = CreateFrame("Frame", nil, scroll)
    list:SetSize(570, ROW)
    scroll:SetScrollChild(list)
    local empty = Label(list, "EMPTY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 4, -8)

    local function GetRow(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, list)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        row:SetSize(570, ROW)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT", 4, 0)
        row.icon:SetSize(22, 22)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        row.name = Label(row)
        row.name:SetPoint("LEFT", 34, 0)
        row.name:SetWidth(220)
        row.cd = Label(row, nil, "GameFontNormal")
        row.cd:SetPoint("LEFT", 264, 0)
        row.cd:SetWidth(70)
        row.status = Label(row)
        row.status:SetPoint("LEFT", 340, 0)
        row.status:SetWidth(110)
        row.delete = Button(row, function() return L.DELETE end, function() Report(Remove(row.tracker)) end)
        row.delete:SetPoint("RIGHT", -4, 0)
        rows[i] = row
        return row
    end

    local function UpdateStatus()
        for i, t in ipairs(db.spells) do
            local row, s = rows[i], state[t]
            if row and s then
                row.icon:SetTexture(s.icon or 134400)   -- question mark
                row.name:SetText(NameOf(t))
                row.cd:SetText(L.SECONDS:format(Seconds(t.cd)))
                local left = s.left or 0
                if left > 0 then
                    row.status:SetText(L.SECONDS:format(math.ceil(left)))
                    row.status:SetTextColor(1, 0.82, 0)
                elseif s.known then
                    row.status:SetText(L.READY)
                    row.status:SetTextColor(0.4, 1, 0.4)
                else
                    row.status:SetText(L.NOT_LEARNED)
                    row.status:SetTextColor(0.6, 0.6, 0.6)
                end
            end
        end
    end

    function RefreshList()
        for i, t in ipairs(db.spells) do
            local row = GetRow(i)
            row.tracker = t
            row.delete.Update()
            row:Show()
        end
        for i = #db.spells + 1, #rows do rows[i]:Hide() end
        list:SetHeight(math.max(1, #db.spells) * ROW)
        empty:SetShown(#db.spells == 0)
        if pom then
            pom.Update()
            pom:SetEnabled(not FindTracker(POM_ID))
        end
        UpdateStatus()
    end

    local wait = 0
    p:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.2
        UpdateStatus()
    end)
    p:SetScript("OnShow", function()
        message:SetText("")
        RefreshTexts()
    end)
    RefreshTexts()
end

local category

function RegisterPanel()
    panel = CreateFrame("Frame")
    panel:Hide()
    panel:SetScript("OnShow", BuildPanel)   -- built on first use, then replaced
    category = Settings.RegisterCanvasLayoutCategory(panel, "PomCursor")
    Settings.RegisterAddOnCategory(category)
end

SLASH_POMCURSOR1 = "/pom"
SlashCmdList.POMCURSOR = function()
    if not category then return end
    if InCombatLockdown() then Say(L.IN_COMBAT) return end
    Settings.OpenToCategory(category:GetID())
end
