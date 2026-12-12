-- /wac api: records which API functions this client has and what a few of them return, so we
-- design against Forever's real behaviour rather than guesses. Results go to
-- WowAltCrafterDB.probe, readable from disk after /reload.
local _, ns = ...

local FUNCTIONS = {
    "GetProfessions",
    "GetProfessionInfo",
    "GetNumSkillLines",
    "GetNumTradeSkills",
    "GetTradeSkillInfo",
    "GetTradeSkillItemLink",
    "GetNumCrafts",
    "GetItemStats",
    "GetNumTalentTabs",
    "GetTalentTabInfo",
    "GetSpecializationInfo",
    "IsPlayerSpell",
    "RegionalUniqueNamesEnabled",
    "C_TradeSkillUI.GetAllRecipeIDs",
    "C_TradeSkillUI.GetRecipeInfo",
    "C_TradeSkillUI.GetRecipeSchematic",
    "C_TradeSkillUI.GetRecipeItemLink",
    "C_TradeSkillUI.GetRecipeOutputItemData",
    "C_TradeSkillUI.GetBaseProfessionInfo",
    "C_TradeSkillUI.GetChildProfessionInfo",
    "C_TradeSkillUI.GetProfessionInfoBySkillLineID",
    "C_TradeSkillUI.IsTradeSkillReady",
    "C_TradeSkillUI.OpenTradeSkill",
    "GetNumTrainerServices",
    "GetTrainerServiceInfo",
    "GetTrainerServiceSkillReq",
    "GetTrainerServiceItemLink",
    "GetTrainerServiceCost",
    "GetTrainerServiceTypeFilter",
    "SetTrainerServiceTypeFilter",
    "ExpandTrainerSkillLine",
    "C_Item.GetItemInfo",
    "C_Item.GetItemStats",
    "C_TooltipInfo.GetHyperlink",
}

local function lookup(path)
    local value = _G
    for part in path:gmatch("[^.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
    end
    return value
end

-- Keeps the count of values, so trailing and embedded nils are reported too.
local function pack(...)
    return { n = select("#", ...), ... }
end

-- Call fn and describe its results as one string ("error: ..." if it throws).
local function describe(fn, ...)
    local results = pack(pcall(fn, ...))
    if not results[1] then
        return "error: " .. tostring(results[2])
    end
    local parts = {}
    for i = 2, results.n do
        parts[#parts + 1] = tostring(results[i])
    end
    return table.concat(parts, ", ")
end

ns.RegisterCommand("api", "check which game API functions exist (saved for debugging)", function()
    local available, missing = {}, {}
    for _, path in ipairs(FUNCTIONS) do
        if type(lookup(path)) == "function" then
            available[#available + 1] = path
        else
            missing[#missing + 1] = path
        end
    end

    local samples = {
        UnitName = describe(UnitName, "player"),
        GetRealmName = describe(GetRealmName),
        GetBuildInfo = describe(GetBuildInfo),
        GetProfessions = GetProfessions and describe(GetProfessions) or nil,
        RegionalUniqueNamesEnabled = RegionalUniqueNamesEnabled and describe(RegionalUniqueNamesEnabled) or nil,
    }

    -- With a trainer window open, keep the first few services' raw data so the fields the
    -- trainer scan relies on can be checked against this client.
    if GetNumTrainerServices and GetNumTrainerServices() > 0 then
        samples.trainer = { count = GetNumTrainerServices() }
        for index = 1, math.min(8, GetNumTrainerServices()) do
            samples.trainer[index] = {
                info = describe(GetTrainerServiceInfo, index),
                skill = describe(GetTrainerServiceSkillReq, index),
                item = describe(GetTrainerServiceItemLink, index),
                cost = GetTrainerServiceCost and describe(GetTrainerServiceCost, index) or nil,
            }
        end
        if GetTrainerServiceTypeFilter then
            for _, serviceType in ipairs({ "available", "unavailable", "used" }) do
                samples.trainer["filter " .. serviceType] = describe(GetTrainerServiceTypeFilter, serviceType)
            end
        end
    end

    ns.db.probe = { time = time(), available = available, missing = missing, samples = samples }
    -- Informational only: the list deliberately includes Classic-era functions to learn which
    -- API family this client has, so "not present" is expected and not an error.
    ns.Print(
        ("API check: %d of %d functions present on this client (absent ones are expected)."):format(
            #available,
            #FUNCTIONS
        )
    )
    ns.Print("Full list saved - /reload to write it to disk.")
end)
