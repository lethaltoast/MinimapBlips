--!strict
-- Minimap Blips v1.6.0 — Native Minimap & Pause Map Ped/Police Blips for GTA VI (VISE v1.2.0+ / ABI 1.11)
-- - 100% native engine blips via GameUI.map.sprite + GameUI.map.style (scale = 0.55, visual dot radius
--   baked crisply into 64x64 RGBA circle textures with subtle grey-white contrast stroke).
-- - Zero 3D in-world markers/chevrons, automatic minimap hide/fade, exact radar rotation & zoom.
-- - Native Pause Map Filter Row ("Minimap Blips") + 5 nested category groups (GameUI.map.row).
-- - Single settings location: Pause -> VISE PLUGINS -> Minimap Blips (minimap-blips.asi).
-- - Preserves native minimap elevation arrows (higher/lower) by default (optional toggle in VISE PLUGINS).

local GameUI = require("game_ui")
local World = require("world_helpers")

local VERSION = "1.6.0"
local MIN_VISE_VERSION = "1.2.0"

local DOT_STYLE = 0x811F9939
local MOD_RED   = 0x291894AD
local MOD_BLUE  = 0x2262B668
local COP_GROUP = 0xA49E591C -- joaat("COP")

-- Verified GTA VI 1.0.2.1 HUD colour palette JOAAT32 hashes (emergency fallback only)
local COLOR_WHITE  = 0x41DD2EAF -- joaat("COLOR_WHITE")
local COLOR_YELLOW = 0x96085F9C -- joaat("COLOR_YELLOW")
local COLOR_PURPLE = 0x144407A5 -- joaat("COLOR_PURPLE")

-- Native radar/map-only parent styles verified directly from GTA VI 1.0.2.1 blip_data.xml:
-- - 0x05F205E6: sibling of blip_style_cop with 8AF38AC9=0x1D632BA1 (0 world/compass opacity at all ranges)
-- - 0x84A8A359 / 0x67531502: only standalone roots with hash_95343E5A=false (world marker disabled)
-- - 0xE9EBA7E2: radar-only with DECFFE48=never (0x3386A3E7) + 8AF38AC9=0x1D632BA1
local PARENT_STYLES = {
    { label = "Cop Zero-3D (0x05F205E6)",      hash = 0x05F205E6, slug = "05f205e6"  },
    { label = "No-3D Root (0x84A8A359)",       hash = 0x84A8A359, slug = "84a8a359"  },
    { label = "No-3D Scaled (0x67531502)",     hash = 0x67531502, slug = "67531502"  },
    { label = "Never-3D Radar (0xE9EBA7E2)",   hash = 0xE9EBA7E2, slug = "e9eba7e2"  },
    { label = "Cop Exact (0xA0ED772A)",        hash = 0xA0ED772A, slug = "a0ed772a"  },
    { label = "Safehouse Native (0xFA79D23F)", hash = 0,          slug = "safehouse" },
}

local function joaat(s: string): number
    if type(vise.joaat) == "function" then
        local ok, h = pcall(vise.joaat, s)
        if ok and type(h) == "number" then return h end
    end
    return 0
end

local clear_all_blips: () -> () = function() end

local COP_REL_HASHES: { [number]: boolean } = { [COP_GROUP] = true }
for _, name in ipairs({ "COP", "POLICE", "SWAT", "NOOSE", "FIB", "SHERIFF", "VCPD" }) do
    local h = joaat(name)
    if h ~= 0 then COP_REL_HASHES[h] = true end
end
local EMS_REL_HASHES: { [number]: boolean } = {}
for _, name in ipairs({ "EMS", "MEDIC", "PARAMEDIC", "AMBULANCE", "FIREMAN", "FIRE" }) do
    local h = joaat(name)
    if h ~= 0 then EMS_REL_HASHES[h] = true end
end

local STORY_MODELS: { [number]: boolean } = {}
for _, name in ipairs({
    "player_zero", "player_one", "player_two",
    "cs_jason", "ig_jason", "player_jason",
    "cs_lucia", "ig_lucia", "player_lucia",
    "cs_cal", "ig_cal", "cs_brian", "ig_brian",
    "cs_boobie", "ig_boobie", "cs_dre", "ig_dre",
    "cs_raul", "ig_raul",
}) do
    local h = joaat(name)
    if h ~= 0 then STORY_MODELS[h] = true end
end

local CFG = {
    enabled = true,
    show_enemies = true,
    show_police = true,
    show_story = true,
    show_armed = true,
    show_neutral = true,
    hide_chevrons = false, -- Keep native minimap elevation arrows (higher/lower) visible by default
    parent_idx = 5,        -- Default 5 = Cop Exact (0xA0ED772A)
    max_dist = 120.0,
    max_blips = 48,
    scan_interval = 0.25,
    move_interval = 0.0,   -- Every-frame smooth position tracking
    police_flash_interval = 0.35,
    -- Visual circle radius ratios baked into the 64x64 RGBA sprite (engine style scale stays at legal 0.55)
    dot_scale = 0.38,
    neutral_scale = 0.28,
    fade_in_rate = 5.0,
    fade_out_rate = 6.0,
    col_enemy = 1,
    col_police_a = 3,
    col_police_b = 1,
    col_armed = 5,
    col_story = 7,
    col_neutral = 9,
}

