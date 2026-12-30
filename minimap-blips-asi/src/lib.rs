#![allow(non_snake_case)]

use std::collections::HashMap;
use std::ffi::{c_char, c_void, CString};
use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;
use windows::core::{s, PCSTR};
use windows::Win32::System::LibraryLoader::{GetModuleFileNameA, GetModuleHandleA, GetProcAddress};

const VISE_OK: i32 = 0;
const VISE_SETTINGS_ROW_BOOL: u32 = 0;
const VISE_SETTINGS_ROW_LIST: u32 = 3;
const MAX_EVENT_BYTES: usize = 65536;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct ViseStrView {
    pub data: *const c_char,
    pub len: usize,
}
impl ViseStrView {
    fn from_static(text: &'static str) -> Self {
        Self { data: text.as_ptr() as *const c_char, len: text.len() }
    }
    fn from_str(text: &str) -> Self {
        Self { data: text.as_ptr() as *const c_char, len: text.len() }
    }
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct ViseHandle {
    pub id: u32,
    pub generation: u32,
}

#[repr(C)]
pub struct VisePluginInfoV1 {
    pub size: u32,
    pub abi_major: u16,
    pub abi_minor: u16,
    pub name: ViseStrView,
    pub version: ViseStrView,
    pub author: ViseStrView,
}

#[repr(C)]
pub struct VisePauseEntryDescV1 {
    pub size: u32,
    pub flags: u32,
    pub label: ViseStrView,
    pub on_select: Option<unsafe extern "C" fn(*mut c_void, ViseHandle) -> i32>,
    pub on_command: Option<unsafe extern "C" fn(*mut c_void, ViseHandle, *const c_void) -> i32>,
    pub user: *mut c_void,
}

#[repr(C)]
pub struct ViseHostApiV1 {
    pub size: u32,
    pub abi_major: u16,
    pub abi_minor: u16,
    pub ctx: *mut c_void,
    pub log: Option<unsafe extern "C" fn(*mut c_void, i32, ViseStrView)>,
    pub register_tick: Option<unsafe extern "C" fn(*mut c_void, TickFn, *mut c_void, *mut ViseHandle) -> i32>,
    pub unregister_tick: Option<unsafe extern "C" fn(*mut c_void, ViseHandle) -> i32>,
    pub query_capability: *const c_void,
    pub register_ui: *const c_void,
    pub unregister_ui: *const c_void,
    pub invoke_native: *const c_void,
    pub invoke_interface: *const c_void,
    pub resolve_native_name: *const c_void,
    pub is_menu_open: *const c_void,
    pub target_image: *const c_void,
    pub subscribe_event: *const c_void,
    pub unsubscribe_event: *const c_void,
    pub emit_event: Option<unsafe extern "C" fn(*mut c_void, ViseStrView, ViseStrView, u32) -> i32>,
    pub register_script: *const c_void,
    pub unregister_script: *const c_void,
    pub script_wait: *const c_void,
    pub register_hud: *const c_void,
    pub unregister_hud: *const c_void,
    pub register_key: *const c_void,
    pub unregister_key: *const c_void,
    pub register_pause_entry: Option<unsafe extern "C" fn(*mut c_void, *const VisePauseEntryDescV1, *mut ViseHandle) -> i32>,
    pub unregister_pause_entry: Option<unsafe extern "C" fn(*mut c_void, ViseHandle) -> i32>,
    pub set_pause_page_active: *const c_void,
    pub return_to_pause_entry: *const c_void,
}

type SettingsCreateFn = unsafe extern "C" fn(*mut c_void, *const c_char, *mut u32) -> i32;
type SettingsDestroyFn = unsafe extern "C" fn(*mut c_void, u32) -> i32;
type SettingsTabAddFn = unsafe extern "C" fn(*mut c_void, u32, *const c_char, *mut u32) -> i32;
type SettingsSectionAddFn = unsafe extern "C" fn(*mut c_void, u32, *const c_char, *mut u32) -> i32;
type SettingsRowAddFn = unsafe extern "C" fn(*mut c_void, u32, *const ViseSettingsRowDescV1, *mut u32) -> i32;
type SettingsRowPollFn = unsafe extern "C" fn(*mut c_void, u32, *mut i32, *mut f32, *mut i32) -> i32;
type SettingsPageOpenFn = unsafe extern "C" fn(*mut c_void, u32) -> i32;

#[repr(C)]
struct ViseSettingsRowDescV1 {
    size: u32,
    kind: u32,
    label: *const c_char,
    help: *const c_char,
    int_value: i32,
    int_min: i32,
    int_max: i32,
    int_step: i32,
    int_default: i32,
    float_value: f32,
    float_min: f32,
    float_max: f32,
    float_step: f32,
    float_default: f32,
    options: *const *const c_char,
    option_count: u32,
    flags: u32,
}

// Field-for-field match with VISE 1.2.0 vise_gameui_api_v1
#[repr(C)]
#[derive(Clone, Copy)]
struct ViseGameUiApiV1 {
    size: u32,
    version: u32,
    available: u32,
    reserved: u32,
    ctx: *mut c_void,

