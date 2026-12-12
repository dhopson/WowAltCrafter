-- Static game data shared by the snapshot and the upgrade evaluator.
-- Pure tables only, so tests can load this file outside the game.
local _, ns = ...

local Data = {}
ns.Data = Data

-- Equipment slots we track: every gear slot except the shirt (4) and tabard (19).
Data.GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

-- Item class IDs (Enum.ItemClass) used in proficiency keys.
Data.ITEM_CLASS_WEAPON = 2
Data.ITEM_CLASS_ARMOR = 4

-- Training spell → the item class/subclass it lets a character use. Forever has no skill-line
-- list, so knowing the spell (IsPlayerSpell) is how we learn what a character can wear or wield.
-- Keys are "class:subclass" strings so the evaluator can look up an item's GetItemInfo result.
Data.PROFICIENCIES = {
    { spell = 9078, class = 4, subclass = 1, name = "Cloth" },
    { spell = 9077, class = 4, subclass = 2, name = "Leather" },
    { spell = 8737, class = 4, subclass = 3, name = "Mail" },
    { spell = 750, class = 4, subclass = 4, name = "Plate" },
    { spell = 9116, class = 4, subclass = 6, name = "Shield" },
    { spell = 196, class = 2, subclass = 0, name = "One-Handed Axes" },
    { spell = 197, class = 2, subclass = 1, name = "Two-Handed Axes" },
    { spell = 264, class = 2, subclass = 2, name = "Bows" },
    { spell = 266, class = 2, subclass = 3, name = "Guns" },
    { spell = 198, class = 2, subclass = 4, name = "One-Handed Maces" },
    { spell = 199, class = 2, subclass = 5, name = "Two-Handed Maces" },
    { spell = 200, class = 2, subclass = 6, name = "Polearms" },
    { spell = 201, class = 2, subclass = 7, name = "One-Handed Swords" },
    { spell = 202, class = 2, subclass = 8, name = "Two-Handed Swords" },
    { spell = 227, class = 2, subclass = 10, name = "Staves" },
    { spell = 15590, class = 2, subclass = 13, name = "Fist Weapons" },
    { spell = 1180, class = 2, subclass = 15, name = "Daggers" },
    { spell = 2567, class = 2, subclass = 16, name = "Thrown" },
    { spell = 5011, class = 2, subclass = 18, name = "Crossbows" },
    { spell = 5009, class = 2, subclass = 19, name = "Wands" },
}

--- The key used for a class/subclass pair in a snapshot's proficiency set.
function Data.ProficiencyKey(class, subclass)
    return class .. ":" .. subclass
end

-- Armor a class learns after creation (Classic rules, unchanged on Forever as far as we know):
-- class → { [armor subclass] = level trained }. Warriors and paladins wear mail from level 1 and
-- learn plate at 40; hunters and shamans learn mail at 40. Proficiencies already known come from
-- the snapshot instead.
Data.ARMOR_TRAINING = {
    WARRIOR = { [4] = 40 },
    PALADIN = { [4] = 40 },
    HUNTER = { [3] = 40 },
    SHAMAN = { [3] = 40 },
}

-- ARMOR weight for characters who can wear mail (3) or plate (4), replacing a lower class
-- default: their armor is their survival, so lighter armor must clearly out-stat it. Example:
-- Toughened Leather Gloves (+6 Agi +2 Str, 57 less armor) are no upgrade for a mail paladin.
Data.HEAVY_ARMOR_WEIGHT = { [3] = 0.1, [4] = 0.12 }

-- Equip location (GetItemInfo's 9th value) → the gear slots an item of that kind can go in.
-- Two slots (rings, trinkets) means it replaces the weaker of the two. Shirts, tabards and bags
-- are missing on purpose: they are never upgrades.
Data.SLOTS_BY_EQUIP_LOC = {
    INVTYPE_HEAD = { 1 },
    INVTYPE_NECK = { 2 },
    INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 },
    INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 },
    INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 },
}

Data.SLOT_NAMES = {
    [1] = "Head",
    [2] = "Neck",
    [3] = "Shoulder",
    [5] = "Chest",
    [6] = "Waist",
    [7] = "Legs",
    [8] = "Feet",
    [9] = "Wrist",
    [10] = "Hands",
    [11] = "Ring",
    [12] = "Ring",
    [13] = "Trinket",
    [14] = "Trinket",
    [15] = "Back",
    [16] = "Main hand",
    [17] = "Off hand",
    [18] = "Ranged",
}

