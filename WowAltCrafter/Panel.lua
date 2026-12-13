-- The addon's one window: "craft gear for", the upgrades this crafter can make for its alts.
-- Docked to the right of the profession window while it is open (that profession only); /wac
-- shows it on its own for every profession this character has scanned. Clicking a row selects
-- the recipe in the profession window, so the next click is Create.
local _, ns = ...
local Data, Evaluator = ns.Data, ns.Evaluator

local WIDTH = 340
local ROW_WIDTH = WIDTH - 40
local HEADER_HEIGHT = 20
local DETAIL_TOP = 17 -- the detail line starts below the item name
local DETAIL_INDENT = 18
local ROW_GAP = 4 -- space below each item row
local STALE_DAYS = 3 -- snapshots older than this get their age shown
local DIFF_STATS = 3 -- stat changes shown per row

local panel = CreateFrame("Frame", "WowAltCrafterPanel", UIParent, "BackdropTemplate")
panel:SetSize(WIDTH, 480)
panel:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
panel:SetBackdropColor(0, 0, 0, 0.92)
panel:EnableMouse(true)
panel:SetMovable(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", function(self)
    if not self.docked then
        self:StartMoving()
    end
end)
panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
panel:Hide()

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 12, -10)
title:SetPoint("RIGHT", -30, 0)
title:SetJustifyH("LEFT")

local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 0, 0)
close:SetScript("OnClick", function()
    if panel.docked then
        -- Remembered, so the panel stays out of the way until /wac brings it back.
        ns.db.settings.panelHidden = true
    end
    panel:Hide()
end)

local status = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
status:SetPoint("BOTTOMLEFT", 12, 10)
status:SetPoint("RIGHT", -12, 0)
status:SetJustifyH("LEFT")

local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 8, -30)
scroll:SetPoint("BOTTOMRIGHT", -28, 26)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(ROW_WIDTH, 1)
scroll:SetScrollChild(content)

local empty = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("TOPLEFT", 4, -8)
empty:SetWidth(ROW_WIDTH - 8)
empty:SetJustifyH("LEFT")

---------------------------------------------------------------- rows

local function money(copper)
    copper = tonumber(copper)
    if not copper then
        return nil
    end
    if GetCoinTextureString then
        return GetCoinTextureString(copper)
    end
    return ("%dg %ds %dc"):format(copper / 10000, copper / 100 % 100, copper % 100)
end

-- Where to learn a learn-next recipe, for its tooltip.
-- The Azeroth Commerce Authority vendor for a profession, on the crafter's side.
local function favorVendor(profession)
    local crafter = ns.db.characters[ns.CharacterKey()]
    local faction = crafter and crafter.faction or "Alliance"
    local name = (ns.MerchantFavor.vendors[faction] or {})[profession] or "the Azeroth Commerce Authority"
    return faction == "Alliance" and (name .. " (" .. ns.MerchantFavor.allianceZone .. ")") or name
end