    status: *const c_void,
    notice_show: *const c_void,
    notice_cancel: *const c_void,
    hud_show: *const c_void,
    hud_poll: *const c_void,
    prompt_show: *const c_void,
    prompt_pressed: *const c_void,
    prompt_hide: *const c_void,
    group_show: *const c_void,
    group_poll: *const c_void,
    group_close: *const c_void,
    page_show: *const c_void,
    page_close: *const c_void,
    page_update: *const c_void,
    page_poll: *const c_void,
    phone_app_add: *const c_void,
    phone_app_remove: *const c_void,
    phone_reminder_add: *const c_void,
    phone_message_send: *const c_void,
    phone_feed_post: *const c_void,
    phone_wallpaper_set: *const c_void,
    phone_picture_set: *const c_void,
    pause_row_add: *const c_void,
    pause_row_remove: *const c_void,
    settings_section_add: *const c_void,
    settings_section_remove: *const c_void,
    settings_row_add: *const c_void,
    settings_row_remove: *const c_void,
    settings_row_add_ex: *const c_void,
    settings_row_poll: *const c_void,
    radio_station_add: *const c_void,
    radio_station_remove: *const c_void,
    radio_tile_set: *const c_void,
    picture_load: *const c_void,
    picture_release: *const c_void,
    picture_bind: *const c_void,
    game_atlas: *const c_void,
    texture_set_request: *const c_void,
    texture_set_release: *const c_void,
    phone_is_open: *const c_void,
    phone_screen_rect: *const c_void,
    phone_set_screen_rect: *const c_void,
    phone_contact_add: *const c_void,
    phone_contact_remove: *const c_void,
    phone_contact_poll: *const c_void,
    phone_app_poll: *const c_void,
    mission_flag_get: *const c_void,
    phone_app_add_clone: *const c_void,
    phone_app_lock: *const c_void,
    save_data_get: *const c_void,
    save_data_set: *const c_void,
    phone_label_watch: *const c_void,
    phone_label_show: *const c_void,
    phone_label_rows: *const c_void,
    page_update_buttons: *const c_void,
    text_key: *const c_void,
    text_key_release: *const c_void,
    phone_call_show: *const c_void,
    phone_call_update: *const c_void,
    phone_call_end: *const c_void,
    phone_call_state: *const c_void,
    map_style_add: *const c_void,
    map_style_remove: *const c_void,
    map_sprite_add: *const c_void,
    map_sprite_remove: *const c_void,
    map_row_add: *const c_void,
    map_row_remove: *const c_void,
    phone_home_apps: *const c_void,
    phone_selected_app: *const c_void,
    phone_open_app: *const c_void,
    phone_messages: *const c_void,
    picture_rgba: *const c_void,
    phone_grid_snapshot: *const c_void,
    map_sprite_swap: *const c_void,
    text_set: *const c_void,
    text_clear: *const c_void,
    phone_screen_state: *const c_void,
    phone_overlay_set: *const c_void,
    phone_contact_callable_add: *const c_void,
    phone_contact_callable_remove: *const c_void,
    phone_contact_callable_clear: *const c_void,
    phone_contact_callable_poll: *const c_void,
    phone_contact_callable_choose: *const c_void,
    prompt_show_for: *const c_void,
    prompt_shown: *const c_void,
    picture_key: *const c_void,
    picture_source: *const c_void,
    text_override: *const c_void,
    phone_select_watch: *const c_void,
    phone_select_poll: *const c_void,
    prompt_stack_snapshot: *const c_void,
    save_data_reset: *const c_void,
    phone_app_dot: *const c_void,
    pause_close: *const c_void,
    need_text: *const c_void,
    glyph_atlas: *const c_void,

    settings_page_create: Option<SettingsCreateFn>,
    settings_page_destroy: Option<SettingsDestroyFn>,
    settings_page_tab_add: Option<SettingsTabAddFn>,
    settings_page_section_add: Option<SettingsSectionAddFn>,
    settings_page_row_add: Option<SettingsRowAddFn>,
    settings_page_row_set_int: *const c_void,
    settings_page_row_set_float: *const c_void,
    settings_page_row_set_range: *const c_void,
    settings_page_row_poll: Option<SettingsRowPollFn>,
    settings_page_open: Option<SettingsPageOpenFn>,
    settings_page_is_open: *const c_void,
    settings_page_row_set_help: *const c_void,
    settings_page_get_focused_row: *const c_void,
    settings_page_select_tab: *const c_void,