local COLOR_PRESETS = {
    { label = "Crimson Red",    r = 255, g =  52, b =  52 },
    { label = "Coral Red",      r = 255, g =  96, b =  82 },
    { label = "Cobalt Blue",    r =  46, g = 142, b = 255 },
    { label = "Cyan",           r =  48, g = 224, b = 240 },
    { label = "Amber Gold",     r = 245, g = 184, b =  46 },
    { label = "Emerald Green",  r =  72, g = 218, b = 122 },
    { label = "Neon Pink",      r = 255, g =  92, b = 188 },
    { label = "Royal Purple",   r = 188, g = 102, b = 255 },
    { label = "Pure White",     r = 246, g = 248, b = 252 },
    { label = "Warm Orange",    r = 255, g = 146, b =  48 },
}

local function color_for_idx(idx: number): { r: number, g: number, b: number, label: string }
    return COLOR_PRESETS[math.clamp(math.floor(idx), 1, #COLOR_PRESETS)] or COLOR_PRESETS[1]
end

type BlipKind = "enemy" | "police" | "story" | "armed" | "neutral"

type TrackedBlip = {
    ped: string,
    blip_id: number,
    kind: BlipKind,
    custom_style: boolean,
    last_seen: number,
    scale: number,
    target_scale: number,
    fading_out: boolean,
}

local STATE = {
    clock = 0.0,
    scan_accum = 0.0,
    move_accum = 0.0,
    flash_accum = 0.0,
    style_retry_accum = 0.0,
    police_flash_red = false,
    blips_by_ped = {} :: { [string]: TrackedBlip },
    blip_count = 0,
    styles_ready = false,
}

local MAP_UI = {
    row_root = nil :: number?,
    rows = {} :: { [BlipKind]: number? },
    styles = {} :: { [string]: number? },
}

local nearby_arr_ptr = buffer.create(8)
local rm_blip_buf = buffer.create(4)

local function log(msg: string)
    if type(vise.log) == "function" then
        pcall(vise.log, "[MinimapBlips] " .. msg)
    end
end

local function has_native(name: string): boolean
    if type(vise.native) ~= "table" or not vise.native.available() then return false end
    if type(vise.native.resolve) == "function" then
        local ok, addr = pcall(vise.native.resolve, name)
        return ok and addr ~= nil
    end
    return true
end

local NATIVE_READY = false
local HAS_NEARBY_PEDS  = false
local HAS_IN_COMBAT    = false
local HAS_REL_BETWEEN  = false
local HAS_REL_GROUP    = false
local HAS_REL_DEF      = false
local HAS_IS_SHOOTING  = false
local HAS_IS_ARMED     = false
local HAS_IS_HUMAN     = false
local HAS_IS_DEAD_PED  = false
local HAS_IS_DEAD_ENT  = false
local HAS_GET_MODEL    = false
local HAS_BLIP_COORDS  = false
local HAS_SET_COORDS   = false
local HAS_SET_STYLE    = false
local HAS_ADD_MOD      = false
local HAS_REM_MOD      = false
local HAS_BLIP_COLOUR  = false
local HAS_BLIP_SCALE   = false
local HAS_REMOVE_BLIP  = false
local HAS_GET_ENT_BLIP = false
local HAS_VERT_IND     = false

local function refresh_natives()
    if NATIVE_READY or not vise.native.available() then return end
    NATIVE_READY = true
    HAS_NEARBY_PEDS  = has_native("PED::GET_PED_NEARBY_PEDS")
    HAS_IN_COMBAT    = has_native("PED::IS_PED_IN_COMBAT")
    HAS_REL_BETWEEN  = has_native("PED::GET_RELATIONSHIP_BETWEEN_PEDS")
    HAS_REL_GROUP    = has_native("PED::GET_PED_RELATIONSHIP_GROUP_HASH")
    HAS_REL_DEF      = has_native("PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH")
    HAS_IS_SHOOTING  = has_native("PED::IS_PED_SHOOTING")
    HAS_IS_ARMED     = has_native("WEAPON::IS_PED_ARMED")
    HAS_IS_HUMAN     = has_native("PED::IS_PED_HUMAN")
    HAS_IS_DEAD_PED  = has_native("PED::IS_PED_DEAD_OR_DYING")
    HAS_IS_DEAD_ENT  = has_native("ENTITY::IS_ENTITY_DEAD")
    HAS_GET_MODEL    = has_native("ENTITY::GET_ENTITY_MODEL")
    HAS_BLIP_COORDS  = has_native("MAP::BLIP_ADD_FOR_COORDS")
    HAS_SET_COORDS   = has_native("MAP::SET_BLIP_COORDS")
    HAS_SET_STYLE    = has_native("MAP::_BLIP_SET_STYLE")
    HAS_ADD_MOD      = has_native("MAP::BLIP_ADD_MODIFIER")
    HAS_REM_MOD      = has_native("MAP::BLIP_REMOVE_MODIFIER")
    HAS_BLIP_COLOUR  = has_native("MAP::_BLIP_OVERRIDE_COLOUR")
    HAS_BLIP_SCALE   = has_native("HUD::SET_BLIP_SCALE")
    HAS_REMOVE_BLIP  = has_native("MAP::REMOVE_BLIP")
    HAS_GET_ENT_BLIP = has_native("MAP::GET_BLIP_FROM_ENTITY")
    HAS_VERT_IND     = has_native("MAP::_SET_VERTICAL_INDICATOR_ON_BLIP")
    log(string.format("v%s ready (VISE >= %s): coords=%s vert_ind=%s set_style=%s",
        VERSION, MIN_VISE_VERSION, tostring(HAS_BLIP_COORDS), tostring(HAS_VERT_IND), tostring(HAS_SET_STYLE)))
end

-- Generates a crisp anti-aliased RGBA8888 circle with a subtle 40% grey-white contrast stroke.
-- Top-left pixel (0,0) is transparent so GameUI.map.sprite(frame="none") pads transparently.
local function make_clean_circle_rgba(sz: number, fill_r_c: number, fill_g_c: number, fill_b_c: number, rad_ratio: number): string
    local buf = buffer.create(sz * sz * 4)
    local half = (sz - 1) * 0.5
    local fill_rad = math.clamp(half * rad_ratio, 3.5, half - 4.0)
    local stroke_w = math.max(2.0, sz * 0.045)
    local stroke_rad = fill_rad + stroke_w
    local edge_end = stroke_rad + 1.4
    -- Subtle 40% grey-white rim for crisp contrast on light roads & dark terrain alike
    local sr, sg, sb = 164, 168, 176
    for y = 0, sz - 1 do
        for x = 0, sz - 1 do
            local dx = x - half
            local dy = y - half
            local d = math.sqrt(dx * dx + dy * dy)
            local r, g, b, alpha = fill_r_c, fill_g_c, fill_b_c, 0
            if d <= fill_rad then
                alpha = 255
            elseif d <= stroke_rad then
                local t = math.clamp((d - fill_rad) / 1.1, 0, 1)
                r = math.floor(fill_r_c + (sr - fill_r_c) * t + 0.5)
                g = math.floor(fill_g_c + (sg - fill_g_c) * t + 0.5)
                b = math.floor(fill_b_c + (sb - fill_b_c) * t + 0.5)
                alpha = 215
            elseif d < edge_end then
                r, g, b = sr, sg, sb
                alpha = math.clamp(math.floor(((edge_end - d) / 1.4) * 215), 0, 215)
            end
            local off = (y * sz + x) * 4
            buffer.writeu8(buf, off + 0, r)
            buffer.writeu8(buf, off + 1, g)
            buffer.writeu8(buf, off + 2, b)
            buffer.writeu8(buf, off + 3, alpha)
        end
    end
    return buffer.tostring(buf)
end

local CUSTOM_COLOR_SPECS = {
    { key = "enemy",       col_fn = function() return color_for_idx(CFG.col_enemy) end,    kind = "enemy" :: BlipKind,   rad_fn = function() return CFG.dot_scale end },
    { key = "police_blue", col_fn = function() return color_for_idx(CFG.col_police_a) end, kind = "police" :: BlipKind,  rad_fn = function() return CFG.dot_scale end },
    { key = "police_red",  col_fn = function() return color_for_idx(CFG.col_police_b) end, kind = "police" :: BlipKind,  rad_fn = function() return CFG.dot_scale end },
    { key = "story",       col_fn = function() return color_for_idx(CFG.col_story) end,    kind = "story" :: BlipKind,   rad_fn = function() return CFG.dot_scale end },
    { key = "armed",       col_fn = function() return color_for_idx(CFG.col_armed) end,    kind = "armed" :: BlipKind,   rad_fn = function() return CFG.dot_scale end },
    { key = "neutral",     col_fn = function() return color_for_idx(CFG.col_neutral) end,  kind = "neutral" :: BlipKind, rad_fn = function() return CFG.neutral_scale end },
}

local SPRITE_CACHE: { [string]: number } = {}
local active_parent_idx = 0

local function init_map_styles()
    if STATE.styles_ready and active_parent_idx == CFG.parent_idx then return end
    local caps = GameUI.capabilities
    if type(caps) ~= "table" or caps.map_styles ~= "native" or caps.map_sprites ~= "native" then
        return
    end

    if caps.map_rows == "native" and MAP_UI.row_root == nil then
        local root, row_err = GameUI.map.row("minimap_blips", {
            label = "Minimap Blips",
            image = "minimap_blips_icons/icon.png",
        })
        if type(root) ~= "number" then
            root, row_err = GameUI.map.row("minimap_blips", { label = "Minimap Blips" })
        end
        if type(root) == "number" then
            MAP_UI.row_root = root
            MAP_UI.rows.enemy   = GameUI.map.row("minimap_blips_enemy",   { label = "Hostile Enemies",    parent = root })
            MAP_UI.rows.police  = GameUI.map.row("minimap_blips_police",  { label = "Police & Patrols",   parent = root })
            MAP_UI.rows.story   = GameUI.map.row("minimap_blips_story",   { label = "Story NPCs",         parent = root })
            MAP_UI.rows.armed   = GameUI.map.row("minimap_blips_armed",   { label = "Armed Civilians",    parent = root })
            MAP_UI.rows.neutral = GameUI.map.row("minimap_blips_neutral", { label = "Normal Pedestrians", parent = root })
        else
            log("Pause Map filter row unavailable: " .. tostring(row_err))
        end
    end

    local ps = PARENT_STYLES[CFG.parent_idx] or PARENT_STYLES[1]
    local ok_count = 0
    local first_err: string? = nil

    for _, spec in ipairs(CUSTOM_COLOR_SPECS) do
        local c = spec.col_fn()
        local rad = math.clamp(spec.rad_fn(), 0.20, 0.72)
        local sp, sp_err = GameUI.map.sprite("mb_clean_" .. spec.key, {
            rgba = make_clean_circle_rgba(64, c.r, c.g, c.b, rad),
            width = 64,
            height = 64,
            frame = "none",
        })
        if type(sp) == "number" then
            SPRITE_CACHE[spec.key] = sp
            local cat = MAP_UI.rows[spec.kind]
            -- NOTE: GameUI.map.style strictly requires 0.5 <= size <= 2.0 (values < 0.5 fail!).
            -- Visual dot sizing is baked crisply into the 64x64 RGBA texture above, while engine size stays at 0.55.
            local opts: any = {
                sprite = sp,
                sprite_color = 0xFFFFFF,
                size = 0.55,
            }
            if ps.hash ~= 0 then
                opts.parent = ps.hash
            end
            if type(cat) == "number" then
                opts.category = cat
            end
            local s, s_err = GameUI.map.style("mb_dot_" .. ps.slug .. "_" .. spec.key, opts)
            if type(s) == "number" then
                MAP_UI.styles[spec.key] = s
                ok_count += 1
            elseif first_err == nil then
                first_err = "style(" .. spec.key .. "): " .. tostring(s_err)
            end
        elseif first_err == nil then
            first_err = "sprite(" .. spec.key .. "): " .. tostring(sp_err)
        end
    end

    if ok_count > 0 then
        STATE.styles_ready = true
        active_parent_idx = CFG.parent_idx
        clear_all_blips()
        log(string.format("Registered v%s native sprites (%d/6 OK, parent=%s [0x%08X], pause_row=%s)",
            VERSION, ok_count, ps.label, ps.hash, tostring(MAP_UI.row_root ~= nil)))
    elseif first_err ~= nil then
        log("Custom style registration failed: " .. first_err)
    end
end

local function load_cfg()
    if type(vise.storage) ~= "table" or type(vise.storage.get) ~= "function" then return end
    local function gb(k: string, def: boolean): boolean
        local ok, v = pcall(vise.storage.get, k)
        if ok and type(v) == "boolean" then return v end
        if ok and type(v) == "number" then return v ~= 0 end
        return def
    end
    local function gn(k: string, def: number): number
        local ok, v = pcall(vise.storage.get, k)
        if ok and type(v) == "number" then return v end
        return def
    end
    CFG.enabled       = gb("enemyblips_enabled", true)
    CFG.show_armed    = gb("enemyblips_armed", true)
    CFG.show_enemies  = gb("enemyblips_enemies", true)
    CFG.show_police   = gb("enemyblips_police", true)
    CFG.show_story    = gb("enemyblips_story", true)
    CFG.show_neutral  = gb("minimapblips_neutral", true)
    CFG.hide_chevrons = gb("minimapblips_hide_chevrons", false)
    CFG.dot_scale     = math.clamp(gn("minimapblips_dot_scale", 0.38), 0.25, 0.72)
    CFG.neutral_scale = math.clamp(gn("minimapblips_neutral_scale", 0.28), 0.20, 0.65)
    CFG.col_enemy     = math.clamp(math.floor(gn("minimapblips_col_enemy", 1)), 1, #COLOR_PRESETS)
    CFG.col_police_a  = math.clamp(math.floor(gn("minimapblips_col_police_a", 3)), 1, #COLOR_PRESETS)
    CFG.col_police_b  = math.clamp(math.floor(gn("minimapblips_col_police_b", 1)), 1, #COLOR_PRESETS)
    CFG.col_armed     = math.clamp(math.floor(gn("minimapblips_col_armed", 5)), 1, #COLOR_PRESETS)
    CFG.col_story     = math.clamp(math.floor(gn("minimapblips_col_story", 7)), 1, #COLOR_PRESETS)
    CFG.col_neutral   = math.clamp(math.floor(gn("minimapblips_col_neutral", 9)), 1, #COLOR_PRESETS)
    local migrated = gb("minimapblips_v16_migrated", false)
    if migrated then
        local pv = gn("minimapblips_parent_idx", 5)
        if pv >= 1 and pv <= #PARENT_STYLES then
            CFG.parent_idx = math.floor(pv)
        end
    else
        CFG.parent_idx = 5
        pcall(vise.storage.set, "minimapblips_v16_migrated", true)
        pcall(vise.storage.set, "minimapblips_parent_idx", 5)
    end
end

local function save_cfg()
    if type(vise.storage) ~= "table" or type(vise.storage.set) ~= "function" then return end
    pcall(vise.storage.set, "enemyblips_enabled", CFG.enabled)
    pcall(vise.storage.set, "enemyblips_armed", CFG.show_armed)
    pcall(vise.storage.set, "enemyblips_enemies", CFG.show_enemies)
    pcall(vise.storage.set, "enemyblips_police", CFG.show_police)
    pcall(vise.storage.set, "enemyblips_story", CFG.show_story)
    pcall(vise.storage.set, "minimapblips_neutral", CFG.show_neutral)
    pcall(vise.storage.set, "minimapblips_hide_chevrons", CFG.hide_chevrons)
    pcall(vise.storage.set, "minimapblips_parent_idx", CFG.parent_idx)
    pcall(vise.storage.set, "minimapblips_dot_scale", CFG.dot_scale)
    pcall(vise.storage.set, "minimapblips_neutral_scale", CFG.neutral_scale)
    pcall(vise.storage.set, "minimapblips_col_enemy", CFG.col_enemy)
    pcall(vise.storage.set, "minimapblips_col_police_a", CFG.col_police_a)
    pcall(vise.storage.set, "minimapblips_col_police_b", CFG.col_police_b)
    pcall(vise.storage.set, "minimapblips_col_armed", CFG.col_armed)
    pcall(vise.storage.set, "minimapblips_col_story", CFG.col_story)
    pcall(vise.storage.set, "minimapblips_col_neutral", CFG.col_neutral)
end

if type(vise.events) == "table" and type(vise.events.on) == "function" then
    pcall(vise.events.on, "enemyblips:cfg", function(raw: any)
        local payload: { [string]: any } = {}
        if type(raw) == "table" then
            payload = raw
        elseif type(raw) == "string" then
            local function jb(k: string): boolean?
                if string.find(raw, '"' .. k .. '"%s*:%s*true') ~= nil then return true end
                if string.find(raw, '"' .. k .. '"%s*:%s*false') ~= nil then return false end
                return nil
            end
            local function jnum(k: string): number?
                local m = string.match(raw, '"' .. k .. '"%s*:%s*([%-]?%d+%.?%d*)')
                return if m ~= nil then tonumber(m) else nil
            end
            payload.enabled       = jb("enabled")
            payload.white         = jb("white")
            payload.enemies       = jb("enemies")
            payload.police        = jb("police")
            payload.story         = jb("story")
            payload.neutral       = jb("neutral")
            payload.hide_chevrons = jb("hide_chevrons")
            payload.parent_idx    = jnum("parent_idx")
            payload.col_enemy     = jnum("col_enemy")
            payload.col_police_a  = jnum("col_police_a")
            payload.col_police_b  = jnum("col_police_b")
            payload.col_armed     = jnum("col_armed")
            payload.col_story     = jnum("col_story")
            payload.col_neutral   = jnum("col_neutral")
            payload.dot_scale     = jnum("dot_scale")
            payload.neutral_scale = jnum("neutral_scale")
        else
            return
        end
        local need_rebuild = false
        if type(payload.enabled) == "boolean" then CFG.enabled = payload.enabled end
        if type(payload.white) == "boolean" then CFG.show_armed = payload.white end
        if type(payload.enemies) == "boolean" then CFG.show_enemies = payload.enemies end
        if type(payload.police) == "boolean" then CFG.show_police = payload.police end
        if type(payload.story) == "boolean" then CFG.show_story = payload.story end
        if type(payload.neutral) == "boolean" then CFG.show_neutral = payload.neutral end
        if type(payload.hide_chevrons) == "boolean" then CFG.hide_chevrons = payload.hide_chevrons end
        if type(payload.parent_idx) == "number" and payload.parent_idx >= 1 and payload.parent_idx <= #PARENT_STYLES then
            CFG.parent_idx = math.floor(payload.parent_idx)
            need_rebuild = true
        end
        if type(payload.col_enemy) == "number" then CFG.col_enemy = math.clamp(math.floor(payload.col_enemy), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.col_police_a) == "number" then CFG.col_police_a = math.clamp(math.floor(payload.col_police_a), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.col_police_b) == "number" then CFG.col_police_b = math.clamp(math.floor(payload.col_police_b), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.col_armed) == "number" then CFG.col_armed = math.clamp(math.floor(payload.col_armed), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.col_story) == "number" then CFG.col_story = math.clamp(math.floor(payload.col_story), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.col_neutral) == "number" then CFG.col_neutral = math.clamp(math.floor(payload.col_neutral), 1, #COLOR_PRESETS); need_rebuild = true end
        if type(payload.dot_scale) == "number" then CFG.dot_scale = math.clamp(payload.dot_scale, 0.25, 0.72); need_rebuild = true end
        if type(payload.neutral_scale) == "number" then CFG.neutral_scale = math.clamp(payload.neutral_scale, 0.20, 0.65); need_rebuild = true end
        save_cfg()
        if need_rebuild then
            STATE.styles_ready = false
            clear_all_blips()
            init_map_styles()
        else
            clear_all_blips()
        end
        log(string.format("cfg updated: on=%s mode=%d armed=%s enemy=%s police=%s story=%s neutral=%s no_chev=%s",
            tostring(CFG.enabled), CFG.parent_idx, tostring(CFG.show_armed), tostring(CFG.show_enemies),
            tostring(CFG.show_police), tostring(CFG.show_story), tostring(CFG.show_neutral), tostring(CFG.hide_chevrons)))
    end)
end

local function entity_exists(h: string): boolean
    if not vise.native.handle_valid(h) then return false end
    local ok, ex = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and ex == true
end

local function entity_is_dead(h: string): boolean
    if HAS_IS_DEAD_PED then
        local ok, d = pcall(vise.native.call, "PED::IS_PED_DEAD_OR_DYING", "h,b->b", h, true)
        if ok and d == true then return true end
    end
    if HAS_IS_DEAD_ENT then
        local ok, d = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h,b->b", h, false)
        if ok and d == true then return true end
    end
    return false
end

local function get_entity_coords(h: string): (boolean, number, number, number)
    local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return true, x, y, z
    end
    return false, 0, 0, 0
end

local function is_ped_human(ped: string): boolean
    if not HAS_IS_HUMAN then return true end
    local ok, res = pcall(vise.native.call, "PED::IS_PED_HUMAN", "h->b", ped)
    return not ok or res ~= false
end

local function is_ped_police(ped: string): boolean
    if HAS_REL_GROUP then
        local ok, rh = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", ped)
        if ok and type(rh) == "number" then
            if EMS_REL_HASHES[rh] then return false end
            if COP_REL_HASHES[rh] then return true end
        end
    end
    if HAS_REL_DEF then
        local ok, rh = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH", "h->u32", ped)
        if ok and type(rh) == "number" then
            if EMS_REL_HASHES[rh] then return false end
            if COP_REL_HASHES[rh] then return true end
        end
    end
    return false
end

local function is_ped_story(ped: string): boolean
    if HAS_GET_MODEL then
        local ok, m = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", ped)
        if ok and type(m) == "number" and STORY_MODELS[m] then return true end
    end
    return false
end

local function is_ped_hostile(ped: string, me: string, dist: number): boolean
    if HAS_IN_COMBAT then
        local ok, ic = pcall(vise.native.call, "PED::IS_PED_IN_COMBAT", "h,h->b", ped, me)
        if ok and ic == true then return true end
    end
    if HAS_REL_BETWEEN then
        local ok, rel = pcall(vise.native.call, "PED::GET_RELATIONSHIP_BETWEEN_PEDS", "h,h->i32", ped, me)
        if ok and type(rel) == "number" and rel >= 5 then return true end
    end
    if HAS_IS_SHOOTING and dist <= 60.0 then
        local ok, sh = pcall(vise.native.call, "PED::IS_PED_SHOOTING", "h->b", ped)
        if ok and sh == true then return true end
    end
    return false
end

local function is_ped_armed(ped: string): boolean
    if not HAS_IS_ARMED then return false end
    local ok, armed = pcall(vise.native.call, "WEAPON::IS_PED_ARMED", "h,i32->b", ped, 4)
    return ok and armed == true
end

local function classify_ped(ped: string, me: string, dist: number): BlipKind?
    if not is_ped_human(ped) then return nil end
    if is_ped_police(ped) then
        return if CFG.show_police then "police" else nil
    end
    if is_ped_hostile(ped, me, dist) then
        return if CFG.show_enemies then "enemy" else nil
    end
    if is_ped_story(ped) then
        return if CFG.show_story then "story" else nil
    end
    if is_ped_armed(ped) then
        return if CFG.show_armed then "armed" else nil
    end
    if CFG.show_neutral then
        return "neutral"
    end
    return nil
end

local function sync_vertical_chevron(blip_id: number)
    if HAS_VERT_IND and blip_id ~= 0 then
        -- Default keeps native minimap height arrows (higher/lower) enabled; only suppress when user opts in.
        if CFG.hide_chevrons then
            pcall(vise.native.call, "MAP::_SET_VERTICAL_INDICATOR_ON_BLIP", "i32,b->b", blip_id, false)
        end
    end
end

local function style_for_kind(kind: BlipKind): (number, boolean)
    if STATE.styles_ready then
        local key = if kind == "police"
            then (if STATE.police_flash_red then "police_red" else "police_blue")
            else kind
        local s = MAP_UI.styles[key]
        if type(s) == "number" then
            return s, true
        end
    end
    return DOT_STYLE, false
end

local function apply_dot_colour(blip_id: number, kind: BlipKind, custom_style: boolean)
    if custom_style then
        local s = style_for_kind(kind)
        if HAS_SET_STYLE then
            pcall(vise.native.call, "MAP::_BLIP_SET_STYLE", "i32,u32->b", blip_id, s)
        end
        sync_vertical_chevron(blip_id)
        return
    end
    if HAS_REM_MOD then
        pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", blip_id, MOD_RED)
        pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", blip_id, MOD_BLUE)
    end
    if HAS_BLIP_COLOUR then
        pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, false, 0)
    end
    if kind == "enemy" then
        if HAS_ADD_MOD then
            pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", blip_id, MOD_RED)
        end
    elseif kind == "police" then
        if HAS_ADD_MOD then
            local m = if STATE.police_flash_red then MOD_RED else MOD_BLUE
            pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", blip_id, m)
        end
    elseif kind == "story" then
        if HAS_BLIP_COLOUR then
            pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, true, COLOR_PURPLE)
        end
    elseif kind == "armed" then
        if HAS_BLIP_COLOUR then
            pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, true, COLOR_YELLOW)
        end
    elseif kind == "neutral" then
        if HAS_BLIP_COLOUR then
            pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, true, COLOR_WHITE)
        end
    end
    sync_vertical_chevron(blip_id)
end

local function remove_blip(blip_id: number)
    if not HAS_REMOVE_BLIP or blip_id == 0 then return end
    buffer.writei32(rm_blip_buf, 0, blip_id)
    pcall(vise.native.call, "MAP::REMOVE_BLIP", "buf->", rm_blip_buf)
end

local function attach_blip(kind: BlipKind, x: number, y: number, z: number): (number?, boolean, number)
    if not HAS_BLIP_COORDS then return nil, false, 1.0 end
    local st, is_custom = style_for_kind(kind)
    local ok, id = pcall(vise.native.call, "MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", st, x, y, z)
    if not ok or type(id) ~= "number" or id == 0 then return nil, false, 1.0 end
    apply_dot_colour(id, kind, is_custom)
    -- Custom sprites bake visual dot radius into the 64x64 RGBA texture, so full scale = 1.0
    local target_sc = if is_custom then 1.0 else (if kind == "neutral" then 0.50 else 0.62)
    local start_sc = 0.12
    if HAS_BLIP_SCALE then
        pcall(vise.native.call, "HUD::SET_BLIP_SCALE", "i32,f32->b", id, start_sc)
    end
    return id, is_custom, target_sc
end

local function get_native_entity_blip(ped: string): number
    if not HAS_GET_ENT_BLIP then return 0 end
    local ok, b = pcall(vise.native.call, "MAP::GET_BLIP_FROM_ENTITY", "h->i32", ped)
    return if ok and type(b) == "number" then b else 0
end

local function remove_tracked(ped_key: string)
    local rec = STATE.blips_by_ped[ped_key]
    if rec ~= nil then
        remove_blip(rec.blip_id)
        STATE.blips_by_ped[ped_key] = nil
        STATE.blip_count = math.max(0, STATE.blip_count - 1)
    end
end

local function fade_out_tracked(ped_key: string)
    local rec = STATE.blips_by_ped[ped_key]
    if rec ~= nil and not rec.fading_out then
        rec.fading_out = true
        rec.target_scale = 0.04
    end
end

clear_all_blips = function()
    for k, rec in pairs(STATE.blips_by_ped) do
        remove_blip(rec.blip_id)
        STATE.blips_by_ped[k] = nil
    end
    STATE.blip_count = 0
end

local function read_nearby_peds(me: string): { string }
    local out: { string } = {}
    if HAS_NEARBY_PEDS and type(vise.memory) == "table" and type(vise.memory.read) == "function" then
        buffer.writeu32(nearby_arr_ptr, 0, 0)
        buffer.writeu32(nearby_arr_ptr, 4, 0)
        local ok_call = pcall(vise.native.call, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", me, nearby_arr_ptr, -1)
        if ok_call then
            local lo, hi = buffer.readu32(nearby_arr_ptr, 0), buffer.readu32(nearby_arr_ptr, 4)
            if lo ~= 0 or hi ~= 0 then
                local addr_hex = string.format("0x%08X%08X", hi, lo)
                local ok_h, hdr = pcall(vise.memory.read, addr_hex, 0x28)
                if ok_h and hdr ~= nil then
                    local count, cap, elem_size = buffer.readu32(hdr, 0x08), buffer.readu32(hdr, 0x0C), buffer.readu32(hdr, 0x10)
                    if elem_size == 16 and count > 0 and count <= 4096 and (cap == 0 or count <= cap) then
                        local n = math.min(count, 64)
                        local ok_f, full = pcall(vise.memory.read, addr_hex, 0x28 + n * 16)
                        if ok_f and full ~= nil then
                            for i = 0, n - 1 do
                                local h = buffer.readstring(full, 0x28 + i * 16, 16)
                                if h ~= me and vise.native.handle_valid(h) then
                                    table.insert(out, h)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if #out == 0 and World.pool_available() then
        for _, h in ipairs(World.get_all_peds(64)) do
            if h ~= me then
                table.insert(out, h)
            end
        end
    end
    return out
end

local function scan_and_sync()
    if not vise.native.available() then return end
    refresh_natives()
    if not CFG.enabled then
        if STATE.blip_count > 0 then clear_all_blips() end
        return
    end
    -- Wait for native zero-3D custom styles to initialize before spawning blips so we never flash 3D stock markers
    if not STATE.styles_ready then
        init_map_styles()
        if not STATE.styles_ready then return end
    end
    local ok_me, me = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_me or type(me) ~= "string" or not vise.native.handle_valid(me) then return end
    local ok_p, px, py, pz = get_entity_coords(me)
    if not ok_p then return end

    local now = STATE.clock
    local peds = read_nearby_peds(me)
    local max_d2 = CFG.max_dist * CFG.max_dist

    for _, ped in ipairs(peds) do
        if entity_exists(ped) and not entity_is_dead(ped) then
            local ok_c, ex, ey, ez = get_entity_coords(ped)
            if ok_c then
                local dx, dy, dz = ex - px, ey - py, ez - pz
                local d2 = dx * dx + dy * dy + dz * dz
                local rec = STATE.blips_by_ped[ped]
                if d2 <= max_d2 then
                    local stock_blip = if rec == nil then get_native_entity_blip(ped) else 0
                    if stock_blip ~= 0 then
                        sync_vertical_chevron(stock_blip)
                        continue
                    end
                    local kind = classify_ped(ped, me, math.sqrt(d2))
                    if kind ~= nil then
                        if rec == nil then
                            if STATE.blip_count < CFG.max_blips then
                                local bid, is_custom, target_sc = attach_blip(kind, ex, ey, ez)
                                if bid ~= nil then
                                    STATE.blips_by_ped[ped] = {
                                        ped = ped,
                                        blip_id = bid,
                                        kind = kind,
                                        custom_style = is_custom,
                                        last_seen = now,
                                        scale = 0.12,
                                        target_scale = target_sc,
                                        fading_out = false,
                                    }
                                    STATE.blip_count += 1
                                end
                            end
                        else
                            rec.last_seen = now
                            if rec.fading_out then
                                rec.fading_out = false
                            end
                            rec.target_scale = if rec.custom_style then 1.0 else (if kind == "neutral" then 0.50 else 0.62)
                            if rec.kind ~= kind then
                                rec.kind = kind
                                apply_dot_colour(rec.blip_id, kind, rec.custom_style)
                            end
                        end
                    elseif rec ~= nil then
                        fade_out_tracked(ped)
                    end
                elseif rec ~= nil then
                    fade_out_tracked(ped)
                end
            end
        elseif STATE.blips_by_ped[ped] ~= nil then
            if entity_exists(ped) then
                fade_out_tracked(ped)
            else
                remove_tracked(ped)
            end
        end
    end

    for ped_key, rec in pairs(STATE.blips_by_ped) do
        if not entity_exists(rec.ped) then
            remove_tracked(ped_key)
        elseif (now - rec.last_seen) > 1.0 or entity_is_dead(rec.ped) then
            fade_out_tracked(ped_key)
        end
    end
end

load_cfg()

vise.on_tick(function(dt: number)
    local step = if type(dt) == "number" and dt > 0 and dt < 0.5 then dt else (1.0 / 60.0)
    STATE.clock += step
    GameUI.update()

    if not STATE.styles_ready then
        STATE.style_retry_accum += step
        if STATE.style_retry_accum >= 1.0 then
            STATE.style_retry_accum = 0.0
            init_map_styles()
        end
    end

    STATE.move_accum += step
    if STATE.move_accum >= CFG.move_interval then
        STATE.move_accum = 0.0
        if STATE.blip_count > 0 then
            local to_remove: { string } = {}
            for ped_key, rec in pairs(STATE.blips_by_ped) do
                if rec.fading_out then
                    rec.scale = math.max(0.04, rec.scale - step * CFG.fade_out_rate)
                    if HAS_BLIP_SCALE then
                        pcall(vise.native.call, "HUD::SET_BLIP_SCALE", "i32,f32->b", rec.blip_id, rec.scale)
                    end
                    if entity_exists(rec.ped) and HAS_SET_COORDS then
                        local ok_c, ex, ey, ez = get_entity_coords(rec.ped)
                        if ok_c then
                            pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", rec.blip_id, ex, ey, ez)
                        end
                    end
                    if rec.scale <= 0.06 then
                        table.insert(to_remove, ped_key)
                    end
                elseif entity_exists(rec.ped) then
                    if HAS_SET_COORDS then
                        local ok_c, ex, ey, ez = get_entity_coords(rec.ped)
                        if ok_c then
                            pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", rec.blip_id, ex, ey, ez)
                        end
                    end
                    if rec.scale ~= rec.target_scale then
                        if rec.scale < rec.target_scale then
                            rec.scale = math.min(rec.target_scale, rec.scale + step * CFG.fade_in_rate)
                        else
                            rec.scale = math.max(rec.target_scale, rec.scale - step * CFG.fade_out_rate)
                        end
                        if HAS_BLIP_SCALE then
                            pcall(vise.native.call, "HUD::SET_BLIP_SCALE", "i32,f32->b", rec.blip_id, rec.scale)
                        end
                    end
                else
                    table.insert(to_remove, ped_key)
                end
            end
            for _, ped_key in ipairs(to_remove) do
                remove_tracked(ped_key)
            end
        end
    end

    STATE.flash_accum += step
    if STATE.flash_accum >= CFG.police_flash_interval then
        STATE.flash_accum = 0.0
        STATE.police_flash_red = not STATE.police_flash_red
        for _, rec in pairs(STATE.blips_by_ped) do
            if rec.kind == "police" then
                if rec.custom_style then
                    local next_s = style_for_kind("police")
                    if HAS_SET_STYLE then
                        pcall(vise.native.call, "MAP::_BLIP_SET_STYLE", "i32,u32->b", rec.blip_id, next_s)
                    end
                elseif HAS_ADD_MOD and HAS_REM_MOD then
                    local rem_m = if STATE.police_flash_red then MOD_BLUE else MOD_RED
                    local add_m = if STATE.police_flash_red then MOD_RED else MOD_BLUE
                    pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", rec.blip_id, rem_m)
                    pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", rec.blip_id, add_m)
                end
            end
        end
    end

    STATE.scan_accum += step
    if STATE.scan_accum >= CFG.scan_interval then
        STATE.scan_accum = 0.0
        scan_and_sync()
    end
end)

if type(vise.on_unload) == "function" then
    vise.on_unload(function()
        clear_all_blips()
        pcall(GameUI.close_all)
        log("unloaded cleanly")
    end)
end

log(string.format("v%s loaded (100%% Native Minimap Blips, VISE PLUGINS settings)", VERSION))
