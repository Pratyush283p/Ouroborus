-- Load from the Hyprland Lua config after its normal keybinds.
local home = os.getenv("HOME")
local data = os.getenv("XDG_DATA_HOME") or home .. "/.local/share"
local cache = os.getenv("XDG_CACHE_HOME") or home .. "/.cache"
local directory = data .. "/caelestia-shell/scripts/infinite-desktop-v2"
local state = cache .. "/caelestia"
local escaped = "'" .. state:gsub("'", "'\\''") .. "'"
os.execute("mkdir -p -- " .. escaped)

local ok, error_message = pcall(function()
    return dofile(directory .. "/desktop.lua")({
        layout_file = directory .. "/layout.lua",
        state_file = state .. "/infinite-desktop-state.lua",
    })
end)
if not ok then
    hl.notify(1, 5000, "rgb(ff6b6b)", "Infinite Desktop: " .. tostring(error_message))
end