    raster_frame: *const c_void,
    sprite_budget: *const c_void,
}

impl Default for ViseGameUiApiV1 {
    fn default() -> Self {
        unsafe { std::mem::zeroed() }
    }
}
unsafe impl Send for ViseGameUiApiV1 {}
unsafe impl Sync for ViseGameUiApiV1 {}

type GetGameUiApiFn = unsafe extern "C" fn(*mut c_void, u32) -> i32;

#[derive(Clone)]
struct SavedPrefs {
    mm_enabled: bool,
    mm_enemies: bool,
    mm_police: bool,
    mm_story: bool,
    mm_armed: bool,
    mm_neutral: bool,
    mm_mode: i32,
    mm_hide_chev: bool,
    mm_col_enemy: i32,
    mm_col_pa: i32,
    mm_col_pb: i32,
    mm_col_armed: i32,
    mm_col_story: i32,
    mm_col_neutral: i32,
    mm_dot_size: i32,
    mm_neut_size: i32,
}

// Locked-in verified defaults matching user's 2h session config:
// Cop Exact (0xA0ED772A) [idx 4], Compact dot & neutral sizes [idx 1], elevation arrows preserved
impl Default for SavedPrefs {
    fn default() -> Self {
        Self {
            mm_enabled: true,
            mm_enemies: true,
            mm_police: true,
            mm_story: true,
            mm_armed: true,
            mm_neutral: true,
            mm_mode: 4,
            mm_hide_chev: false,
            mm_col_enemy: 0,
            mm_col_pa: 2,
            mm_col_pb: 0,
            mm_col_armed: 4,
            mm_col_story: 6,
            mm_col_neutral: 8,
            mm_dot_size: 1,
            mm_neut_size: 1,
        }
    }
}

struct MinimapPage {
    page_id: u32,
    r_enabled: u32,
    r_enemies: u32,
    r_police: u32,
    r_story: u32,
    r_armed: u32,
    r_neutral: u32,
    r_mode: u32,
    r_hide_chev: u32,
    r_col_enemy: u32,
    r_col_pa: u32,
    r_col_pb: u32,
    r_col_armed: u32,
    r_col_story: u32,
    r_col_neutral: u32,
    r_dot_size: u32,
    r_neut_size: u32,
}

static HOST_PTR: Mutex<usize> = Mutex::new(0);
static API_CACHE: Mutex<Option<ViseGameUiApiV1>> = Mutex::new(None);
static MM_STATE: Mutex<Option<MinimapPage>> = Mutex::new(None);
static PREFS: Mutex<Option<SavedPrefs>> = Mutex::new(None);
static MM_PAUSE_H: Mutex<ViseHandle> = Mutex::new(ViseHandle { id: 0, generation: 0 });
static TICK_H: Mutex<ViseHandle> = Mutex::new(ViseHandle { id: 0, generation: 0 });
static PAUSE_REG_DONE: AtomicBool = AtomicBool::new(false);
static INITIAL_SYNC_SENT: AtomicBool = AtomicBool::new(false);
static SYNC_DELAY: Mutex<f64> = Mutex::new(0.0);
static POLL_ACCUM: Mutex<f64> = Mutex::new(0.0);

type TickFn = unsafe extern "C" fn(*mut c_void, f64);

const MODES: [&str; 6] = [
    "Cop Zero-3D (0x05F205E6)",
    "No-3D Root (0x84A8A359)",
    "No-3D Scaled (0x67531502)",
    "Never-3D Radar (0xE9EBA7E2)",
    "Cop Exact (0xA0ED772A)",
    "Safehouse Native (0xFA79D23F)",
];
const COLORS: [&str; 10] = [
    "Crimson Red", "Coral Red", "Cobalt Blue", "Cyan", "Amber Gold",
    "Emerald Green", "Neon Pink", "Royal Purple", "Pure White", "Warm Orange",
];
const DOT_SIZES: [&str; 5] = ["Tiny", "Compact", "Standard", "Large", "XL"];
const DOT_VALS: [f32; 5] = [0.30, 0.38, 0.46, 0.54, 0.64];
const NEUT_SIZES: [&str; 5] = ["Tiny", "Compact", "Standard", "Large", "XL"];
const NEUT_VALS: [f32; 5] = [0.22, 0.28, 0.34, 0.42, 0.50];

fn log_msg(msg: &str) {
    let ptr = *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner());
    if ptr == 0 {
        return;
    }
    unsafe {
        let host = &*(ptr as *const ViseHostApiV1);
        if let Some(f) = host.log {
            let line = format!("[MinimapBlips] {msg}");
            f(host.ctx, 1, ViseStrView::from_str(&line));
        }
    }
}

fn emit_event(topic: &str, payload: &str) {
    let ptr = *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner());
    if ptr == 0 || payload.len() > MAX_EVENT_BYTES {
        return;
    }
    unsafe {
        let host = &*(ptr as *const ViseHostApiV1);
        if let Some(f) = host.emit_event {
            let _ = f(host.ctx, ViseStrView::from_str(topic), ViseStrView::from_str(payload), 1);
        }
    }
}