-- Stat keys used throughout (see Stats.lua), in the order and wording the panel shows them.
-- SHADOW, FIRE, ... are "+N damage done by <school> spells" equip effects.
Data.STAT_LABELS = {
    STR = "Str",
    AGI = "Agi",
    STA = "Sta",
    INT = "Int",
    SPI = "Spi",
    SP = "SP",
    HEAL = "Heal",
    SHADOW = "Shadow",
    FIRE = "Fire",
    FROST = "Frost",
    ARCANE = "Arcane",
    NATURE = "Nature",
    HOLY = "Holy",
    AP = "AP",
    RAP = "RAP",
    MP5 = "MP5",
    CRIT = "Crit",
    HIT = "Hit",
    SPELLCRIT = "Spell crit",
    SPELLHIT = "Spell hit",
    DEF = "Def",
    DODGE = "Dodge",
    ARMOR = "Armor",
    DPS = "DPS",
}

-- Default stat weights per class (UnitClass's file name). Forever has no usable spec, so
-- these are one rough profile per class for levelling, not a simulator; WowAltCrafterDB.weights
-- ["Name Surname"] replaces them for one character. DPS is weapon damage per second and only
-- counts in the weapon slots it suits (see Evaluator): MELEE_DPS for slots 16/17, RANGED_DPS for 18.
-- ARMOR is small but non-zero so plain white items still beat an empty slot or a worse white item.
Data.CLASS_WEIGHTS = {
    WARRIOR = {
        STR = 1,
        AGI = 0.6,
        STA = 0.5,
        AP = 0.45,
        CRIT = 12,
        HIT = 12,
        DEF = 0.3,
        DODGE = 3,
        ARMOR = 0.02,
        MELEE_DPS = 3,
        RANGED_DPS = 0.3,
    },
    PALADIN = {
        STR = 1,
        STA = 0.5,
        AGI = 0.4,
        INT = 0.35,
        SPI = 0.1,
        SP = 0.3,
        HEAL = 0.3,
        HOLY = 0.3,
        AP = 0.45,
        CRIT = 12,
        HIT = 12,
        MP5 = 0.6,
        ARMOR = 0.02,
        MELEE_DPS = 3,
    },
    HUNTER = {
        AGI = 1,
        STA = 0.4,
        INT = 0.3,
        STR = 0.05,
        SPI = 0.05,
        AP = 0.2,
        RAP = 0.45,
        CRIT = 12,
        HIT = 12,
        MP5 = 0.5,
        ARMOR = 0.015,
        MELEE_DPS = 0.5,
        RANGED_DPS = 2.5,
    },
    ROGUE = {
        AGI = 1,
        STR = 0.5,
        STA = 0.4,
        AP = 0.5,
        CRIT = 14,
        HIT = 14,
        DODGE = 2,
        ARMOR = 0.02,
        MELEE_DPS = 3,
        RANGED_DPS = 0.3,
    },
    PRIEST = {
        INT = 1,
        SPI = 0.7,
        STA = 0.4,
        SP = 0.8,
        HEAL = 0.7,
        HOLY = 0.4,
        SHADOW = 0.5,
        SPELLCRIT = 8,
        MP5 = 1.2,
        ARMOR = 0.005,
        RANGED_DPS = 1,
    },
    SHAMAN = {
        INT = 0.7,
        STR = 0.6,
        AGI = 0.4,
        STA = 0.5,
        SPI = 0.2,
        SP = 0.6,
        HEAL = 0.5,
        NATURE = 0.5,
        FIRE = 0.3,
        FROST = 0.2,
        AP = 0.3,
        CRIT = 8,
        MP5 = 0.8,
        ARMOR = 0.015,
        MELEE_DPS = 2,
    },
    MAGE = {
        INT = 1,
        SPI = 0.4,
        STA = 0.4,
        SP = 1,
        FIRE = 0.8,
        FROST = 0.8,
        ARCANE = 0.6,
        SPELLCRIT = 10,
        SPELLHIT = 10,
        MP5 = 1,
        ARMOR = 0.005,
        RANGED_DPS = 1,
    },
    WARLOCK = {
        INT = 0.8,
        STA = 0.6,
        SPI = 0.4,
        SP = 1,
        SHADOW = 1,
        FIRE = 0.6,
        SPELLCRIT = 8,
        SPELLHIT = 10,
        MP5 = 0.8,
        ARMOR = 0.005,
        RANGED_DPS = 1,
    },
    DRUID = {
        AGI = 0.7,
        STR = 0.6,
        INT = 0.6,
        STA = 0.5,
        SPI = 0.3,
        SP = 0.5,
        HEAL = 0.5,
        NATURE = 0.4,
        ARCANE = 0.3,
        AP = 0.3,
        CRIT = 8,
        MP5 = 0.8,
        ARMOR = 0.02,
        MELEE_DPS = 1,
    },
}
