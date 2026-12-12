-- Saves what a profession trainer teaches, with the skill each recipe needs, in
-- WowAltCrafterDB.trainers[profession]. It is account-wide: one visit by any character covers
-- every crafter of that profession. The "learn next" list compares it with what each crafter
-- has learned (Recipes.lua). The profession window can't supply this on Forever: it lists
-- every unlearned recipe from any source, with no source or required skill.
local _, ns = ...

local Trainer = {}
ns.Trainer = Trainer

local SERVICE_TYPES = { "available", "unavailable", "used" }

-- The trainer window hides some services by default (e.g. ones you can't learn yet). Show all
-- of them while reading, then put the player's filter back.
local function withAllServicesShown(read)
    local saved = {}
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        for _, serviceType in ipairs(SERVICE_TYPES) do
            -- Booleans: the old Blizzard UI passed 1/nil, so the flag is read as a boolean (and a
            -- 0 would count as "on").
            saved[serviceType] = GetTrainerServiceTypeFilter(serviceType) and true or false
            SetTrainerServiceTypeFilter(serviceType, true)
        end
    end
    if ExpandTrainerSkillLine then
        ExpandTrainerSkillLine(0) -- 0 = expand every header, so no service is hidden under one
    end
    -- pcall so the player's filter is restored even if reading fails; the error is re-raised.
    local ok, result, detail = pcall(read)
    for serviceType, value in pairs(saved) do
        SetTrainerServiceTypeFilter(serviceType, value)
    end
    if not ok then
        error(result, 0)
    end
    return result, detail
end

local function readServices()
    local byProfession, count = {}, 0
    for index = 1, GetNumTrainerServices() do
        local name, _, category = GetTrainerServiceInfo(index)
        local skillName, skillRank = GetTrainerServiceSkillReq(index)
        local itemID = ns.Items.IDFromLink(GetTrainerServiceItemLink(index))
        -- Only item-making profession recipes: class spells have no skill requirement, and
        -- recipes without an item (e.g. enchants) can't be gear for an alt.
        if category ~= "header" and skillName and itemID then
            byProfession[skillName] = byProfession[skillName] or {}
            byProfession[skillName][itemID] = {
                name = name,
                skill = skillRank,
                cost = GetTrainerServiceCost and GetTrainerServiceCost(index) or nil,
            }
            count = count + 1
        end
    end
    return byProfession, count
end

--- Save the open trainer's recipes. Returns the number saved and the profession(s), or nil and
--- a reason.
function Trainer.Scan()
    if not ns.db then
        return nil, "saved data isn't loaded yet"
    end
    if not (GetNumTrainerServices and GetNumTrainerServices() > 0) then
        return nil, "open a profession trainer's window first"
    end
    local byProfession, count = withAllServicesShown(readServices)
    if count == 0 then
        return nil, "this trainer teaches no item-making profession recipes"
    end
    local names = {}
    for profession, recipes in pairs(byProfession) do
        -- Merge rather than replace: trainers in different places can teach slightly different
        -- lists, and a recipe doesn't stop existing because this one lacks it.
        local saved = ns.db.trainers[profession] or { recipes = {} }
        for itemID, recipe in pairs(recipes) do
            saved.recipes[itemID] = recipe
        end
        saved.scanned = time()
        ns.db.trainers[profession] = saved
        names[#names + 1] = profession
    end
    return count, table.concat(names, ", ")
end

-- Only TRAINER_SHOW: changing the filter while scanning fires TRAINER_UPDATE, which would
-- otherwise trigger another scan, and another.
local frame = CreateFrame("Frame")
frame:RegisterEvent("TRAINER_SHOW")
frame:SetScript("OnEvent", function()
    C_Timer.After(0.5, Trainer.Scan) -- the service list fills in just after the window opens
end)

ns.RegisterCommand("trainer", "save the open profession trainer's recipes now (also automatic)", function()
    local count, detail = Trainer.Scan()
    if count then
        ns.Print(("saved %d trainer recipes for %s (written to disk on /reload or logout)"):format(count, detail))
    else
        ns.Print("no trainer scan:", detail)
    end
end)
