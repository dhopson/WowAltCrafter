-- Records this character's level, gear, professions and proficiencies in
-- WowAltCrafterDB.characters, so crafting characters can see what their alts need.
local _, ns = ...
local Data = ns.Data

local Snapshot = {}
ns.Snapshot = Snapshot

-- Midnight-era clients hide some unit data ("secret values") in combat and instances.
local function readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function readGear()
    local gear = {}
    for _, slot in ipairs(Data.GEAR_SLOTS) do
        gear[slot] = GetInventoryItemLink("player", slot)
    end
    return gear
end

local function readProfessions()
    local professions = {}
    -- pairs, not ipairs: GetProfessions returns nil for unlearned slots in the middle.
    for _, index in pairs({ GetProfessions() }) do
        local name, _, rank, max, _, _, skillLine = GetProfessionInfo(index)
        if name then
            professions[#professions + 1] = { name = name, skillLine = skillLine, rank = rank, max = max }
        end
    end
    return professions
end

local function readProficiencies()
    local known = {}
    for _, p in ipairs(Data.PROFICIENCIES) do
        if IsPlayerSpell(p.spell) then
            known[Data.ProficiencyKey(p.class, p.subclass)] = true
        end
    end
    return known
end

--- Save a fresh snapshot of the current character. Returns true, or false and the reason when
--- something isn't readable yet (automatic triggers ignore it; the next one tries again).
function Snapshot.Take()
    if not ns.db then
        return false, "saved data isn't loaded yet"
    end
    local key = ns.CharacterKey()
    if not key then
        return false, "couldn't read this character's name"
    end
    local level = UnitLevel("player")
    if not readable(level) then
        return false, "the game is hiding this character's level right now (combat or instance?)"
    end
    local className, classFile = UnitClass("player")
    ns.db.characters[key] = {
        class = className,
        classFile = classFile,
        race = (UnitRace("player")),
        faction = (UnitFactionGroup("player")),
        level = level,
        gear = readGear(),
        professions = readProfessions(),
        proficiencies = readProficiencies(),
        updated = time(),
    }
    ns.Notify("characters")
    return true
end

-- Several events usually fire together (e.g. a level-up changes skills and spells), and some
-- values settle a moment after the event, so take one snapshot shortly after the last of them.
local pending = false
local function ScheduleSnapshot()
    if pending then
        return
    end
    pending = true
    C_Timer.After(1, function()
        pending = false
        Snapshot.Take()
    end)
end

local TRIGGERS = {
    "PLAYER_LOGIN",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_LEVEL_UP",
    "SKILL_LINES_CHANGED",
    "SPELLS_CHANGED", -- new weapon/armor proficiency
}

local frame = CreateFrame("Frame")
for _, event in ipairs(TRIGGERS) do
    -- pcall: registering an event this client doesn't have is an error, and Forever's event
    -- list isn't documented.
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", ScheduleSnapshot)

ns.RegisterCommand("snap", "take a snapshot of this character now", function()
    local ok, reason = Snapshot.Take()
    if ok then
        ns.Print("snapshot saved for", ns.CharacterKey(), "(written to disk on /reload or logout)")
    else
        ns.Print("no snapshot:", reason)
    end
end)

ns.RegisterCommand("list", "show the characters saved so far", function()
    local keys = {}
    for key in pairs(ns.db.characters) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    if #keys == 0 then
        ns.Print("no characters saved yet")
    end
    for _, key in ipairs(keys) do
        local c = ns.db.characters[key]
        print(("  %s - %d %s, updated %s"):format(key, c.level, c.class, date("%Y-%m-%d %H:%M", c.updated)))
        for profession, scan in pairs(ns.db.recipes[key] or {}) do
            local count = 0
            for _ in pairs(scan.recipes) do
                count = count + 1
            end
            print(
                ("      %s %s: %d item recipes, scanned %s"):format(
                    profession,
                    tostring(scan.skill),
                    count,
                    date("%Y-%m-%d %H:%M", scan.scanned)
                )
            )
        end
    end
end)
