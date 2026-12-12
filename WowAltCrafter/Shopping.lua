-- The materials shopping list for one character: every reagent needed to craft each of its
-- suggested items once, against what the crafter has; items already made don't count. No WoW API
-- here, so it is unit-tested outside the game (tests/test_shopping.lua).
local _, ns = ...

local Shopping = {}
ns.Shopping = Shopping

--- How many of `count` copies of an item aren't being worn. `slots` lists the gear slots to
--- check; wornIn(slot) gives the item ID in one (nil when empty).
function Shopping.Unworn(itemID, count, slots, wornIn)
    for _, slot in ipairs(slots) do
        if wornIn(slot) == itemID then
            count = count - 1
        end
    end
    return math.max(count, 0)
end

--- Mark suggestions whose item the crafter already has (s.crafted = true). Each copy on hand
--- covers one suggestion, in list order, so one pair of boots isn't counted for two alts.
--- countOf(itemID) gives how many the crafter has.
function Shopping.MarkCrafted(suggestions, countOf)
    local left = {}
    for _, s in ipairs(suggestions) do
        local id = s.item.id
        if left[id] == nil then
            left[id] = countOf(id) or 0
        end
        s.crafted = left[id] > 0
        if s.crafted then
            left[id] = left[id] - 1
        end
    end
end

--- Totals for `suggestions` (each with reagents = { { itemID, count } }), skipping crafted ones.
--- countOf(itemID) gives how many the crafter has; assumed(itemID) is true for reagents to treat
--- as on hand (cloth).
--- Returns { { itemID, need, have, missing, assumed } } — short reagents first, most missing
--- first, assumed ones last — and how many reagents are short.
function Shopping.Totals(suggestions, countOf, assumed)
    local need = {}
    for _, s in ipairs(suggestions) do
        for _, reagent in ipairs(not s.crafted and s.reagents or {}) do
            need[reagent.itemID] = (need[reagent.itemID] or 0) + reagent.count
        end
    end
    local list, short = {}, 0
    for itemID, amount in pairs(need) do
        local have = countOf(itemID) or 0
        local isAssumed = assumed(itemID) == true
        local missing = isAssumed and 0 or math.max(amount - have, 0)
        if missing > 0 then
            short = short + 1
        end
        list[#list + 1] = { itemID = itemID, need = amount, have = have, missing = missing, assumed = isAssumed }
    end
    table.sort(list, function(a, b)
        if a.assumed ~= b.assumed then
            return not a.assumed
        end
        if a.missing ~= b.missing then
            return a.missing > b.missing
        end
        return a.itemID < b.itemID
    end)
    return list, short
end
