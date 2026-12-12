-- Reads the learned recipes from the open profession window into
-- WowAltCrafterDB.recipes[character][profession]. The game only exposes a profession's recipe
-- list while its window is open, so each profession has to be opened once per crafter (and
-- again after learning recipes; the window does that update by itself while it is open).
local _, ns = ...

local Recipes = {}
ns.Recipes = Recipes

-- GetRecipeInfo().relativeDifficulty → the colour the profession window shows.
local DIFFICULTY = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }

--- The open profession's name and skill level, or nil.
function Recipes.CurrentProfession(tradeSkill)
    local info = tradeSkill.GetChildProfessionInfo and tradeSkill.GetChildProfessionInfo()
    if not (info and info.professionName and info.professionName ~= "") then
        info = tradeSkill.GetBaseProfessionInfo()
    end
    if not info then
        return nil
    end
    local name = info.parentProfessionName or info.professionName
    if not name or name == "" then
        return nil
    end
    return name, info.skillLevel
end

local function readReagents(tradeSkill, recipeID)
    local reagents = {}
    local schematic = tradeSkill.GetRecipeSchematic(recipeID, false)
    for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagents and slot.reagents[1]
        if reagent and reagent.itemID then
            reagents[#reagents + 1] = { itemID = reagent.itemID, count = slot.quantityRequired or 1 }
        end
    end
    return reagents
end

local function readOutput(tradeSkill, recipeID)
    -- pcall: this can fail for recipes that make no item.
    local ok, output = pcall(tradeSkill.GetRecipeOutputItemData, recipeID)
    if ok and type(output) == "table" and output.itemID then
        return output.itemID, output.hyperlink
    end
end

--- Save the open profession's item-making recipes. Returns the number saved, or nil and a reason.
function Recipes.Scan()
    local tradeSkill = C_TradeSkillUI
    if not ns.db then
        return nil, "saved data isn't loaded yet"
    end
    if not (tradeSkill and tradeSkill.IsTradeSkillReady and tradeSkill.IsTradeSkillReady()) then
        return nil, "open a profession window first"
    end
    if tradeSkill.IsTradeSkillLinked and tradeSkill.IsTradeSkillLinked() then
        return nil, "this is someone else's profession (linked in chat)"
    end
    local key = ns.CharacterKey()
    local profession, skill = Recipes.CurrentProfession(tradeSkill)
    if not key or not profession then
        return nil, "couldn't tell which character or profession this is"
    end

    local recipes, count = {}, 0
    for _, recipeID in ipairs(tradeSkill.GetAllRecipeIDs() or {}) do
        -- GetAllRecipeIDs also lists every recipe the character hasn't learned, from any source
        -- (547 for Leatherworking), with no source or required skill on Forever; trainer
        -- recipes come from the trainer window instead (Trainer.lua).
        local info = tradeSkill.GetRecipeInfo(recipeID)
        local itemID, link
        if info and info.learned then
            itemID, link = readOutput(tradeSkill, recipeID)
        end
        if itemID then -- gear comes from item-making recipes; enchants etc. are out of scope
            recipes[recipeID] = {
                name = info.name,
                itemID = itemID,
                link = link,
                difficulty = DIFFICULTY[info.relativeDifficulty],
                reagents = readReagents(tradeSkill, recipeID),
            }
            count = count + 1
        end
    end

    ns.db.recipes[key] = ns.db.recipes[key] or {}
    ns.db.recipes[key][profession] = { skill = skill, scanned = time(), recipes = recipes }
    ns.Notify("recipes")
    return count, profession
end

-- Select and scroll to a recipe in the open profession window's own list. Returns false if the
-- window isn't showing a list with that recipe in it (closed, other profession, filtered out).
local function selectInList(tradeSkill, professionsFrame, recipeID)
    local page = professionsFrame and professionsFrame.CraftingPage
    local info = page and page:IsVisible() and tradeSkill.GetRecipeInfo(recipeID)
    if not info then
        return false
    end
    local node = page.RecipeList:SelectRecipe(info, false)
    if not node then
        return false
    end
    page.RecipeList.ScrollBox:ScrollToElementData(node)
    return true
end

--- Show a recipe in the profession window. Returns whether the game accepted the request.
-- The list is tried first because OpenRecipe only asks: the window may put the answer off until
-- its next list update, so clicks did nothing the first time it was opened (reported 2026-12-12).
function Recipes.Select(tradeSkill, professionsFrame, recipeID)
    -- pcall: the list is Blizzard's internal UI code and may change with a patch.
    local ok, selected = pcall(selectInList, tradeSkill, professionsFrame, recipeID)
    if ok and selected then
        return true
    end
    -- pcall: OpenRecipe errors if the recipe's profession isn't the one open.
    return tradeSkill.OpenRecipe ~= nil and (pcall(tradeSkill.OpenRecipe, recipeID))
end

-- The window fires several updates while it loads and filters, so scan once things settle.
local pending = false
local function ScheduleScan()
    if pending then
        return
    end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        Recipes.Scan()
    end)
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED" }) do
    -- pcall: registering an event this client doesn't have is an error, and Forever's event
    -- list isn't documented.
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", ScheduleScan)

ns.RegisterCommand("scan", "save the open profession's recipes now (also happens automatically)", function()
    local count, detail = Recipes.Scan()
    if count then
        ns.Print(("saved %d item recipes for %s (written to disk on /reload or logout)"):format(count, detail))
    else
        ns.Print("no scan:", detail)
    end
end)
