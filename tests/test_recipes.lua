-- Tests for Recipes.Select: jumping to a recipe in the profession window.
-- Run from the repo root: lua5.1 tests/test_recipes.lua
local t = dofile("tests/harness.lua")

-- Recipes.lua creates its event frame on load; rawset keeps the stub out of luacheck's globals.
local stubFrame = { RegisterEvent = function() end, SetScript = function() end }
rawset(_G, "CreateFrame", function()
    return stubFrame
end)
local ns = t.load("WowAltCrafter/Recipes.lua", { RegisterCommand = function() end })
local Select = ns.Recipes.Select

-- A profession window listing recipe 10, and a log of what was asked of it and of OpenRecipe.
local function setup(visible)
    local log = {}
    local tradeSkill = {
        GetRecipeInfo = function(recipeID)
            return { recipeID = recipeID }
        end,
        OpenRecipe = function(recipeID)
            log.opened = recipeID
        end,
    }
    local list = { ScrollBox = {} }
    function list.SelectRecipe(_, info)
        if info.recipeID == 10 then
            log.selected = info.recipeID
            return "node10"
        end
    end
    function list.ScrollBox.ScrollToElementData(_, node)
        log.scrolled = node
    end
    local page = { RecipeList = list }
    function page.IsVisible()
        return visible
    end
    return tradeSkill, { CraftingPage = page }, log
end

t.test("selects and scrolls the open list without waiting on OpenRecipe", function()
    local tradeSkill, window, log = setup(true)
    assert(Select(tradeSkill, window, 10) == true)
    assert(log.selected == 10 and log.scrolled == "node10" and log.opened == nil)
end)

t.test("falls back to OpenRecipe when the list doesn't have the recipe", function()
    local tradeSkill, window, log = setup(true)
    assert(Select(tradeSkill, window, 11) == true)
    assert(log.opened == 11 and log.scrolled == nil)
end)

t.test("falls back to OpenRecipe when the window is closed or not loaded", function()
    local tradeSkill, window, log = setup(false)
    assert(Select(tradeSkill, window, 10) == true)
    assert(log.opened == 10 and log.selected == nil)
    log.opened = nil
    assert(Select(tradeSkill, nil, 10) == true)
    assert(log.opened == 10)
end)

t.test("falls back to OpenRecipe when Blizzard's list code errors", function()
    local tradeSkill, window, log = setup(true)
    window.CraftingPage.RecipeList.SelectRecipe = nil
    assert(Select(tradeSkill, window, 10) == true)
    assert(log.opened == 10)
end)

t.test("reports failure when OpenRecipe errors or is missing", function()
    local tradeSkill = setup(true)
    tradeSkill.OpenRecipe = error
    assert(Select(tradeSkill, nil, 10) == false)
    tradeSkill.OpenRecipe = nil
    assert(Select(tradeSkill, nil, 10) == false)
end)

t.finish()