local function learnSource(s)
    local learn = s.learn
    local text = ("Learn at skill %d from "):format(learn.skill or 0)
    if learn.source == "trainer" then
        local cost = money(learn.cost)
        return text .. "a trainer" .. (cost and (" for " .. cost) or "")
    end
    if learn.source == "favor" then
        local standing = learn.reputation and (", " .. learn.reputation .. " with the Azeroth Commerce Authority") or ""
        return ("%s%s for %d Merchant's Favor%s. Bind on pickup: only for the crafter (prices as of %s)."):format(
            text,
            favorVendor(s.profession),
            learn.favor,
            standing,
            ns.MerchantFavor.checked
        )
    end
    local where = {}
    for _, vendor in ipairs(learn.vendors or {}) do
        where[#where + 1] = vendor[1] .. (vendor[2] and (" (" .. vendor[2] .. ")") or "")
    end
    return text .. "a pattern sold by " .. (#where > 0 and table.concat(where, ", ") or "a vendor")
end

local function hideTooltips()
    GameTooltip:Hide()
    if ShoppingTooltip1 then
        ShoppingTooltip1:Hide()
    end
end

-- Item tooltip, with the alt's current item beside it for comparison.
-- Cloth (and bolts) count as on hand when the player says so; thread shares cloth's item class
-- but has to be bought, so it never does. Rare cloth like Mooncloth is assumed too.
local ITEM_CLASS_TRADE_GOODS, TRADE_GOODS_CLOTH = 7, 5
local function isCloth(itemID)
    local item = ns.db.settings.assumeCloth and ns.Items.Describe(itemID)
    return item
        and item.classID == ITEM_CLASS_TRADE_GOODS
        and item.subclassID == TRADE_GOODS_CLOTH
        and not item.name:find("Thread")
end

local function wornInSlot(slot)
    return GetInventoryItemID("player", slot)
end

-- GetItemCount includes what the character is wearing, which isn't available to send to an alt
-- or craft with, so those copies are taken off.
local function countInBags(itemID, includeBank)
    return ns.Shopping.Unworn(itemID, C_Item.GetItemCount(itemID, includeBank), Data.GEAR_SLOTS, wornInSlot)
end

local function countInBagsAndBank(itemID)
    return countInBags(itemID, true)
end

-- A character header's tooltip: the mats to craft everything listed for that character once.
local function showShopping(row)
    local shopping = row.shopping
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(("Mats to make each item above for %s once"):format(shopping.character), 1, 1, 1)
    for _, entry in ipairs(shopping.list) do
        local item = ns.Items.Describe(entry.itemID)
        local name = item and item.name or ("item " .. entry.itemID)
        local amounts
        if entry.assumed then
            amounts = ("|cff999999%d (cloth, assumed on hand)|r"):format(entry.need)
        elseif entry.missing > 0 then
            amounts = ("need %d, have %d: |cffff5555%d short|r"):format(entry.need, entry.have, entry.missing)
        else
            amounts = ("need %d, have %d |cff33ff33ok|r"):format(entry.need, entry.have)
        end
        GameTooltip:AddDoubleLine(name, amounts, 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:AddLine("Counts bags and bank. /wac cloth: treat cloth as on hand (on/off).", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function showTooltip(row)
    if row.shopping then
        showShopping(row)
        return
    end
    local s = row.suggestion
    if not s then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(s.item.link)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("For %s: %s"):format(s.character, row.detail:GetText() or ""), 0.4, 0.8, 1, true)
    if s.learn then
        GameTooltip:AddLine(learnSource(s), 1, 0.82, 0, true)
    end
    GameTooltip:Show()
    if s.current and ShoppingTooltip1 then
        ShoppingTooltip1:SetOwner(GameTooltip, "ANCHOR_NONE")
        ShoppingTooltip1:ClearAllPoints()
        ShoppingTooltip1:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 4, 0)
        ShoppingTooltip1:SetHyperlink(s.current.link)
        ShoppingTooltip1:Show()
    end
end

local function selectRecipe(row)
    local s = row.suggestion
    if not s or s.learn then -- nothing to select for a recipe not learned yet
        return
    end
    if not ns.Recipes.Select(C_TradeSkillUI, ProfessionsFrame, s.recipeID) then
        ns.Print(("open %s to make %s"):format(s.profession or "the profession", s.item.name))
    end
end

local rows = {}

local function getRow(index)
    local row = rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, content)
    row:SetWidth(ROW_WIDTH)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.title:SetPoint("TOPLEFT", 4, -3)
    row.title:SetPoint("RIGHT", -44, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false) -- long names are cut off rather than running into the next line
    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.right:SetPoint("TOPRIGHT", -4, -4)
    row.right:SetJustifyH("RIGHT")
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.detail:SetPoint("TOPLEFT", DETAIL_INDENT, -DETAIL_TOP)
    -- A fixed width (not a right anchor) so GetStringHeight knows where the text wraps.
    row.detail:SetWidth(ROW_WIDTH - DETAIL_INDENT - 4)
    row.detail:SetJustifyH("LEFT")
    -- Rows already made (the item is in the crafter's bags or bank) are greyed with a stamp.
    row.stamp = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    row.stamp:SetPoint("CENTER", 20, 0)
    row.stamp:SetText("CRAFTED")
    row.stamp:SetTextColor(0.2, 1, 0.2, 0.85)
    -- Notes (e.g. "talk to a trainer") are full sentences: they wrap rather than being cut off.
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.note:SetPoint("TOPLEFT", 4, -3)
    row.note:SetWidth(ROW_WIDTH - 8)
    row.note:SetJustifyH("LEFT")
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", hideTooltips)
    row:SetScript("OnClick", selectRecipe)
    rows[index] = row
    return row
end

local function characterLine(key, character)
    local text = ("%s (%d %s)"):format(key, character.level, character.class or "?")
    local days = math.floor((time() - (character.updated or 0)) / 86400)
    if days >= STALE_DAYS then
        text = text .. ("  |cff999999snapshot %d days old|r"):format(days)
    end
    return text
end

-- How many the crafter can make with what's in its bags. Counted from the scanned reagents:
-- Forever's GetRecipeInfo leaves numAvailable empty (seen 2026-12-10).
local function craftableText(s)
    local count = Evaluator.Craftable(s.reagents, countInBags)
    if not count then
        return ""
    end
    return count > 0 and ("|cff33ff33x%d|r"):format(count) or "|cff999999no mats|r"
end

-- Learn-next rows: the skill needed, green if the crafter has it.
local function skillText(s)
    local color = (s.crafterSkill or 0) >= (s.learn.skill or 0) and "|cff33ff33" or "|cffff5555"
    return ("%sskill %d|r"):format(color, s.learn.skill or 0)
end

local function itemDetail(s)
    local parts = { Evaluator.FormatDiff(s.diff, DIFF_STATS) }
    parts[#parts + 1] = "vs " .. (s.current and s.current.name or "empty")
    if s.wearableAt then
        parts[#parts + 1] = "|cffffcc00at " .. s.wearableAt .. "|r"
    end
    if s.learn and s.learn.source == "vendor" then
        parts[#parts + 1] = "(pattern)"
    elseif s.learn and s.learn.source == "favor" then
        parts[#parts + 1] = ("(%d favor%s)"):format(
            s.learn.favor,
            s.learn.reputation and (", " .. s.learn.reputation) or ""
        )
    end
    if not panel.docked and s.profession then
        parts[#parts + 1] = "(" .. s.profession .. ")"
    end
    return table.concat(parts, "  ")
end

local function qualityColor(quality)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    return color and color.hex or "|cffffffff"
end

-- The rows to show, in order: { text } for headers and notes, { suggestion } for items.
local function entries(craftable, learnable, notes, shopping)
    local out = {}
    local function addList(list, shoppingFor)
        local lastCharacter
        for _, s in ipairs(list) do
            if s.character ~= lastCharacter then
                lastCharacter = s.character
                out[#out + 1] = {
                    text = "|cff33ccff" .. characterLine(s.character, ns.db.characters[s.character]) .. "|r",
                    shopping = shoppingFor and shoppingFor[s.character],
                }
            end
            out[#out + 1] = { suggestion = s }
        end
    end
    addList(craftable, shopping)
    if #learnable > 0 or #notes > 0 then
        out[#out + 1] = { text = "|cffffd100Learn next|r" }
        for _, note in ipairs(notes) do
            out[#out + 1] = { note = note }
        end
        addList(learnable)
    end
    return out
end

-- The right side of a character header: are the mats for its rows all on hand?
local function shoppingSummary(shopping)
    if #shopping.list == 0 then
        return ""
    end
    if shopping.short == 0 then
        return "|cff33ff33mats ok|r"
    end
    return ("|cffff5555%d short|r"):format(shopping.short)
end

local function stripColors(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- An item row's texts: normal, or greyed out with a CRAFTED stamp when it's already made.
local function showItem(row, s)
    local name = ("%s  %s%s|r"):format(Data.SLOT_NAMES[s.slot], qualityColor(s.item.quality), s.item.name)
    local detail = itemDetail(s)
    if s.crafted then
        row.title:SetText(stripColors(name))
        row.title:SetTextColor(0.45, 0.45, 0.45)
        row.detail:SetText(stripColors(detail))
        row.detail:SetTextColor(0.35, 0.35, 0.35)
        row.right:SetText("")
    else
        row.title:SetText(name)
        row.title:SetTextColor(1, 1, 1)
        row.detail:SetText(detail)
        row.detail:SetTextColor(0.5, 0.5, 0.5)
        row.right:SetText(s.learn and skillText(s) or craftableText(s))
    end
end

local function layout(list)
    local y = 0
    for index, entry in ipairs(list) do
        local row = getRow(index)
        local s = entry.suggestion
        row.suggestion = s
        row.shopping = entry.shopping
        row.note:SetText(entry.note or "")
        row.stamp:SetShown(s ~= nil and s.crafted == true)
        if entry.note then
            row.title:SetText("")
            row.right:SetText("")
            row.detail:SetText("")
            row:SetHeight(row.note:GetStringHeight() + 3 + ROW_GAP)
        elseif s then
            showItem(row, s)
            -- Long details wrap; size the row to fit them so it doesn't overlap the next one.
            row:SetHeight(DETAIL_TOP + row.detail:GetStringHeight() + ROW_GAP)
        else
            row:SetHeight(HEADER_HEIGHT)
            row.title:SetTextColor(1, 1, 1)
            row.title:SetText(entry.text)
            row.right:SetText(entry.shopping and shoppingSummary(entry.shopping) or "")
            row.detail:SetText("")
        end
        row:SetPoint("TOPLEFT", 0, -y)
        row:Show()
        y = y + row:GetHeight()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    content:SetHeight(math.max(y, 1))
end

-- How far things attached to the profession window stick out past its right edge. Forever puts
-- the profession tabs (Professions1Tab, ...) there, and other addons add buttons too.
local function overhangRight()
    local frame = ProfessionsFrame
    local scale = frame:GetEffectiveScale()
    local edge = frame:GetRight()
    if not edge then
        return 0
    end
    local furthest = edge
    for _, child in ipairs({ frame:GetChildren() }) do
        local right = child ~= panel and child:IsShown() and child:GetRight()
        if right then
            furthest = math.max(furthest, right * child:GetEffectiveScale() / scale)
        end
    end
    return furthest - edge
end

local function placeDocked()
    local x = overhangRight() + 2
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", x, 0)
    panel:SetPoint("BOTTOMLEFT", ProfessionsFrame, "BOTTOMRIGHT", x, 0)
end

---------------------------------------------------------------- data

-- The profession scans to show: the open profession's when docked, else all of this
-- character's. Returns { [profession] = scan } and the professions' names.
local function scansToShow(crafterKey)
    local wanted = panel.docked and ns.Recipes.CurrentProfession(C_TradeSkillUI) or nil
    local scans, names = {}, {}
    for profession, scan in pairs(ns.db.recipes[crafterKey] or {}) do
        -- Only professions that make gear: Cooking, Mining, First Aid... have nothing to show.
        local gear = ns.Learnable.IsGearProfession(ns.RecipeData, profession)
        if gear and (not wanted or profession == wanted) then
            scans[profession] = scan
            names[#names + 1] = profession
        end
    end
    table.sort(names)
    return scans, table.concat(names, ", ")
end

local function emptyText(characters, crafterKey, professions, pending)
    if pending then
        return "Loading item data..."
    end
    if professions == "" then
        return "No professions scanned yet: open each profession window once on this character."
    end
    local others = 0
    for key in pairs(characters) do
        if key ~= crafterKey then
            others = others + 1
        end
    end
    if others == 0 then
        return "No other characters on this side saved yet: log in on each alt once so its gear is known."
    end
    return ("Nothing from %s would be an upgrade for your characters right now."):format(professions)
end

-- What the crafter can make now, across `scans`.
local function craftableSuggestions(scans, common)
    local recipes, professionOf = {}, {}
    for profession, scan in pairs(scans) do
        for recipeID, recipe in pairs(scan.recipes) do
            recipes[recipeID] = recipe
            professionOf[recipeID] = profession
        end
    end
    local args = { recipes = recipes }
    for k, v in pairs(common) do
        args[k] = v
    end
    local list, pending = Evaluator.Suggestions(args)
    for _, s in ipairs(list) do
        s.profession = professionOf[s.recipeID]
        s.reagents = recipes[s.recipeID].reagents
    end
    return list, pending
end

-- Recipes worth learning, per gear profession in `scans`, and notes on missing trainer data.
local function learnableSuggestions(scans, common, craftable)
    local list, pending, notes = {}, false, {}
    for profession, scan in pairs(scans) do
        if not ns.db.trainers[profession] then
            notes[#notes + 1] = ("Talk to a %s trainer once to list what it teaches."):format(profession)
        end
        local args = {
            profession = profession,
            learned = scan.recipes,
            trainer = ns.db.trainers[profession],
            recipeData = ns.RecipeData,
            vendors = ns.db.settings.vendorPatterns,
            merchantFavor = ns.MerchantFavor,
            favor = ns.db.settings.favorPatterns,
            craftable = craftable,
        }
        for k, v in pairs(common) do
            args[k] = v
        end
        local found, unknown = ns.Learnable.Suggestions(args)
        pending = pending or unknown
        for _, s in ipairs(found) do
            s.profession = profession
            s.crafterSkill = scan.skill
            list[#list + 1] = s
        end
    end
    table.sort(list, Evaluator.SuggestionOrder)
    table.sort(notes)
    return list, pending, notes
end

local function refresh()
    if not (panel:IsShown() and ns.db) then
        return
    end
    if panel.docked then
        placeDocked() -- the profession tabs can appear after the window opens
    end
    local crafterKey = ns.CharacterKey()
    local scans, professions = scansToShow(crafterKey)
    title:SetText("Craft gear for" .. (professions ~= "" and (" - " .. professions) or ""))
    local common = {
        characters = Evaluator.SameFaction(ns.db.characters, (UnitFactionGroup("player"))),
        crafterKey = crafterKey,
        describe = ns.Items.Describe,
        overrides = ns.db.weights,
        lookahead = ns.db.settings.lookahead,
    }
    local craftable, pending = craftableSuggestions(scans, common)
    local learnable, learnPending, notes = learnableSuggestions(scans, common, craftable)
    pending = pending or learnPending
    ns.Shopping.MarkCrafted(craftable, countInBagsAndBank)
    local byCharacter = {}
    for _, s in ipairs(craftable) do
        byCharacter[s.character] = byCharacter[s.character] or {}
        table.insert(byCharacter[s.character], s)
    end
    local shopping = {}
    for character, rowsFor in pairs(byCharacter) do
        local totals, short = ns.Shopping.Totals(rowsFor, countInBagsAndBank, isCloth)
        shopping[character] = { character = character, list = totals, short = short }
    end
    local list = entries(craftable, learnable, notes, shopping)
    layout(list)
    empty:SetText(
        #craftable == 0 and #learnable == 0 and emptyText(common.characters, crafterKey, professions, pending) or ""
    )
    empty:SetPoint("TOPLEFT", 4, -8 - content:GetHeight())
    status:SetText(pending and #list > 0 and "Loading item data - more may appear." or "")
end

-- Refreshing re-reads every recipe against every alt, so coalesce bursts of notifications.
local refreshQueued = false
local function queueRefresh()
    if refreshQueued then
        return
    end
    refreshQueued = true
    C_Timer.After(0.2, function()
        refreshQueued = false
        refresh()
    end)
end
-- Bags change as items are crafted and mats used up: "xN", "mats ok" and CRAFTED follow them.
local bagWatcher = CreateFrame("Frame")
bagWatcher:RegisterEvent("BAG_UPDATE_DELAYED")
bagWatcher:SetScript("OnEvent", function()
    if panel:IsShown() then
        queueRefresh()
    end
end)
for _, topic in ipairs({ "recipes", "characters", "items" }) do
    ns.Listen(topic, queueRefresh)
end

---------------------------------------------------------------- showing

local function dock()
    panel.docked = true
    panel:SetParent(ProfessionsFrame)
    placeDocked()
    panel:Show()
    queueRefresh()
end

local function showStandalone()
    panel.docked = false
    panel:SetParent(UIParent)
    panel:ClearAllPoints()
    panel:SetHeight(480)
    panel:SetPoint("CENTER")
    panel:Show()
    queueRefresh()
end

local function professionWindowOpen()
    return ProfessionsFrame and ProfessionsFrame:IsShown()
end

-- Is the open profession window one of this character's gear professions? Not for a profession
-- linked in chat (its recipes aren't this character's) or one that makes no gear.
local function gearProfessionOpen()
    local linked = C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked()
    local profession = ns.Recipes.CurrentProfession(C_TradeSkillUI)
    return professionWindowOpen()
        and not linked
        and profession ~= nil
        and ns.Learnable.IsGearProfession(ns.RecipeData, profession)
end

-- Dock beside the profession window while it shows a gear profession; switching to another tab
-- (Cooking, Mining...) hides the panel again.
local function followProfessionWindow()
    if gearProfessionOpen() and not ns.db.settings.panelHidden then
        if not (panel.docked and panel:IsShown()) then
            dock()
        end
    elseif panel.docked then
        panel:Hide()
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE" }) do
    -- pcall: registering an event this client doesn't have is an error.
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SKILL_CLOSE" then
        if panel.docked then
            panel:Hide()
        end
    else
        followProfessionWindow()
    end
end)

--- /wac: with a profession window open, bring the docked panel back (or hide it); otherwise
--- toggle the panel on its own for every scanned profession.
local function toggle()
    if gearProfessionOpen() then
        local show = not (panel:IsShown() and panel.docked)
        ns.db.settings.panelHidden = not show
        if show then
            dock()
        else
            panel:Hide()
        end
    elseif panel:IsShown() and not panel.docked then
        panel:Hide()
    else
        showStandalone()
    end
end

ns.RegisterCommand("show", "show or hide the craft-gear-for panel (also just /wac)", toggle)

ns.RegisterCommand("favor", "list Merchant's Favor patterns under Learn next (toggle; on by default)", function()
    ns.db.settings.favorPatterns = not ns.db.settings.favorPatterns
    ns.Print("Merchant's Favor patterns in Learn next:", ns.db.settings.favorPatterns and "on" or "off")
    queueRefresh()
end)

ns.RegisterCommand("cloth", "count cloth as on hand in the mats totals (toggle; on by default)", function()
    ns.db.settings.assumeCloth = not ns.db.settings.assumeCloth
    ns.Print("cloth assumed on hand:", ns.db.settings.assumeCloth and "on" or "off")
    queueRefresh()
end)

ns.RegisterCommand("vendors", "also list vendor patterns under Learn next (toggle)", function()
    ns.db.settings.vendorPatterns = not ns.db.settings.vendorPatterns
    ns.Print("vendor patterns in Learn next:", ns.db.settings.vendorPatterns and "on" or "off")
    queueRefresh()
end)