fn cfg_paths() -> Option<(PathBuf, PathBuf)> {
    let mut buf = [0u8; 1024];
    let len = unsafe {
        let hmod = GetModuleHandleA(s!("minimap-blips.asi")).ok()?;
        GetModuleFileNameA(Some(hmod), &mut buf) as usize
    };
    if len == 0 || len >= buf.len() {
        return None;
    }
    let dll_path = PathBuf::from(String::from_utf8_lossy(&buf[..len]).to_string());
    let bin_dir = dll_path.parent()?.parent()?;
    Some((
        bin_dir.join("mods").join("minimap_blips.cfg"),
        bin_dir.join("mods").join("gremlin_minimap_vise.cfg"),
    ))
}

fn load_prefs() -> SavedPrefs {
    let mut p = SavedPrefs::default();
    let Some((primary, legacy)) = cfg_paths() else { return p };
    let text = fs::read_to_string(&primary)
        .or_else(|_| fs::read_to_string(&legacy));
    let Ok(text) = text else { return p };

    let mut map = HashMap::new();
    for line in text.lines() {
        if let Some((k, v)) = line.split_once('=') {
            if let Ok(iv) = v.trim().parse::<i32>() {
                map.insert(k.trim().to_string(), iv);
            }
        }
    }
    let gb = |k: &str, def: bool| map.get(k).map(|v| *v != 0).unwrap_or(def);
    let gi = |k: &str, def: i32, lo: i32, hi: i32| map.get(k).copied().unwrap_or(def).clamp(lo, hi);

    p.mm_enabled = gb("mm_enabled", p.mm_enabled);
    p.mm_enemies = gb("mm_enemies", p.mm_enemies);
    p.mm_police = gb("mm_police", p.mm_police);
    p.mm_story = gb("mm_story", p.mm_story);
    p.mm_armed = gb("mm_armed", p.mm_armed);
    p.mm_neutral = gb("mm_neutral", p.mm_neutral);
    p.mm_mode = gi("mm_mode", p.mm_mode, 0, (MODES.len() as i32) - 1);
    p.mm_hide_chev = gb("mm_hide_chev", p.mm_hide_chev);
    p.mm_col_enemy = gi("mm_col_enemy", p.mm_col_enemy, 0, (COLORS.len() as i32) - 1);
    p.mm_col_pa = gi("mm_col_pa", p.mm_col_pa, 0, (COLORS.len() as i32) - 1);
    p.mm_col_pb = gi("mm_col_pb", p.mm_col_pb, 0, (COLORS.len() as i32) - 1);
    p.mm_col_armed = gi("mm_col_armed", p.mm_col_armed, 0, (COLORS.len() as i32) - 1);
    p.mm_col_story = gi("mm_col_story", p.mm_col_story, 0, (COLORS.len() as i32) - 1);
    p.mm_col_neutral = gi("mm_col_neutral", p.mm_col_neutral, 0, (COLORS.len() as i32) - 1);
    p.mm_dot_size = gi("mm_dot_size", p.mm_dot_size, 0, (DOT_SIZES.len() as i32) - 1);
    p.mm_neut_size = gi("mm_neut_size", p.mm_neut_size, 0, (NEUT_SIZES.len() as i32) - 1);
    p
}

fn save_prefs(p: &SavedPrefs) {
    let Some((path, _)) = cfg_paths() else { return };
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let b = |v: bool| if v { 1 } else { 0 };
    let body = format!(
        "mm_enabled={}\nmm_enemies={}\nmm_police={}\nmm_story={}\nmm_armed={}\nmm_neutral={}\n\
         mm_mode={}\nmm_hide_chev={}\nmm_col_enemy={}\nmm_col_pa={}\nmm_col_pb={}\n\
         mm_col_armed={}\nmm_col_story={}\nmm_col_neutral={}\nmm_dot_size={}\nmm_neut_size={}\n",
        b(p.mm_enabled), b(p.mm_enemies), b(p.mm_police), b(p.mm_story), b(p.mm_armed), b(p.mm_neutral),
        p.mm_mode, b(p.mm_hide_chev), p.mm_col_enemy, p.mm_col_pa, p.mm_col_pb,
        p.mm_col_armed, p.mm_col_story, p.mm_col_neutral, p.mm_dot_size, p.mm_neut_size,
    );
    let _ = fs::write(&path, body);
}

fn current_prefs() -> SavedPrefs {
    let mut guard = PREFS.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(ref p) = *guard {
        return p.clone();
    }
    let loaded = load_prefs();
    *guard = Some(loaded.clone());
    loaded
}

