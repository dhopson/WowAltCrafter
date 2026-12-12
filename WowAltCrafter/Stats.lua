-- Turns what the game says about an item into one stats table keyed like Data.STAT_LABELS.
-- Two sources: C_Item.GetItemStats (primary stats, armor, weapon DPS) and the tooltip's
-- "Equip:" lines (spell power, healing, attack power...), which the stat list may not include.
-- No WoW API here, so it is unit-tested outside the game (tests/test_stats.lua).
local _, ns = ...

local Stats = {}
ns.Stats = Stats

-- GetItemStats keys → our keys.
local STAT_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "STR",
    ITEM_MOD_AGILITY_SHORT = "AGI",
    ITEM_MOD_STAMINA_SHORT = "STA",
    ITEM_MOD_INTELLECT_SHORT = "INT",
    ITEM_MOD_SPIRIT_SHORT = "SPI",
    ITEM_MOD_SPELL_POWER_SHORT = "SP",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SP",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL",
    ITEM_MOD_ATTACK_POWER_SHORT = "AP",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP",
    ITEM_MOD_MANA_REGENERATION_SHORT = "MP5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "DEF",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS",
    RESISTANCE0_NAME = "ARMOR",
}

local SCHOOLS = { "Shadow", "Fire", "Frost", "Arcane", "Nature", "Holy" }

-- enUS "Equip:" wordings → the stat(s) each captured number is. The first pattern that matches a
-- line wins, so more specific wordings come first. Forever's own wording for healing gear is
-- "Increases healing done by up to 9 and damage done by up to 3 for all magical spells".
local EQUIP_PATTERNS = {
    { "healing done by up to (%d+) and damage done by up to (%d+)", "HEAL", "SP" },
    { "damage and healing done by magical spells and effects by up to (%d+)", "SP" },
    { "healing done by spells and effects by up to (%d+)", "HEAL" },
    { "%+(%d+) ranged attack power", "RAP" },
    { "%+(%d+) attack power", "AP" },
    { "critical strike with spells by (%d+)%%", "SPELLCRIT" },
    { "chance to hit with spells by (%d+)%%", "SPELLHIT" },
    { "chance to get a critical strike by (%d+)%%", "CRIT" },
    { "chance to hit by (%d+)%%", "HIT" },
    { "(%d+) mana per 5 sec", "MP5" },
    { "defense %+(%d+)", "DEF" },
    { "chance to dodge an attack by (%d+)%%", "DODGE" },
}
for _, school in ipairs(SCHOOLS) do
    table.insert(
        EQUIP_PATTERNS,
        1,
        { "damage done by " .. school:lower() .. " spells and effects by up to (%d+)", school:upper() }
    )
end

local function add(stats, key, amount)
    stats[key] = (stats[key] or 0) + amount
end

-- Stats from one "Equip:" line, skipping any the stat list already counted.
local function addEquipLine(stats, line, fromList)
    local text = line:lower()
    for _, pattern in ipairs(EQUIP_PATTERNS) do
        local values = { text:match(pattern[1]) }
        if values[1] then
            for i, value in ipairs(values) do
                local key = pattern[i + 1]
                if not fromList[key] then
                    add(stats, key, tonumber(value))
                end
            end
            return
        end
    end
end

--- Build a stats table from GetItemStats' result (or nil) and the tooltip's left-hand lines.
function Stats.FromGame(rawStats, tooltipLines)
    local stats, fromList = {}, {}
    for gameKey, amount in pairs(rawStats or {}) do
        local key = STAT_KEYS[gameKey]
        if key and type(amount) == "number" then
            add(stats, key, amount)
            fromList[key] = true
        end
    end
    for _, line in ipairs(tooltipLines or {}) do
        if type(line) == "string" and line:find("^Equip:") then
            addEquipLine(stats, line, fromList)
        end
    end
    return stats
end
