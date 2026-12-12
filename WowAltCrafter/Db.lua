-- Saved-variable defaults and versioned migrations for WowAltCrafterDB.
-- No WoW API here, so it is unit-tested outside the game (tests/test_db.lua).
local _, ns = ...

local Db = {}
ns.Db = Db

Db.VERSION = 1

local DEFAULTS = {
    characters = {}, -- [key "Name Surname"] = snapshot (see Snapshot.lua)
    recipes = {}, -- [key][profession] = { skill, scanned, recipes } (see Recipes.lua)
    trainers = {}, -- [profession] = { scanned, recipes = { [itemID] = { name, skill, cost } } }
    weights = {}, -- [key] = { AGI = 1, ... }: replaces the class's stat weights (Data.CLASS_WEIGHTS)
    settings = {
        lookahead = 3, -- also suggest items this many levels above the alt's level
        panelHidden = false, -- closed beside the profession window; /wac brings it back
        vendorPatterns = false, -- Learn next also lists gold vendor patterns (/wac vendors)
        favorPatterns = true, -- Learn next lists Merchant's Favor patterns (/wac favor)
        assumeCloth = true, -- mats totals treat cloth as on hand (/wac cloth)
    },
}

-- MIGRATIONS[n] upgrades a table saved at version n-1 to version n. Add one whenever the
-- saved layout changes, and bump Db.VERSION to match.
local MIGRATIONS = {}

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        out[k] = copy(v)
    end
    return out
end

-- Fill in missing keys without touching values the player already has.
local function fillDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = copy(v)
        elseif type(v) == "table" and type(target[k]) == "table" then
            fillDefaults(target[k], v)
        end
    end
end

--- Return a ready-to-use database: `saved` upgraded in place, or a new one if it is missing
--- or not a table. A brand-new table skips migrations (there is nothing to migrate).
function Db.Prepare(saved)
    local db = type(saved) == "table" and saved or {}
    local from = db.version
    if from then
        for v = from + 1, Db.VERSION do
            if MIGRATIONS[v] then
                MIGRATIONS[v](db)
            end
        end
    end
    fillDefaults(db, DEFAULTS)
    db.version = Db.VERSION
    return db
end
