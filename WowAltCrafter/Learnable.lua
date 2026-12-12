-- The "learn next" list: recipes a crafter hasn't learned whose item would be an upgrade for an
-- alt. Trainer recipes come from the in-game trainer scan (Trainer.lua), Merchant's Favor
-- patterns from MerchantFavorData.lua and gold vendor patterns from RecipeData.lua (each when the
-- player turns them on); drops and quests are never listed. No WoW API here,
-- so it is unit-tested outside the game (tests/test_learnable.lua).
local _, ns = ...
local Evaluator = ns.Evaluator

local Learnable = {}
ns.Learnable = Learnable

local function hasSource(pattern, source)
    for _, s in ipairs(pattern.sources or {}) do
        if s == source then
            return true
        end
    end
    return false
end

-- RecipeData's entry for a profession, found by its English name.
local function professionData(recipeData, profession)
    for _, data in pairs(recipeData and recipeData.professions or {}) do
        if data.name == profession then
            return data
        end
    end
end

--- Does RecipeData cover this profession (Blacksmithing, Leatherworking, Tailoring, Engineering)?
function Learnable.IsGearProfession(recipeData, profession)
    return professionData(recipeData, profession) ~= nil
end

--- Unlearned recipes for one profession, keyed by the item they make:
--- { itemID, source = "trainer" | "favor" | "vendor", skill, cost, favor, reputation, vendors }.
--- A trainer recipe wins over a Favor pattern, which wins over a gold vendor's. args: { profession,
--- learned (a scan's recipes table), trainer (db.trainers[profession] or nil), merchantFavor
--- (ns.MerchantFavor), favor (include Favor patterns), recipeData (ns.RecipeData), vendors
--- (include gold vendor patterns) }.
function Learnable.Recipes(args)
    local known = {}
    for _, recipe in pairs(args.learned or {}) do
        known[recipe.itemID] = true
    end
    local recipes = {}
    for itemID, taught in pairs(args.trainer and args.trainer.recipes or {}) do
        if not known[itemID] then
            recipes[itemID] = { itemID = itemID, source = "trainer", skill = taught.skill, cost = taught.cost }
        end
    end
    -- Favor patterns are "sold by a vendor" in RecipeData too, but for Favor, not gold: they are
    -- only ever listed as Favor patterns.
    local favorItems = args.merchantFavor and args.merchantFavor.items[args.profession] or {}
    if args.favor then
        for itemID, sold in pairs(favorItems) do
            if not known[itemID] and not recipes[itemID] then
                recipes[itemID] = {
                    itemID = itemID,
                    source = "favor",
                    skill = sold.skill,
                    favor = sold.favor,
                    reputation = sold.reputation,
                }
            end
        end
    end
    if args.vendors then
        local data = professionData(args.recipeData, args.profession)
        for _, recipe in pairs(data and data.recipes or {}) do
            if not known[recipe.item] and not recipes[recipe.item] and not favorItems[recipe.item] then
                for _, pattern in ipairs(recipe.patterns) do
                    if hasSource(pattern, "vendor") then
                        recipes[recipe.item] = {
                            itemID = recipe.item,
                            source = "vendor",
                            skill = pattern.skill,
                            pattern = pattern.item,
                            vendors = pattern.vendors,
                        }
                        break
                    end
                end
            end
        end
    end
    return recipes
end

--- Only the learnable upgrades that beat what the crafter can already make for that character
--- and slot: learning a recipe is pointless if a known one makes something as good.
function Learnable.BetterThanCraftable(learnable, craftable)
    local best = {}
    for _, s in ipairs(craftable) do
        local key = s.character .. "#" .. s.slot
        best[key] = math.max(best[key] or 0, s.gain)
    end
    local kept = {}
    for _, s in ipairs(learnable) do
        if s.gain > (best[s.character .. "#" .. s.slot] or 0) then
            kept[#kept + 1] = s
        end
    end
    return kept
end

--- The learn-next suggestions: Evaluator.Suggestions over Learnable.Recipes, filtered by
--- BetterThanCraftable. args: Learnable.Recipes' args plus Evaluator.Suggestions' (characters,
--- crafterKey, describe, overrides, lookahead) and `craftable`, the crafter's current suggestions.
function Learnable.Suggestions(args)
    local recipes = Learnable.Recipes(args)
    local list, pending = Evaluator.Suggestions({
        recipes = recipes,
        characters = args.characters,
        crafterKey = args.crafterKey,
        describe = args.describe,
        overrides = args.overrides,
        lookahead = args.lookahead,
    })
    list = Learnable.BetterThanCraftable(list, args.craftable)
    for _, s in ipairs(list) do
        s.learn = recipes[s.recipeID]
    end
    return list, pending
end
