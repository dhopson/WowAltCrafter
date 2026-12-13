-- Decides which crafted items are upgrades for which characters. Works on plain item
-- descriptions (see Items.Describe), never on the WoW API, so it is unit-tested outside the game
-- (tests/test_evaluator.lua).
--
-- An item description: { id, link, name, equipLoc, minLevel, classID, subclassID, bop, stats }.
-- A character: a snapshot from Snapshot.lua ({ classFile, level, proficiencies, gear, ... }).
local _, ns = ...
local Data = ns.Data

local Evaluator = {}
ns.Evaluator = Evaluator

local RANGED_SLOT = 18

--- The weights for a character: its override if it has one, else its class's defaults.
--- Mail and plate wearers get a higher ARMOR weight (Data.HEAVY_ARMOR_WEIGHT), so lighter armor
--- has to clearly out-stat their heavier armor. An override is used exactly as given.
function Evaluator.WeightsFor(key, character, overrides)
    if overrides and overrides[key] then
        return overrides[key]
    end
    local weights = Data.CLASS_WEIGHTS[character.classFile] or {}
    local armor = weights.ARMOR or 0
    for subclass, weight in pairs(Data.HEAVY_ARMOR_WEIGHT) do
        local at = Evaluator.TrainedAt(character, Data.ITEM_CLASS_ARMOR, subclass)
        if at and at <= character.level then
            armor = math.max(armor, weight)
        end
    end
    if armor == (weights.ARMOR or 0) then
        return weights
    end
    local adjusted = { ARMOR = armor }
    for stat, weight in pairs(weights) do
        adjusted[stat] = adjusted[stat] or weight
    end
    return adjusted
end

--- The level from which a character can use an item class/subclass: its own level if it
--- already knows the proficiency, the class's training level (Data.ARMOR_TRAINING) if it learns
--- it later, or nil if it never will.
function Evaluator.TrainedAt(character, classID, subclassID)
    local known = character.proficiencies or {}
    if known[Data.ProficiencyKey(classID, subclassID)] then
        return character.level
    end
    if classID == Data.ITEM_CLASS_ARMOR then
        local training = Data.ARMOR_TRAINING[character.classFile]
        return training and training[subclassID]
    end
end

--- One item's worth in a given slot. Weapon DPS counts as melee or ranged by slot.
function Evaluator.Score(stats, weights, slot)
    local score = 0
    for key, amount in pairs(stats or {}) do
        if key == "DPS" then
            key = slot == RANGED_SLOT and "RANGED_DPS" or "MELEE_DPS"
        end
        score = score + amount * (weights[key] or 0)
    end
    return score
end

-- The level from which this character can use this kind of item, or nil if never. Weapons and
-- armor need their proficiency (stored by the snapshot, or learned later: mail and plate at 40);
-- miscellaneous armor (subclass 0: rings, necks, trinkets) and everything else needs nothing.
local function usableFrom(item, character)
    local isGear = item.classID == Data.ITEM_CLASS_WEAPON or item.classID == Data.ITEM_CLASS_ARMOR
    if not isGear or (item.classID == Data.ITEM_CLASS_ARMOR and item.subclassID == 0) then
        return 0
    end
    return Evaluator.TrainedAt(character, item.classID, item.subclassID)
end

-- The equipped item a candidate would replace, as { slot, value, item } where value counts
-- everything it displaces, or nil if the candidate doesn't fit (an off-hand with a two-hander
-- equipped). `describe(link)` returns a description, or nil if the game hasn't loaded it yet;
-- in that case the second result is true ("ask again later").
local function replaced(item, character, weights, describe)
    local gear = character.gear or {}
    local function equipped(slot)
        local link = gear[slot]
        if not link then
            return { slot = slot, value = 0 }
        end
        local current = describe(link)
        if not current then
            return nil
        end
        return { slot = slot, value = Evaluator.Score(current.stats, weights, slot), item = current }
    end

    local slots = Data.SLOTS_BY_EQUIP_LOC[item.equipLoc]
    if item.equipLoc == "INVTYPE_2HWEAPON" then
        local mainHand, offHand = equipped(16), equipped(17)
        if not (mainHand and offHand) then
            return nil, true
        end
        mainHand.value = mainHand.value + offHand.value
        return mainHand
    end
    if slots[1] == 17 then
        local mainHand = equipped(16)
        if not mainHand then
            return nil, true
        end
        if mainHand.item and mainHand.item.equipLoc == "INVTYPE_2HWEAPON" then
            return nil
        end
    end

    local weakest
    for _, slot in ipairs(slots) do
        local current = equipped(slot)
        if not current then
            return nil, true
        end
        if not weakest or current.value < weakest.value then
            weakest = current
        end
    end
    return weakest
end