fn broadcast_full_prefs(p: &SavedPrefs) {
    let ds = DOT_VALS.get(p.mm_dot_size as usize).copied().unwrap_or(0.38);
    let ns = NEUT_VALS.get(p.mm_neut_size as usize).copied().unwrap_or(0.28);
    let mm_json = format!(
        r#"{{"enabled":{},"enemies":{},"police":{},"story":{},"white":{},"neutral":{},"parent_idx":{},"hide_chevrons":{},"col_enemy":{},"col_police_a":{},"col_police_b":{},"col_armed":{},"col_story":{},"col_neutral":{},"dot_scale":{:.2},"neutral_scale":{:.2}}}"#,
        p.mm_enabled, p.mm_enemies, p.mm_police, p.mm_story, p.mm_armed, p.mm_neutral,
        p.mm_mode + 1, p.mm_hide_chev,
        p.mm_col_enemy + 1, p.mm_col_pa + 1, p.mm_col_pb + 1,
        p.mm_col_armed + 1, p.mm_col_story + 1, p.mm_col_neutral + 1,
        ds, ns,
    );
    emit_event("enemyblips:cfg", &mm_json);
}

unsafe fn resolve_api() -> Option<ViseGameUiApiV1> {
    if let Some(a) = *API_CACHE.lock().unwrap_or_else(|e| e.into_inner()) {
        return Some(a);
    }
    let hmod = match GetModuleHandleA(s!("vise_core.dll")) {
        Ok(h) => h,
        Err(_) => {
            log_msg("resolve_api: vise_core.dll module handle not found");
            return None;
        }
    };
    let Some(proc_addr) = GetProcAddress(hmod, PCSTR(c"vise_core_get_gameui_api".as_ptr() as *const u8)) else {
        log_msg("resolve_api: vise_core_get_gameui_api export missing");
        return None;
    };
    let get_api: GetGameUiApiFn = std::mem::transmute(proc_addr);
    let mut api = ViseGameUiApiV1::default();
    let expected = std::mem::size_of::<ViseGameUiApiV1>() as u32;
    let rc = get_api(&mut api as *mut _ as *mut c_void, expected);
    if rc == 0 || api.available == 0 || api.ctx.is_null() {
        return None;
    }
    if api.settings_page_create.is_none() || api.settings_page_open.is_none() {
        return None;
    }
    *API_CACHE.lock().unwrap_or_else(|e| e.into_inner()) = Some(api);
    Some(api)
}

unsafe fn add_bool(api: &ViseGameUiApiV1, sec: u32, label: &str, help: &str, val: bool) -> u32 {
    let cl = CString::new(label).unwrap_or_default();
    let ch = CString::new(help).unwrap_or_default();
    let desc = ViseSettingsRowDescV1 {
        size: std::mem::size_of::<ViseSettingsRowDescV1>() as u32,
        kind: VISE_SETTINGS_ROW_BOOL,
        label: cl.as_ptr(),
        help: ch.as_ptr(),
        int_value: if val { 1 } else { 0 },
        int_min: 0, int_max: 1, int_step: 1, int_default: if val { 1 } else { 0 },
        float_value: 0.0, float_min: 0.0, float_max: 0.0, float_step: 0.0, float_default: 0.0,
        options: std::ptr::null(), option_count: 0, flags: 0,
    };
    let mut id = 0u32;
    if let Some(f) = api.settings_page_row_add {
        let _ = f(api.ctx, sec, &desc, &mut id);
    }
    id
}

unsafe fn add_list(api: &ViseGameUiApiV1, sec: u32, label: &str, help: &str, opts: &[&str], idx: i32) -> u32 {
    let cl = CString::new(label).unwrap_or_default();
    let ch = CString::new(help).unwrap_or_default();
    let cs: Vec<CString> = opts.iter().map(|s| CString::new(*s).unwrap_or_default()).collect();
    let ptrs: Vec<*const c_char> = cs.iter().map(|c| c.as_ptr()).collect();
    let desc = ViseSettingsRowDescV1 {
        size: std::mem::size_of::<ViseSettingsRowDescV1>() as u32,
        kind: VISE_SETTINGS_ROW_LIST,
        label: cl.as_ptr(),
        help: ch.as_ptr(),
        int_value: idx,
        int_min: 0, int_max: (opts.len() as i32).saturating_sub(1), int_step: 1, int_default: idx,
        float_value: 0.0, float_min: 0.0, float_max: 0.0, float_step: 0.0, float_default: 0.0,
        options: ptrs.as_ptr(), option_count: ptrs.len() as u32, flags: 0,
    };
    let mut id = 0u32;
    if let Some(f) = api.settings_page_row_add {
        let _ = f(api.ctx, sec, &desc, &mut id);
    }
    id
}

