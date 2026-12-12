-- Reads items from the game into the plain descriptions the evaluator works on (see
-- Evaluator.lua). Item data arrives from the server on demand: Describe returns nil for an item
-- not loaded yet, asks for it, and fires ns.Notify("items") when items arrive.
local _, ns = ...

local Items = {}
ns.Items = Items

-- Descriptions keyed by link or item ID. Item data doesn't change during a session.
local cache = {}

--- The item ID in an item link (Forever's links start with a quality prefix, so never parse
--- by colour code).
function Items.IDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function tooltipLines(link)
    local lines = {}
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    for _, line in ipairs(ok and data and data.lines or {}) do
        -- Secret values (Midnight-era restrictions) aren't strings we can read; skip them.
        if type(line.leftText) == "string" and not (issecretvalue and issecretvalue(line.leftText)) then
            lines[#lines + 1] = line.leftText
        end
    end
    return lines
end

--- A description of an item (a link or an item ID), or nil if the game hasn't loaded it yet.
function Items.Describe(item)
    if cache[item] then
        return cache[item]
    end
    local name, link, quality, _, minLevel, _, _, _, equipLoc, icon, _, classID, subclassID, bindType =
        C_Item.GetItemInfo(item)
    if not name then
        local id = type(item) == "number" and item or Items.IDFromLink(item)
        if id then
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil
    end
    -- An item link carries random suffixes ("of the Owl") and crafted bonuses, so prefer it.
    local source = type(item) == "string" and item or link
    local description = {
        id = Items.IDFromLink(link),
        link = source,
        name = name,
        quality = quality,
        icon = icon,
        equipLoc = equipLoc,
        minLevel = minLevel,
        classID = classID,
        subclassID = subclassID,
        bop = bindType == 1, -- Enum.ItemBind.OnAcquire
        stats = ns.Stats.FromGame(C_Item.GetItemStats(source), tooltipLines(source)),
    }
    cache[item] = description
    return description
end

-- Many items can arrive at once (a whole recipe list); notify once they have.
local pending = false
local frame = CreateFrame("Frame")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:SetScript("OnEvent", function()
    if pending then
        return
    end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        ns.Notify("items")
    end)
end)

ns.RegisterCommand("item", "show how an item is read, e.g. /wac item [shift-click an item]", function(args)
    local link = args:match("|H(item:[^|]+)|h") or args
    local item = Items.Describe(link)
    if not item then
        ns.Print("item not loaded yet (or not an item link) - try again in a moment")
        return
    end
    ns.Print(
        ("%s: %s, level %s, class %s:%s%s"):format(
            item.name,
            tostring(item.equipLoc),
            tostring(item.minLevel),
            tostring(item.classID),
            tostring(item.subclassID),
            item.bop and ", bind on pickup" or ""
        )
    )
    for key, amount in pairs(item.stats) do
        print(("  %s %s"):format(ns.Data.STAT_LABELS[key] or key, amount))
    end
end)