--- Is `item` an upgrade for `character`? Returns { slot, gain, value, current, wearableAt } or
--- nil; a second result of true means "unknown yet" (an equipped item isn't loaded).
--- opts: { weights, lookahead, isCrafter } — BoP items only count for the crafter itself.
function Evaluator.Compare(item, character, describe, opts)
    if not Data.SLOTS_BY_EQUIP_LOC[item.equipLoc] then
        return nil
    end
    if item.bop and not opts.isCrafter then
        return nil
    end
    local trained = usableFrom(item, character)
    if not trained then
        return nil
    end
    -- Wearable once both the item's level and the armor training are reached.
    local minLevel = math.max(item.minLevel or 0, trained)
    if minLevel > character.level + (opts.lookahead or 0) then
        return nil
    end
    local old, pending = replaced(item, character, opts.weights, describe)
    if not old then
        return nil, pending
    end
    local value = Evaluator.Score(item.stats, opts.weights, old.slot)
    if value <= old.value then
        return nil
    end
    return {
        slot = old.slot,
        gain = value - old.value,
        value = value,
        current = old.item,
        wearableAt = minLevel > character.level and minLevel or nil,
    }
end

--- The stats that differ between two items, as { { key, delta } }, most important first.
--- Only stats the character values are listed.
function Evaluator.Diff(newStats, oldStats, weights, slot)
    local keys = {}
    for key in pairs(newStats or {}) do
        keys[key] = true
    end
    for key in pairs(oldStats or {}) do
        keys[key] = true
    end
    local diff = {}
    for key in pairs(keys) do
        local delta = ((newStats or {})[key] or 0) - ((oldStats or {})[key] or 0)
        local weight = Evaluator.Score({ [key] = 1 }, weights, slot)
        if delta ~= 0 and weight > 0 then
            diff[#diff + 1] = { key = key, delta = delta, worth = math.abs(delta * weight) }
        end
    end
    table.sort(diff, function(a, b)
        if a.worth ~= b.worth then
            return a.worth > b.worth
        end
        return a.key < b.key
    end)
    return diff
end

--- A short text for a diff, e.g. "+6 Agi -2 Sta", showing at most `limit` stats.
function Evaluator.FormatDiff(diff, limit)
    local parts = {}
    for i = 1, math.min(#diff, limit or #diff) do
        local d = diff[i]
        local amount = math.floor(math.abs(d.delta) * 10 + 0.5) / 10
        parts[#parts + 1] = (d.delta > 0 and "+" or "-") .. amount .. " " .. (Data.STAT_LABELS[d.key] or d.key)
    end
    return table.concat(parts, " ")
end

--- How many times a recipe can be made from `reagents` ({ { itemID, count } }), with
--- countOf(itemID) giving how many are on hand; nil if the recipe's reagents are unknown.
function Evaluator.Craftable(reagents, countOf)
    if not reagents or #reagents == 0 then
        return nil
    end
    local times = math.huge
    for _, reagent in ipairs(reagents) do
        times = math.min(times, math.floor((countOf(reagent.itemID) or 0) / reagent.count))
    end
    return times
end

-- Keep, per character and slot, the best item wearable now, plus a better one wearable soon.
-- Several boots being upgrades is noise: the panel shows only the ones worth making.
local function keepBest(found)
    local best = {}
    for _, s in ipairs(found) do
        local group = s.character .. "#" .. s.slot .. (s.wearableAt and "#later" or "#now")
        if not best[group] or s.gain > best[group].gain then
            best[group] = s
        end
    end
    local kept = {}
    for group, s in pairs(best) do
        local now = best[group:gsub("#later$", "#now")]
        if not (s.wearableAt and now and now.gain >= s.gain) then
            kept[#kept + 1] = s
        end
    end
    return kept
end

--- Sort order for suggestion lists: by character, then biggest gain first.
function Evaluator.SuggestionOrder(a, b)
    if a.character ~= b.character then
        return a.character < b.character
    end
    if a.gain ~= b.gain then
        return a.gain > b.gain
    end
    return a.recipeID < b.recipeID
end

--- The saved characters on `faction`'s side ("Alliance" or "Horde"): crafted gear can't be
--- mailed or traded across factions, so the other side's alts are no use to a crafter. A
--- character with no saved faction is kept, as is everyone when `faction` is unknown, rather
--- than hiding alts on a guess.
function Evaluator.SameFaction(characters, faction)
    if not faction then
        return characters
    end
    local out = {}
    for key, character in pairs(characters) do
        if character.faction == nil or character.faction == faction then
            out[key] = character
        end
    end
    return out
end

--- Every upgrade a crafter's scanned recipes can make, for every saved character, sorted by
--- character then gain. args: { recipes (a scan's recipes table), characters (db.characters),
--- crafterKey, describe, overrides (db.weights), lookahead }. The second result is true when some
--- items weren't loaded yet, so the list may grow on a later call.
function Evaluator.Suggestions(args)
    local found, pending = {}, false
    for recipeID, recipe in pairs(args.recipes) do
        local item = args.describe(recipe.link or recipe.itemID)
        if not item then
            pending = true
        elseif Data.SLOTS_BY_EQUIP_LOC[item.equipLoc] then
            for key, character in pairs(args.characters) do
                local opts = {
                    weights = Evaluator.WeightsFor(key, character, args.overrides),
                    lookahead = args.lookahead,
                    isCrafter = key == args.crafterKey,
                }
                local upgrade, unknown = Evaluator.Compare(item, character, args.describe, opts)
                pending = pending or unknown == true
                if upgrade then
                    upgrade.character = key
                    upgrade.recipeID = recipeID
                    upgrade.item = item
                    upgrade.diff = Evaluator.Diff(
                        item.stats,
                        upgrade.current and upgrade.current.stats,
                        opts.weights,
                        upgrade.slot
                    )
                    found[#found + 1] = upgrade
                end
            end
        end
    end
    local list = keepBest(found)
    table.sort(list, Evaluator.SuggestionOrder)
    return list, pending
end