unsafe fn make_tab(api: &ViseGameUiApiV1, page: u32, name: &str) -> u32 {
    let c = CString::new(name).unwrap_or_default();
    let mut tid = 0u32;
    if let Some(f) = api.settings_page_tab_add {
        if f(api.ctx, page, c.as_ptr(), &mut tid) == VISE_OK {
            return tid;
        }
    }
    0
}

unsafe fn make_sec(api: &ViseGameUiApiV1, tab: u32, name: &str) -> u32 {
    if tab == 0 {
        return 0;
    }
    let c = CString::new(name).unwrap_or_default();
    let mut sid = 0u32;
    if let Some(f) = api.settings_page_section_add {
        if f(api.ctx, tab, c.as_ptr(), &mut sid) == VISE_OK {
            return sid;
        }
    }
    0
}

unsafe fn ensure_minimap_page() -> bool {
    if MM_STATE.lock().map(|g| g.is_some()).unwrap_or(false) {
        return true;
    }
    let Some(api) = resolve_api() else { return false };
    let p = current_prefs();
    let ct = CString::new("Minimap Blips").unwrap();
    let mut pid = 0u32;
    let rc = (api.settings_page_create.unwrap())(api.ctx, ct.as_ptr(), &mut pid);
    if rc != VISE_OK || pid == 0 {
        log_msg(&format!("ensure_minimap_page: create failed rc={rc} pid={pid}"));
        return false;
    }
    let t1 = make_tab(&api, pid, "Filters & Mode");
    let s1 = make_sec(&api, t1, "Minimap Pedestrians & Police");
    let r_enabled = add_bool(&api, s1, "Enable Minimap Blips", "Show tactical & pedestrian radar dots.", p.mm_enabled);
    let r_enemies = add_bool(&api, s1, "Hostile Enemies", "Show hostile attackers on the minimap.", p.mm_enemies);
    let r_police = add_bool(&api, s1, "Police & Patrols", "Show flashing cop dots on the minimap.", p.mm_police);
    let r_story = add_bool(&api, s1, "Story NPCs", "Show story characters on the minimap.", p.mm_story);
    let r_armed = add_bool(&api, s1, "Armed Civilians", "Show armed civilians on the minimap.", p.mm_armed);
    let r_neutral = add_bool(&api, s1, "Normal Pedestrians", "Show regular pedestrians on the minimap.", p.mm_neutral);

    let s1b = make_sec(&api, t1, "Native Radar Strategy");
    let r_mode = add_list(
        &api, s1b, "Native Blip Style Parent",
        "Native radar/map-only parent style (zero 3D world icons, automatic minimap hide & zoom).",
        &MODES, p.mm_mode,
    );
    let r_hide_chev = add_bool(&api, s1b, "Hide Elevation Arrows", "Hide minimap height arrows on native blips.", p.mm_hide_chev);

    let t2 = make_tab(&api, pid, "Colors & Sizing");
    let s2 = make_sec(&api, t2, "Custom Blip Colors");
    let r_col_enemy = add_list(&api, s2, "Enemy Color", "Color preset for hostile enemies.", &COLORS, p.mm_col_enemy);
    let r_col_pa = add_list(&api, s2, "Police Flash A", "First alternating police flash color.", &COLORS, p.mm_col_pa);
    let r_col_pb = add_list(&api, s2, "Police Flash B", "Second alternating police flash color.", &COLORS, p.mm_col_pb);
    let r_col_armed = add_list(&api, s2, "Armed Color", "Color preset for armed civilians.", &COLORS, p.mm_col_armed);
    let r_col_story = add_list(&api, s2, "Story NPC Color", "Color preset for story characters.", &COLORS, p.mm_col_story);
    let r_col_neutral = add_list(&api, s2, "Normal Ped Color", "Color preset for normal pedestrians.", &COLORS, p.mm_col_neutral);

    let s2b = make_sec(&api, t2, "Dot Visual Size");
    let r_dot_size = add_list(&api, s2b, "Enemy / Cop / Armed Size", "Visual radius baked into custom circle sprites.", &DOT_SIZES, p.mm_dot_size);
    let r_neut_size = add_list(&api, s2b, "Normal Ped Size", "Visual radius baked into normal pedestrian dots.", &NEUT_SIZES, p.mm_neut_size);

    *MM_STATE.lock().unwrap_or_else(|e| e.into_inner()) = Some(MinimapPage {
        page_id: pid,
        r_enabled, r_enemies, r_police, r_story, r_armed, r_neutral,
        r_mode, r_hide_chev,
        r_col_enemy, r_col_pa, r_col_pb, r_col_armed, r_col_story, r_col_neutral,
        r_dot_size, r_neut_size,
    });
    true
}

unsafe fn poll_row(api: &ViseGameUiApiV1, row_id: u32) -> Option<i32> {
    if row_id == 0 {
        return None;
    }
    let f = api.settings_page_row_poll?;
    let mut iv = 0i32;
    let mut fv = 0.0f32;
    let mut changed = 0i32;
    if f(api.ctx, row_id, &mut iv, &mut fv, &mut changed) == VISE_OK && changed != 0 {
        Some(iv)
    } else {
        None
    }
}

