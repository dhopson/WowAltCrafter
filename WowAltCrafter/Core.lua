-- WowAltCrafter core: loads the saved database, identifies the character and dispatches /wac.
-- Feature modules register slash subcommands through ns.RegisterCommand.
local ADDON, ns = ...

local commands = {} -- [name] = { fn = function(args), help = "text" }
local commandOrder = {}

function ns.Print(...)
    print("|cff33ccffWowAltCrafter|r:", ...)
end

--- Add a /wac subcommand. Commands are listed in /wac help in registration order.
function ns.RegisterCommand(name, help, fn)
    commands[name] = { fn = fn, help = help }
    commandOrder[#commandOrder + 1] = name
end

-- Change notifications between modules, e.g. Recipes → Panel ("recipes" after a scan).
local listeners = {} -- [topic] = { fn, ... }

--- Call fn() whenever `topic` is notified.
function ns.Listen(topic, fn)
    listeners[topic] = listeners[topic] or {}
    table.insert(listeners[topic], fn)
end

function ns.Notify(topic)
    for _, fn in ipairs(listeners[topic] or {}) do
        fn()
    end
end

--- This character's saved-data key, e.g. "Alice Example" (see Identity.Key).
function ns.CharacterKey()
    local name, second = UnitName("player")
    local uniqueNames = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
    return ns.Identity.Key(name, second, uniqueNames, GetRealmName(), CHARACTERNAME_SURNAME_SEPARATOR)
end

ns.RegisterCommand("help", "list commands", function()
    ns.Print("commands:")
    for _, name in ipairs(commandOrder) do
        print(("  /wac %s - %s"):format(name, commands[name].help))
    end
end)

local function OnSlash(msg)
    local name, args = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    -- Bare /wac opens the panel (Panel.lua's "show").
    local command = commands[name ~= "" and name:lower() or "show"]
    if command then
        command.fn(args)
    else
        ns.Print(("unknown command '%s' - try /wac help"):format(name))
    end
end

SLASH_WOWALTCRAFTER1 = "/wac"
SlashCmdList.WOWALTCRAFTER = OnSlash

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")
    -- Saved variables are loaded by now; modules start using ns.db from PLAYER_LOGIN onwards.
    WowAltCrafterDB = ns.Db.Prepare(WowAltCrafterDB)
    ns.db = WowAltCrafterDB
end)