unsafe extern "C" fn on_select_minimap(_user: *mut c_void, _entry: ViseHandle) -> i32 {
    if ensure_minimap_page() {
        let api_opt = *API_CACHE.lock().unwrap_or_else(|e| e.into_inner());
        let pid_opt = MM_STATE.lock().unwrap_or_else(|e| e.into_inner()).as_ref().map(|s| s.page_id);
        if let (Some(api), Some(pid)) = (api_opt, pid_opt) {
            if let Some(open) = api.settings_page_open {
                let rc = open(api.ctx, pid);
                return if rc == VISE_OK { 1 } else { 0 };
            }
        }
    }
    0
}

unsafe extern "C" fn on_tick(_user: *mut c_void, dt: f64) {
    if !PAUSE_REG_DONE.swap(true, Ordering::AcqRel) {
        let _ = current_prefs();
        let ptr = *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner());
        if ptr != 0 {
            let h = &*(ptr as *const ViseHostApiV1);
            if h.abi_major == 1 && h.abi_minor >= 5 {
                if let Some(reg) = h.register_pause_entry {
                    let d1 = VisePauseEntryDescV1 {
                        size: std::mem::size_of::<VisePauseEntryDescV1>() as u32,
                        flags: 0,
                        label: ViseStrView::from_static("Minimap Blips"),
                        on_select: Some(on_select_minimap),
                        on_command: None,
                        user: std::ptr::null_mut(),
                    };
                    let mut ph1 = ViseHandle::default();
                    if reg(h.ctx, &d1, &mut ph1) == VISE_OK && ph1.id != 0 {
                        *MM_PAUSE_H.lock().unwrap_or_else(|e| e.into_inner()) = ph1;
                        log_msg("Registered VISE PLUGINS entry 'Minimap Blips'");
                    }
                }
            }
        }
    }

    if !INITIAL_SYNC_SENT.load(Ordering::Acquire) {
        if let Ok(mut d) = SYNC_DELAY.lock() {
            *d += dt.max(0.0);
            if *d >= 3.5 && !INITIAL_SYNC_SENT.swap(true, Ordering::AcqRel) {
                let p = current_prefs();
                broadcast_full_prefs(&p);
            }
        }
    }

    let Ok(mut acc) = POLL_ACCUM.lock() else { return };
    *acc += dt.max(0.0);
    if *acc < 0.1 {
        return;
    }
    *acc = 0.0;

    let Some(api) = *API_CACHE.lock().unwrap_or_else(|e| e.into_inner()) else { return };
    let mut prefs_dirty = false;
    let mut prefs = current_prefs();

    if let Some(r) = MM_STATE.lock().unwrap_or_else(|e| e.into_inner()).as_ref() {
        let mut ups = Vec::new();
        if let Some(v) = poll_row(&api, r.r_enabled) {
            prefs.mm_enabled = v != 0; prefs_dirty = true;
            ups.push(format!(r#""enabled":{}"#, prefs.mm_enabled));
        }
        if let Some(v) = poll_row(&api, r.r_enemies) {
            prefs.mm_enemies = v != 0; prefs_dirty = true;
            ups.push(format!(r#""enemies":{}"#, prefs.mm_enemies));
        }
        if let Some(v) = poll_row(&api, r.r_police) {
            prefs.mm_police = v != 0; prefs_dirty = true;
            ups.push(format!(r#""police":{}"#, prefs.mm_police));
        }
        if let Some(v) = poll_row(&api, r.r_story) {
            prefs.mm_story = v != 0; prefs_dirty = true;
            ups.push(format!(r#""story":{}"#, prefs.mm_story));
        }
        if let Some(v) = poll_row(&api, r.r_armed) {
            prefs.mm_armed = v != 0; prefs_dirty = true;
            ups.push(format!(r#""white":{}"#, prefs.mm_armed));
        }
        if let Some(v) = poll_row(&api, r.r_neutral) {
            prefs.mm_neutral = v != 0; prefs_dirty = true;
            ups.push(format!(r#""neutral":{}"#, prefs.mm_neutral));
        }
        if let Some(i) = poll_row(&api, r.r_mode) {
            prefs.mm_mode = i.clamp(0, (MODES.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""parent_idx":{}"#, prefs.mm_mode + 1));
        }
        if let Some(v) = poll_row(&api, r.r_hide_chev) {
            prefs.mm_hide_chev = v != 0; prefs_dirty = true;
            ups.push(format!(r#""hide_chevrons":{}"#, prefs.mm_hide_chev));
        }
        if let Some(i) = poll_row(&api, r.r_col_enemy) {
            prefs.mm_col_enemy = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_enemy":{}"#, prefs.mm_col_enemy + 1));
        }
        if let Some(i) = poll_row(&api, r.r_col_pa) {
            prefs.mm_col_pa = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_police_a":{}"#, prefs.mm_col_pa + 1));
        }
        if let Some(i) = poll_row(&api, r.r_col_pb) {
            prefs.mm_col_pb = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_police_b":{}"#, prefs.mm_col_pb + 1));
        }
        if let Some(i) = poll_row(&api, r.r_col_armed) {
            prefs.mm_col_armed = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_armed":{}"#, prefs.mm_col_armed + 1));
        }
        if let Some(i) = poll_row(&api, r.r_col_story) {
            prefs.mm_col_story = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_story":{}"#, prefs.mm_col_story + 1));
        }
        if let Some(i) = poll_row(&api, r.r_col_neutral) {
            prefs.mm_col_neutral = i.clamp(0, (COLORS.len() as i32) - 1); prefs_dirty = true;
            ups.push(format!(r#""col_neutral":{}"#, prefs.mm_col_neutral + 1));
        }
        if let Some(i) = poll_row(&api, r.r_dot_size) {
            prefs.mm_dot_size = i.clamp(0, (DOT_SIZES.len() as i32) - 1); prefs_dirty = true;
            let ds = DOT_VALS.get(prefs.mm_dot_size as usize).copied().unwrap_or(0.38);
            ups.push(format!(r#""dot_scale":{ds:.2}"#));
        }
        if let Some(i) = poll_row(&api, r.r_neut_size) {
            prefs.mm_neut_size = i.clamp(0, (NEUT_SIZES.len() as i32) - 1); prefs_dirty = true;
            let ns = NEUT_VALS.get(prefs.mm_neut_size as usize).copied().unwrap_or(0.28);
            ups.push(format!(r#""neutral_scale":{ns:.2}"#));
        }
        if !ups.is_empty() {
            let json = format!("{{{}}}", ups.join(","));
            emit_event("enemyblips:cfg", &json);
        }
    }

    if prefs_dirty {
        *PREFS.lock().unwrap_or_else(|e| e.into_inner()) = Some(prefs.clone());
        save_prefs(&prefs);
    }
}

#[no_mangle]
pub unsafe extern "C" fn vise_plugin_init(
    host: *const ViseHostApiV1,
    info: *mut VisePluginInfoV1,
) -> i32 {
    if host.is_null() || info.is_null() {
        return 1;
    }
    let h = &*host;
    if h.abi_major != 1 || h.abi_minor < 5 || h.size < std::mem::size_of::<ViseHostApiV1>() as u32 {
        return 1;
    }
    let out = &mut *info;
    out.size = std::mem::size_of::<VisePluginInfoV1>() as u32;
    out.abi_major = 1;
    out.abi_minor = h.abi_minor.min(11);
    out.name = ViseStrView::from_static("Minimap Blips Settings");
    out.version = ViseStrView::from_static(env!("CARGO_PKG_VERSION"));
    out.author = ViseStrView::from_static("lethaltoast");
    *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner()) = host as usize;
    PAUSE_REG_DONE.store(false, Ordering::Relaxed);
    INITIAL_SYNC_SENT.store(false, Ordering::Relaxed);
    if let Ok(mut d) = SYNC_DELAY.lock() {
        *d = 0.0;
    }
    if let Some(reg_tick) = h.register_tick {
        let mut th = ViseHandle::default();
        if reg_tick(h.ctx, on_tick, std::ptr::null_mut(), &mut th) == VISE_OK {
            *TICK_H.lock().unwrap_or_else(|e| e.into_inner()) = th;
        }
    }
    0
}

#[no_mangle]
pub unsafe extern "C" fn vise_plugin_shutdown() {
    let ptr = *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner());
    if ptr != 0 {
        let h = &*(ptr as *const ViseHostApiV1);
        if let Some(unreg_t) = h.unregister_tick {
            let th = *TICK_H.lock().unwrap_or_else(|e| e.into_inner());
            if th.id != 0 {
                let _ = unreg_t(h.ctx, th);
            }
        }
        if let Some(unreg_p) = h.unregister_pause_entry {
            let p1 = *MM_PAUSE_H.lock().unwrap_or_else(|e| e.into_inner());
            if p1.id != 0 {
                let _ = unreg_p(h.ctx, p1);
            }
        }
    }
    if let Some(api) = API_CACHE.lock().unwrap_or_else(|e| e.into_inner()).take() {
        if let Some(destroy) = api.settings_page_destroy {
            if let Some(mm) = MM_STATE.lock().unwrap_or_else(|e| e.into_inner()).take() {
                let _ = destroy(api.ctx, mm.page_id);
            }
        }
    }
    *HOST_PTR.lock().unwrap_or_else(|e| e.into_inner()) = 0;
}
