-- Chen Pro v4.0.0 (Patch 7.42a / Umbrella API v2.0)
-- Base architecture: tinker_pro.lua (qLocalization, panel_frame/theme, HUD edge dock, toasts, farm map, CHN1 profiles, inv badges)
-- Auto-updater: puck_pro.lua (HEAD ref SHA resolution, multi-mirror fallback, changelog history card, cross-script stacking, atomic writes)
-- Chen engines: Chen Creeps (Humanizer controller, modes, smart spells) + Anoint/Martyrdom 7.42a Chain + HoG Predictor + Push/Stack/Farm

local qLocalization = (function()
	local lib = {}

	local state = {
		lang = (Menu and type(Menu.Find) == "function")
			and Menu.Find("SettingsHidden", "", "", "", "Main", "Language") or nil,
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers = {}

	function helpers.resolve(root, path)
		for key in path:gmatch("[^.]+") do
			if type(root) ~= "table" then
				return nil
			end
			root = root[key]
		end
		return root
	end

	function helpers.is_object(value)
		return type(value) == "table" or type(value) == "userdata"
	end

	function helpers.has_method(object, name)
		return helpers.is_object(object) and type(object[name]) == "function"
	end

	function helpers.is_menu_object(value)
		return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
	end

	function helpers.is_list(value)
		if type(value) ~= "table" or #value == 0 then
			return false
		end
		for i = 1, #value do
			if type(value[i]) ~= "string" then
				return false
			end
		end
		return true
	end

	function helpers.is_indexed_list(object)
		return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
	end

	function lib.new(translations)
		local languages = {}
		if state.lang and type(state.lang.List) == "function" then
			for i, name in ipairs(state.lang:List() or {}) do
				local code = name:match("%a+")
				if code and translations[code] then
					languages[i - 1] = code
				end
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
		}

		local methods = {}

		function methods.get_language(language_index)
			if language_index == nil and state.lang and type(state.lang.Get) == "function" then
				language_index = state.lang:Get()
			end
			if language_index ~= nil and localization.languages[language_index] then
				return localization.languages[language_index]
			end
			if Steam and type(Steam.GetGameLanguage) == "function" then
				local gl = Steam.GetGameLanguage()
				if type(gl) == "string" and gl:lower():find("rus", 1, true) and translations.ru then
					return "ru"
				end
			end
			return "en"
		end

		function methods.localize(path, language_index)
			if type(path) ~= "string" then
				return path
			end
			local language = methods.get_language(language_index)
			return helpers.resolve(localization.translations[language], path)
				or helpers.resolve(localization.translations.en, path)
				or path
		end

		function methods.has(path)
			if type(path) ~= "string" then
				return false
			end
			return helpers.resolve(localization.translations.en, path) ~= nil
				or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
		end

		function methods.localize_items(items, language_index)
			local result, localized = {}, false
			for i = 1, #items do
				local value = items[i]
				if methods.has(value) then
					result[i] = methods.localize(value, language_index)
					localized = true
				else
					result[i] = value
				end
			end
			return result, localized
		end

		function methods.apply(object, kind, path, language_index)
			if kind == "label" then
				object:ForceLocalization(methods.localize(path, language_index))
			elseif kind == "tooltip" then
				object:ToolTip(methods.localize(path, language_index))
			elseif kind == "items" then
				local value = object:Get()
				object:Update((methods.localize_items(path, language_index)))
				object:Set(value)
			end
		end

		function methods.track(object, kind, path, apply_now)
			local record = localization.objects[object]
			if record == nil then
				record = {}
				localization.objects[object] = record
			end
			record[kind] = path
			if apply_now then
				methods.apply(object, kind, path)
			end
		end

		function methods.register(object, path)
			if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
				return
			end
			methods.track(object, "label", path, true)
		end

		function methods.update(language_index)
			for object, record in pairs(localization.objects) do
				for kind, path in pairs(record) do
					pcall(methods.apply, object, kind, path, language_index)
				end
			end
		end

		function methods.wrap(target, bind_self)
			if not helpers.is_object(target) then
				return target
			end
			local proxy
			proxy = setmetatable({}, {
				__index = function(_, key)
					local member = target[key]
					if type(member) ~= "function" then
						return member
					end
					return function(...)
						local args = table.pack(...)
						if bind_self and args[1] == proxy then
							table.remove(args, 1)
							args.n = args.n - 1
						end
						if key == "Switch" and args.n < 2 then
							args[2] = false
							args.n = 2
						end
						local name_path, item_paths
						if setters[key] then
							if methods.has(args[1]) then
								methods.track(target, setters[key], args[1], false)
								args[1] = methods.localize(args[1])
							end
						else
							local name_index = bind_self and 1 or args.n
							if methods.has(args[name_index]) then
								name_path = args[name_index]
							end
							local items_index
							if key == "Combo" then
								items_index = 2
							elseif key == "Update" and helpers.is_indexed_list(target) then
								items_index = 1
							end
							if items_index ~= nil and helpers.is_list(args[items_index]) then
								local items, localized = methods.localize_items(args[items_index])
								if localized then
									item_paths = args[items_index]
									args[items_index] = items
								end
							end
						end
						local results
						if bind_self then
							results = table.pack(member(target, table.unpack(args, 1, args.n)))
						else
							results = table.pack(member(table.unpack(args, 1, args.n)))
						end
						for i = 1, results.n do
							local result = results[i]
							if helpers.is_menu_object(result) then
								if name_path then
									methods.register(result, name_path)
								end
								if item_paths then
									methods.track(result, "items", item_paths, false)
									item_paths = nil
								end
								results[i] = methods.wrap(result, true)
							end
						end
						if item_paths then
							methods.track(target, "items", item_paths, false)
						end
						return table.unpack(results, 1, results.n)
					end
				end,
				__newindex = function(_, key, value)
					target[key] = value
				end,
			})
			return proxy
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,
			Get = methods.localize,
			Localize = methods.localize,
			Update = methods.update,
			Register = methods.register,
			Wrap = methods.wrap,
			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang and type(state.lang.SetCallback) == "function" then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()
			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	end

	return lib
end)()

local localization = qLocalization.new({
	en = {
		-- Tabs & Groups
		chn_tab_main = "Main Settings",
		chn_tab_saves = "Saves & Auto",
		chn_tab_units = "Unit Control",
		chn_tab_vis = "HUD & Map",
		chn_tab_cfg = "Configs",
		chn_group_core = "Core & Combat",
		chn_group_zealot = "Zealot / Martyrdom (7.42a)",
		chn_group_items = "Items",
		chn_group_upd = "Auto Update",
		chn_group_hog = "Hand of God & Saves",
		chn_group_auto = "Interrupt & Killsteal",
		chn_group_uc = "Creep Controller",
		chn_group_modes = "Modes & Push / Farm / Stack",
		chn_group_pers = "Holy Persuasion (7.42a)",
		chn_group_hud = "HUD & Panels",
		chn_group_map = "Tactical Jungle Map",
		chn_group_world = "World Visuals",
		chn_group_cfg = "Profile Manager",

		-- Core
		chn_enable = "Enable Chen Pro",
		chn_enable_tip = "Master switch for Chen Pro v4.0.0 (Patch 7.42a).",
		chn_gear_extra = "Extra",
		chn_debug = "Debug log",
		chn_debug_tip = "Write detailed actions and diagnostics to Umbrella debug.log.",
		chn_manual_pause = "Manual cast pause",
		chn_manual_pause_tip = "Pause passive hero auto-casts briefly after your own cast order.",
		chn_protect_scepter = "Protect Scepter ult channel",
		chn_protect_scepter_tip = "Block accidental move/attack orders during Hand of God 6s channel.",
		chn_synergy = "Yield to Umbrella built-ins",
		chn_synergy_tip = "Briefly yield cast/move orders while another Umbrella module casts.",
		chn_combo_key = "Combo key",
		chn_combo_key_tip = "Hold: Penitence, Divine Favor, items, hit & run, creeps focus & spells.",
		chn_harass_key = "Harass key",
		chn_harass_key_tip = "Hold: Penitence + creep harass spells without full item dump.",
		chn_pen_first = "Penitence first",
		chn_pen_first_tip = "Cast Penitence (60/120/180/240 pure) before item burst & creep swings.",
		chn_df_combo = "Divine Favor in combo",
		chn_df_combo_tip = "Cast Divine Favor on Chen or threatened nearby ally during combo.",
		chn_hitrun = "Hit & Run",
		chn_keep_dist = "Keep distance %",
		chn_target_rad = "Target search radius",
		chn_move_mode = "Combo movement",
		chn_mv_target = "To target",
		chn_mv_cursor = "To cursor",
		chn_mv_none = "Stand still",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Show chain damage label",
		chn_z_show_tip = "Display exact Anoint + Martyrdom sacrifice damage above visible enemy heroes.",
		chn_z_autokill = "Martyrdom auto-killsteal",
		chn_z_autokill_tip = "Auto-sacrifice creep chain when lethal (counts talent HP, amp, armor/MR & barriers).",
		chn_z_resurrect = "Auto Zealot resurrect (7.42a)",
		chn_z_resurrect_tip = "Cast active Zealot resurrect when off cooldown and no live zealot is up.",
		chn_z_key = "Lock / cancel chain key",
		chn_z_key_tip = "First press locks cursor enemy and waits for lethal damage; second press cancels.",
		chn_z_ox = "Label X offset (px)",
		chn_z_oy = "Label height (px)",
		chn_z_scale = "Label scale (%)",

		-- Items
		chn_items_on = "Use items",
		chn_off_items = "Offensive & control",
		chn_sup_items = "Save & aura items",
		chn_linken_items = "Linken breakers",
		chn_neu_off = "Offensive neutrals",
		chn_neu_def = "Defensive neutrals",
		chn_wand_auto = "Auto Wand / Stick / Faerie",
		chn_wand_hp = "Wand HP%",

		-- Updater (puck_pro parity)
		chn_upd_mode = "Mode",
		chn_upd_mode_tip = "Ask: shows update card with changelog and choice. Auto: installs silently in menu. Off: manual only.",
		chn_upd_m_ask = "Ask me",
		chn_upd_m_auto = "Auto",
		chn_upd_m_off = "Off",
		chn_upd_status_lbl = "v4.0.0",
		chn_upd_check = "Check / Update",
		chn_upd_check_tip = "Check GitHub (ro33-it/Chen_pro) for a newer version and open the update card.",
		chn_upd_changelog = "What's New",
		chn_upd_changelog_tip = "Open the scrollable changelog card for current and past versions.",
		chn_upd_reload = "Reload Scripts",
		chn_upd_reload_tip = "Reload Umbrella scripts now to apply the downloaded update.",
		chn_upd_st_idle = "%s (latest)",
		chn_upd_st_checking = "%s (checking...)",
		chn_upd_st_downloading = "Downloading %s...",
		chn_upd_st_avail = "Available: %s",
		chn_upd_st_ready = "Installed %s (reload)",
		chn_upd_st_err = "%s (no response)",
		chn_upd_st_nowrite = "%s (write error)",
		chn_upd_st_off = "%s (auto off)",
		chn_upd_st_dup = "%s (duplicates: %d)",
		chn_upd_card_title = "Chen Pro",
		chn_upd_card_sub_avail = "Update available",
		chn_upd_card_sub_done = "Updated",
		chn_upd_card_sub_cur = "What's new",
		chn_upd_card_dl = "Downloading update...",
		chn_upd_card_ready = "Update installed. Reload scripts to apply.",
		chn_upd_card_fallback = "Stability fixes and small improvements.",
		chn_upd_btn_update = "Update",
		chn_upd_btn_later = "Later",
		chn_upd_btn_skip = "Skip",
		chn_upd_btn_reload = "Reload now",
		chn_upd_btn_ok = "Got it",
		chn_upd_toast_ready = "[Chen Pro] Updated to %s! Reloading...",
		chn_upd_toast_avail = "[Chen Pro] New version %s is available",
		chn_upd_toast_latest = "[Chen Pro] Already on the latest version (%s)",
		chn_upd_toast_dedup = "[Chen Pro] Removed %d duplicate copy(ies), kept chen.lua.",
		chn_upd_toast_dedup_lock = "[Chen Pro] Found %d duplicate chen*.lua file(s) that could not be removed automatically.",

		-- Saves & Auto
		chn_hog_on = "Hand of God auto save",
		chn_hog_ally_hp = "Ally save HP%",
		chn_hog_self_hp = "Self save HP%",
		chn_hog_proj = "Predict lethal projectiles",
		chn_hog_min_allies = "Team heal min allies",
		chn_hog_purge = "Purge talent save (Lvl 25)",
		chn_hog_mek_first = "Prefer Mek/Greaves nearby",
		chn_df_auto = "Auto Divine Favor (in danger)",
		chn_df_hp = "Divine Favor HP%",
		chn_sup_allies = "Save allies with items",
		chn_sup_heal_hp = "Heal / aura HP%",
		chn_sup_save_hp = "Shield / Glimmer HP%",
		chn_sup_aoe_min = "Pipe / Crimson min enemies",
		chn_int_on = "Auto interrupt (Chen + creeps)",
		chn_int_tp = "Interrupt teleports",
		chn_int_chan = "Interrupt channels",
		chn_int_tools = "Interrupt tools",
		chn_ks_on = "Auto killsteal (Penitence + creeps)",
		chn_ks_tools = "Killsteal tools",

		-- Unit Control (Chen Creeps + 7.42a)
		chn_uc_guard = "Keep selection clean",
		chn_uc_guard_tip = "Removes script-driven creeps from selection when Chen is selected.",
		chn_uc_block_clicks = "Ignore my clicks on driven creeps",
		chn_uc_block_clicks_tip = "Drops manual orders issued strictly to script-driven creeps.",
		chn_uc_rate = "Order rate (orders/s)",
		chn_uc_rate_tip = "Global order budget respecting Humanizer ticks.",
		chn_uc_fight = "Fight with Chen",
		chn_uc_focus = "Focus priority",
		chn_uc_foc_hero = "Your target",
		chn_uc_foc_low = "Lowest HP",
		chn_uc_foc_near = "Nearest",
		chn_uc_fight_rad = "Fight radius",
		chn_uc_mytarget = "Attack my target",
		chn_uc_mytarget_tip = "Creeps assist whatever Chen right-clicks (including creeps & neutrals).",
		chn_uc_follow = "Escort Chen (formation)",
		chn_uc_spread = "Formation spread",
		chn_uc_spells = "Use creep spells",
		chn_uc_spells_enemy = "Spells on target",
		chn_uc_spells_ally = "Heals / buffs on allies",
		chn_uc_spells_ally_hp = "Ally HP%",
		chn_uc_spells_rad = "No-target spell radius",
		chn_uc_spells_gap = "Gap between casts",
		chn_uc_spells_save = "Save disables for heroes",
		chn_uc_harpy = "Smart Harpy flying vision",
		chn_uc_hurricane = "Wildwing Hurricane vector pull",
		chn_uc_hurricane_tip = "2-step vector cast (EF:0, 0.075s delay) pushing enemies toward your team or tower.",
		chn_uc_purge = "Smart Satyr dispel/purge",
		chn_uc_purge_tip = "Dispel Ghost/Windrun/Surge/Ion Shell on enemies or slows/silences on allies.",
		chn_uc_skeletons = "Auto Troll skeletons",

		-- Modes, Push, Stack, Farm
		chn_key_attack = "Attack cursor key",
		chn_key_attack_tip = "Creeps focus enemy under cursor and cast spells on it.",
		chn_key_block = "Block target key",
		chn_key_block_tip = "Wall ahead of target or closed ring around it.",
		chn_block_mode = "Block shape",
		chn_bm_wall = "Wall ahead",
		chn_bm_ring = "Ring around",
		chn_block_dist = "Wall distance",
		chn_block_ring_r = "Ring radius",
		chn_block_hold = "Hold position in block",
		chn_key_dance = "Carousel key",
		chn_key_dance_tip = "Creeps run in a circle continuously.",
		chn_dance_center = "Carousel center",
		chn_dc_hero = "Chen",
		chn_dc_cursor = "Cursor",
		chn_dc_target = "Target",
		chn_dance_r = "Carousel radius",
		chn_dance_speed = "Carousel speed %",
		chn_dance_dir = "Direction",
		chn_dd_cw = "Clockwise",
		chn_dd_ccw = "Counter-clockwise",
		chn_key_hold = "Hold position key",
		chn_key_recall = "Recall to Chen key",

		chn_key_push = "Auto-push ALL key (1 press)",
		chn_key_push_tip = "Press once to send ALL creeps down a lane; press again to stop.",
		chn_push_lane = "Push lane choice",
		chn_pl_near = "Nearest lane",
		chn_pl_max = "Most pushed / weakest tower",
		chn_pl_top = "Top",
		chn_pl_mid = "Mid",
		chn_pl_bot = "Bottom",
		chn_push_rad = "Push search radius",
		chn_push_lasthit = "Finish wounded creeps first",
		chn_push_tower = "Hit tower after wave",
		chn_push_spells = "Use waveclear spells on push",
		chn_push_flee_hp = "Retreat creep HP% on push",

		chn_stack_on = "Auto-stack jungle",
		chn_stack_key = "Stack ALL key (toggle)",
		chn_stack_sec = "Pull second",
		chn_farm_on = "Auto-farm jungle",
		chn_farm_key = "Farm ALL key (toggle)",
		chn_farm_hp = "Farm retreat HP%",
		chn_farm_spells = "Use spells when farming",

		-- Holy Persuasion
		chn_pers_auto = "Auto Persuasion",
		chn_pers_key = "Manual Persuade key",
		chn_pers_mode = "Persuade mode",
		chn_pm_off = "Off",
		chn_pm_prio = "Best priority only",
		chn_pm_fill = "Fill any & upgrade",
		chn_pers_list = "Creep priority (drag)",
		chn_pers_recall = "Safe auto-recall (7.42a self-TP)",
		chn_pers_recall_hp = "Recall creep HP%",

		-- HUD, Map & Visuals (tinker_pro style)
		chn_ui_style = "UI Style",
		chn_st_min = "Minimal",
		chn_st_cls = "Classic",
		chn_st_glow = "Glow",
		chn_st_cyb = "Cyber",
		chn_hide_menu = "Hide HUD when menu open",
		chn_ctrl_drag = "Hold Ctrl to drag HUD",
		chn_edge_dock = "Magnetic edge dock",
		chn_toasts = "Event toasts (LMB camera)",
		chn_status_hud = "Show Status Pill",
		chn_pnl_on = "Show Unit Control Panel",
		chn_pnl_compact = "Compact panel rows",
		chn_map_on = "Show Tactical Jungle Map",
		chn_map_key = "Toggle Jungle Map key",
		chn_map_style = "Map style",
		chn_ms_tac = "Tactical",
		chn_ms_acc = "Accent",
		chn_ms_vec = "Vector",
		chn_map_towers = "Show towers & outposts",
		chn_map_enemies = "Show enemy fog memory",
		chn_map_units = "Show driven units on map",
		chn_map_tips = "Show camp tooltips",
		chn_map_reset = "Reset camp filters",
		chn_vis_on = "Show world visuals",
		chn_vis_camps = "Stack / farm camp lines",
		chn_vis_ranges = "Penitence range ring on hold",
		chn_vis_target = "Target circle & line",
		chn_vis_hog = "Hand of God alert pill",
		chn_inv_badges = "Inventory ON/OFF badges",
		chn_badge_on = "ON",
		chn_badge_off = "OFF",

		-- HUD Strings
		chn_pill_units = "UNITS",
		chn_pill_map = "MAP",
		chn_pill_idle = "Escort",
		chn_pill_push = "Push",
		chn_pill_stack = "Stack",
		chn_pill_farm = "Farm",
		chn_pill_block = "Block",
		chn_pill_dance = "Carousel",
		chn_pill_hold = "Hold",
		chn_pill_atk = "Attack",
		chn_pnl_title = "CHEN UNITS",
		chn_pnl_all = "ALL",
		chn_pnl_fol = "FOL",
		chn_pnl_psh = "PSH",
		chn_pnl_max = "MAX",
		chn_pnl_stk = "STK",
		chn_pnl_frm = "FRM",
		chn_pnl_hld = "HLD",
		chn_pnl_empty = "No controlled units",
		chn_map_title = "Jungle & Unit Map",
		chn_map_all = "ALL",
		chn_map_top = "TOP",
		chn_map_mid = "MID",
		chn_map_bot = "BOT",
		chn_map_anc = "ANC",
		chn_map_safe = "SAFE",
		chn_map_risk = "RISK",
		chn_map_dark = "DARK",
		chn_map_cleared = "Cleared",
		chn_map_disabled = "Disabled (LMB)",
		chn_map_tier0 = "Small",
		chn_map_tier1 = "Medium",
		chn_map_tier2 = "Large",
		chn_map_tier3 = "Ancient",
		chn_lbl_kill = "KILL",
		chn_lbl_stack = "STACK",
		chn_lbl_farm = "FARM",
		chn_lbl_save = "HAND OF GOD",
		chn_toast_hog = "Hand of God",
		chn_toast_pers = "Persuaded",
		chn_toast_kill = "Martyrdom KS",
		chn_toast_int = "Interrupted",
		chn_warn_title = "DISABLE BUILT-IN CHEN SCRIPT",
		chn_warn_sub = "Both scripts are sending conflicting orders.",
		chn_warn_path = "Turn off: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- Config Profiles (CHN1)
		chn_cfg_list = "Profile",
		chn_cfg_name = "Name",
		chn_cfg_load = "Load",
		chn_cfg_save = "Save",
		chn_cfg_rename = "Rename",
		chn_cfg_del = "Delete",
		chn_cfg_export = "Export to clipboard",
		chn_cfg_import = "Import from clipboard",
		chn_cfg_code = "Config code",
		chn_cfg_status = "Standard",
		chn_cfg_std = "Standard",
		chn_cfg_s_loaded = "Loaded: %s",
		chn_cfg_s_saved = "Saved: %s",
		chn_cfg_s_del = "Deleted: %s",
		chn_cfg_s_exp = "Exported %d bytes",
		chn_cfg_s_imp = "Imported: %s",
		chn_cfg_s_err = "Invalid CHN1 code",
	},
	ru = {
		-- Tabs & Groups
		chn_tab_main = "Основные",
		chn_tab_saves = "Сейвы и Авто",
		chn_tab_units = "Контроль юнитов",
		chn_tab_vis = "HUD и Карта",
		chn_tab_cfg = "Профили",
		chn_group_core = "Ядро и Комбо",
		chn_group_zealot = "Фанатик / Martyrdom (7.42a)",
		chn_group_items = "Предметы",
		chn_group_upd = "Автообновление",
		chn_group_hog = "Hand of God и Сейвы",
		chn_group_auto = "Сбив и Киллстил",
		chn_group_uc = "Контроллер крипов",
		chn_group_modes = "Режимы, Пуш, Фарм и Стак",
		chn_group_pers = "Holy Persuasion (7.42a)",
		chn_group_hud = "HUD и Панели",
		chn_group_map = "Тактическая карта леса",
		chn_group_world = "Визуалы в мире",
		chn_group_cfg = "Управление профилями",

		-- Core
		chn_enable = "Включить Chen Pro",
		chn_enable_tip = "Главный переключатель Chen Pro v4.0.0 (патч 7.42a).",
		chn_gear_extra = "Дополнительно",
		chn_debug = "Отладка в лог",
		chn_debug_tip = "Писать подробные действия и диагностику в debug.log.",
		chn_manual_pause = "Пауза после ручного каста",
		chn_manual_pause_tip = "Кратко ставить на паузу пассивные автокасты героя после твоего клика.",
		chn_protect_scepter = "Защита канала Аганима (6с)",
		chn_protect_scepter_tip = "Блокирует случайные приказы движения/атаки во время канала Hand of God.",
		chn_synergy = "Уступать встроенным модулям",
		chn_synergy_tip = "Кратко уступать каст/движение, когда работает другой модуль Umbrella.",
		chn_combo_key = "Клавиша комбо",
		chn_combo_key_tip = "Удерживать: Penitence, Divine Favor, предметы, хит-энд-ран, фокус и спеллы крипов.",
		chn_harass_key = "Клавиша харасса",
		chn_harass_key_tip = "Удерживать: Penitence + спеллы крипов без полного слива предметов.",
		chn_pen_first = "Сначала Penitence",
		chn_pen_first_tip = "Сначала накладывать Penitence (60/120/180/240 чистый) перед уроном и крипами.",
		chn_df_combo = "Divine Favor в комбо",
		chn_df_combo_tip = "Давать Divine Favor на Чена или раненого союзника рядом в комбо.",
		chn_hitrun = "Hit & Run",
		chn_keep_dist = "Дистанция %",
		chn_target_rad = "Радиус поиска цели",
		chn_move_mode = "Движение в комбо",
		chn_mv_target = "К цели",
		chn_mv_cursor = "К курсору",
		chn_mv_none = "Стоять",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Показывать урон цепочки",
		chn_z_show_tip = "Метка точного урона Anoint + Martyrdom над видимыми врагами.",
		chn_z_autokill = "Авто-киллстил Martyrdom",
		chn_z_autokill_tip = "Автоматически жертвует цепочку крипов при летальном уроне (талант HP, амплификатор, броня/резист и барьеры).",
		chn_z_resurrect = "Авто-воскрешение Zealot (7.42a)",
		chn_z_resurrect_tip = "Использует активку Zealot при откате, если живого фанатика нет.",
		chn_z_key = "Фиксировать / отменить цепочку",
		chn_z_key_tip = "Первое нажатие фиксирует врага под курсором и ждёт летальный урон; повторное отменяет.",
		chn_z_ox = "Смещение X (пкс)",
		chn_z_oy = "Высота над врагом (пкс)",
		chn_z_scale = "Размер метки (%)",

		-- Items
		chn_items_on = "Использовать предметы",
		chn_off_items = "Атакующие и контроль",
		chn_sup_items = "Сейв и ауры",
		chn_linken_items = "Сбив Linken's",
		chn_neu_off = "Атакующие нейтралки",
		chn_neu_def = "Защитные нейтралки",
		chn_wand_auto = "Авто Wand / Stick / Faerie",
		chn_wand_hp = "Порог HP Wand %",

		-- Updater (puck_pro parity)
		chn_upd_mode = "Режим",
		chn_upd_mode_tip = "Спрашивать: показывает карточку обновления с выбором. Авто: ставит сам в меню. Выкл: только вручную.",
		chn_upd_m_ask = "Спрашивать",
		chn_upd_m_auto = "Авто",
		chn_upd_m_off = "Выкл",
		chn_upd_status_lbl = "v4.0.0",
		chn_upd_check = "Проверить / Обновить",
		chn_upd_check_tip = "Проверить новую версию на GitHub (ro33-it/Chen_pro) и открыть карточку.",
		chn_upd_changelog = "Что нового",
		chn_upd_changelog_tip = "Открыть прокручиваемую историю изменений текущей и прошлых версий.",
		chn_upd_reload = "Перезагрузить скрипты",
		chn_upd_reload_tip = "Перезагрузить скрипты Umbrella для применения скачанного обновления.",
		chn_upd_st_idle = "%s (последняя)",
		chn_upd_st_checking = "%s (проверка...)",
		chn_upd_st_downloading = "Скачивание %s...",
		chn_upd_st_avail = "Доступна %s",
		chn_upd_st_ready = "Готова %s (релоад)",
		chn_upd_st_err = "%s (нет ответа)",
		chn_upd_st_nowrite = "%s (ошибка записи)",
		chn_upd_st_off = "%s (авто выкл)",
		chn_upd_st_dup = "%s (дубликаты: %d)",
		chn_upd_card_title = "Chen Pro",
		chn_upd_card_sub_avail = "Доступно обновление",
		chn_upd_card_sub_done = "Установлено",
		chn_upd_card_sub_cur = "Что нового",
		chn_upd_card_dl = "Скачиваем обновление...",
		chn_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
		chn_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
		chn_upd_btn_update = "Обновить",
		chn_upd_btn_later = "Позже",
		chn_upd_btn_skip = "Пропустить",
		chn_upd_btn_reload = "Перезагрузить",
		chn_upd_btn_ok = "Понятно",
		chn_upd_toast_ready = "[Chen Pro] Обновлён до %s! Перезагрузка...",
		chn_upd_toast_avail = "[Chen Pro] Доступна новая версия %s",
		chn_upd_toast_latest = "[Chen Pro] У вас уже последняя версия (%s)",
		chn_upd_toast_dedup = "[Chen Pro] Удалены дубликаты скрипта (%d шт.), оставлен chen.lua.",
		chn_upd_toast_dedup_lock = "[Chen Pro] Найдены дубликаты chen*.lua (%d шт.), не удалось удалить автоматически.",

		-- Saves & Auto
		chn_hog_on = "Авто-сейв Hand of God",
		chn_hog_ally_hp = "HP% союзника",
		chn_hog_self_hp = "HP% себя",
		chn_hog_proj = "Учитывать летящие тычки/спеллы",
		chn_hog_min_allies = "Мин. союзников для хила",
		chn_hog_purge = "Сейв талантом диспела (25 ур.)",
		chn_hog_mek_first = "Сначала Mek/Greaves рядом",
		chn_df_auto = "Авто Divine Favor (в опасности)",
		chn_df_hp = "Порог HP Divine Favor %",
		chn_sup_allies = "Сейвить союзников предметами",
		chn_sup_heal_hp = "HP% для хила / аур",
		chn_sup_save_hp = "HP% для щитов / Glimmer",
		chn_sup_aoe_min = "Мин. врагов для Pipe / Crimson",
		chn_int_on = "Авто-сбив (Чен + крипы)",
		chn_int_tp = "Сбивать телепорты",
		chn_int_chan = "Сбивать каналы",
		chn_int_tools = "Инструменты сбива",
		chn_ks_on = "Авто-киллстил (Penitence + крипы)",
		chn_ks_tools = "Инструменты добивания",

		-- Unit Control (Chen Creeps + 7.42a)
		chn_uc_guard = "Чистое выделение",
		chn_uc_guard_tip = "Убирает ведомых крипов из выделения, когда выбран Чен.",
		chn_uc_block_clicks = "Игнорировать мои клики по крипам",
		chn_uc_block_clicks_tip = "Гасит ручные приказы, отданные строго ведомым крипам.",
		chn_uc_rate = "Темп приказов (в сек)",
		chn_uc_rate_tip = "Общий бюджет приказов с учётом тиков Humanizer.",
		chn_uc_fight = "Бить вместе с Ченом",
		chn_uc_focus = "Приоритет фокуса",
		chn_uc_foc_hero = "Цель героя",
		chn_uc_foc_low = "Меньше HP",
		chn_uc_foc_near = "Ближайший",
		chn_uc_fight_rad = "Радиус боя",
		chn_uc_mytarget = "Бить мою цель",
		chn_uc_mytarget_tip = "Крипы подхватывают всё, что атакует Чен (включая крипов и нейтралов).",
		chn_uc_follow = "Строй вокруг Чена",
		chn_uc_spread = "Разброс строя",
		chn_uc_spells = "Жать способности крипов",
		chn_uc_spells_enemy = "Спеллы по цели",
		chn_uc_spells_ally = "Хилы / бафы союзникам",
		chn_uc_spells_ally_hp = "HP% союзника",
		chn_uc_spells_rad = "Радиус спеллов без цели",
		chn_uc_spells_gap = "Пауза между кастами",
		chn_uc_spells_save = "Беречь контроль на героев",
		chn_uc_harpy = "Умный взлёт Гарпии",
		chn_uc_hurricane = "Векторный Hurricane (Wildwing)",
		chn_uc_hurricane_tip = "2-шаговый векторный каст (EF:0, задержка 0.075с) — задувает врагов к союзникам или вышке.",
		chn_uc_purge = "Умный диспел Сатира",
		chn_uc_purge_tip = "Снимает Ghost/Windrun/Surge/Ion Shell с врагов или замедления/сало с союзников.",
		chn_uc_skeletons = "Авто-скелеты Тролля",

		-- Modes, Push, Stack, Farm
		chn_key_attack = "Клавиша атаки курсора",
		chn_key_attack_tip = "Крипы фокусят юнита под курсором и жмут в него спеллы.",
		chn_key_block = "Клавиша блока цели",
		chn_key_block_tip = "Стенка спереди от цели или закрытое кольцо вокруг.",
		chn_block_mode = "Форма блока",
		chn_bm_wall = "Стенка спереди",
		chn_bm_ring = "Кольцо вокруг",
		chn_block_dist = "Вынос стенки",
		chn_block_ring_r = "Радиус кольца",
		chn_block_hold = "Hold Position в блоке",
		chn_key_dance = "Клавиша хоровода",
		chn_key_dance_tip = "Крипы непрерывно бегают по кругу.",
		chn_dance_center = "Центр хоровода",
		chn_dc_hero = "Чен",
		chn_dc_cursor = "Курсор",
		chn_dc_target = "Цель",
		chn_dance_r = "Радиус хоровода",
		chn_dance_speed = "Скорость %",
		chn_dance_dir = "Направление",
		chn_dd_cw = "По часовой",
		chn_dd_ccw = "Против часовой",
		chn_key_hold = "Клавиша стоять (Hold)",
		chn_key_recall = "Клавиша сбора к Чену",

		chn_key_push = "Автопуш ВСЕХ (1 нажатие)",
		chn_key_push_tip = "Нажал один раз — все крипы пошли пушить линию; повторное отменяет.",
		chn_push_lane = "Линия для пуша",
		chn_pl_near = "Ближайшая",
		chn_pl_max = "Самая пропушенная (без backdoor)",
		chn_pl_top = "Верх (Top)",
		chn_pl_mid = "Центр (Mid)",
		chn_pl_bot = "Низ (Bot)",
		chn_push_rad = "Радиус поиска на пуше",
		chn_push_lasthit = "Добивать раненых крипов",
		chn_push_tower = "Бить башню после волны",
		chn_push_spells = "Спеллы по волне при пуше",
		chn_push_flee_hp = "Отход крипа на пуше HP%",

		chn_stack_on = "Авто-стак леса",
		chn_stack_key = "Стакать ВСЕМИ (вкл/выкл)",
		chn_stack_sec = "Секунда отвода",
		chn_farm_on = "Авто-фарм леса",
		chn_farm_key = "Фармить ВСЕМИ (вкл/выкл)",
		chn_farm_hp = "Отход при фарме HP%",
		chn_farm_spells = "Спеллы при фарме",

		-- Holy Persuasion
		chn_pers_auto = "Авто Holy Persuasion",
		chn_pers_key = "Ручной призыв под курсором",
		chn_pers_mode = "Режим приручения",
		chn_pm_off = "Выкл",
		chn_pm_prio = "Только приоритетные",
		chn_pm_fill = "Заполнять и улучшать",
		chn_pers_list = "Приоритет крипов",
		chn_pers_recall = "Безопасный отзыв (7.42a self-TP)",
		chn_pers_recall_hp = "Отзывать при HP% крипа",

		-- HUD, Map & Visuals
		chn_ui_style = "Стиль интерфейса",
		chn_st_min = "Минимал",
		chn_st_cls = "Классик",
		chn_st_glow = "Неон",
		chn_st_cyb = "Кибер",
		chn_hide_menu = "Скрывать HUD при открытом меню",
		chn_ctrl_drag = "Тянуть HUD с Ctrl",
		chn_edge_dock = "Примагничивание к краю экрана",
		chn_toasts = "Уведомления (ЛКМ — камера)",
		chn_status_hud = "Показывать статус-бар",
		chn_pnl_on = "Показывать панель юнитов",
		chn_pnl_compact = "Компактные строки",
		chn_map_on = "Показывать карту леса",
		chn_map_key = "Клавиша карты леса",
		chn_map_style = "Стиль карты",
		chn_ms_tac = "Тактика",
		chn_ms_acc = "Акцент",
		chn_ms_vec = "Вектор",
		chn_map_towers = "Вышки и аванпосты",
		chn_map_enemies = "Память врагов в тумане",
		chn_map_units = "Подконтрольные юниты",
		chn_map_tips = "Подсказки лагерей",
		chn_map_reset = "Сбросить фильтры кемпов",
		chn_vis_on = "Визуалы в мире",
		chn_vis_camps = "Линии стака / фарма",
		chn_vis_ranges = "Радиус Penitence",
		chn_vis_target = "Круг и линия до цели",
		chn_vis_hog = "Плашка Hand of God",
		chn_inv_badges = "Бейджи ВКЛ/ВЫКЛ в инвентаре",
		chn_badge_on = "ВКЛ",
		chn_badge_off = "ВЫКЛ",

		-- HUD Strings
		chn_pill_units = "ЮНИТЫ",
		chn_pill_map = "КАРТА",
		chn_pill_idle = "Строй",
		chn_pill_push = "Пуш",
		chn_pill_stack = "Стак",
		chn_pill_farm = "Фарм",
		chn_pill_block = "Блок",
		chn_pill_dance = "Хоровод",
		chn_pill_hold = "Hold",
		chn_pill_atk = "Атака",
		chn_pnl_title = "ЮНИТЫ ЧЕНА",
		chn_pnl_all = "ВСЕ",
		chn_pnl_fol = "СТР",
		chn_pnl_psh = "ПУШ",
		chn_pnl_max = "МКС",
		chn_pnl_stk = "СТК",
		chn_pnl_frm = "ФРМ",
		chn_pnl_hld = "СТП",
		chn_pnl_empty = "Нет подконтрольных юнитов",
		chn_map_title = "Карта леса и юнитов",
		chn_map_all = "ВСЕ",
		chn_map_top = "ТОП",
		chn_map_mid = "МИД",
		chn_map_bot = "БОТ",
		chn_map_anc = "ЭНШ",
		chn_map_safe = "ТИХО",
		chn_map_risk = "РИСК",
		chn_map_dark = "ТЬМА",
		chn_map_cleared = "Зачищен",
		chn_map_disabled = "Выключен (ЛКМ)",
		chn_map_tier0 = "Мелкий",
		chn_map_tier1 = "Средний",
		chn_map_tier2 = "Крупный",
		chn_map_tier3 = "Древний",
		chn_lbl_kill = "УБЬЁТ",
		chn_lbl_stack = "СТАК",
		chn_lbl_farm = "ФАРМ",
		chn_lbl_save = "HAND OF GOD",
		chn_toast_hog = "Hand of God",
		chn_toast_pers = "Приручен",
		chn_toast_kill = "Martyrdom КС",
		chn_toast_int = "Сбит каст",
		chn_warn_title = "ВЫКЛЮЧИ ОСНОВНОЙ СКРИПТ CHEN!",
		chn_warn_sub = "Оба скрипта отдают конфликтующие приказы.",
		chn_warn_path = "Отключи: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- Config Profiles (CHN1)
		chn_cfg_list = "Профиль",
		chn_cfg_name = "Имя",
		chn_cfg_load = "Загрузить",
		chn_cfg_save = "Сохранить",
		chn_cfg_rename = "Переименовать",
		chn_cfg_del = "Удалить",
		chn_cfg_export = "Экспорт в буфер",
		chn_cfg_import = "Импорт из буфера",
		chn_cfg_code = "Код профиля",
		chn_cfg_status = "Стандартный",
		chn_cfg_std = "Стандартный",
		chn_cfg_s_loaded = "Загружен: %s",
		chn_cfg_s_saved = "Сохранён: %s",
		chn_cfg_s_del = "Удалён: %s",
		chn_cfg_s_exp = "Экспортировано %d байт",
		chn_cfg_s_imp = "Импортирован: %s",
		chn_cfg_s_err = "Неверный код CHN1",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

-- ============================================================================
-- Constants & Complete Patch 7.42a Data Catalog
-- ============================================================================
local K = {
	HERO_NAME = "npc_dota_hero_chen",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_chen_png.vtex_c",
	TAB_NAME = "Chen Pro",
	FINGERPRINT_KEY = "chn_group_core",
	DB_KEY = "chen_pro",
	VERSION = "v4.0.0",
	DUP_GUARD_MIN_VER = { 4, 0, 0 },
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/Chen_pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/Chen_pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
	},
	UPD_FILE = "chen.lua",
	UPD_MIN_BYTES = 45000,
	UPD_CHECK_SEC = 300,
	CFG_PREFIX = "CHN1",
	CFG_FILE = "chen_pro_presets.txt",
	MAP_IMG = "panorama/images/minimap/dota_minimap_png.vtex_c",
	MAP_WORLD_MIN = -8288,
	MAP_WORLD_MAX = 8288,
	SLOTS = 8,
	MY_TARGET_RANGE = 1600,
	FOUNTAIN_RAD = Vector(-7150, -6600, 392),
	FOUNTAIN_DIRE = Vector(7150, 6600, 392),
	CHANGELOG = {
		ru = {
			"Полный рерайт Chen Pro v4.0.0 на архитектуре tinker_pro.lua: прокси qLocalization (EN/RU на лету), 5 вкладок меню, единая тема Menu.Style(), 4 стиля HUD (Minimal/Classic/Glow/Cyber) с Blur/Shadow/OutlineGradient, магнитный Status Pill, уведомления с прыжком камеры и профили CHN1 (CRC16)",
			"Автообновление перенесено из puck_pro.lua: резолв HEAD SHA через GitHub API, зеркала Raw/jsDelivr, скроллируемая карточка истории версий с кросс-скриптовым стекингом (_G.__better_upd_cards), дедупликация chen*.lua и атомарная запись",
			"Тактическая карта леса и юнитов (стиль tinker_pro): Camps.GetAll + FALLBACK_CAMPS, переключение кемпов кликом, вышки/аванпосты, память врагов в тумане и живые позиции подконтрольных крипов",
			"Новые абузы 7.42a: 2-шаговый векторный Hurricane Wildwing (EF:0, задержка 0.075с), умный диспел Сатира, авто-скелеты Тролля, опциональное авто-воскрешение Zealot, точная цепочка Anoint+Martyrdom с барьерами и талантами, безопасный self-TP Holy Persuasion и защита 6с канала Аганима",
			"Автоматическое отключение биндов, когда в матче выбран любой герой кроме Chen (как в puck_pro v3.8.8)",
		},
		en = {
			"Complete Chen Pro v4.0.0 rewrite on tinker_pro.lua architecture: live EN/RU qLocalization proxy, 5 menu tabs, Menu.Style() theme sync, 4 HUD styles (Minimal/Classic/Glow/Cyber) with Blur/Shadow/OutlineGradient, magnetic Status Pill, clickable event toasts, and CHN1 (CRC16) config profiles",
			"Ported puck_pro.lua auto-updater: GitHub API HEAD SHA resolution, Raw/jsDelivr mirrors, scrollable multi-version update card with cross-script stacking (_G.__better_upd_cards), chen*.lua deduplication, and atomic backup/tmp writes",
			"Tactical Jungle & Unit Map (tinker_pro style): Camps.GetAll + FALLBACK_CAMPS, click-to-toggle camps, towers/outposts, enemy fog memory, and live controlled unit markers",
			"Patch 7.42a abuses: 2-step vector Wildwing Hurricane (EF:0, 0.075s delay), smart Satyr dispel/purge, auto Dark Troll skeletons, optional active Zealot resurrect, exact Anoint+Martyrdom barrier/talent chain, safe Holy Persuasion self-TP, and 6s Scepter channel protection",
			"Auto-disables keybinds when the in-game local hero is not Chen (matching puck_pro v3.8.8)",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v4.0.0",
			ru = {
				"Полный рерайт Chen Pro v4.0.0 на архитектуре tinker_pro.lua + автообновление как в puck_pro.lua",
				"Тактическая карта леса/юнитов, Status Pill с Edge Dock, уведомления, бейджи инвентаря и профили CHN1",
				"Абузы 7.42a: цепочка Anoint+Martyrdom, векторный Hurricane (EF:0), диспел Сатира, скелеты Тролля, Zealot resurrect, безопасный self-TP и защита канала Аганима",
			},
			en = {
				"Complete Chen Pro v4.0.0 rewrite on tinker_pro.lua base + puck_pro.lua auto-updater",
				"Tactical Jungle/Unit Map, magnetic Status Pill, clickable toasts, inventory badges, and CHN1 profiles",
				"Patch 7.42a abuses: Anoint+Martyrdom chain, vector Hurricane (EF:0), Satyr purge, Troll skeletons, Zealot resurrect, safe self-TP, and Scepter channel guard",
			},
		},
		{
			ver = "v3.0.0",
			ru = { "Добавлена цепочка Anoint + Martyrdom 7.42a, Humanizer-контроллер крипов, блок, хоровод, автопуш, авто-стак и авто-фарм" },
			en = { "Added 7.42a Anoint + Martyrdom chain, Humanizer creep controller, block, carousel, auto-push, auto-stack, and auto-farm" },
		},
	},
	SPELLS = {
		penitence = { name = "chen_penitence", menu = "chen_penitence", range = 800, cast_pt = 0.30, target = "unit" },
		divine_favor = { name = "chen_divine_favor", menu = "chen_divine_favor", range = 900, cast_pt = 0.30, target = "ally" },
		persuasion = { name = "chen_holy_persuasion", menu = "chen_holy_persuasion", range = 600, cast_pt = 0.30, target = "unit" },
		hand_of_god = { name = "chen_hand_of_god", menu = "chen_hand_of_god", range = 99999, cast_pt = 0.30, target = "none" },
		zealot = { name = "chen_zealot", menu = "chen_zealot", range = 0, cast_pt = 0.0, target = "none" },
	},
	ITEMS = {
		hex = { name = "item_sheepstick", menu = "item_sheepstick", icon = "panorama/images/items/sheepstick_png.vtex_c", range = 800, target = "unit", int = true, linken = true },
		orchid = { name = "item_orchid", menu = "item_orchid", icon = "panorama/images/items/orchid_png.vtex_c", range = 900, target = "unit", linken = true },
		bloodthorn = { name = "item_bloodthorn", menu = "item_bloodthorn", icon = "panorama/images/items/bloodthorn_png.vtex_c", range = 900, target = "unit", linken = true },
		atos = { name = "item_rod_of_atos", menu = "item_rod_of_atos", icon = "panorama/images/items/rod_of_atos_png.vtex_c", range = 1100, target = "unit", linken = true },
		gungnir = { name = "item_gungir", menu = "item_gungir", icon = "panorama/images/items/gungir_png.vtex_c", range = 1100, target = "pos" },
		eul = { name = "item_cyclone", menu = "item_cyclone", icon = "panorama/images/items/cyclone_png.vtex_c", range = 550, target = "unit", int = true, linken = true },
		wind_waker = { name = "item_wind_waker", menu = "item_wind_waker", icon = "panorama/images/items/wind_waker_png.vtex_c", range = 550, target = "unit", int = true, save = true, linken = true },
		nullifier = { name = "item_nullifier", menu = "item_nullifier", icon = "panorama/images/items/nullifier_png.vtex_c", range = 900, target = "unit", linken = true },
		solar_crest = { name = "item_solar_crest", menu = "item_solar_crest", icon = "panorama/images/items/solar_crest_png.vtex_c", range = 1000, target = "ally", save = true },
		pavise = { name = "item_pavise", menu = "item_pavise", icon = "panorama/images/items/pavise_png.vtex_c", range = 1000, target = "ally", save = true },
		glimmer = { name = "item_glimmer_cape", menu = "item_glimmer_cape", icon = "panorama/images/items/glimmer_cape_png.vtex_c", range = 600, target = "ally", save = true },
		lotus = { name = "item_lotus_orb", menu = "item_lotus_orb", icon = "panorama/images/items/lotus_orb_png.vtex_c", range = 900, target = "ally", save = true },
		mekansm = { name = "item_mekansm", menu = "item_mekansm", icon = "panorama/images/items/mekansm_png.vtex_c", range = 1200, target = "none", heal = true },
		greaves = { name = "item_guardian_greaves", menu = "item_guardian_greaves", icon = "panorama/images/items/guardian_greaves_png.vtex_c", range = 1200, target = "none", heal = true },
		pipe = { name = "item_pipe", menu = "item_pipe", icon = "panorama/images/items/pipe_png.vtex_c", range = 1200, target = "none", aoe = true },
		crimson = { name = "item_crimson_guard", menu = "item_crimson_guard", icon = "panorama/images/items/crimson_guard_png.vtex_c", range = 1200, target = "none", aoe = true },
		drum = { name = "item_ancient_janggo", menu = "item_ancient_janggo", icon = "panorama/images/items/ancient_janggo_png.vtex_c", range = 1200, target = "none" },
		bearing = { name = "item_boots_of_bearing", menu = "item_boots_of_bearing", icon = "panorama/images/items/boots_of_bearing_png.vtex_c", range = 1200, target = "none" },
		locket = { name = "item_holy_locket", menu = "item_holy_locket", icon = "panorama/images/items/holy_locket_png.vtex_c", range = 500, target = "ally", heal = true },
		force = { name = "item_force_staff", menu = "item_force_staff", icon = "panorama/images/items/force_staff_png.vtex_c", range = 750, target = "unit", linken = true },
		dagon = { name = "item_dagon_5", aliases = { "item_dagon", "item_dagon_2", "item_dagon_3", "item_dagon_4", "item_dagon_5" }, menu = "item_dagon_5", icon = "panorama/images/items/dagon_5_png.vtex_c", range = 700, target = "unit", ks = true, linken = true },
		vessel = { name = "item_spirit_vessel", menu = "item_spirit_vessel", icon = "panorama/images/items/spirit_vessel_png.vtex_c", range = 950, target = "unit" },
		urn = { name = "item_urn_of_shadows", menu = "item_urn_of_shadows", icon = "panorama/images/items/urn_of_shadows_png.vtex_c", range = 950, target = "unit" },
		veil = { name = "item_veil_of_discord", menu = "item_veil_of_discord", icon = "panorama/images/items/veil_of_discord_png.vtex_c", range = 1000, target = "pos" },
		shiva = { name = "item_shivas_guard", menu = "item_shivas_guard", icon = "panorama/images/items/shivas_guard_png.vtex_c", range = 900, target = "none" },
		wand = { name = "item_magic_wand", aliases = { "item_magic_stick", "item_magic_wand" }, menu = "item_magic_wand", icon = "panorama/images/items/magic_wand_png.vtex_c", range = 0, target = "none" },
		faerie = { name = "item_faerie_fire", menu = "item_faerie_fire", icon = "panorama/images/items/faerie_fire_png.vtex_c", range = 0, target = "none" },
		-- Neutral Items (verified 7.42a/7.38+)
		n_seeds = { name = "item_seeds_of_serenity", menu = "item_seeds_of_serenity", icon = "panorama/images/items/seeds_of_serenity_png.vtex_c", range = 350, target = "pos", neutral = true, heal = true },
		n_ash = { name = "item_ash_legion_shield", menu = "item_ash_legion_shield", icon = "panorama/images/items/ash_legion_shield_png.vtex_c", range = 800, target = "none", neutral = true, save = true },
		n_polly = { name = "item_polliwog_charm", menu = "item_polliwog_charm", icon = "panorama/images/items/polliwog_charm_png.vtex_c", range = 1000, target = "ally", neutral = true, heal = true },
		n_safety = { name = "item_safety_bubble", menu = "item_safety_bubble", icon = "panorama/images/items/safety_bubble_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_ess = { name = "item_essence_ring", menu = "item_essence_ring", icon = "panorama/images/items/essence_ring_png.vtex_c", range = 0, target = "none", neutral = true, heal = true },
		n_asc = { name = "item_ascetic_cap", menu = "item_ascetic_cap", icon = "panorama/images/items/ascetic_cap_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_mana = { name = "item_mana_draught", menu = "item_mana_draught", icon = "panorama/images/items/mana_draught_png.vtex_c", range = 0, target = "none", neutral = true },
		n_crip = { name = "item_crippling_crossbow", menu = "item_crippling_crossbow", icon = "panorama/images/items/crippling_crossbow_png.vtex_c", range = 600, target = "unit", neutral = true },
		n_dazz = { name = "item_dandelion_amulet", menu = "item_dandelion_amulet", icon = "panorama/images/items/dandelion_amulet_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
	},
	OFF_ITEMS = { "hex", "orchid", "bloodthorn", "atos", "gungnir", "nullifier", "vessel", "urn", "veil", "shiva", "dagon", "drum", "bearing" },
	SUP_ITEMS = { "greaves", "mekansm", "locket", "glimmer", "lotus", "solar_crest", "pavise", "pipe", "crimson", "wind_waker" },
	LINKEN_ITEMS = { "force", "eul", "atos", "orchid", "nullifier", "hex" },
	INT_ITEMS = { "hex", "eul", "wind_waker" },
	KS_ITEMS = { "dagon" },
	NEU_OFF = { "n_crip" },
	NEU_DEF = { "n_ash", "n_seeds", "n_polly", "n_safety", "n_ess", "n_mana" },
	BAD_STATES = {
		Enum.ModifierState.MODIFIER_STATE_INVULNERABLE,
		Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE,
		Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME,
		Enum.ModifierState.MODIFIER_STATE_UNTARGETABLE,
	},
	MUTE_STATES = {
		Enum.ModifierState.MODIFIER_STATE_SILENCED,
		Enum.ModifierState.MODIFIER_STATE_STUNNED,
		Enum.ModifierState.MODIFIER_STATE_HEXED,
		Enum.ModifierState.MODIFIER_STATE_MUTED,
	},
	SKIP_UNIT = {
		npc_dota_target_dummy = true,
		npc_dota_hero_target_dummy = true,
	},
	GOALS = {
		[Enum.TeamNum.TEAM_RADIANT] = {
			top = { "npc_dota_badguys_tower1_top", "npc_dota_badguys_tower2_top", "npc_dota_badguys_tower3_top", "npc_dota_badguys_tower4", "npc_dota_badguys_fort" },
			mid = { "npc_dota_badguys_tower1_mid", "npc_dota_badguys_tower2_mid", "npc_dota_badguys_tower3_mid", "npc_dota_badguys_tower4", "npc_dota_badguys_fort" },
			bot = { "npc_dota_badguys_tower1_bot", "npc_dota_badguys_tower2_bot", "npc_dota_badguys_tower3_bot", "npc_dota_badguys_tower4", "npc_dota_badguys_fort" },
		},
		[Enum.TeamNum.TEAM_DIRE] = {
			top = { "npc_dota_goodguys_tower1_top", "npc_dota_goodguys_tower2_top", "npc_dota_goodguys_tower3_top", "npc_dota_goodguys_tower4", "npc_dota_goodguys_fort" },
			mid = { "npc_dota_goodguys_tower1_mid", "npc_dota_goodguys_tower2_mid", "npc_dota_goodguys_tower3_mid", "npc_dota_goodguys_tower4", "npc_dota_goodguys_fort" },
			bot = { "npc_dota_goodguys_tower1_bot", "npc_dota_goodguys_tower2_bot", "npc_dota_goodguys_tower3_bot", "npc_dota_goodguys_tower4", "npc_dota_goodguys_fort" },
		},
	},
	NEVER_SPELL = {
		mud_golem_rock_destroy = true,
		kobold_tunneler_prospecting = true,
		ghost_frost_attack = true,
		enraged_wildkin_hurricane = true,
		harpy_scout_take_off = true,
		chen_martyrdom = true,
		chen_anoint = true,
		chen_test_of_faith_teleport = true,
	},
	SPELL_PRIO = {
		dark_troll_warlord_ensnare = 100,
		centaur_khan_war_stomp = 96,
		mud_golem_hurl_boulder = 94,
		mud_golem_hurl_big_boulder = 94,
		ogre_bruiser_ogre_smash = 92,
		spawnlord_master_freeze = 88,
		spawnlord_master_stomp = 86,
		polar_furbolg_ursa_warrior_thunder_clap = 85,
		big_thunder_lizard_slam = 84,
		frogmen_arm_of_the_deep = 83,
		frogmen_congregation_of_the_deep = 82,
		frogmen_tendrils_of_the_deep = 81,
		enraged_wildkin_tornado = 80,
		warpine_raider_seed_shot = 79,
		black_dragon_fireball = 78,
		satyr_hellcaller_shockwave = 76,
		ice_shaman_incendiary_bomb = 75,
		harpy_storm_chain_lightning = 73,
		eimermole_miners_slam = 72,
		ancient_golem_rockslide = 70,
		ogre_seal_flop = 68,
		giant_wolf_intimidate = 62,
		kobold_disarm = 60,
		fel_beast_haunt = 56,
		satyr_soulstealer_mana_burn = 55,
		satyr_trickster_purge = 52,
		radigull_eggstremism = 48,
		big_thunder_lizard_frenzy = 42,
		frogmen_water_bubble_large = 38,
		frogmen_water_bubble_medium = 36,
		frogmen_water_bubble_small = 34,
		forest_troll_high_priest_heal = 35,
		ogre_magi_frost_armor = 32,
		dark_troll_warlord_raise_dead = 28,
	},
	HERO_ONLY_SPELL = {
		dark_troll_warlord_ensnare = true,
		mud_golem_hurl_boulder = true,
		mud_golem_hurl_big_boulder = true,
		spawnlord_master_freeze = true,
		giant_wolf_intimidate = true,
		kobold_disarm = true,
		satyr_soulstealer_mana_burn = true,
		satyr_trickster_purge = true,
		black_dragon_fireball = true,
		enraged_wildkin_tornado = true,
		warpine_raider_seed_shot = true,
		ice_shaman_incendiary_bomb = true,
		fel_beast_haunt = true,
	},
	DISABLE_KIND = {
		dark_troll_warlord_ensnare = "root",
		spawnlord_master_freeze = "root",
		frogmen_tendrils_of_the_deep = "root",
		centaur_khan_war_stomp = "stun",
		mud_golem_hurl_boulder = "stun",
		mud_golem_hurl_big_boulder = "stun",
		ogre_bruiser_ogre_smash = "stun",
		spawnlord_master_stomp = "stun",
		big_thunder_lizard_slam = "stun",
		enraged_wildkin_tornado = "stun",
		ancient_golem_rockslide = "stun",
		ogre_seal_flop = "stun",
		frogmen_arm_of_the_deep = "stun",
	},
	INT_CREEP_SPELLS = {
		centaur_khan_war_stomp = true,
		mud_golem_hurl_boulder = true,
		mud_golem_hurl_big_boulder = true,
		ogre_bruiser_ogre_smash = true,
		spawnlord_master_stomp = true,
		enraged_wildkin_tornado = true,
		enraged_wildkin_hurricane = true,
		ogre_seal_flop = true,
		frogmen_arm_of_the_deep = true,
		ancient_golem_rockslide = true,
	},
	FARM_SPELLS = {
		polar_furbolg_ursa_warrior_thunder_clap = true,
		centaur_khan_war_stomp = true,
		satyr_hellcaller_shockwave = true,
		black_dragon_fireball = true,
		big_thunder_lizard_slam = true,
		big_thunder_lizard_frenzy = true,
		harpy_storm_chain_lightning = true,
		dark_troll_warlord_raise_dead = true,
		eimermole_miners_slam = true,
		frogmen_congregation_of_the_deep = true,
		ice_shaman_incendiary_bomb = true,
	},
	DISPEL_ENEMY_MODS = {
		modifier_ghost_state = true,
		modifier_windrunner_windrun = true,
		modifier_dark_seer_surge = true,
		modifier_dark_seer_ion_shell = true,
		modifier_omniknight_repel = true,
		modifier_ogre_magi_bloodlust = true,
		modifier_ember_spirit_flame_guard = true,
		modifier_necrolyte_sadist_active = true,
		modifier_lich_frost_shield = true,
		modifier_item_glimmer_cape_fade = true,
		modifier_item_solar_crest_armor_addition = true,
		modifier_rune_haste = true,
		modifier_rune_doubledamage = true,
	},
	DISPEL_ALLY_MODS = {
		modifier_silence = true,
		modifier_orchid_malevolence_debuff = true,
		modifier_bloodthorn_debuff = true,
		modifier_item_rod_of_atos_debuff = true,
		modifier_crystal_maiden_frostbite = true,
		modifier_slark_pounce_leash = true,
		modifier_skywrath_mage_concussive_shot_slow = true,
		modifier_venomancer_venomous_gale = true,
	},
	PERS_LIST = {
		{ unit = "npc_dota_neutral_centaur_khan", menu = "centaur_khan", lvl = 5, anc = false, icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c" },
		{ unit = "npc_dota_neutral_dark_troll_warlord", menu = "dark_troll_warlord", lvl = 5, anc = false, icon = "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c" },
		{ unit = "npc_dota_neutral_satyr_hellcaller", menu = "satyr_hellcaller", lvl = 5, anc = false, icon = "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c" },
		{ unit = "npc_dota_neutral_polar_furbolg_ursa_warrior", menu = "ursa_warrior", lvl = 5, anc = false, icon = "panorama/images/spellicons/polar_furbolg_ursa_warrior_thunder_clap_png.vtex_c" },
		{ unit = "npc_dota_neutral_enraged_wildkin", menu = "wildkin", lvl = 5, anc = false, icon = "panorama/images/spellicons/enraged_wildkin_tornado_png.vtex_c" },
		{ unit = "npc_dota_neutral_alpha_wolf", menu = "alpha_wolf", lvl = 5, anc = false, icon = "panorama/images/spellicons/alpha_wolf_command_aura_png.vtex_c" },
		{ unit = "npc_dota_neutral_mud_golem", menu = "mud_golem", lvl = 4, anc = false, icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c" },
		{ unit = "npc_dota_neutral_ogre_mauler", menu = "ogre_bruiser", lvl = 4, anc = false, icon = "panorama/images/spellicons/ogre_bruiser_ogre_smash_png.vtex_c" },
		{ unit = "npc_dota_neutral_ogre_magi", menu = "ogre_magi", lvl = 4, anc = false, icon = "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c" },
		{ unit = "npc_dota_neutral_harpy_storm", menu = "harpy_storm", lvl = 3, anc = false, icon = "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c" },
		{ unit = "npc_dota_neutral_harpy_scout", menu = "harpy_scout", lvl = 2, anc = false, icon = "panorama/images/spellicons/harpy_scout_take_off_png.vtex_c" },
		{ unit = "npc_dota_neutral_forest_troll_high_priest", menu = "troll_priest", lvl = 3, anc = false, icon = "panorama/images/spellicons/forest_troll_high_priest_heal_png.vtex_c" },
		{ unit = "npc_dota_neutral_satyr_trickster", menu = "satyr_trickster", lvl = 3, anc = false, icon = "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c" },
		{ unit = "npc_dota_neutral_black_dragon", menu = "black_dragon", lvl = 6, anc = true, icon = "panorama/images/spellicons/black_dragon_fireball_png.vtex_c" },
		{ unit = "npc_dota_neutral_big_thunder_lizard", menu = "thunder_lizard", lvl = 6, anc = true, icon = "panorama/images/spellicons/big_thunder_lizard_frenzy_png.vtex_c" },
		{ unit = "npc_dota_neutral_granite_golem", menu = "granite_golem", lvl = 6, anc = true, icon = "panorama/images/spellicons/granite_golem_hp_aura_png.vtex_c" },
		{ unit = "npc_dota_neutral_prowler_shaman", menu = "prowler_shaman", lvl = 6, anc = true, icon = "panorama/images/spellicons/spawnlord_master_freeze_png.vtex_c" },
		{ unit = "npc_dota_neutral_ice_shaman", menu = "ice_shaman", lvl = 5, anc = true, icon = "panorama/images/spellicons/ice_shaman_incendiary_bomb_png.vtex_c" },
	},
	PERS_BY_UNIT = {},
	FALLBACK_CAMPS = {
		{ tier = 1, x = -1962, y = -4740, z = 312, bmin = { -2304, -5088 }, bmax = { -1619, -4393 } },
		{ tier = 3, x = 4099, y = 63, z = 214, bmin = { 3528, -402 }, bmax = { 4670, 528 } },
		{ tier = 3, x = -4797, y = -104, z = 292, bmin = { -5349, -592 }, bmax = { -4245, 385 } },
		{ tier = 1, x = 193, y = -5154, z = 108, bmin = { -251, -5532 }, bmax = { 636, -4776 } },
		{ tier = 2, x = -1512, y = -3458, z = -20, bmin = { -2036, -3881 }, bmax = { -988, -3034 } },
		{ tier = 2, x = 4751, y = -3904, z = 56, bmin = { 4379, -4313 }, bmax = { 5122, -3495 } },
		{ tier = 1, x = -766, y = 4912, z = 86, bmin = { -1216, 4520 }, bmax = { -316, 5304 } },
		{ tier = 1, x = 3392, y = -1216, z = 300, bmin = { 3008, -1536 }, bmax = { 3776, -896 } },
		{ tier = 0, x = 4045, y = -5043, z = 94, bmin = { 3647, -5438 }, bmax = { 4443, -4648 } },
		{ tier = 2, x = 7937, y = -57, z = 204, bmin = { 7617, -409 }, bmax = { 8257, 295 } },
		{ tier = 2, x = -4854, y = 3991, z = 98, bmin = { -5212, 3584 }, bmax = { -4496, 4398 } },
		{ tier = 1, x = 1152, y = 4096, z = -20, bmin = { 783, 3772 }, bmax = { 1521, 4420 } },
		{ tier = 1, x = -4032, y = 895, z = 44, bmin = { -4368, 535 }, bmax = { -3696, 1255 } },
		{ tier = 1, x = -769, y = -7685, z = -32, bmin = { -1068, -8019 }, bmax = { -469, -7350 } },
		{ tier = 1, x = 307, y = 7710, z = 236, bmin = { -40, 7358 }, bmax = { 654, 8062 } },
		{ tier = 2, x = 1088, y = 2536, z = -20, bmin = { 637, 2142 }, bmax = { 1539, 2931 } },
		{ tier = 0, x = 8448, y = 1216, z = 428, bmin = { 8192, 896 }, bmax = { 8704, 1536 } },
		{ tier = 2, x = -8261, y = -431, z = 204, bmin = { -8645, -815 }, bmax = { -7877, -47 } },
		{ tier = 0, x = -2964, y = 7412, z = 127, bmin = { -3319, 7060 }, bmax = { -2609, 7764 } },
		{ tier = 1, x = -2568, y = 3857, z = 369, bmin = { -2923, 3543 }, bmax = { -2213, 4171 } },
		{ tier = 0, x = 2671, y = -8370, z = 16, bmin = { 2344, -8714 }, bmax = { 2999, -8027 } },
		{ tier = 1, x = 1832, y = -4033, z = 158, bmin = { 1458, -4448 }, bmax = { 2206, -3618 } },
		{ tier = 0, x = -3940, y = 4946, z = 76, bmin = { -4260, 4550 }, bmax = { -3620, 5341 } },
		{ tier = 0, x = -7982, y = -1783, z = 212, bmin = { -8357, -2173 }, bmax = { -7608, -1392 } },
		{ tier = 1, x = 2080, y = 7896, z = 250, bmin = { 1629, 7524 }, bmax = { 2531, 8268 } },
		{ tier = 1, x = -2480, y = -8400, z = -32, bmin = { -2856, -8768 }, bmax = { -2104, -8032 } },
		{ tier = 1, x = 4399, y = -8290, z = 16, bmin = { 4072, -8634 }, bmax = { 4727, -7947 } },
		{ tier = 1, x = -4240, y = 8256, z = 127, bmin = { -4595, 7904 }, bmax = { -3885, 8608 } },
	},
}
for i, r in ipairs(K.PERS_LIST) do
	K.PERS_BY_UNIT[r.unit] = { rec = r, idx = i }
end

-- ============================================================================
-- Runtime State & Render Cache
-- ============================================================================
local ORDER = Enum.UnitOrder
local ISSUER = Enum.PlayerOrderIssuer
local AB = Enum.AbilityBehavior
local TEAM = Enum.TargetTeam

local S = {
	team = 2,
	pid = 0,
	last_game_time = nil,
	last_binds_hero_ok = nil,
	is_hero_active = false,
	manual_pause_until = 0,
	ext_cast_yield_until = 0,
	pending_cast = nil,
	pending_vec = nil,
	last_hog_t = 0,
	last_df_t = 0,
	last_pers_t = 0,
	last_zealot_t = 0,
	last_int_t = 0,
	last_ks_t = 0,
	last_wand_t = 0,
	last_sup_t = 0,
	last_cast_t = 0,
	pers_cd = {},
	hog_alert = nil,
	active_target = nil,
	hero_target = nil,
	builtin_widget = nil,
	builtin_conflict = false,
	builtin_t = 0,
	-- Creep Controller
	scan = {},
	scan_t = 0,
	scan_names = "",
	units = {},
	units_map = {},
	busy = {},
	sent = {},
	slot = {},
	spells = {},
	cast_cd = {},
	unit_mode = {}, -- per-unit override: "follow"|"push_near"|"push_max"|"stack"|"farm"|"hold"
	unit_camp = {},
	mode = nil,     -- global mode: "attack"|"block"|"dance"|"hold"|"push"|"stack"|"farm"|nil
	cmd_target = nil,
	dance_center = nil,
	dance_t0 = 0,
	recall_until = 0,
	hold_stop = false,
	dir_x = 1,
	dir_y = 0,
	rr = 0,
	budget = 12,
	budget_t = 0,
	gate = true,
	tick_t = 0,
	spell_t = 0,
	guard_t = 0,
	goal_t = 0,
	goal_cache = {},
	-- Jungle & Tactical Map
	camps = {},
	camps_loaded = false,
	camp_disabled = {},
	camp_cleared = {},
	last_min = -1,
	towers = {},
	outposts = {},
	towers_t = 0,
	enemies = {},
	allies = {},
	projs = {},
	enemy_mem = {},
	threat_state = "SAFE",
	vis_alive = 0,
	tot_alive = 0,
	-- Zealot / Martyrdom Chain (7.42a)
	z = {
		creeps = {},
		chain = nil,
		preview = nil,
		armed = nil,
		automatic = nil,
		held = false,
		scan_at = 0,
		markers = {},
		marker_t = 0,
	},
	-- HUD / Toasts / Drag
	toasts = {},
	hud = {
		status_pos = { x = 22, y = 260 },
		status_right = false,
		status_folded = false,
		status_rect = nil,
		status_btns = {},
		pnl_pos = { x = 22, y = 310 },
		pnl_rect = nil,
		pnl_btns = {},
		pnl_open = true,
		map_pos = { x = 360, y = 140 },
		map_rect = nil,
		map_btns = {},
		map_open = false,
		hover_camp = nil,
		drag_target = nil,
		drag_ox = 0,
		drag_oy = 0,
		prefs_loaded = false,
	},
	-- Config Store (CHN1)
	cfg = {
		loaded = false,
		entries = {},
		names = {},
		active = nil,
	},
	-- GitHub Auto-Updater (puck_pro parity)
	upd = {
		st = "idle",
		latest = nil,
		err = nil,
		head_sha = nil,
		remote_notes = nil,
		remote_history = nil,
		layout_cache = nil,
		checked_latest = false,
		pending_reload = false,
		force_reload = false,
		reload_at = nil,
		dup_reload_at = nil,
		dup_warn = nil,
		notified = nil,
		auto_shown = nil,
		card_open = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_rect = nil,
		btns = {},
		scroll = 0,
		max_scroll = 0,
		sb_rect = nil,
		sb_drag = nil,
		mouse_down = false,
		http_seq = 0,
		req_id = 0,
		busy_since = 0,
		first = true,
		start_clock = os.clock(),
		next_tick = 0,
		last_tick = 0,
		last_lang = nil,
		last_mode = nil,
		post_checked = false,
		_stack_db_at = 0,
		_stack_db_h = 0,
		_stack_op_ep = 0,
	},
}

local R = {
	inited = false,
	font_n = nil,
	font_b = nil,
	font_fa = nil,
	imgs = {},
	panel_theme = nil,
	panel_theme_at = 0,
	panel_blur = nil,
	panel_blur_strength = 0,
	panel_time = os.clock(),
	hud_dt = 0.016,
	hud_last_clk = os.clock(),
	hud_motion = {},
	inv_badge_cache = {},
	inv_badge_cache_at = -1,
	inv_hits = {},
	inv_swallow_up = false,
	inv_last_at = 0,
	inv_last_w = nil,
	map_tex = nil,
	map_tex_tried = false,
}

local H = {}
local Z = {}
local ui = {}

-- ============================================================================
-- Menu Construction (tinker_pro.lua 5-tab layout via qLocalization)
-- ============================================================================
do
	local tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	if tab and tab.Image then
		tab:Image(K.HERO_ICON)
	elseif tab and tab.Icon then
		tab:Icon("\u{f521}")
	end

	local p_main = tab:Create("chn_tab_main")
	local p_saves = tab:Create("chn_tab_saves")
	local p_units = tab:Create("chn_tab_units")
	local p_vis = tab:Create("chn_tab_vis")
	local p_cfg = tab:Create("chn_tab_cfg")

	-- Tab 1: Main Settings
	local g_core = p_main:Create(K.FINGERPRINT_KEY, Enum.GroupSide.Left)
	local g_zealot = p_main:Create("chn_group_zealot", Enum.GroupSide.Left)
	local g_items = p_main:Create("chn_group_items", Enum.GroupSide.Right)
	local g_upd = p_main:Create("chn_group_upd", Enum.GroupSide.Right)

	ui.enable = g_core:Switch("chn_enable", true, "\u{f00c}")
	ui.enable:ToolTip("chn_enable_tip")
	local g_ext = ui.enable:Gear("chn_gear_extra")
	ui.debug = g_ext:Switch("chn_debug", false, "\u{f188}")
	ui.debug:ToolTip("chn_debug_tip")
	ui.manual_pause = g_ext:Slider("chn_manual_pause", 0.0, 2.0, 0.4, "%.2f s")
	ui.manual_pause:ToolTip("chn_manual_pause_tip")
	ui.protect_scepter = g_ext:Switch("chn_protect_scepter", true, "\u{f3ed}")
	ui.protect_scepter:ToolTip("chn_protect_scepter_tip")
	ui.synergy = g_ext:Switch("chn_synergy", true, "\u{f0ec}")
	ui.synergy:ToolTip("chn_synergy_tip")

	ui.combo_key = g_core:Bind("chn_combo_key", Enum.ButtonCode.KEY_NONE, "\u{f71c}")
	ui.combo_key:ToolTip("chn_combo_key_tip")
	ui.harass_key = g_core:Bind("chn_harass_key", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
	ui.harass_key:ToolTip("chn_harass_key_tip")
	ui.pen_first = g_core:Switch("chn_pen_first", true, "panorama/images/spellicons/chen_penitence_png.vtex_c")
	ui.pen_first:ToolTip("chn_pen_first_tip")
	ui.df_combo = g_core:Switch("chn_df_combo", true, "panorama/images/spellicons/chen_divine_favor_png.vtex_c")
	ui.df_combo:ToolTip("chn_df_combo_tip")
	ui.hitrun = g_core:Switch("chn_hitrun", true, "\u{f70c}")
	ui.keep_dist = g_core:Slider("chn_keep_dist", 40, 100, 82, "%d%%")
	ui.target_rad = g_core:Slider("chn_target_rad", 500, 1800, 1100, "%d")
	ui.move_mode = g_core:Combo("chn_move_mode", { "chn_mv_target", "chn_mv_cursor", "chn_mv_none" }, 0)

	ui.z_show = g_zealot:Switch("chn_z_show", true, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_show:ToolTip("chn_z_show_tip")
	ui.z_autokill = g_zealot:Switch("chn_z_autokill", false, "\u{f54c}")
	ui.z_autokill:ToolTip("chn_z_autokill_tip")
	ui.z_resurrect = g_zealot:Switch("chn_z_resurrect", false, "panorama/images/spellicons/chen_zealot_png.vtex_c")
	ui.z_resurrect:ToolTip("chn_z_resurrect_tip")
	ui.z_key = g_zealot:Bind("chn_z_key", Enum.ButtonCode.KEY_NONE, "\u{f05b}")
	ui.z_key:ToolTip("chn_z_key_tip")
	ui.z_ox = g_zealot:Slider("chn_z_ox", -250, 250, 0, "%d")
	ui.z_oy = g_zealot:Slider("chn_z_oy", -150, 300, 92, "%d")
	ui.z_scale = g_zealot:Slider("chn_z_scale", 50, 220, 100, "%d%%")

	local function build_item_list(ids)
		local list = {}
		for _, id in ipairs(ids) do
			local d = K.ITEMS[id]
			if d then list[#list + 1] = { d.menu, d.icon, true } end
		end
		return list
	end
	ui.items_on = g_items:Switch("chn_items_on", true, "\u{f290}")
	ui.off_items = g_items:MultiSelect("chn_off_items", build_item_list(K.OFF_ITEMS), true)
	ui.off_items:DragAllowed(true)
	ui.sup_items = g_items:MultiSelect("chn_sup_items", build_item_list(K.SUP_ITEMS), true)
	ui.sup_items:DragAllowed(true)
	ui.linken_items = g_items:MultiSelect("chn_linken_items", build_item_list(K.LINKEN_ITEMS), true)
	ui.linken_items:DragAllowed(true)
	ui.neu_off = g_items:MultiSelect("chn_neu_off", build_item_list(K.NEU_OFF), true)
	ui.neu_def = g_items:MultiSelect("chn_neu_def", build_item_list(K.NEU_DEF), true)
	ui.wand_auto = g_items:Switch("chn_wand_auto", true, "panorama/images/items/magic_wand_png.vtex_c")
	ui.wand_hp = g_items:Slider("chn_wand_hp", 10, 65, 32, "%d%%")

	ui.upd_mode = g_upd:Combo("chn_upd_mode", { "chn_upd_m_ask", "chn_upd_m_auto", "chn_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("chn_upd_mode_tip")
	ui.upd_status = g_upd:Label("chn_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("chn_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("chn_upd_check_tip")
	ui.upd_changelog = g_upd:Button("chn_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("chn_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("chn_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("chn_upd_reload_tip")
	ui.upd_reload:Visible(false)

	-- Tab 2: Saves & Auto
	local g_hog = p_saves:Create("chn_group_hog", Enum.GroupSide.Left)
	local g_auto = p_saves:Create("chn_group_auto", Enum.GroupSide.Right)

	ui.hog_on = g_hog:Switch("chn_hog_on", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	ui.hog_ally_hp = g_hog:Slider("chn_hog_ally_hp", 10, 60, 28, "%d%%")
	ui.hog_self_hp = g_hog:Slider("chn_hog_self_hp", 10, 65, 32, "%d%%")
	ui.hog_proj = g_hog:Switch("chn_hog_proj", true, "\u{f0e7}")
	ui.hog_min_allies = g_hog:Slider("chn_hog_min_allies", 2, 5, 3, "%d")
	ui.hog_purge = g_hog:Switch("chn_hog_purge", true, "\u{f132}")
	ui.hog_mek_first = g_hog:Switch("chn_hog_mek_first", true, "panorama/images/items/guardian_greaves_png.vtex_c")
	ui.df_auto = g_hog:Switch("chn_df_auto", true, "panorama/images/spellicons/chen_divine_favor_png.vtex_c")
	ui.df_hp = g_hog:Slider("chn_df_hp", 20, 90, 62, "%d%%")
	ui.sup_allies = g_hog:Switch("chn_sup_allies", true, "\u{f004}")
	ui.sup_heal_hp = g_hog:Slider("chn_sup_heal_hp", 25, 90, 60, "%d%%")
	ui.sup_save_hp = g_hog:Slider("chn_sup_save_hp", 15, 75, 42, "%d%%")
	ui.sup_aoe_min = g_hog:Slider("chn_sup_aoe_min", 1, 5, 2, "%d")

	ui.int_on = g_auto:Switch("chn_int_on", true, "\u{f05e}")
	ui.int_tp = g_auto:Switch("chn_int_tp", true, "panorama/images/items/tpscroll_png.vtex_c")
	ui.int_chan = g_auto:Switch("chn_int_chan", true, "\u{f017}")
	ui.int_tools = g_auto:MultiSelect("chn_int_tools", build_item_list(K.INT_ITEMS), true)
	ui.ks_on = g_auto:Switch("chn_ks_on", true, "\u{f54c}")
	ui.ks_tools = g_auto:MultiSelect("chn_ks_tools", {
		{ K.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
		{ K.ITEMS.dagon.menu, K.ITEMS.dagon.icon, true },
	}, true)

	-- Tab 3: Unit Control
	local g_uc = p_units:Create("chn_group_uc", Enum.GroupSide.Left)
	local g_modes = p_units:Create("chn_group_modes", Enum.GroupSide.Right)
	local g_pers = p_units:Create("chn_group_pers", Enum.GroupSide.Left)

	ui.uc_guard = g_uc:Switch("chn_uc_guard", true, "\u{f245}")
	ui.uc_guard:ToolTip("chn_uc_guard_tip")
	ui.uc_block_clicks = g_uc:Switch("chn_uc_block_clicks", false, "\u{f05e}")
	ui.uc_block_clicks:ToolTip("chn_uc_block_clicks_tip")
	ui.uc_rate = g_uc:Slider("chn_uc_rate", 2, 30, 12, "%d/s")
	ui.uc_rate:ToolTip("chn_uc_rate_tip")
	ui.uc_fight = g_uc:Switch("chn_uc_fight", true, "\u{f71c}")
	ui.uc_focus = g_uc:Combo("chn_uc_focus", { "chn_uc_foc_hero", "chn_uc_foc_low", "chn_uc_foc_near" }, 0)
	ui.uc_fight_rad = g_uc:Slider("chn_uc_fight_rad", 600, 2000, 1100, "%d")
	ui.uc_mytarget = g_uc:Switch("chn_uc_mytarget", true, "\u{f140}")
	ui.uc_mytarget:ToolTip("chn_uc_mytarget_tip")
	ui.uc_follow = g_uc:Switch("chn_uc_follow", true, "\u{f4d7}")
	ui.uc_spread = g_uc:Slider("chn_uc_spread", 120, 700, 260, "%d")
	ui.uc_spells = g_uc:Switch("chn_uc_spells", true, "\u{f0e7}")
	ui.uc_spells_enemy = g_uc:Switch("chn_uc_spells_enemy", true, "\u{f05b}")
	ui.uc_spells_ally = g_uc:Switch("chn_uc_spells_ally", true, "\u{f004}")
	ui.uc_spells_ally_hp = g_uc:Slider("chn_uc_spells_ally_hp", 20, 95, 72, "%d%%")
	ui.uc_spells_rad = g_uc:Slider("chn_uc_spells_rad", 200, 900, 420, "%d")
	ui.uc_spells_gap = g_uc:Slider("chn_uc_spells_gap", 0.1, 2.0, 0.35, "%.2f s")
	ui.uc_spells_save = g_uc:Switch("chn_uc_spells_save", true, "\u{f3ed}")
	ui.uc_harpy = g_uc:Switch("chn_uc_harpy", true, "panorama/images/spellicons/harpy_scout_take_off_png.vtex_c")
	ui.uc_hurricane = g_uc:Switch("chn_uc_hurricane", true, "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c")
	ui.uc_hurricane:ToolTip("chn_uc_hurricane_tip")
	ui.uc_purge = g_uc:Switch("chn_uc_purge", true, "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c")
	ui.uc_purge:ToolTip("chn_uc_purge_tip")
	ui.uc_skeletons = g_uc:Switch("chn_uc_skeletons", true, "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c")

	ui.key_attack = g_modes:Bind("chn_key_attack", Enum.ButtonCode.KEY_NONE, "\u{f71c}")
	ui.key_attack:ToolTip("chn_key_attack_tip")
	ui.key_block = g_modes:Bind("chn_key_block", Enum.ButtonCode.KEY_NONE, "\u{f05e}")
	ui.key_block:ToolTip("chn_key_block_tip")
	ui.block_mode = g_modes:Combo("chn_block_mode", { "chn_bm_wall", "chn_bm_ring" }, 0)
	ui.block_dist = g_modes:Slider("chn_block_dist", 80, 400, 160, "%d")
	ui.block_ring_r = g_modes:Slider("chn_block_ring_r", 90, 350, 150, "%d")
	ui.block_hold = g_modes:Switch("chn_block_hold", true, "\u{f256}")
	ui.key_dance = g_modes:Bind("chn_key_dance", Enum.ButtonCode.KEY_NONE, "\u{f0e2}")
	ui.key_dance:ToolTip("chn_key_dance_tip")
	ui.dance_center = g_modes:Combo("chn_dance_center", { "chn_dc_hero", "chn_dc_cursor", "chn_dc_target" }, 0)
	ui.dance_r = g_modes:Slider("chn_dance_r", 120, 700, 260, "%d")
	ui.dance_speed = g_modes:Slider("chn_dance_speed", 10, 200, 75, "%d%%")
	ui.dance_dir = g_modes:Combo("chn_dance_dir", { "chn_dd_cw", "chn_dd_ccw" }, 0)
	ui.key_hold = g_modes:Bind("chn_key_hold", Enum.ButtonCode.KEY_NONE, "\u{f256}")
	ui.key_recall = g_modes:Bind("chn_key_recall", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")

	ui.key_push = g_modes:Bind("chn_key_push", Enum.ButtonCode.KEY_NONE, "\u{f447}")
	ui.key_push:ToolTip("chn_key_push_tip")
	ui.push_lane = g_modes:Combo("chn_push_lane", { "chn_pl_near", "chn_pl_max", "chn_pl_top", "chn_pl_mid", "chn_pl_bot" }, 1)
	ui.push_rad = g_modes:Slider("chn_push_rad", 450, 1600, 950, "%d")
	ui.push_lasthit = g_modes:Switch("chn_push_lasthit", true, "\u{f004}")
	ui.push_tower = g_modes:Switch("chn_push_tower", true, "\u{f447}")
	ui.push_spells = g_modes:Switch("chn_push_spells", true, "\u{f0e7}")
	ui.push_flee_hp = g_modes:Slider("chn_push_flee_hp", 0, 50, 18, "%d%%")

	ui.stack_on = g_modes:Switch("chn_stack_on", true, "\u{f5fd}")
	ui.stack_key = g_modes:Bind("chn_stack_key", Enum.ButtonCode.KEY_NONE, "\u{f5fd}")
	ui.stack_sec = g_modes:Slider("chn_stack_sec", 48, 56, 53, "%d s")
	ui.farm_on = g_modes:Switch("chn_farm_on", true, "\u{f1bb}")
	ui.farm_key = g_modes:Bind("chn_farm_key", Enum.ButtonCode.KEY_NONE, "\u{f1bb}")
	ui.farm_hp = g_modes:Slider("chn_farm_hp", 0, 60, 22, "%d%%")
	ui.farm_spells = g_modes:Switch("chn_farm_spells", true, "\u{f0e7}")

	ui.pers_auto = g_pers:Switch("chn_pers_auto", false, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c")
	ui.pers_key = g_pers:Bind("chn_pers_key", Enum.ButtonCode.KEY_NONE, "\u{f05b}")
	ui.pers_mode = g_pers:Combo("chn_pers_mode", { "chn_pm_off", "chn_pm_prio", "chn_pm_fill" }, 2)
	local p_items = {}
	for _, r in ipairs(K.PERS_LIST) do
		p_items[#p_items + 1] = { r.menu, r.icon, true }
	end
	ui.pers_list = g_pers:MultiSelect("chn_pers_list", p_items, true)
	ui.pers_list:DragAllowed(true)
	ui.pers_recall = g_pers:Switch("chn_pers_recall", false, "\u{f015}")
	ui.pers_recall_hp = g_pers:Slider("chn_pers_recall_hp", 10, 55, 25, "%d%%")

	-- Tab 4: HUD & Map
	local g_hud = p_vis:Create("chn_group_hud", Enum.GroupSide.Left)
	local g_map = p_vis:Create("chn_group_map", Enum.GroupSide.Right)
	local g_world = p_vis:Create("chn_group_world", Enum.GroupSide.Left)

	ui.ui_style = g_hud:Combo("chn_ui_style", { "chn_st_min", "chn_st_cls", "chn_st_glow", "chn_st_cyb" }, 1)
	ui.hide_menu = g_hud:Switch("chn_hide_menu", false, "\u{f070}")
	ui.ctrl_drag = g_hud:Switch("chn_ctrl_drag", false, "\u{f047}")
	ui.edge_dock = g_hud:Switch("chn_edge_dock", true, "\u{f0c1}")
	ui.toasts = g_hud:Switch("chn_toasts", true, "\u{f0f3}")
	ui.status_hud = g_hud:Switch("chn_status_hud", true, "\u{f2bb}")
	ui.pnl_on = g_hud:Switch("chn_pnl_on", true, "\u{f0c0}")
	ui.pnl_compact = g_hud:Switch("chn_pnl_compact", false, "\u{f066}")

	ui.map_on = g_map:Switch("chn_map_on", true, "\u{f279}")
	ui.map_key = g_map:Bind("chn_map_key", Enum.ButtonCode.KEY_NONE, "\u{f279}")
	ui.map_style = g_map:Combo("chn_map_style", { "chn_ms_tac", "chn_ms_acc", "chn_ms_vec" }, 0)
	ui.map_towers = g_map:Switch("chn_map_towers", true, "\u{f447}")
	ui.map_enemies = g_map:Switch("chn_map_enemies", true, "\u{f06e}")
	ui.map_units = g_map:Switch("chn_map_units", true, "\u{f0c0}")
	ui.map_tips = g_map:Switch("chn_map_tips", true, "\u{f05a}")
	ui.map_reset = g_map:Button("chn_map_reset", function() end)

	ui.vis_on = g_world:Switch("chn_vis_on", true, "\u{f06e}")
	ui.vis_camps = g_world:Switch("chn_vis_camps", true, "\u{f5fd}")
	ui.vis_ranges = g_world:Switch("chn_vis_ranges", false, "\u{f1ce}")
	ui.vis_target = g_world:Switch("chn_vis_target", true, "\u{f05b}")
	ui.vis_hog = g_world:Switch("chn_vis_hog", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	ui.inv_badges = g_world:Switch("chn_inv_badges", true, "\u{f205}")

	-- Tab 5: Configs (CHN1)
	local g_cfg = p_cfg:Create("chn_group_cfg", Enum.GroupSide.Left)
	ui.cfg_list = g_cfg:Combo("chn_cfg_list", { "chn_cfg_std" }, 0)
	ui.cfg_name = g_cfg:Input("chn_cfg_name", "")
	ui.cfg_load = g_cfg:Button("chn_cfg_load", function() end)
	ui.cfg_save = g_cfg:Button("chn_cfg_save", function() end)
	ui.cfg_rename = g_cfg:Button("chn_cfg_rename", function() end)
	ui.cfg_del = g_cfg:Button("chn_cfg_del", function() end)
	ui.cfg_export = g_cfg:Button("chn_cfg_export", function() end)
	ui.cfg_import = g_cfg:Button("chn_cfg_import", function() end)
	ui.cfg_code = g_cfg:Input("chn_cfg_code", "")
	ui.cfg_status = g_cfg:Label("chn_cfg_status", "\u{f05a}")
end

local function refresh_disabled()
	local on = ui.enable and ui.enable:Get()
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	local me = in_game and Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me) or (NPC.GetUnitName(me) == K.HERO_NAME)
	local binds_on = on and hero_ok

	for _, wk in ipairs({ "combo_key", "harass_key", "z_key", "key_attack", "key_block", "key_dance", "key_hold", "key_recall", "key_push", "stack_key", "farm_key", "pers_key", "map_key" }) do
		if ui[wk] then ui[wk]:Disabled(not binds_on) end
	end
	if ui.block_dist then ui.block_dist:Disabled(not on or ui.block_mode:Get() ~= 0) end
	if ui.block_ring_r then ui.block_ring_r:Disabled(not on or ui.block_mode:Get() ~= 1) end
	if ui.uc_spells_ally_hp then ui.uc_spells_ally_hp:Disabled(not on or not ui.uc_spells:Get() or not ui.uc_spells_ally:Get()) end
	if ui.uc_focus then ui.uc_focus:Disabled(not on or not ui.uc_fight:Get()) end
	if ui.uc_fight_rad then ui.uc_fight_rad:Disabled(not on or not ui.uc_fight:Get()) end
	if ui.uc_spread then ui.uc_spread:Disabled(not on or not ui.uc_follow:Get()) end
	if ui.wand_hp then ui.wand_hp:Disabled(not on or not ui.wand_auto:Get()) end
	if ui.df_hp then ui.df_hp:Disabled(not on or not ui.df_auto:Get()) end
	if ui.z_ox then ui.z_ox:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_oy then ui.z_oy:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_scale then ui.z_scale:Disabled(not on or not ui.z_show:Get()) end
	if ui.keep_dist then ui.keep_dist:Disabled(not on or not ui.hitrun:Get()) end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.block_mode:SetCallback(refresh_disabled)
ui.uc_spells:SetCallback(refresh_disabled)
ui.uc_spells_ally:SetCallback(refresh_disabled)
ui.uc_fight:SetCallback(refresh_disabled)
ui.uc_follow:SetCallback(refresh_disabled)
ui.wand_auto:SetCallback(refresh_disabled)
ui.df_auto:SetCallback(refresh_disabled)
ui.z_show:SetCallback(refresh_disabled)
ui.hitrun:SetCallback(refresh_disabled)
ui.map_reset:SetCallback(function()
	S.camp_disabled = {}
	S.camp_cleared = {}
	H.save_hud_prefs()
end)

-- ============================================================================
-- Core Helpers, Safety, Humanizer Gate & Mitigation
-- ============================================================================
function H.log(msg)
	if ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function" then
		Log.Write("[Chen Pro] " .. tostring(msg))
	end
end

function H.clamp(v, lo, hi)
	return (v < lo and lo) or (v > hi and hi) or v
end

function H.now()
	return (GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or os.clock()
end

function H.dota_time()
	return (GameRules and GameRules.GetDOTATime) and (GameRules.GetDOTATime(false, true) or 0) or H.now()
end

function H.ping()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local ok, v = pcall(NetChannel.GetAvgLatency, Enum.Flow.FLOW_OUTGOING)
		if ok and type(v) == "number" then return H.clamp(v, 0.0, 0.35) end
	end
	return 0.05
end

function H.idx(u)
	return (u and Entity.IsEntity(u)) and (Entity.GetIndex(u) or -1) or -1
end

function H.same(a, b)
	return a ~= nil and b ~= nil and Entity.IsEntity(a) and Entity.IsEntity(b) and Entity.GetIndex(a) == Entity.GetIndex(b)
end

function H.dist2d(a, b)
	return (a and b) and a:Distance2D(b) or 1e9
end

function H.cell(pos)
	return math.floor(pos.x / 150) .. ":" .. math.floor(pos.y / 150)
end

function H.has_bit(mask, bit)
	return (mask and mask > 0) and (math.floor(mask / bit) % 2 == 1) or false
end

function H.try(fn, ...)
	local ok, r = pcall(fn, ...)
	if ok then return r end
	return nil
end

function H.alive_npc(n)
	return n ~= nil and NPCs.Contains(n) and Entity.IsAlive(n) and not Entity.IsDormant(n)
end

function H.attackable(n)
	if not H.alive_npc(n) or not NPC.IsVisible(n) then return false end
	for _, st in ipairs(K.BAD_STATES) do
		if NPC.HasState(n, st) then return false end
	end
	return true
end

function H.muted(n)
	if not H.alive_npc(n) then return true end
	for _, st in ipairs(K.MUTE_STATES) do
		if NPC.HasState(n, st) then return true end
	end
	return false
end

function H.stealth(me)
	if not H.alive_npc(me) then return false end
	return NPC.HasModifier(me, "modifier_invisible")
		or NPC.HasModifier(me, "modifier_smoke_of_deceit")
		or NPC.HasModifier(me, "modifier_item_glimmer_cape_fade")
end

function H.hog_channel(me)
	if not H.alive_npc(me) then return false end
	return NPC.IsChannellingAbility(me) and NPC.HasModifier(me, "modifier_chen_hand_of_god_channel")
end

function H.hp_pct(u)
	return H.alive_npc(u) and (Entity.GetHealth(u) * 100.0 / math.max(1, Entity.GetMaxHealth(u))) or 0
end

function H.fountain(team)
	return (team == Enum.TeamNum.TEAM_DIRE) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RAD
end

function H.norm2d(x, y)
	local l = math.sqrt(x * x + y * y)
	if l < 0.001 then return 1, 0, 0 end
	return x / l, y / l, l
end

function H.extend2d(a, b, d)
	local dx, dy, l = H.norm2d(b.x - a.x, b.y - a.y)
	if l < 0.001 then return a end
	return Vector(a.x + dx * d, a.y + dy * d, b.z or a.z or 128)
end

function H.forward_of(n)
	local f = Entity.GetRotation(n):GetForward()
	local l = math.sqrt(f.x * f.x + f.y * f.y)
	if l < 0.01 then return 1, 0 end
	return f.x / l, f.y / l
end

function H.facing_hero(me)
	local x, y = H.forward_of(me)
	if x * S.dir_x + y * S.dir_y < 0.77 then
		S.dir_x, S.dir_y = x, y
	end
	return S.dir_x, S.dir_y
end

function H.turned(center, dx, dy, ang, r)
	local c, s = math.cos(ang), math.sin(ang)
	return Vector(center.x + (dx * c - dy * s) * r, center.y + (dx * s + dy * c) * r, center.z)
end

function H.local_chen()
	local me = Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	if me and NPCs.Contains(me) and NPC.GetUnitName(me) == K.HERO_NAME and Entity.IsAlive(me) then
		return me
	end
	return nil
end

function H.synergy_yield(now)
	if ui.synergy and ui.synergy:Get() and now < (S.ext_cast_yield_until or 0) then
		return true
	end
	return false
end

function H.refill_budget(now)
	local rate = ui.uc_rate and ui.uc_rate:Get() or 12
	if S.budget_t == 0 or now < S.budget_t then S.budget_t = now end
	S.budget = math.min(rate, S.budget + (now - S.budget_t) * rate)
	S.budget_t = now
end

function H.update_gate()
	S.gate = true
	if Humanizer and Humanizer.OrdersCanBeCastedThisTick then
		local n = H.try(Humanizer.OrdersCanBeCastedThisTick)
		if (type(n) == "number" and n <= 0) or n == false then S.gate = false end
	end
	if S.gate and Humanizer and Humanizer.IsSafeToCastOrder and H.try(Humanizer.IsSafeToCastOrder) == false then
		S.gate = false
	end
end

function H.can_order()
	return S.gate and S.budget >= 1
end

function H.issue_unit(kind, target, pos, u, ab, exec_fast)
	if not H.alive_npc(u) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	S.budget = math.max(0, S.budget - 1)
	Player.PrepareUnitOrders(pl, kind, target, pos, ab,
		ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, (exec_fast == true), nil, false)
end

function H.order_one(u, kind, pos, tag, hold, target, force)
	local idx = H.idx(u)
	if idx < 0 or not S.units_map[idx] then return end
	S.busy[idx] = true
	local now = H.now()
	local s = S.sent[idx]
	if not force and s and s.key == tag and NPC.IsAttacking(u) then return end
	if s and ((s.key == tag and (now - s.t) < (hold or 0.8)) or (now - s.t) < 0.42) then return end
	if not H.can_order() then return end
	S.sent[idx] = { key = tag, t = now }
	H.issue_unit(kind, target, pos, u, nil, false)
end

function H.slot_of(u)
	local idx = H.idx(u)
	local n = S.slot[idx]
	if n then return n end
	local used = {}
	for _, v in pairs(S.slot) do used[v] = true end
	for i = 1, K.SLOTS do
		if not used[i] then S.slot[idx] = i; return i end
	end
	S.slot[idx] = 1
	return 1
end

function H.special(ab, key, fallback)
	if ab and Entity.IsAbility(ab) then
		for _, fn_name in ipairs({ "GetLevelSpecialValueFor", "GetSpecialValueFor" }) do
			local getter = Ability[fn_name]
			if getter then
				local ok, val = pcall(getter, ab, key)
				if ok and type(val) == "number" and val > 0 then return val end
			end
		end
	end
	return fallback
end

function H.has_shard(me)
	return H.alive_npc(me) and (NPC.HasShard and NPC.HasShard(me) or NPC.HasModifier(me, "modifier_item_aghanims_shard"))
end

function H.has_purge_talent(me)
	if not H.alive_npc(me) then return false end
	for i = 0, 24 do
		local ab = NPC.GetAbilityByIndex(me, i)
		if ab and Entity.IsAbility(ab) and Ability.GetLevel(ab) > 0 then
			local nm = Ability.GetName(ab) or ""
			if nm:find("chen", 1, true) and (nm:find("purge", 1, true) or nm:find("dispel", 1, true) or nm:find("hand_of_god_strong", 1, true)) then
				return true
			end
		end
	end
	return false
end

function H.penitence_dmg(me)
	local ab = NPC.GetAbility(me, K.SPELLS.penitence.name)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0 end
	local lvl = Ability.GetLevel(ab)
	local tbl = { 60, 120, 180, 240 }
	return H.special(ab, "damage", tbl[lvl] or 60)
end

function H.persuade_limits(me)
	local ab = NPC.GetAbility(me, K.SPELLS.persuasion.name)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0, 0, 0 end
	local lvl = Ability.GetLevel(ab)
	local max_u = H.special(ab, "max_units", lvl)
	local req = H.special(ab, "level_req", lvl >= 4 and 6 or (lvl == 3 and 5 or (lvl == 2 and 4 or 3)))
	local max_anc = 0
	if H.has_shard(me) then
		local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.name)
		max_anc = hog and Ability.GetLevel(hog) or 0
	end
	return math.floor(max_u), math.floor(req), math.floor(max_anc)
end

function H.mitigate(t, raw, kind)
	if not H.alive_npc(t) or raw <= 0 then return 0 end
	local mult = 1.0
	if kind == "magic" then
		mult = NPC.GetMagicalArmorDamageMultiplier and NPC.GetMagicalArmorDamageMultiplier(t) or 0.75
	elseif kind == "phys" then
		mult = NPC.GetArmorDamageMultiplier and NPC.GetArmorDamageMultiplier(t) or 0.75
	end
	local shields = (NPC.GetBarriers and NPC.GetBarriers(t)) or {}
	local all_s = (shields.all and shields.all.current) or 0
	local typed = (kind == "magic" and shields.magic and shields.magic.current)
		or (kind == "phys" and shields.physical and shields.physical.current) or 0
	return math.max(0, raw * mult - all_s - typed)
end

function H.get_action(me, id)
	local sp = K.SPELLS[id]
	if sp then
		local ab = NPC.GetAbility(me, sp.name)
		if ab and Entity.IsAbility(ab) and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then
			return ab, sp
		end
		return nil, sp
	end
	local it = K.ITEMS[id]
	if it then
		local names = it.aliases or { it.name }
		for _, nm in ipairs(names) do
			local ent = NPC.GetItem(me, nm, true)
			if ent and Entity.IsAbility(ent) then return ent, it end
		end
		return nil, it
	end
	return nil, nil
end

function H.can_cast(me, id, allow_hog)
	if not H.alive_npc(me) then return false, nil, nil end
	if not allow_hog and H.hog_channel(me) then return false, nil, nil end
	local ent, def = H.get_action(me, id)
	if not ent or not def then return false, nil, def end
	if Ability.IsCastable(ent, NPC.GetMana(me)) then
		return true, ent, def
	end
	return false, ent, def
end

function H.cast_range(me, ent, def)
	local cr = (ent and Ability.GetCastRange and Ability.GetCastRange(ent)) or (def and def.range) or 600
	if cr <= 0 then cr = (def and def.range) or 600 end
	local bonus = (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	return cr + bonus
end

function H.cast_hero(me, id, tgt, pos)
	local ok, ent, def = H.can_cast(me, id, id == "hand_of_god")
	if not ok or not ent or not def then return false end
	local now = H.now()
	if (now - S.last_cast_t) < 0.08 then return false end
	if def.target == "none" then
		Ability.CastNoTarget(ent)
	elseif def.target == "pos" then
		local p = pos or (tgt and Entity.GetAbsOrigin(tgt)) or Entity.GetAbsOrigin(me)
		if not p then return false end
		Ability.CastPosition(ent, p)
	else
		if not tgt or not H.alive_npc(tgt) then return false end
		Ability.CastTarget(ent, tgt)
	end
	S.last_cast_t = now
	if id == "hand_of_god" then S.last_hog_t = now
	elseif id == "divine_favor" then S.last_df_t = now
	elseif id == "persuasion" then S.last_pers_t = now
	elseif id == "zealot" then S.last_zealot_t = now end
	return true
end

-- ============================================================================
-- Theme, Panel Frame, Motion & Toasts Engine (tinker_pro.lua)
-- ============================================================================
function H.ensure_render()
	if R.inited then return end
	R.inited = true
	R.font_n = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	R.font_b = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 700)
	R.font_fa = Render.LoadFont("Font Awesome 6 Free Solid", Enum.FontCreate.FONTFLAG_ANTIALIAS, 900)
end

function H.img(path)
	if not path or path == "" then return nil end
	local v = R.imgs[path]
	if v ~= nil then return v or nil end
	local ok, h = pcall(Render.LoadImage, path)
	if ok and h then R.imgs[path] = h; return h end
	R.imgs[path] = false
	return nil
end

function H.text_size(font, sz, txt)
	if not font then return Vec2(#tostring(txt or "") * sz * 0.55, sz) end
	return Render.TextSize(font, sz, tostring(txt or ""))
end

function H.panel_style()
	return (ui.ui_style and ui.ui_style:Get()) or 1
end

function H.panel_alpha(color, alpha)
	local a = H.clamp(alpha or 1, 0, 1)
	if not color then return Color(255, 255, 255, math.floor(255 * a + 0.5)) end
	return Color(color.r or 255, color.g or 255, color.b or 255, math.floor((color.a or 255) * a + 0.5))
end

function H.panel_lerp_col(c1, c2, t, alpha_mul)
	local k = H.clamp(t or 0, 0, 1)
	local am = H.clamp(alpha_mul or 1, 0, 1)
	local r = math.floor((c1.r or 255) + ((c2.r or 255) - (c1.r or 255)) * k + 0.5)
	local g = math.floor((c1.g or 255) + ((c2.g or 255) - (c1.g or 255)) * k + 0.5)
	local b = math.floor((c1.b or 255) + ((c2.b or 255) - (c1.b or 255)) * k + 0.5)
	local a = math.floor(((c1.a or 255) + ((c2.a or 255) - (c1.a or 255)) * k) * am + 0.5)
	return Color(r, g, b, a)
end

function H.panel_orb_colors(t, alpha)
	local p = (t or 0) * 1.4
	local q = Color(70, 225, 255, 240)
	local w = Color(95, 145, 255, 240)
	local e = Color(255, 196, 64, 240)
	local function sample(ph)
		local m = ph % 3
		if m < 1 then return H.panel_lerp_col(q, w, m, alpha)
		elseif m < 2 then return H.panel_lerp_col(w, e, m - 1, alpha)
		else return H.panel_lerp_col(e, q, m - 2, alpha) end
	end
	return sample(p), sample(p + 0.85), sample(p + 1.70), sample(p + 2.45)
end

function H.panel_theme()
	local clk = os.clock()
	if not R.panel_theme or not R.panel_theme_at or clk >= R.panel_theme_at or (clk + 1) < R.panel_theme_at then
		local s = (Menu and Menu.Style and Menu.Style()) or {}
		R.panel_theme = {
			main_background = s.main_background or Color(14, 16, 21, 236),
			left_tabs_background = s.left_tabs_background or Color(19, 22, 29, 244),
			group_background = s.group_background or Color(22, 25, 33, 215),
			button_background = s.button_background or Color(32, 36, 46, 225),
			button_active_background = s.button_active_background or Color(46, 52, 66, 235),
			outline = s.outline or Color(255, 255, 255, 34),
			primary = s.primary or Color(80, 175, 255, 255),
			primary_widgets_text = s.primary_widgets_text or Color(172, 178, 192, 235),
			active_widgets_text = s.active_widgets_text or Color(245, 247, 252, 255),
			section_group_text = s.section_group_text or Color(148, 156, 170, 225),
			indication_active = s.indication_active or Color(98, 224, 138, 240),
			indication_inactive = s.indication_inactive or Color(232, 92, 86, 235),
		}
		if not R.panel_blur and Menu and Menu.Find then
			R.panel_blur = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")
		end
		local bval = R.panel_blur and R.panel_blur:Get() or 0
		R.panel_blur_strength = H.clamp(tonumber(bval) or 0, 0, 1.5)
		R.panel_theme_at = clk + ((Menu and Menu.Opened and Menu.Opened()) and 0.15 or 1.50)
	end
	return R.panel_theme
end

function H.panel_fill(x, y, w, h, color, radius)
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
	Render.FilledRect(Vec2(ix, iy), Vec2(ix + iw, iy + ih), color, radius or 0, Enum.DrawFlags.RoundCornersAll)
end

function H.panel_frame(x, y, w, h, theme, color, radius, alpha, frameless, no_blur)
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.max(2, math.floor(w + 0.5)), math.max(2, math.floor(h + 0.5))
	local rad = radius or 0
	local al = H.clamp(alpha or 1, 0, 1)
	local st = H.panel_style()
	local a, b = Vec2(ix, iy), Vec2(ix + iw, iy + ih)
	if st >= 1 and al >= 0.08 and iw >= 6 and ih >= 6 then
		if st == 1 then
			Render.Shadow(a, b, Color(0, 0, 0, math.floor(105 * al + 0.5)), 12, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 2))
		elseif st == 2 then
			Render.Shadow(a, b, H.panel_alpha(theme.primary, 0.40 * al), 16, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		elseif st == 3 then
			local o1 = H.panel_orb_colors(R.panel_time, 0.48 * al)
			Render.Shadow(a, b, o1, 18, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		end
		if (not no_blur) and (R.panel_blur_strength or 0) > 0.02 and ((color and color.a or 255) * al) < 235 then
			Render.Blur(a, b, R.panel_blur_strength, al, rad, Enum.DrawFlags.RoundCornersAll)
		end
	end
	Render.FilledRect(a, b, H.panel_alpha(color, al), rad, Enum.DrawFlags.RoundCornersAll)
	if st >= 1 and iw > rad * 2 + 8 and al >= 0.15 then
		local sheen = math.floor(18 * al + 0.5)
		Render.Gradient(Vec2(ix + rad, iy + 1), Vec2(ix + iw - rad, iy + 2), Color(255, 255, 255, 0), Color(255, 255, 255, sheen), Color(255, 255, 255, 0), Color(255, 255, 255, sheen))
	end
	if st == 2 then
		local pulse = 0.48 + 0.34 * math.sin((R.panel_time or 0) * 2.4)
		local c_pri = H.panel_alpha(theme.primary, pulse * al)
		local c_out = H.panel_alpha(theme.outline, al)
		Render.OutlineGradient(a, b, c_pri, c_out, c_out, c_pri, rad, Enum.DrawFlags.RoundCornersAll, 1.2)
	elseif st == 3 then
		local o1, o2, o3, o4 = H.panel_orb_colors(R.panel_time, al * 0.88)
		Render.OutlineGradient(a, b, o1, o2, o4, o3, rad, Enum.DrawFlags.RoundCornersAll, 1.35)
	elseif not frameless then
		Render.Rect(a, b, H.panel_alpha(theme.outline, al), rad, Enum.DrawFlags.RoundCornersAll, 1)
	end
end

function H.hud_motion(key, target, duration)
	local val = R.hud_motion[key] or 0
	val = H.clamp(val + (target and 1 or -1) * (R.hud_dt or 0.016) / math.max(0.05, duration), 0, 1)
	R.hud_motion[key] = val
	return val * val * (3 - 2 * val)
end

function H.hud_mix(a, b, t)
	return Color(math.floor(a.r + (b.r - a.r) * t + 0.5), math.floor(a.g + (b.g - a.g) * t + 0.5),
		math.floor(a.b + (b.b - a.b) * t + 0.5), math.floor(a.a + (b.a - a.a) * t + 0.5))
end

function H.ctrl_held()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function H.can_drag_hud()
	if ui.ctrl_drag and ui.ctrl_drag:Get() then return H.ctrl_held() end
	return true
end

function H.push_toast(kind, title, sub, pos, hero_uname, icon_path, dur, now)
	if not (ui.toasts and ui.toasts:Get()) then return end
	local t_now = now or H.now()
	local list = S.toasts
	for i = #list, 1, -1 do
		local cur = list[i]
		if cur.kind == kind and cur.hero_uname == hero_uname and (t_now - cur.at) < 1.2 then
			cur.expire_at = t_now + (dur or 4.0)
			cur.sub = sub or cur.sub
			if pos then cur.pos = pos end
			return
		end
	end
	if #list >= 3 then table.remove(list, 1) end
	list[#list + 1] = {
		kind = kind, title = title or "", sub = sub or "", pos = pos,
		hero_uname = hero_uname, icon_path = icon_path,
		at = t_now, dur = dur or 4.0, expire_at = t_now + (dur or 4.0), rect = nil,
	}
end

function H.toasts_on_key(data)
	local list = S.toasts
	if not list or #list == 0 or not data then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 and data.key ~= Enum.ButtonCode.KEY_MOUSE2 then return true end
	local mx, my = Input.GetCursorPos()
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		for i = 1, #list do
			local r = list[i].rect
			if r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then return false end
		end
		return true
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		for i = #list, 1, -1 do
			local t = list[i]
			local r = t.rect
			if r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
				if data.key == Enum.ButtonCode.KEY_MOUSE2 then
					table.remove(list, i)
				elseif t.pos and Engine and type(Engine.ExecuteCommand) == "function" then
					Engine.ExecuteCommand(string.format("dota_camera_set_lookatpos %.1f %.1f", t.pos.x, t.pos.y))
				end
				return false
			end
		end
	end
	return true
end

function H.draw_toasts(scr, now)
	if not (ui.toasts and ui.toasts:Get()) then S.toasts = {}; return end
	local list = S.toasts
	for i = #list, 1, -1 do
		local t = list[i]
		if (not t) or now >= (t.expire_at or 0) or now < (t.at or 0) - 0.1 then table.remove(list, i) end
	end
	if #list == 0 then return end
	H.ensure_render()
	local theme = H.panel_theme()
	local ac = theme.primary
	local tw, th = 224, 48
	local base_x = math.max(12, math.floor(scr.x - tw - 16))
	local base_y = math.floor(scr.y * 0.28)
	for i = 1, #list do
		local t = list[i]
		local ty = base_y + (i - 1) * (th + 8)
		local rem = math.max(0, (t.expire_at or now) - now)
		local pct = H.clamp(rem / math.max(0.5, t.dur or 4.0), 0, 1)
		local fade = H.clamp(rem / 0.25, 0, 1)
		local hov = Input.IsCursorInRect(base_x, ty, tw, th)
		t.rect = { x = base_x, y = ty, w = tw, h = th }
		H.panel_frame(base_x, ty, tw, th, theme, theme.main_background, 6, fade * 0.94, false, true)
		if hov then
			Render.Rect(Vec2(base_x, ty), Vec2(base_x + tw, ty + th), H.panel_alpha(ac, fade * 0.95), 6, Enum.DrawFlags.RoundCornersAll, 1.5)
		end
		local a_fg = math.floor(255 * fade + 0.5)
		local cx = base_x + 8
		local hi = t.hero_uname and H.img("panorama/images/heroes/icons/" .. tostring(t.hero_uname) .. "_png.vtex_c") or nil
		if hi then
			Render.Image(hi, Vec2(cx, ty + 9), Vec2(28, 28), Color(255, 255, 255, a_fg), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
			cx = cx + 34
		end
		local col_k = (t.kind == "kill") and Color(255, 110, 120, 255) or ((t.kind == "save") and Color(94, 224, 140, 255) or ac)
		Render.Text(R.font_b, 12, t.title, Vec2(cx, ty + 7), H.panel_alpha(theme.active_widgets_text, fade))
		Render.Text(R.font_n, 11, t.sub, Vec2(cx, ty + 24), H.panel_alpha(col_k, fade))
		local ab_ic = t.icon_path and H.img(t.icon_path) or nil
		if ab_ic then
			Render.Image(ab_ic, Vec2(base_x + tw - 28, ty + 11), Vec2(20, 20), Color(255, 255, 255, a_fg), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
		end
		local bw = math.max(2, math.floor((tw - 12) * pct + 0.5))
		H.panel_fill(base_x + 6, ty + th - 4, bw, 2, H.panel_alpha(col_k, fade * 0.85), 1)
	end
end

function H.load_hud_prefs()
	local h = S.hud
	if h.prefs_loaded then return end
	h.prefs_loaded = true
	if Config and type(Config.ReadString) == "function" then
		local sx = tonumber(Config.ReadString(K.DB_KEY, "hud_sx", ""))
		local sy = tonumber(Config.ReadString(K.DB_KEY, "hud_sy", ""))
		if sx and sy then h.status_pos.x, h.status_pos.y = sx, sy end
		h.status_right = (Config.ReadString(K.DB_KEY, "hud_sr", "0") == "1")
		h.status_folded = (Config.ReadString(K.DB_KEY, "hud_sf", "0") == "1")
		local px = tonumber(Config.ReadString(K.DB_KEY, "pnl_x", ""))
		local py = tonumber(Config.ReadString(K.DB_KEY, "pnl_y", ""))
		if px and py then h.pnl_pos.x, h.pnl_pos.y = px, py end
		local mx = tonumber(Config.ReadString(K.DB_KEY, "map_x", ""))
		local my = tonumber(Config.ReadString(K.DB_KEY, "map_y", ""))
		if mx and my then h.map_pos.x, h.map_pos.y = mx, my end
		local dis = Config.ReadString(K.DB_KEY, "camps_off", "")
		if type(dis) == "string" and dis ~= "" then
			S.camp_disabled = {}
			for id_s in dis:gmatch("[^,]+") do
				local id = tonumber(id_s)
				if id then S.camp_disabled[id] = true end
			end
		end
	end
end

function H.save_hud_prefs()
	if not (Config and type(Config.WriteString) == "function") then return end
	local h = S.hud
	Config.WriteString(K.DB_KEY, "hud_sx", tostring(math.floor(h.status_pos.x)))
	Config.WriteString(K.DB_KEY, "hud_sy", tostring(math.floor(h.status_pos.y)))
	Config.WriteString(K.DB_KEY, "hud_sr", h.status_right and "1" or "0")
	Config.WriteString(K.DB_KEY, "hud_sf", h.status_folded and "1" or "0")
	Config.WriteString(K.DB_KEY, "pnl_x", tostring(math.floor(h.pnl_pos.x)))
	Config.WriteString(K.DB_KEY, "pnl_y", tostring(math.floor(h.pnl_pos.y)))
	Config.WriteString(K.DB_KEY, "map_x", tostring(math.floor(h.map_pos.x)))
	Config.WriteString(K.DB_KEY, "map_y", tostring(math.floor(h.map_pos.y)))
	local parts = {}
	for id, v in pairs(S.camp_disabled) do if v then parts[#parts + 1] = tostring(id) end end
	Config.WriteString(K.DB_KEY, "camps_off", table.concat(parts, ","))
end

-- ============================================================================
-- Humanizer Creep Controller, Smart Spells & 7.42a Abuses
-- ============================================================================
function H.collect_creeps(me, now)
	local my = H.idx(me)
	local pid = Hero.GetPlayerID and Hero.GetPlayerID(me) or S.pid
	if now >= S.scan_t then
		S.scan_t = now + 0.45
		local found = {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if H.alive_npc(u) then
				local name = NPC.GetUnitName(u) or ""
				if NPC.IsControllableByPlayer(u, pid) and H.idx(u) ~= my
					and Entity.IsSameTeam(u, me) and not NPC.IsHero(u) and not NPC.IsIllusion(u)
					and not NPC.IsCourier(u) and not NPC.IsWard(u) and not NPC.IsStructure(u)
					and not K.SKIP_UNIT[name] then
					found[#found + 1] = u
				end
			end
		end
		table.sort(found, function(a, b) return H.idx(a) < H.idx(b) end)
		S.scan = found
	end
	local list, map = {}, {}
	for _, u in ipairs(S.scan) do
		if H.alive_npc(u) and not (NPC.IsWaitingToSpawn and NPC.IsWaitingToSpawn(u)) then
			local id = H.idx(u)
			map[id] = u
			list[#list + 1] = u
		end
	end
	S.units, S.units_map = list, map
	for id in pairs(S.slot) do
		if not map[id] then
			S.slot[id], S.sent[id], S.spells[id], S.unit_mode[id], S.unit_camp[id] = nil, nil, nil, nil, nil
		end
	end
	return list, map
end

function H.unit_spells(u, idx, now)
	local c = S.spells[idx]
	if c and now < c.t then return c.list end
	local list = {}
	for i = 0, 5 do
		local ab = NPC.GetAbilityByIndex(u, i)
		if ab and Entity.IsAbility(ab) and Ability.GetLevel(ab) > 0 and not Ability.IsPassive(ab) and not Ability.IsHidden(ab) then
			local beh = Ability.GetBehavior(ab)
			local skip = H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_PASSIVE)
				or H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_HIDDEN)
				or H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_NOT_LEARNABLE)
				or H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_TOGGLE)
				or H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_AURA)
				or H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_ATTACK)
			local name = Ability.GetName(ab) or ""
			if not skip and not K.NEVER_SPELL[name] and name:sub(1, 5) ~= "chen_" then
				local score = K.SPELL_PRIO[name]
				if not score then
					score = H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) and 50
						or (H.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) and 45 or 40)
				end
				list[#list + 1] = {
					ab = ab, key = idx .. ":" .. i, beh = beh, name = name, score = score,
					team = Ability.GetTargetTeam(ab), cr = Ability.GetCastRange(ab),
				}
			end
		end
	end
	S.spells[idx] = { t = now + 3.0, list = list }
	return list
end

function H.wounded_ally(u, pos, range)
	local pct = (ui.uc_spells_ally_hp and ui.uc_spells_ally_hp:Get() or 72) / 100
	local best, bv = nil, nil
	for _, n in ipairs(NPCs.InRadius(pos, range, Entity.GetTeamNum(u), Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if H.alive_npc(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) and not NPC.IsStructure(n) then
			local v = Entity.GetHealth(n) / math.max(1, Entity.GetMaxHealth(n))
			if v < pct and (not bv or v < bv) then best, bv = n, v end
		end
	end
	return best
end

function H.wasteful_spell(sp, t, is_hero, save)
	if sp.team == TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then return false end
	if save and K.HERO_ONLY_SPELL[sp.name] and not is_hero then return true end
	if not t then return false end
	local d = K.DISABLE_KIND[sp.name]
	if d == "stun" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED) then return true end
	if d == "root" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return true end
	if sp.name == "satyr_soulstealer_mana_burn" and NPC.GetMana(t) < 60 then return true end
	return false
end

-- 2-step Vector Targeting Hurricane (puck_pro EF:0 + 0.075s delay so Humanizer keeps order!)
function H.tick_pending_vec(now)
	local pv = S.pending_vec
	if not pv then return end
	if not H.alive_npc(pv.u) or not H.alive_npc(pv.t) or not Entity.IsAbility(pv.ab) then
		S.pending_vec = nil
		return
	end
	if now >= pv.due_at then
		S.pending_vec = nil
		H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, pv.t, pv.start_pos, pv.u, pv.ab, false)
	end
end

function H.try_hurricane_vector(me, u, t, now)
	if not (ui.uc_hurricane and ui.uc_hurricane:Get()) or S.pending_vec then return false end
	local ab = NPC.GetAbility(u, "enraged_wildkin_hurricane")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	if not H.attackable(t) or not NPC.IsHero(t) then return false end
	local up, tp, mp = Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(t), Entity.GetAbsOrigin(me)
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 500 end
	if H.dist2d(up, tp) > cr then return false end
	local idx = H.idx(u)
	if (S.cast_cd[idx .. ":hurr"] or 0) > now then return false end
	-- Pull enemy toward Chen / fountain direction
	local dest = H.extend2d(tp, (H.dist2d(tp, mp) > 150) and mp or H.fountain(S.team), 420)
	if not H.can_order() then return false end
	S.cast_cd[idx .. ":hurr"] = now + 2.5
	S.busy[idx] = true
	H.issue_unit(ORDER.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION, nil, dest, u, ab, false)
	S.pending_vec = { u = u, t = t, ab = ab, start_pos = tp, due_at = now + 0.075 }
	H.log("Wildwing Hurricane vector pull -> " .. (NPC.GetUnitName(t) or ""))
	return true
end

function H.try_satyr_purge(u, now)
	if not (ui.uc_purge and ui.uc_purge:Get()) then return false end
	local ab = NPC.GetAbility(u, "satyr_trickster_purge")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	local idx = H.idx(u)
	if (S.cast_cd[idx .. ":prg"] or 0) > now then return false end
	local up = Entity.GetAbsOrigin(u)
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 350 end
	-- Priority 1: dispel dangerous buff on enemy hero
	for _, h in ipairs(Heroes.InRadius(up, cr + 100, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.attackable(h) then
			for mod_name in pairs(K.DISPEL_ENEMY_MODS) do
				if NPC.HasModifier(h, mod_name) and H.can_order() then
					S.cast_cd[idx .. ":prg"] = now + 1.5
					S.busy[idx] = true
					H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, h, Entity.GetAbsOrigin(h), u, ab, false)
					return true
				end
			end
		end
	end
	-- Priority 2: dispel debuff on allied hero
	for _, h in ipairs(Heroes.InRadius(up, cr + 100, S.team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if H.alive_npc(h) then
			for mod_name in pairs(K.DISPEL_ALLY_MODS) do
				if NPC.HasModifier(h, mod_name) and H.can_order() then
					S.cast_cd[idx .. ":prg"] = now + 1.5
					S.busy[idx] = true
					H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, h, Entity.GetAbsOrigin(h), u, ab, false)
					return true
				end
			end
		end
	end
	return false
end

function H.try_harpy_vision(u, in_fight, now)
	if not (ui.uc_harpy and ui.uc_harpy:Get()) then return end
	if (NPC.GetUnitName(u) or "") ~= "npc_dota_neutral_harpy_scout" then return end
	local ab = NPC.GetAbility(u, "harpy_scout_take_off")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return end
	local idx = H.idx(u)
	if (S.cast_cd[idx .. ":fly"] or 0) > now then return end
	local active = Ability.GetToggleState and Ability.GetToggleState(ab) or false
	local mp_pct = NPC.GetMana(u) * 100 / math.max(1, NPC.GetMaxMana(u))
	local want = in_fight and mp_pct > 20
	if (want and not active) or ((not want) and active and mp_pct < 25) then
		if H.can_order() then
			S.cast_cd[idx .. ":fly"] = now + 1.2
			H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TOGGLE, nil, Entity.GetAbsOrigin(u), u, ab, false)
		end
	end
end

function H.cast_creep_spells(me, list, t, now, farm_only)
	if not (ui.uc_spells and ui.uc_spells:Get()) or now < S.spell_t then return end
	S.spell_t = now + 0.08
	if (now - S.last_cast_t) < (ui.uc_spells_gap and ui.uc_spells_gap:Get() or 0.35) then return end
	local tp = (t and H.alive_npc(t)) and Entity.GetAbsOrigin(t) or nil
	local is_hero = t ~= nil and H.alive_npc(t) and Entity.IsHero(t)
	local enemy_on = ui.uc_spells_enemy and ui.uc_spells_enemy:Get()
	local ally_on = ui.uc_spells_ally and ui.uc_spells_ally:Get()
	local save = ui.uc_spells_save and ui.uc_spells_save:Get()
	local best = nil
	for _, u in ipairs(list) do
		if H.alive_npc(u) and not H.muted(u) and not NPC.IsChannellingAbility(u) then
			if (not farm_only) and is_hero then
				if H.try_hurricane_vector(me, u, t, now) then return end
			end
			if (not farm_only) and H.try_satyr_purge(u, now) then return end
			H.try_harpy_vision(u, is_hero, now)
			local idx = H.idx(u)
			local spells = H.unit_spells(u, idx, now)
			local upos, mana = Entity.GetAbsOrigin(u), NPC.GetMana(u)
			local ally = nil
			for _, sp in ipairs(spells) do
				if farm_only and not K.FARM_SPELLS[sp.name] then goto cont_sp end
				if sp.name == "dark_troll_warlord_raise_dead" and not (ui.uc_skeletons and ui.uc_skeletons:Get()) then goto cont_sp end
				if (not best or sp.score > best.score)
					and (S.cast_cd[sp.key] or 0) <= now
					and Ability.IsCastable(sp.ab, mana)
					and not H.wasteful_spell(sp, t, is_hero, save and not farm_only) then
					local cr = (sp.cr and sp.cr > 0) and sp.cr or (ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420)
					local in_range = tp ~= nil and H.dist2d(upos, tp) <= cr
					local kind, ct, cpos
					if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
						if enemy_on and in_range and sp.team ~= TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
							kind, ct, cpos = ORDER.DOTA_UNIT_ORDER_CAST_TARGET, t, tp
						elseif ally_on and sp.team == TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
							if ally == nil then ally = H.wounded_ally(u, upos, cr) or false end
							if ally and H.dist2d(upos, Entity.GetAbsOrigin(ally)) <= cr then
								kind, ct, cpos = ORDER.DOTA_UNIT_ORDER_CAST_TARGET, ally, Entity.GetAbsOrigin(ally)
							end
						end
					elseif enemy_on and in_range then
						if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
							kind, cpos = ORDER.DOTA_UNIT_ORDER_CAST_POSITION, tp
						elseif H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
							kind, cpos = ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, upos
						end
					end
					if kind then
						best = { u = u, idx = idx, sp = sp, kind = kind, t = ct, pos = cpos, score = sp.score }
					end
				end
				::cont_sp::
			end
		end
	end
	if best and H.can_order() then
		S.cast_cd[best.sp.key] = now + 1.0
		S.last_cast_t = now
		S.busy[best.idx] = true
		H.issue_unit(best.kind, best.t, best.pos, best.u, best.sp.ab, false)
	end
end

function H.lane_goal_for(me, lane_key)
	local now = H.now()
	local c = S.goal_cache[lane_key]
	if c and now < c.t then return c.unit, c.pos end
	local names = K.GOALS[S.team] and K.GOALS[S.team][lane_key]
	if not names then return nil, nil end
	local rank = {}
	for i, nm in ipairs(names) do rank[nm] = i end
	local best, br = nil, nil
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and NPC.IsStructure(u) and not Entity.IsSameTeam(u, me) then
			local r = rank[NPC.GetUnitName(u) or ""]
			if r and (not br or r < br) then best, br = u, r end
		end
	end
	local pos = best and Entity.GetAbsOrigin(best) or nil
	S.goal_cache[lane_key] = { t = now + 2.0, unit = best, pos = pos }
	return best, pos
end

function H.pick_lane(me, pos, mode_idx)
	if mode_idx == 2 then return "top"
	elseif mode_idx == 3 then return "mid"
	elseif mode_idx == 4 then return "bot" end
	if mode_idx == 1 then -- most pushed / weakest non-backdoored tower
		local best_k, best_sc = "mid", -1e9
		for _, lk in ipairs({ "top", "mid", "bot" }) do
			local tw = H.lane_goal_for(me, lk)
			if tw and H.alive_npc(tw) then
				local bd = NPC.HasModifier(tw, "modifier_backdoor_protection_active") or NPC.HasModifier(tw, "modifier_backdoor_protection_in_base")
				local hp_r = Entity.GetHealth(tw) / math.max(1, Entity.GetMaxHealth(tw))
				local sc = (bd and -500 or 0) + (1.0 - hp_r) * 1000
				if sc > best_sc then best_sc = sc; best_k = lk end
			end
		end
		return best_k
	end
	local best_k, bd = "mid", math.huge
	for _, lk in ipairs({ "top", "mid", "bot" }) do
		local _, g = H.lane_goal_for(me, lk)
		if g then
			local d = H.dist2d(pos, g)
			if d < bd then bd = d; best_k = lk end
		end
	end
	return best_k
end

function H.push_units(me, list, now, lane_override)
	local r = ui.push_rad and ui.push_rad:Get() or 950
	local low_first = ui.push_lasthit and ui.push_lasthit:Get()
	local hit_tw = ui.push_tower and ui.push_tower:Get()
	local flee_hp = ui.push_flee_hp and ui.push_flee_hp:Get() or 18
	local pack_t = nil
	for _, u in ipairs(list) do
		local up = Entity.GetAbsOrigin(u)
		if flee_hp > 0 and H.hp_pct(u) <= flee_hp then
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "pflee", 1.2, nil, true)
		else
			local lk = lane_override or H.pick_lane(me, up, ui.push_lane and ui.push_lane:Get() or 1)
			local g_unit, g_pos = H.lane_goal_for(me, lk)
			local best, bv = nil, nil
			for _, n in ipairs(NPCs.InRadius(up, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
				if H.attackable(n) and not NPC.IsStructure(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) then
					local v = low_first and Entity.GetHealth(n) or H.dist2d(up, Entity.GetAbsOrigin(n))
					if not bv or v < bv then best, bv = n, v end
				end
			end
			if best then
				pack_t = pack_t or best
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(best), "p" .. H.idx(best), 1.0, best)
			elseif g_pos then
				if hit_tw and g_unit and H.alive_npc(g_unit) and H.dist2d(up, g_pos) <= r then
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, "ptw", 2.0, g_unit)
				else
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, g_pos, "pm" .. H.cell(g_pos), 1.5, nil, true)
				end
			end
		end
	end
	if pack_t and ui.push_spells and ui.push_spells:Get() then
		H.cast_creep_spells(me, list, pack_t, now, true)
	end
	return pack_t
end

function H.block_target(list, t)
	local tp, tag = Entity.GetAbsOrigin(t), "b" .. H.idx(t)
	table.sort(list, function(a, b) return H.slot_of(a) < H.slot_of(b) end)
	local n = #list
	if ui.block_mode:Get() == 1 then
		local r = ui.block_ring_r:Get()
		for k, u in ipairs(list) do
			local ang = ((k - 0.5) / n) * math.pi * 2
			local p = Vector(tp.x + math.cos(ang) * r, tp.y + math.sin(ang) * r, tp.z)
			if H.dist2d(Entity.GetAbsOrigin(u), p) > 80 then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "g" .. tag .. k .. H.cell(p), 0.75, nil, true)
			elseif ui.block_hold:Get() then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, p, "gh" .. tag .. k, 2.5, nil, true)
			else
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.0, t)
			end
		end
	else
		local fx, fy = H.forward_of(t)
		local px, py = -fy, fx
		local d = ui.block_dist:Get()
		for k, u in ipairs(list) do
			local off = (k - (n + 1) / 2) * 90
			local p = Vector(tp.x + fx * d + px * off, tp.y + fy * d + py * off, tp.z)
			if H.dist2d(Entity.GetAbsOrigin(u), p) > 70 then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "w" .. tag .. k .. H.cell(p), 0.35, nil, true)
			elseif ui.block_hold:Get() then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, p, "wh" .. tag .. k, 2.5, nil, true)
			end
		end
	end
end

function H.carousel(list, now)
	local c = S.dance_center
	if not c then return end
	local r = ui.dance_r:Get()
	local w = ui.dance_speed:Get() / 100
	local dir = (ui.dance_dir:Get() == 0) and -1 or 1
	table.sort(list, function(a, b) return H.slot_of(a) < H.slot_of(b) end)
	local n = #list
	local base = (now - S.dance_t0) * w * dir
	for k, u in ipairs(list) do
		local ang = base + ((k - 1) / n) * math.pi * 2 + 0.8 * dir
		local p = Vector(c.x + math.cos(ang) * r, c.y + math.sin(ang) * r, c.z)
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "d" .. k, 0.1, nil, true)
	end
end

function H.attack_all(list, t)
	local tp, tag = Entity.GetAbsOrigin(t), "t" .. H.idx(t)
	for _, u in ipairs(list) do
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.2, t)
	end
end

function H.hold_all(list, pos)
	if S.hold_stop then
		S.hold_stop = false
		S.sent = {}
		for _, u in ipairs(list) do
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_STOP, pos, "stop", 0.5, nil, true)
		end
		return
	end
	for _, u in ipairs(list) do
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, pos, "hold", 2.5, nil, true)
	end
end

function H.formation(me, list, r)
	local pos = Entity.GetAbsOrigin(me)
	local dx, dy = H.facing_hero(me)
	local n = #list
	if n == 0 then return end
	for k = 1, n do
		local u = list[(S.rr + k - 1) % n + 1]
		local slot = H.slot_of(u)
		local p = H.turned(pos, dx, dy, math.pi + ((slot - 0.5) / K.SLOTS - 0.5) * math.pi * 1.4, r)
		if H.dist2d(Entity.GetAbsOrigin(u), p) > 220 then
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "f" .. H.cell(p), 1.2)
		end
	end
	S.rr = (S.rr + 1) % n
end

-- ============================================================================
-- Jungle Camps, Auto-Stack & Auto-Farm (Camps.GetAll + FALLBACK_CAMPS)
-- ============================================================================
function H.load_camps()
	if S.camps_loaded and #S.camps > 0 then return end
	local out = {}
	if Camps and type(Camps.GetAll) == "function" then
		local ok, raw = pcall(Camps.GetAll)
		if ok and type(raw) == "table" and #raw > 0 then
			for i, c in ipairs(raw) do
				local pos = (type(c) == "table" and c.pos) or (Camp and Camp.GetCampBox and nil) or nil
				if not pos and c and type(c.GetOrigin) == "function" then pos = H.try(c.GetOrigin, c) end
				if not pos and c and type(Entity.GetAbsOrigin) == "function" then pos = H.try(Entity.GetAbsOrigin, c) end
				if pos then
					local tier = (type(c) == "table" and c.tier) or (NPC and 1) or 1
					if c.GetCampType then
						local ct = H.try(c.GetCampType, c)
						if type(ct) == "number" then tier = H.clamp(ct, 0, 3) end
					end
					out[#out + 1] = { id = i, pos = pos, tier = tier }
				end
			end
		end
	end
	if #out == 0 then
		for i, fc in ipairs(K.FALLBACK_CAMPS) do
			out[#out + 1] = { id = i, pos = Vector(fc.x, fc.y, fc.z), tier = fc.tier }
		end
	end
	S.camps = out
	S.camps_loaded = true
end

function H.camp_neutrals(camp)
	local res = {}
	if not camp or not camp.pos then return res end
	for _, n in ipairs(NPCs.InRadius(camp.pos, 520, S.team, Enum.TeamType.TEAM_ENEMY, false, false) or {}) do
		if H.alive_npc(n) and (NPC.IsNeutral and NPC.IsNeutral(n)) and not (NPC.IsRoshan and NPC.IsRoshan(n)) then
			res[#res + 1] = n
		end
	end
	return res
end

function H.pick_camp(pos, used, for_farm, cur_min)
	H.load_camps()
	local best, bsc = nil, math.huge
	for _, c in ipairs(S.camps) do
		if not S.camp_disabled[c.id] and not used[c.id] then
			if for_farm and S.camp_cleared[c.id] == cur_min then goto next_c end
			local d = H.dist2d(pos, c.pos)
			local en = H.count_enemies(c.pos, 900)
			if en > 0 then d = d + 3500 end
			if c.tier == 3 and for_farm then d = d + 350 end
			if d < bsc then bsc = d; best = c end
		end
		::next_c::
	end
	return best
end

function H.open_pull_point(camp, dist)
	local center = Vector(0, 0, camp.pos.z or 128)
	local dir = H.extend2d(camp.pos, center, dist)
	local dx, dy = H.norm2d(dir.x - camp.pos.x, dir.y - camp.pos.y)
	for _, ang in ipairs({ 0, 0.55, -0.55, 1.1, -1.1, 1.7, -1.7, math.pi }) do
		local p = H.turned(camp.pos, dx, dy, ang, dist)
		if (not GridNav) or (not GridNav.IsTraversable) or GridNav.IsTraversable(p) then
			return p
		end
	end
	return dir
end

function H.run_stack_unit(u, used, cur_min)
	local idx = H.idx(u)
	local up = Entity.GetAbsOrigin(u)
	local dt = H.dota_time()
	if dt < 58 then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, up, "stkwait", 2.0)
		return
	end
	local camp = S.unit_camp[idx]
	if (not camp) or S.camp_disabled[camp.id] or used[camp.id] then
		camp = H.pick_camp(up, used, false, cur_min)
		S.unit_camp[idx] = camp
	end
	if not camp then return end
	used[camp.id] = true
	local sec = dt % 60
	local is_ranged = (NPC.GetAttackRange and NPC.GetAttackRange(u) or 150) > 250
	local pull_sec = (ui.stack_sec and ui.stack_sec:Get() or 53) + (is_ranged and 0.6 or 0)
	local d_camp = H.dist2d(up, camp.pos)
	if sec >= pull_sec and sec < 59.8 then
		local neut = H.camp_neutrals(camp)
		if #neut > 0 and d_camp <= 550 and sec < pull_sec + 1.8 then
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(neut[1]), "stkhit" .. camp.id, 0.9, neut[1], true)
		else
			local pull_pt = H.open_pull_point(camp, 760)
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, pull_pt, "stkpull" .. camp.id, 0.7, nil, true)
		end
	else
		local wait_pt = H.open_pull_point(camp, 320)
		if H.dist2d(up, wait_pt) > 130 then
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "stkpos" .. camp.id, 1.4)
		end
	end
end

function H.run_farm_unit(me, u, used, now, cur_min)
	local idx = H.idx(u)
	local up = Entity.GetAbsOrigin(u)
	local flee_hp = ui.farm_hp and ui.farm_hp:Get() or 22
	if flee_hp > 0 and H.hp_pct(u) <= flee_hp then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "frmflee", 1.2, nil, true)
		return
	end
	if H.count_enemies(up, 850) > 0 then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "frmsafe", 1.0, nil, true)
		return
	end
	local camp = S.unit_camp[idx]
	if (not camp) or S.camp_disabled[camp.id] or used[camp.id] or S.camp_cleared[camp.id] == cur_min then
		camp = H.pick_camp(up, used, true, cur_min)
		S.unit_camp[idx] = camp
	end
	if not camp then return end
	used[camp.id] = true
	local neut = H.camp_neutrals(camp)
	local d = H.dist2d(up, camp.pos)
	if #neut > 0 then
		table.sort(neut, function(a, b) return Entity.GetHealth(a) < Entity.GetHealth(b) end)
		local tgt = neut[1]
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(tgt), "frmhit" .. H.idx(tgt), 1.0, tgt)
		if ui.farm_spells and ui.farm_spells:Get() then
			H.cast_creep_spells(me, { u }, tgt, now, true)
		end
	elseif d < 280 then
		S.camp_cleared[camp.id] = cur_min
		S.unit_camp[idx] = nil
	else
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, camp.pos, "frmmv" .. camp.id, 1.5, nil, true)
	end
end

-- ============================================================================
-- Anoint + Martyrdom 7.42a Sacrifice Chain (exact barrier/talent math)
-- ============================================================================
function Z.spell(unit, name)
	if not H.alive_npc(unit) then return nil end
	local ab = NPC.GetAbility(unit, name)
	if ab and Entity.IsAbility(ab) and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then
		return ab
	end
	return nil
end

function Z.ready(unit, ab)
	return ab ~= nil and Entity.IsAbility(ab) and Ability.IsCastable(ab, NPC.GetMana(unit))
end

function Z.sacrifice_dmg(unit, martyr, hp_bonus, amp)
	local hp = Entity.GetHealth(unit)
	if not martyr then hp = hp * (1 + hp_bonus / 100) end
	return (25 + hp * 0.20) * (1 + amp / 100)
end

function Z.scan(hero, team, pid, target)
	local units = target and (NPCs.InRadius(Entity.GetAbsOrigin(target), 3500, team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) or (NPCs.GetAll() or {})
	local out = {}
	for _, u in ipairs(units) do
		if u ~= hero and H.alive_npc(u) and Entity.GetTeamNum(u) == team and NPC.IsControllableByPlayer(u, pid) then
			local m = Z.spell(u, "chen_martyrdom")
			if m or Z.spell(u, "chen_anoint") then
				out[#out + 1] = { unit = u, martyr = m }
			end
		end
	end
	S.z.creeps = out
end

function Z.plan(hero, target, ignore_dist)
	local first = nil
	for _, row in ipairs(S.z.creeps) do
		if row.martyr then first = row; break end
	end
	local steps = {}
	if first and Z.ready(first.unit, first.martyr) then
		local r = Ability.GetCastRange(first.martyr); if r <= 0 then r = 500 end
		if ignore_dist or H.dist2d(Entity.GetAbsOrigin(first.unit), Entity.GetAbsOrigin(target)) <= r then
			steps[1] = first.unit
		end
	end
	for _, row in ipairs(S.z.creeps) do
		if not row.martyr and Z.ready(row.unit, Z.spell(row.unit, "chen_anoint")) then
			if ignore_dist or H.dist2d(Entity.GetAbsOrigin(row.unit), Entity.GetAbsOrigin(target)) <= 500 then
				steps[#steps + 1] = row.unit
			end
		end
	end
	table.sort(steps, function(a, b)
		if first and a ~= b then
			if a == first.unit then return true end
			if b == first.unit then return false end
		end
		return Entity.GetHealth(a) > Entity.GetHealth(b)
	end)
	local mult = 1.0
	local dtype = first and Ability.GetDamageType(first.martyr) or 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then
		mult = NPC.GetMagicalArmorDamageMultiplier(target)
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then
		mult = NPC.GetArmorDamageMultiplier(target)
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then
		mult = math.max(0, math.min(1, NPC.GetArmorDamageMultiplier(target), NPC.GetMagicalArmorDamageMultiplier(target)))
	end
	local innate = NPC.GetAbility(hero, "chen_zealot")
	local talent = NPC.GetAbility(hero, "special_bonus_unique_chen_zealot")
	local hp_bonus = (talent and Ability.GetLevel(talent) > 0) and H.special(innate, "bonus_hp", 25) or 0
	local amp = H.special(innate, "damage_bonus", 0)
	local raw = 0
	for _, u in ipairs(steps) do
		raw = raw + Z.sacrifice_dmg(u, Z.spell(u, "chen_martyrdom"), hp_bonus, amp)
	end
	local shields = (NPC.GetBarriers and NPC.GetBarriers(target)) or {}
	local function sh(kind) return (shields[kind] and shields[kind].current) or 0 end
	local typed = 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then typed = sh("magic")
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then typed = sh("physical")
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then typed = math.max(sh("physical"), sh("magic")) end
	local amount = math.max(0, math.floor(raw * mult - sh("all") - typed))
	return { target = target, steps = steps, amount = amount, raw = math.floor(raw + 0.5), index = 1 }
end

function Z.advance(now)
	local z = S.z
	local c = z.chain
	if not c then return end
	local u = c.steps[c.index]
	if not H.attackable(c.target) or not u or now > (c.deadline or 0) then
		z.chain = nil
		return
	end
	if c.phase == "sacrifice" then
		if H.alive_npc(u) then return end
		z.armed, z.chain, z.scan_at = c.target, nil, 0
		return
	end
	if not H.alive_npc(u) then
		z.armed, z.chain, z.scan_at = c.target, nil, 0
		return
	end
	if NPC.HasState(c.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then return end
	local m = Z.spell(u, "chen_martyrdom")
	if m then
		if c.phase == "anoint" then
			z.armed, z.chain, z.scan_at = c.target, nil, 0
			return
		end
		local cr = Ability.GetCastRange(m); if cr <= 0 then cr = 500 end
		if Z.ready(u, m) and H.dist2d(Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(c.target)) <= cr then
			Ability.CastTarget(m, c.target)
			c.phase, c.deadline = "sacrifice", now + 2.0
		end
		return
	end
	if c.phase == "anoint" then return end
	local an = Z.spell(u, "chen_anoint")
	if Z.ready(u, an) then
		Ability.CastNoTarget(an)
		c.phase, c.deadline = "anoint", now + 2.0
	end
end

function Z.tick(me, now)
	local z = S.z
	local down = (not Input.IsInputCaptured()) and ui.z_key and ui.z_key:IsDown() or false
	local pressed = down and not z.held
	z.held = down

	-- Optional 7.42a active Zealot resurrect when no zealot is alive
	if ui.z_resurrect and ui.z_resurrect:Get() and (now - S.last_zealot_t) > 2.0 then
		local ok, zab = H.can_cast(me, "zealot", false)
		if ok and zab and not Ability.IsPassive(zab) then
			local has_z = false
			for _, u in ipairs(S.units) do
				if Z.spell(u, "chen_martyrdom") then has_z = true; break end
			end
			if not has_z then H.cast_hero(me, "zealot") end
		end
	end

	if z.automatic and (pressed or not (ui.z_autokill and ui.z_autokill:Get())) then
		z.armed, z.chain, z.automatic = nil, nil, nil
	end
	if pressed and (z.chain or z.armed) then
		z.chain, z.armed, z.preview = nil, nil, nil
		return
	end
	if z.chain then
		Z.advance(now)
		if not z.chain and not z.armed then z.automatic = nil end
		return
	end
	if not pressed and (now - (z.scan_at or 0)) < 0.16 then return end
	z.scan_at = now
	local pid = Hero.GetPlayerID and Hero.GetPlayerID(me) or S.pid
	local tgt = z.armed or (Input.GetNearestHeroToCursor and Input.GetNearestHeroToCursor(S.team, Enum.TeamType.TEAM_ENEMY))
	if pressed and tgt and H.attackable(tgt) then z.armed = tgt end
	if not z.armed and not pressed and ui.z_autokill and ui.z_autokill:Get() then
		Z.scan(me, S.team, pid, nil)
		local lowest = nil
		for _, h in ipairs(Heroes.GetAll() or {}) do
			if H.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
				local hp = Entity.GetHealth(h)
				local p = Z.plan(me, h, false)
				if (not lowest or hp < lowest) and p.amount >= hp and #p.steps > 0 then
					lowest, tgt = hp, h
				end
			end
		end
		if lowest then z.armed, z.automatic = tgt, true end
	end
	z.preview = nil
	if not tgt or not H.attackable(tgt) then z.armed, z.automatic = nil, nil; return end
	Z.scan(me, S.team, pid, tgt)
	z.preview = Z.plan(me, tgt, false)
	if z.automatic and z.preview.amount < Entity.GetHealth(tgt) then z.armed, z.automatic = nil, nil; return end
	if z.armed and z.preview.amount >= Entity.GetHealth(tgt) and #z.preview.steps > 0 then
		H.push_toast("kill", L("chn_toast_kill"), (NPC.GetUnitName(tgt) or ""):gsub("^npc_dota_hero_", ""):upper(), Entity.GetAbsOrigin(tgt), NPC.GetUnitName(tgt), "panorama/images/spellicons/chen_martyrdom_png.vtex_c", 3.5, now)
		z.chain, z.preview, z.armed = z.preview, nil, nil
		z.chain.deadline = now + 2.0
		Z.advance(now)
	end
end

-- ============================================================================
-- Trackers, Global Hand of God Predictor, Saves, Interrupt, KS & Persuasion
-- ============================================================================
function H.update_trackers(me, now)
	local allies, enemies = {}, {}
	local vis_a, tot_a = 0, 0
	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and NPCs.Contains(h) and not NPC.IsIllusion(h) then
			local id = H.idx(h)
			local alive = Entity.IsAlive(h)
			local dorm = Entity.IsDormant(h)
			local pos = (alive and not dorm) and Entity.GetAbsOrigin(h) or nil
			local hp = alive and Entity.GetHealth(h) or 0
			local max_hp = alive and math.max(1, Entity.GetMaxHealth(h)) or 1
			local rec = {
				u = h, idx = id, alive = alive, vis = alive and not dorm and NPC.IsVisible(h),
				pos = pos, hp = hp, max_hp = max_hp, hp_pct = hp * 100 / max_hp,
				invuln = alive and not dorm and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE),
				out = alive and not dorm and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME),
				grave = alive and not dorm and (NPC.HasModifier(h, "modifier_dazzle_shallow_grave") or NPC.HasModifier(h, "modifier_oracle_false_promise_timer")),
				ice_blast = alive and not dorm and NPC.HasModifier(h, "modifier_ice_blast"),
				has_df = alive and not dorm and NPC.HasModifier(h, "modifier_chen_divine_favor_aura"),
				stunned = alive and not dorm and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_STUNNED),
				silenced = alive and not dorm and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_SILENCED),
				dot = 0,
			}
			if Entity.IsSameTeam(h, me) then
				local prev = S.allies[id]
				if prev and prev.hp and alive and now > (prev.t or now) then
					local dt = now - prev.t
					if dt >= 0.05 and dt <= 0.5 and hp < prev.hp then
						rec.dot = H.clamp((prev.hp - hp) / dt, 0, 800)
					else
						rec.dot = (prev.dot or 0) * 0.85
					end
				end
				rec.t = now
				allies[id] = rec
			else
				enemies[id] = rec
				if alive then
					tot_a = tot_a + 1
					if rec.vis and pos then
						vis_a = vis_a + 1
						S.enemy_mem[id] = { uname = NPC.GetUnitName(h) or "", pos = pos, seen_at = now }
					end
				end
			end
		end
	end
	S.allies, S.enemies = allies, enemies
	S.vis_alive, S.tot_alive = vis_a, tot_a
	local miss = tot_a - vis_a
	if tot_a > 0 and miss >= 3 then S.threat_state = "DARK"
	elseif tot_a > 0 and miss >= 2 then S.threat_state = "RISK"
	else S.threat_state = "SAFE" end

	for k, p in pairs(S.projs) do
		if now > (p.impact_at or 0) + 0.3 then S.projs[k] = nil end
	end

	-- Update cached towers & outposts for Tactical Map
	if now >= S.towers_t then
		S.towers_t = now + 2.5
		local tws, ops = {}, {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if H.alive_npc(u) and NPC.IsStructure(u) then
				local un = NPC.GetUnitName(u) or ""
				local p = Entity.GetAbsOrigin(u)
				if p then
					if un:find("tower", 1, true) then
						tws[#tws + 1] = { pos = p, is_ally = Entity.IsSameTeam(u, me) }
					elseif un:find("watch_tower", 1, true) then
						ops[#ops + 1] = { pos = p, is_ally = Entity.IsSameTeam(u, me) }
					end
				end
			end
		end
		S.towers, S.outposts = tws, ops
	end
end

function H.count_enemies(pos, rad)
	local cnt, md = 0, math.huge
	if not pos then return 0, md end
	for _, tr in pairs(S.enemies) do
		if tr.alive and tr.vis and tr.pos and not tr.invuln and not tr.out then
			local d = H.dist2d(pos, tr.pos)
			if d <= rad then cnt = cnt + 1; if d < md then md = d end end
		end
	end
	return cnt, md
end

function H.incoming_dmg(ai, now, win)
	local tot = (S.allies[ai] and S.allies[ai].dot or 0) * win
	for _, p in pairs(S.projs) do
		if p.tgt_idx == ai and p.impact_at >= now - 0.06 and p.impact_at <= now + win then
			tot = tot + (p.dmg or 0)
		end
	end
	return tot
end

function H.run_hog_save(me, now)
	if not (ui.hog_on and ui.hog_on:Get()) then S.hog_alert = nil; return false end
	local ok, hog = H.can_cast(me, "hand_of_god", false)
	if not ok or not hog or (now - S.last_hog_t) < 1.0 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local cp = ((Ability.GetCastPoint and Ability.GetCastPoint(hog)) or 0.30) + H.ping() + 0.12
	local a_thr, s_thr, min_a = ui.hog_ally_hp:Get(), ui.hog_self_hp:Get(), ui.hog_min_allies:Get()
	local purge_ok = ui.hog_purge:Get() and H.has_purge_talent(me)
	local hurt, tgt, rsn = 0, nil, nil
	for ai, atr in pairs(S.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.grave and not atr.ice_blast then
			local thr = H.same(atr.u, me) and s_thr or a_thr
			local n_en, min_d = H.count_enemies(atr.pos, 950)
			local inc = ui.hog_proj:Get() and H.incoming_dmg(ai, now, cp + 0.25) or 0
			local lethal = inc > 0 and (atr.hp - inc) <= math.max(85, atr.max_hp * 0.12)
			local danger = (n_en > 0) or (inc > 0) or (atr.dot > 35)
			if danger and atr.hp_pct <= 55 then hurt = hurt + 1 end
			local save, r = false, nil
			if lethal then save, r = true, "LETHAL"
			elseif danger and atr.hp_pct <= thr then save, r = true, string.format("HP %.0f%%", atr.hp_pct)
			elseif purge_ok and danger and (atr.stunned or atr.silenced) and atr.hp_pct <= thr + 20 and min_d <= 750 then save, r = true, "PURGE" end
			if save then
				if ui.hog_mek_first:Get() and not lethal and atr.hp_pct > 15 and H.dist2d(mp, atr.pos) <= 1150 then
					for _, mid in ipairs({ "greaves", "mekansm" }) do
						if ui.items_on:Get() and ui.sup_items:Get(K.ITEMS[mid].menu) and H.cast_hero(me, mid) then return true end
					end
				end
				tgt, rsn = atr, r; break
			end
		end
	end
	if (not tgt) and hurt >= min_a then tgt, rsn = S.allies[H.idx(me)], "TEAM x" .. hurt end
	if tgt and H.cast_hero(me, "hand_of_god") then
		local un = NPC.GetUnitName(tgt.u) or ""
		local msg = un:gsub("^npc_dota_hero_", ""):upper() .. " • " .. tostring(rsn)
		S.hog_alert = { text = msg, until_at = now + 3.0 }
		H.push_toast("save", L("chn_toast_hog"), msg, tgt.pos, un, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c", 4.0, now)
		return true
	end
	return false
end

function H.run_divine_favor(me, now, in_combo)
	if (now - S.last_df_t) < 0.35 then return false end
	local ok, df = H.can_cast(me, "divine_favor", false)
	if not ok or not df then return false end
	local mp, cr, thr = Entity.GetAbsOrigin(me), H.cast_range(me, df, K.SPELLS.divine_favor), ui.df_hp:Get()
	local best, bhp = nil, 101
	for ai, atr in pairs(S.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.has_df and H.dist2d(mp, atr.pos) <= cr then
			local n_en = H.count_enemies(atr.pos, 950)
			local danger = (n_en > 0) or (atr.dot > 20) or (H.incoming_dmg(ai, now, 0.8) > 0)
			local want = (in_combo and ui.df_combo:Get() and n_en > 0 and atr.hp_pct <= 92)
				or (ui.df_auto:Get() and ((danger and atr.hp_pct <= thr) or atr.hp_pct <= math.min(thr, 38)))
			if want and atr.hp_pct < bhp then bhp = atr.hp_pct; best = atr end
		end
	end
	if best then return H.cast_hero(me, "divine_favor", best.u, best.pos) end
	return false
end

function H.run_support_items(me, now)
	if not (ui.items_on:Get() and ui.sup_allies:Get()) or (now - S.last_sup_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local heal_hp, save_hp, aoe_min = ui.sup_heal_hp:Get(), ui.sup_save_hp:Get(), ui.sup_aoe_min:Get()
	for _, id in ipairs(K.SUP_ITEMS) do
		local def = K.ITEMS[id]
		if def and ui.sup_items:Get(def.menu) then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local cr = H.cast_range(me, ent, def)
				if def.aoe then
					if H.count_enemies(mp, 950) >= aoe_min and H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.heal and def.target == "none" then
					for _, atr in pairs(S.allies) do
						if atr.alive and atr.pos and H.dist2d(mp, atr.pos) <= 1150 and atr.hp_pct <= heal_hp and H.count_enemies(atr.pos, 950) > 0 then
							if H.cast_hero(me, id) then S.last_sup_t = now; return true end
						end
					end
				elseif def.target == "ally" then
					local thr = def.save and save_hp or heal_hp
					local best, bhp = nil, thr + 1
					for _, atr in pairs(S.allies) do
						if atr.alive and atr.pos and not atr.invuln and H.dist2d(mp, atr.pos) <= cr and atr.hp_pct < bhp and H.count_enemies(atr.pos, 950) > 0 then
							bhp = atr.hp_pct; best = atr
						end
					end
					if best and H.cast_hero(me, id, best.u, best.pos) then S.last_sup_t = now; return true end
				end
			end
		end
	end
	-- Defensive neutrals
	for _, id in ipairs(K.NEU_DEF) do
		local def = K.ITEMS[id]
		if def and ui.neu_def:Get(def.menu) then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				if id == "n_mana" and (NPC.GetMana(me) * 100 / math.max(1, NPC.GetMaxMana(me))) <= 35 then
					if H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.target == "none" and H.hp_pct(me) <= save_hp and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.target == "ally" and H.hp_pct(me) <= heal_hp and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id, me, mp) then S.last_sup_t = now; return true end
				elseif def.target == "pos" and H.hp_pct(me) <= heal_hp and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id, nil, mp) then S.last_sup_t = now; return true end
				end
			end
		end
	end
	return false
end

function H.run_wand(me, now)
	if not ui.wand_auto:Get() or (now - S.last_wand_t) < 0.35 then return false end
	if H.hp_pct(me) > ui.wand_hp:Get() or H.count_enemies(Entity.GetAbsOrigin(me), 1000) == 0 then return false end
	for _, id in ipairs({ "wand", "faerie" }) do
		local ok, ent = H.can_cast(me, id, false)
		if ok and ent then
			local chg = (id == "faerie") or ((Ability.GetCurrentCharges and Ability.GetCurrentCharges(ent) or 0) > 0)
			if chg and H.cast_hero(me, id) then S.last_wand_t = now; return true end
		end
	end
	return false
end

function H.run_interrupt(me, now)
	if not ui.int_on:Get() or (now - S.last_int_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(S.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln then
			local is_tp = NPC.HasModifier(etr.u, "modifier_teleporting")
			local is_ch = NPC.IsChannellingAbility(etr.u)
			if (is_tp and ui.int_tp:Get()) or (is_ch and ui.int_chan:Get()) then
				for _, id in ipairs(K.INT_ITEMS) do
					if ui.items_on:Get() and ui.int_tools:Get(K.ITEMS[id].menu) then
						local ok, ent = H.can_cast(me, id, false)
						if ok and ent and H.dist2d(mp, etr.pos) <= H.cast_range(me, ent, K.ITEMS[id]) then
							if H.cast_hero(me, id, etr.u, etr.pos) then
								S.last_int_t = now
								H.push_toast("save", L("chn_toast_int"), (NPC.GetUnitName(etr.u) or ""):gsub("^npc_dota_hero_", ""):upper(), etr.pos, NPC.GetUnitName(etr.u), K.ITEMS[id].icon, 3.0, now)
								return true
							end
						end
					end
				end
				for _, u in ipairs(S.units) do
					if H.alive_npc(u) and not H.muted(u) then
						local up = Entity.GetAbsOrigin(u)
						if H.try_hurricane_vector(me, u, etr.u, now) then S.last_int_t = now; return true end
						for _, sp in ipairs(H.unit_spells(u, H.idx(u), now)) do
							if K.INT_CREEP_SPELLS[sp.name] and sp.name ~= "enraged_wildkin_hurricane" and Ability.IsCastable(sp.ab, NPC.GetMana(u)) then
								local cr = (sp.cr and sp.cr > 0) and sp.cr or 350
								if H.dist2d(up, etr.pos) <= cr and H.can_order() then
									S.last_int_t = now
									if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
										H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, etr.u, etr.pos, u, sp.ab, false)
									elseif H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
										H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, etr.pos, u, sp.ab, false)
									else
										H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, up, u, sp.ab, false)
									end
									return true
								end
							end
						end
					end
				end
			end
		end
	end
	return false
end

function H.run_killsteal(me, now)
	if not ui.ks_on:Get() or (now - S.last_ks_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(S.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln and not etr.out then
			if ui.ks_tools:Get(K.SPELLS.penitence.menu) then
				local ok, pen = H.can_cast(me, "penitence", false)
				if ok and pen and H.dist2d(mp, etr.pos) <= H.cast_range(me, pen, K.SPELLS.penitence) then
					local dmg = H.mitigate(etr.u, H.penitence_dmg(me), "pure")
					if dmg > 0 and etr.hp <= dmg then
						S.last_ks_t = now
						return H.cast_hero(me, "penitence", etr.u, etr.pos)
					end
				end
			end
			if ui.items_on:Get() and ui.ks_tools:Get(K.ITEMS.dagon.menu) then
				local ok, dag = H.can_cast(me, "dagon", false)
				if ok and dag and H.dist2d(mp, etr.pos) <= H.cast_range(me, dag, K.ITEMS.dagon) then
					local raw = H.special(dag, "damage", 400)
					if etr.hp <= H.mitigate(etr.u, raw, "magic") then
						S.last_ks_t = now
						return H.cast_hero(me, "dagon", etr.u, etr.pos)
					end
				end
			end
		end
	end
	return false
end

function H.run_persuade(me, now, force_key)
	local mode = ui.pers_mode:Get()
	if (not force_key) and ((not ui.pers_auto:Get()) or mode == 0) then return false end
	if (now - S.last_pers_t) < 0.90 then return false end
	local ok, p = H.can_cast(me, "persuasion", false)
	if not ok or not p then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not force_key and H.count_enemies(mp, 900) > 0 then return false end
	local max_u, req, max_anc = H.persuade_limits(me)
	if max_u <= 0 then return false end
	local en_map = {}
	for i, nm in ipairs(ui.pers_list:ListEnabled() or {}) do en_map[nm] = i end
	local cr = H.cast_range(me, p, K.SPELLS.persuasion)
	local sr = force_key and (cr + 300) or cr
	local pers_cnt, anc_cnt, worst_rk = 0, 0, -1
	for _, u in ipairs(S.units) do
		if NPC.HasModifier(u, "modifier_chen_holy_persuasion") then
			pers_cnt = pers_cnt + 1
			if NPC.IsAncient and NPC.IsAncient(u) then anc_cnt = anc_cnt + 1 end
			local pi = K.PERS_BY_UNIT[NPC.GetUnitName(u) or ""]
			local rk = (pi and en_map[pi.rec.menu]) or 200
			if rk > worst_rk then worst_rk = rk end
		end
	end
	local cur = force_key and Input.GetWorldCursorPos() or nil
	local best, bsc = nil, math.huge
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and Entity.GetTeamNum(u) ~= S.team and (NPC.IsNeutral and NPC.IsNeutral(u))
			and not (NPC.IsRoshan and NPC.IsRoshan(u)) and not NPC.HasModifier(u, "modifier_chen_holy_persuasion")
			and not NPC.HasModifier(u, "modifier_dominated") and (S.pers_cd[H.idx(u)] or 0) <= now then
			local un = NPC.GetUnitName(u) or ""
			if not un:find("miniboss", 1, true) then
				local pi = K.PERS_BY_UNIT[un]
				local is_anc = (NPC.IsAncient and NPC.IsAncient(u)) or (pi and pi.rec.anc)
				local lvl = (NPC.GetCurrentLevel and NPC.GetCurrentLevel(u)) or (pi and pi.rec.lvl) or 3
				local up = Entity.GetAbsOrigin(u)
				if up and lvl <= req and ((not is_anc) or anc_cnt < max_anc) and H.dist2d(mp, up) <= sr then
					local rk = (pi and en_map[pi.rec.menu]) or 200
					local is_en = (pi and en_map[pi.rec.menu] ~= nil)
					local allow = (pers_cnt < max_u and (force_key or mode == 2 or is_en))
						or (pers_cnt >= max_u and (mode == 2 or force_key) and is_en and rk < worst_rk)
					if allow then
						local sc = rk * 1000 + (cur and H.dist2d(cur, up) or H.dist2d(mp, up))
						if sc < bsc then bsc = sc; best = u end
					end
				end
			end
		end
	end
	if best and H.cast_hero(me, "persuasion", best, Entity.GetAbsOrigin(best)) then
		S.pers_cd[H.idx(best)] = now + 2.2
		H.push_toast("info", L("chn_toast_pers"), (NPC.GetUnitName(best) or ""):gsub("^npc_dota_neutral_", ""), Entity.GetAbsOrigin(best), nil, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c", 3.0, now)
		return true
	end
	return false
end

function H.run_recall_742a(me, now)
	if not ui.pers_recall:Get() or H.hog_channel(me) then return false end
	local mp = Entity.GetAbsOrigin(me)
	if H.count_enemies(mp, 850) > 0 then return false end
	local ok, p = H.can_cast(me, "persuasion", false)
	if not ok or not p then return false end
	for _, u in ipairs(S.units) do
		if NPC.HasModifier(u, "modifier_chen_holy_persuasion") and H.hp_pct(u) <= ui.pers_recall_hp:Get()
			and H.dist2d(mp, Entity.GetAbsOrigin(u)) > 1050 and H.count_enemies(Entity.GetAbsOrigin(u), 900) > 0 then
			return H.cast_hero(me, "persuasion", me, mp)
		end
	end
	return false
end

-- ============================================================================
-- Combat, Combo, Hit & Run & Selection Guard
-- ============================================================================
function H.pick_fight_target(me)
	local pos, r = Entity.GetAbsOrigin(me), ui.uc_fight_rad:Get()
	local focus = ui.uc_focus:Get()
	local list = {}
	for _, h in ipairs(Heroes.InRadius(pos, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.attackable(h) and not NPC.IsIllusion(h) then list[#list + 1] = h end
	end
	if #list == 0 then return nil end
	if focus == 0 and H.attackable(S.hero_target) and H.dist2d(pos, Entity.GetAbsOrigin(S.hero_target)) <= r then
		return S.hero_target
	end
	local best, bv = nil, nil
	for _, h in ipairs(list) do
		local v = (focus == 2) and H.dist2d(pos, Entity.GetAbsOrigin(h)) or (Entity.GetHealth(h) / math.max(1, Entity.GetMaxHealth(h)))
		if not bv or v < bv then best, bv = h, v end
	end
	return best
end

function H.combo_target(me)
	local mp, r = Entity.GetAbsOrigin(me), ui.target_rad:Get()
	local cur = Input.GetWorldCursorPos()
	local best, bsc = nil, math.huge
	for _, h in ipairs(Heroes.InRadius(mp, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.attackable(h) and not NPC.IsIllusion(h) then
			local d = cur and H.dist2d(cur, Entity.GetAbsOrigin(h)) or H.dist2d(mp, Entity.GetAbsOrigin(h))
			if d < bsc then bsc = d; best = h end
		end
	end
	return best
end

function H.hitrun(me, t, now)
	if not H.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 600) + 60
	local keep = atk_r * (ui.keep_dist:Get() / 100)
	local d = H.dist2d(mp, tp)
	if ui.hitrun:Get() and NPC.IsAttacking(me) and d < keep then
		local mv = ui.move_mode:Get()
		if mv == 1 then
			local cur = Input.GetWorldCursorPos()
			if cur then Player.PrepareUnitOrders(Players.GetLocal(), ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cur, nil, ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false) end
		elseif mv == 0 then
			local away = H.extend2d(tp, mp, keep + 60)
			Player.PrepareUnitOrders(Players.GetLocal(), ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, away, nil, ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
		end
	elseif (now - (S.last_cast_t or 0)) > 0.12 then
		Player.PrepareUnitOrders(Players.GetLocal(), ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, t, tp, nil, ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
	end
end

function H.run_combo(me, t, now, harass)
	if not H.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	-- Linken breaker
	if (not harass) and ui.items_on:Get() and NPC.IsLinkensProtected and NPC.IsLinkensProtected(t) then
		for _, id in ipairs(K.LINKEN_ITEMS) do
			if ui.linken_items:Get(K.ITEMS[id].menu) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and H.dist2d(mp, tp) <= H.cast_range(me, ent, K.ITEMS[id]) then
					if H.cast_hero(me, id, t, tp) then return end
				end
			end
		end
	end
	if ui.pen_first:Get() then
		local ok, pen = H.can_cast(me, "penitence", false)
		if ok and pen and H.dist2d(mp, tp) <= H.cast_range(me, pen, K.SPELLS.penitence) then
			if H.cast_hero(me, "penitence", t, tp) then return end
		end
	end
	if (not harass) and ui.df_combo:Get() then
		if H.run_divine_favor(me, now, true) then return end
	end
	if (not harass) and ui.items_on:Get() then
		for _, id in ipairs(K.OFF_ITEMS) do
			local def = K.ITEMS[id]
			if def and ui.off_items:Get(def.menu) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and H.dist2d(mp, tp) <= H.cast_range(me, ent, def) then
					if H.cast_hero(me, id, t, tp) then return end
				end
			end
		end
		for _, id in ipairs(K.NEU_OFF) do
			local def = K.ITEMS[id]
			if def and ui.neu_off:Get(def.menu) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and H.dist2d(mp, tp) <= H.cast_range(me, ent, def) then
					if H.cast_hero(me, id, t, tp) then return end
				end
			end
		end
	end
	H.attack_all(S.units, t)
	H.cast_creep_spells(me, S.units, t, now, false)
	H.hitrun(me, t, now)
end

function H.guard_selection(me, now)
	if not ui.uc_guard:Get() or not next(S.busy) or now < S.guard_t then return end
	S.guard_t = now + 0.2
	local pl = Players.GetLocal()
	if not pl then return end
	local my = H.idx(me)
	local keep, drop, has_hero = {}, false, false
	for _, u in ipairs(Player.GetSelectedUnits(pl) or {}) do
		local id = H.idx(u)
		if id == my then has_hero = true end
		if S.busy[id] and id ~= my then drop = true else keep[#keep + 1] = u end
	end
	if not has_hero or not drop or #keep == 0 then return end
	Player.ClearSelectedUnits(pl)
	for _, u in ipairs(keep) do Player.AddSelectedUnit(pl, u) end
end

function H.set_all_mode(mode)
	S.mode = (mode == "follow") and nil or mode
	S.cmd_target = nil
	if mode == "hold" then S.hold_stop = true end
	for _, u in ipairs(S.units) do
		local id = H.idx(u)
		S.unit_mode[id] = nil
		S.unit_camp[id] = nil
	end
end

function H.set_one_mode(u_idx, mode)
	S.unit_mode[u_idx] = (mode == "follow") and nil or mode
	S.unit_camp[u_idx] = nil
end

function H.tick_creeps(me, now)
	if now < S.tick_t then return end
	S.tick_t = now + 0.1
	H.refill_budget(now)
	H.update_gate()
	local list = H.collect_creeps(me, now)
	S.busy = {}
	if #list == 0 then S.active_target = nil; return end
	local dt = H.dota_time()
	local cur_min = math.floor(dt / 60)
	if cur_min ~= S.last_min then
		S.last_min = cur_min
		S.camp_cleared = {}
	end
	local used_camps = {}
	local auto_list = {}
	for _, u in ipairs(list) do
		local id = H.idx(u)
		local um = S.unit_mode[id]
		if um == "push_near" then
			H.push_units(me, { u }, now, H.pick_lane(me, Entity.GetAbsOrigin(u), 0))
		elseif um == "push_max" then
			H.push_units(me, { u }, now, H.pick_lane(me, Entity.GetAbsOrigin(u), 1))
		elseif um == "stack" and ui.stack_on:Get() then
			H.run_stack_unit(u, used_camps, cur_min)
		elseif um == "farm" and ui.farm_on:Get() then
			H.run_farm_unit(me, u, used_camps, now, cur_min)
		elseif um == "hold" then
			H.hold_all({ u }, Entity.GetAbsOrigin(u))
		else
			auto_list[#auto_list + 1] = u
		end
	end
	if #auto_list == 0 then return end
	if S.mode == "dance" then
		S.active_target = nil
		if ui.dance_center:Get() == 0 then S.dance_center = Entity.GetAbsOrigin(me) end
		if ui.dance_center:Get() == 2 and H.attackable(S.cmd_target) then S.dance_center = Entity.GetAbsOrigin(S.cmd_target) end
		return H.carousel(auto_list, now)
	end
	if S.mode == "hold" then
		S.active_target = nil
		return H.hold_all(auto_list, Entity.GetAbsOrigin(me))
	end
	if S.mode == "push" then
		local pt = H.push_units(me, auto_list, now, nil)
		S.active_target = pt
		return
	end
	if S.mode == "stack" then
		for _, u in ipairs(auto_list) do H.run_stack_unit(u, used_camps, cur_min) end
		return
	end
	if S.mode == "farm" then
		for _, u in ipairs(auto_list) do H.run_farm_unit(me, u, used_camps, now, cur_min) end
		return
	end
	if S.mode == "block" then
		if H.attackable(S.cmd_target) then
			S.active_target = S.cmd_target
			H.block_target(auto_list, S.cmd_target)
			return H.cast_creep_spells(me, auto_list, S.cmd_target, now, false)
		end
		S.mode, S.cmd_target = nil, nil
	end
	if S.mode == "attack" then
		if H.attackable(S.cmd_target) then
			S.active_target = S.cmd_target
			H.attack_all(auto_list, S.cmd_target)
			return H.cast_creep_spells(me, auto_list, S.cmd_target, now, false)
		end
		S.mode, S.cmd_target = nil, nil
	end
	if now < S.recall_until then
		S.active_target = nil
		return H.formation(me, auto_list, 180)
	end
	local mp = Entity.GetAbsOrigin(me)
	if ui.uc_mytarget:Get() and H.attackable(S.hero_target) and not Entity.IsSameTeam(S.hero_target, me)
		and H.dist2d(mp, Entity.GetAbsOrigin(S.hero_target)) <= K.MY_TARGET_RANGE then
		S.active_target = S.hero_target
		H.attack_all(auto_list, S.hero_target)
		return H.cast_creep_spells(me, auto_list, S.hero_target, now, false)
	end
	local t = ui.uc_fight:Get() and H.pick_fight_target(me) or nil
	S.active_target = t
	if t then
		H.attack_all(auto_list, t)
		return H.cast_creep_spells(me, auto_list, t, now, false)
	end
	H.cast_creep_spells(me, auto_list, nil, now, false)
	if ui.uc_follow:Get() then
		H.formation(me, auto_list, ui.uc_spread:Get())
	end
end

-- ============================================================================
-- Visuals: Status Pill, Unit Panel, Tactical Jungle Map, Badges & Conflict
-- ============================================================================
function H.map_w2s(wx, wy, mx, my, mw, mh)
	local nx = (wx - K.MAP_WORLD_MIN) / (K.MAP_WORLD_MAX - K.MAP_WORLD_MIN)
	local ny = 1.0 - (wy - K.MAP_WORLD_MIN) / (K.MAP_WORLD_MAX - K.MAP_WORLD_MIN)
	return mx + H.clamp(nx, 0, 1) * mw, my + H.clamp(ny, 0, 1) * mh
end

function H.draw_status_hud(scr)
	local h = S.hud
	if not (ui.status_hud and ui.status_hud:Get()) then h.status_rect = nil; h.status_btns = {}; return end
	H.load_hud_prefs()
	H.ensure_render()
	local th = H.panel_theme()
	local ac = th.primary
	local m_lbl = L("chn_pill_idle")
	local m_col = Color(111, 214, 111, 255)
	if S.mode == "push" then m_lbl, m_col = L("chn_pill_push"), Color(255, 195, 70, 255)
	elseif S.mode == "stack" then m_lbl, m_col = L("chn_pill_stack"), Color(90, 215, 255, 255)
	elseif S.mode == "farm" then m_lbl, m_col = L("chn_pill_farm"), Color(135, 230, 115, 255)
	elseif S.mode == "block" then m_lbl, m_col = L("chn_pill_block"), Color(255, 130, 90, 255)
	elseif S.mode == "dance" then m_lbl, m_col = L("chn_pill_dance"), Color(205, 145, 255, 255)
	elseif S.mode == "hold" then m_lbl, m_col = L("chn_pill_hold"), Color(185, 190, 200, 255)
	elseif S.mode == "attack" then m_lbl, m_col = L("chn_pill_atk"), Color(255, 95, 95, 255) end

	local status_txt = m_lbl .. " • " .. tostring(#S.units)
	local thr_lbl = (S.threat_state == "DARK") and L("chn_map_dark") or ((S.threat_state == "RISK") and L("chn_map_risk") or L("chn_map_safe"))
	local thr_col = (S.threat_state == "DARK") and Color(235, 95, 90, 255) or ((S.threat_state == "RISK") and Color(255, 195, 70, 255) or Color(111, 214, 111, 255))
	local thr_txt = thr_lbl .. " " .. tostring(S.vis_alive) .. "/" .. tostring(S.tot_alive)

	local u_lbl, map_lbl = L("chn_pill_units"), L("chn_pill_map")
	local u_bw = H.text_size(R.font_b, 11, u_lbl).x + 18
	local map_bw = H.text_size(R.font_b, 11, map_lbl).x + 18
	local st_w = math.max(96, H.text_size(R.font_b, 12, status_txt).x + 14)
	local th_w = H.text_size(R.font_b, 11, thr_txt).x + 14
	local hh = 34
	local full_w = 38 + st_w + th_w + u_bw + map_bw + 18
	local edge_dock = (ui.edge_dock and ui.edge_dock:Get() == true)
	local x, py, right_side, docked
	if edge_dock then
		local lim = math.max(0, scr.x - full_w)
		x = math.floor(H.clamp(h.status_pos.x, 0, lim))
		if h.status_right and h.drag_target ~= "status" then x = lim end
		if x <= 6 then x = 0 elseif x >= lim - 6 then x = lim end
		py = math.floor(H.clamp(h.status_pos.y, 6, scr.y - hh - 6))
		right_side = x > lim * 0.5
		docked = (x == 0 or x == lim)
		h.status_pos.x, h.status_pos.y = x, py
		h.status_right = (x == lim)
		if not docked then h.status_folded = false end
	else
		x = math.floor(H.clamp(h.status_pos.x, 6, math.max(6, scr.x - full_w - 6)))
		py = math.floor(H.clamp(h.status_pos.y, 6, scr.y - hh - 6))
		h.status_pos.x, h.status_pos.y = x, py
		right_side, docked = false, false
		h.status_folded = false
	end

	local open = edge_dock and (1 - H.hud_motion("chn_st_fold", h.status_folded, 0.22)) or 1
	local body_w = math.floor(82 + (full_w - 82) * open + 0.5)
	local px = (edge_dock and right_side) and (x + full_w - body_w) or x
	h.status_rect = { x = px, y = py, w = body_w, h = hh }
	h.status_btns = {}
	H.panel_frame(px, py, body_w, hh, th, th.main_background, 17, 0.94, false)

	local hi = H.img(K.HERO_ICON)
	if hi then
		Render.Image(hi, Vec2(px + 5, py + 5), Vec2(24, 24), Color(255, 255, 255, 255), 12, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end
	if open > 0.72 then
		local cx = px + 36
		Render.Text(R.font_b, 12, status_txt, Vec2(cx, py + 9), m_col)
		cx = cx + st_w
		Render.Text(R.font_b, 11, thr_txt, Vec2(cx, py + 10), thr_col)
		cx = cx + th_w
		local uhov = Input.IsCursorInRect(cx, py + 5, u_bw, 24)
		local uon = h.pnl_open
		H.panel_fill(cx, py + 5, u_bw, 24, H.panel_alpha(uon and ac or th.button_background, uhov and 0.95 or (uon and 0.35 or 0.75)), 6)
		Render.Rect(Vec2(cx, py + 5), Vec2(cx + u_bw, py + 29), uon and ac or th.outline, 6, Enum.DrawFlags.RoundCornersAll, 1)
		Render.Text(R.font_b, 11, u_lbl, Vec2(cx + 9, py + 10), uon and Color(255, 255, 255, 255) or th.primary_widgets_text)
		h.status_btns[#h.status_btns + 1] = { id = "toggle_pnl", x = cx, y = py + 5, w = u_bw, h = 24 }
		cx = cx + u_bw + 6
		local mhov = Input.IsCursorInRect(cx, py + 5, map_bw, 24)
		local mon = h.map_open
		H.panel_fill(cx, py + 5, map_bw, 24, H.panel_alpha(mon and ac or th.button_background, mhov and 0.95 or (mon and 0.35 or 0.75)), 6)
		Render.Rect(Vec2(cx, py + 5), Vec2(cx + map_bw, py + 29), mon and ac or th.outline, 6, Enum.DrawFlags.RoundCornersAll, 1)
		Render.Text(R.font_b, 11, map_lbl, Vec2(cx + 9, py + 10), mon and Color(255, 255, 255, 255) or th.primary_widgets_text)
		h.status_btns[#h.status_btns + 1] = { id = "toggle_map", x = cx, y = py + 5, w = map_bw, h = 24 }
	elseif docked then
		Render.Text(R.font_b, 11, tostring(#S.units), Vec2(px + 38, py + 10), m_col)
	end
end

function H.draw_unit_panel(scr)
	local h = S.hud
	if not (ui.pnl_on and ui.pnl_on:Get()) or not h.pnl_open then h.pnl_rect = nil; h.pnl_btns = {}; return end
	H.ensure_render()
	local th = H.panel_theme()
	local ac = th.primary
	local row_h = (ui.pnl_compact and ui.pnl_compact:Get()) and 22 or 26
	local w = 312
	local n_rows = math.max(1, math.min(8, #S.units))
	local hh = 58 + n_rows * row_h + 8
	local px = math.floor(H.clamp(h.pnl_pos.x, 6, math.max(6, scr.x - w - 6)))
	local py = math.floor(H.clamp(h.pnl_pos.y, 6, math.max(6, scr.y - hh - 6)))
	h.pnl_pos.x, h.pnl_pos.y = px, py
	h.pnl_rect = { x = px, y = py, w = w, h = hh }
	h.pnl_btns = {}
	H.panel_frame(px, py, w, hh, th, th.main_background, 10, 0.94, false)

	Render.Text(R.font_b, 12, L("chn_pnl_title") .. " (" .. #S.units .. ")", Vec2(px + 12, py + 8), th.active_widgets_text)
	local cx_x = px + w - 24
	h.pnl_btns[#h.pnl_btns + 1] = { id = "close_pnl", x = cx_x, y = py + 6, w = 18, h = 18 }
	Render.Text(R.font_b, 12, "×", Vec2(cx_x + 4, py + 6), Input.IsCursorInRect(cx_x, py + 6, 18, 18) and ac or th.primary_widgets_text)

	-- ALL buttons row
	local modes = {
		{ k = "follow", lbl = L("chn_pnl_fol") },
		{ k = "push_near", lbl = L("chn_pnl_psh") },
		{ k = "push_max", lbl = L("chn_pnl_max") },
		{ k = "stack", lbl = L("chn_pnl_stk") },
		{ k = "farm", lbl = L("chn_pnl_frm") },
		{ k = "hold", lbl = L("chn_pnl_hld") },
	}
	Render.Text(R.font_b, 10, L("chn_pnl_all"), Vec2(px + 12, py + 31), th.section_group_text)
	local bx0 = px + 56
	local bw = 38
	for i, m in ipairs(modes) do
		local bx = bx0 + (i - 1) * (bw + 3)
		local by = py + 28
		local hov = Input.IsCursorInRect(bx, by, bw, 19)
		local act = (m.k == "follow" and S.mode == nil) or (m.k == "push_near" and S.mode == "push") or (m.k == S.mode)
		H.panel_fill(bx, by, bw, 19, H.panel_alpha(act and ac or th.button_background, hov and 0.95 or (act and 0.42 or 0.72)), 4)
		Render.Text(R.font_b, 10, m.lbl, Vec2(bx + 7, by + 3), act and Color(255, 255, 255, 255) or th.primary_widgets_text)
		h.pnl_btns[#h.pnl_btns + 1] = { id = "all", mode = m.k, x = bx, y = by, w = bw, h = 19 }
	end

	if #S.units == 0 then
		Render.Text(R.font_n, 11, L("chn_pnl_empty"), Vec2(px + 12, py + 58), th.primary_widgets_text)
		return
	end
	for i = 1, math.min(8, #S.units) do
		local u = S.units[i]
		local uid = H.idx(u)
		local ry = py + 54 + (i - 1) * row_h
		local nm = (NPC.GetUnitName(u) or "unit"):gsub("^npc_dota_neutral_", ""):gsub("^npc_dota_", "")
		if #nm > 13 then nm = nm:sub(1, 13) end
		local hp_p = H.hp_pct(u)
		local hc = (hp_p > 55) and Color(110, 224, 135, 255) or ((hp_p > 28) and Color(255, 200, 75, 255) or Color(240, 88, 88, 255))
		Render.Text(R.font_b, 10, nm, Vec2(px + 12, ry + 3), th.active_widgets_text)
		Render.FilledRect(Vec2(px + 12, ry + row_h - 5), Vec2(px + 12 + 88, ry + row_h - 2), Color(255, 255, 255, 22), 1)
		Render.FilledRect(Vec2(px + 12, ry + row_h - 5), Vec2(px + 12 + math.floor(88 * H.clamp(hp_p / 100, 0, 1)), ry + row_h - 2), hc, 1)
		local cur_m = S.unit_mode[uid] or "follow"
		for j, m in ipairs(modes) do
			local bx = px + 108 + (j - 1) * 32
			local by = ry + 1
			local act = (cur_m == m.k)
			local hov = Input.IsCursorInRect(bx, by, 29, row_h - 6)
			H.panel_fill(bx, by, 29, row_h - 6, H.panel_alpha(act and ac or th.button_background, hov and 0.95 or (act and 0.48 or 0.55)), 4)
			Render.Text(R.font_b, 9, m.lbl:sub(1, 3), Vec2(bx + 4, by + 2), act and Color(255, 255, 255, 255) or th.primary_widgets_text)
			h.pnl_btns[#h.pnl_btns + 1] = { id = "one", uid = uid, mode = m.k, x = bx, y = by, w = 29, h = row_h - 6 }
		end
	end
end

function H.draw_farm_map(scr, now)
	local h = S.hud
	if not (ui.map_on and ui.map_on:Get()) or not h.map_open then h.map_rect = nil; h.map_btns = {}; h.hover_camp = nil; return end
	H.load_hud_prefs()
	H.load_camps()
	H.ensure_render()
	local th = H.panel_theme()
	local ac = th.primary
	local w, hh = 380, 424
	local px = math.floor(H.clamp(h.map_pos.x, 6, math.max(6, scr.x - w - 6)))
	local py = math.floor(H.clamp(h.map_pos.y, 6, math.max(6, scr.y - hh - 6)))
	h.map_pos.x, h.map_pos.y = px, py
	h.map_rect = { x = px, y = py, w = w, h = hh }
	h.map_btns = {}
	h.hover_camp = nil
	H.panel_frame(px, py, w, hh, th, th.main_background, 10, 0.96, false)

	Render.Text(R.font_b, 13, L("chn_map_title"), Vec2(px + 12, py + 9), th.active_widgets_text)
	local cx_btn = px + w - 24
	h.map_btns[#h.map_btns + 1] = { id = "close_map", x = cx_btn, y = py + 7, w = 18, h = 18 }
	Render.Text(R.font_b, 13, "×", Vec2(cx_btn + 4, py + 7), Input.IsCursorInRect(cx_btn, py + 7, 18, 18) and ac or th.primary_widgets_text)

	local mx, my, mw, mh = px + 10, py + 32, w - 20, 356
	local mstyle = ui.map_style and ui.map_style:Get() or 0
	if not R.map_tex_tried then
		R.map_tex_tried = true
		R.map_tex = H.img(K.MAP_IMG)
	end
	if R.map_tex then
		Render.Image(R.map_tex, Vec2(mx, my), Vec2(mw, mh), (mstyle == 2) and Color(210, 218, 226, 255) or Color(155, 178, 192, 255), 6, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), (mstyle == 2) and 0 or 0.65)
		Render.FilledRect(Vec2(mx, my), Vec2(mx + mw, my + mh), Color(8, 12, 18, 78), 6, Enum.DrawFlags.RoundCornersAll)
	else
		Render.FilledRect(Vec2(mx, my), Vec2(mx + mw, my + mh), Color(18, 23, 28, 255), 6, Enum.DrawFlags.RoundCornersAll)
		local rx1, ry1 = H.map_w2s(-7200, 4800, mx, my, mw, mh)
		local rx2, ry2 = H.map_w2s(7200, -4800, mx, my, mw, mh)
		Render.Line(Vec2(rx1, ry1), Vec2(rx2, ry2), Color(42, 92, 128, 165), 8.0)
	end
	Render.Rect(Vec2(mx, my), Vec2(mx + mw, my + mh), Color(255, 255, 255, 26), 6, Enum.DrawFlags.RoundCornersAll, 1)

	-- Towers & Outposts
	if ui.map_towers:Get() then
		for _, tw in ipairs(S.towers) do
			local tx, ty = H.map_w2s(tw.pos.x, tw.pos.y, mx, my, mw, mh)
			Render.FilledRect(Vec2(tx - 2.5, ty - 2.5), Vec2(tx + 2.5, ty + 2.5), tw.is_ally and Color(90, 220, 120, 230) or Color(235, 90, 85, 230), 1)
		end
		for _, op in ipairs(S.outposts) do
			local ox, oy = H.map_w2s(op.pos.x, op.pos.y, mx, my, mw, mh)
			Render.FilledCircle(Vec2(ox, oy), 2.8, op.is_ally and Color(80, 210, 255, 235) or Color(255, 160, 60, 235))
		end
	end

	-- Camps (click to toggle)
	local cur_min = math.floor(H.dota_time() / 60)
	local cmx, cmy = Input.GetCursorPos()
	for _, c in ipairs(S.camps) do
		local sx, sy = H.map_w2s(c.pos.x, c.pos.y, mx, my, mw, mh)
		local dis = (S.camp_disabled[c.id] == true)
		local clr = (S.camp_cleared[c.id] == cur_min)
		local r = (c.tier == 3) and 7.0 or ((c.tier == 2) and 5.6 or 4.6)
		local col = dis and Color(90, 94, 102, 185) or (clr and Color(115, 122, 134, 195) or ((mstyle == 1) and ac or Color(118, 224, 118, 240)))
		Render.FilledCircle(Vec2(sx, sy), r + 1.5, Color(10, 12, 16, 225))
		if c.tier == 3 and not dis then Render.Circle(Vec2(sx, sy), r + 2.2, Color(255, 205, 75, 230), 1.4) end
		Render.FilledCircle(Vec2(sx, sy), r, col)
		if dis then
			Render.Line(Vec2(sx - 3, sy - 3), Vec2(sx + 3, sy + 3), Color(235, 92, 86, 225), 1.4)
			Render.Line(Vec2(sx + 3, sy - 3), Vec2(sx - 3, sy + 3), Color(235, 92, 86, 225), 1.4)
		end
		if math.abs(cmx - sx) <= 9 and math.abs(cmy - sy) <= 9 then
			h.hover_camp = { camp = c, sx = sx, sy = sy, dis = dis, clr = clr }
			Render.Circle(Vec2(sx, sy), r + 3.5, Color(255, 255, 255, 240), 1.2)
		end
		h.map_btns[#h.map_btns + 1] = { id = "camp", cid = c.id, x = sx - 9, y = sy - 9, w = 18, h = 18 }
	end

	-- Enemy fog memory
	if ui.map_enemies:Get() then
		for _, m in pairs(S.enemy_mem) do
			if m.pos and (now - (m.seen_at or 0)) <= 20 then
				local ex, ey = H.map_w2s(m.pos.x, m.pos.y, mx, my, mw, mh)
				local hi = m.uname ~= "" and H.img("panorama/images/heroes/icons/" .. m.uname .. "_png.vtex_c") or nil
				if hi then
					Render.Image(hi, Vec2(ex - 7, ey - 7), Vec2(14, 14), Color(255, 255, 255, 210), 7, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
				else
					Render.FilledCircle(Vec2(ex, ey), 4.0, Color(235, 85, 85, 220))
				end
			end
		end
	end

	-- Controlled units on map
	if ui.map_units:Get() then
		for _, u in ipairs(S.units) do
			if H.alive_npc(u) then
				local up = Entity.GetAbsOrigin(u)
				local ux, uy = H.map_w2s(up.x, up.y, mx, my, mw, mh)
				local cmp = S.unit_camp[H.idx(u)]
				if cmp and cmp.pos then
					local tx, ty = H.map_w2s(cmp.pos.x, cmp.pos.y, mx, my, mw, mh)
					Render.Line(Vec2(ux, uy), Vec2(tx, ty), Color(90, 215, 255, 165), 1.3)
				end
				Render.FilledCircle(Vec2(ux, uy), 4.2, Color(10, 12, 16, 230))
				Render.FilledCircle(Vec2(ux, uy), 3.0, Color(80, 215, 255, 255))
			end
		end
	end

	if h.hover_camp and ui.map_tips:Get() then
		local hc = h.hover_camp
		local tl = L("chn_map_tier" .. tostring(hc.camp.tier or 1))
		local st = hc.dis and L("chn_map_disabled") or (hc.clr and L("chn_map_cleared") or tl)
		local tw = H.text_size(R.font_b, 11, st).x + 12
		H.panel_fill(hc.sx + 8, hc.sy - 12, tw, 20, Color(12, 14, 18, 235), 4)
		Render.Text(R.font_b, 11, st, Vec2(hc.sx + 14, hc.sy - 8), th.active_widgets_text)
	end

	-- Quick bar: Reset / Toggle Push
	local by = my + mh + 8
	local b1 = { id = "reset_camps", x = mx, y = by, w = 110, h = 22 }
	h.map_btns[#h.map_btns + 1] = b1
	H.panel_fill(b1.x, b1.y, b1.w, b1.h, H.panel_alpha(th.button_background, 0.85), 5)
	Render.Text(R.font_b, 10, L("chn_map_all"), Vec2(b1.x + 42, b1.y + 5), th.active_widgets_text)
	local b2 = { id = "push_all", x = mx + 118, y = by, w = 110, h = 22 }
	h.map_btns[#h.map_btns + 1] = b2
	H.panel_fill(b2.x, b2.y, b2.w, b2.h, H.panel_alpha((S.mode == "push") and ac or th.button_background, 0.85), 5)
	Render.Text(R.font_b, 10, L("chn_pill_push"), Vec2(b2.x + 40, b2.y + 5), (S.mode == "push") and Color(255, 255, 255, 255) or th.active_widgets_text)
	local b3 = { id = "stack_all", x = mx + 236, y = by, w = 110, h = 22 }
	h.map_btns[#h.map_btns + 1] = b3
	H.panel_fill(b3.x, b3.y, b3.w, b3.h, H.panel_alpha((S.mode == "stack") and ac or th.button_background, 0.85), 5)
	Render.Text(R.font_b, 10, L("chn_pill_stack"), Vec2(b3.x + 40, b3.y + 5), (S.mode == "stack") and Color(255, 255, 255, 255) or th.active_widgets_text)
end

function H.hud_on_key(data)
	if not data then return true end
	local h = S.hud
	local mx, my = Input.GetCursorPos()
	local is_down = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_up = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP)
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local function in_rect(r) return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h end
	if is_down then
		for _, b in ipairs(h.status_btns or {}) do
			if in_rect(b) then
				if b.id == "toggle_pnl" then h.pnl_open = not h.pnl_open
				elseif b.id == "toggle_map" then h.map_open = not h.map_open end
				return false
			end
		end
		for _, b in ipairs(h.pnl_btns or {}) do
			if in_rect(b) then
				if b.id == "close_pnl" then h.pnl_open = false
				elseif b.id == "all" then H.set_all_mode(b.mode)
				elseif b.id == "one" then H.set_one_mode(b.uid, b.mode) end
				return false
			end
		end
		for _, b in ipairs(h.map_btns or {}) do
			if in_rect(b) then
				if b.id == "close_map" then h.map_open = false
				elseif b.id == "camp" then S.camp_disabled[b.cid] = not S.camp_disabled[b.cid] or nil; H.save_hud_prefs()
				elseif b.id == "reset_camps" then S.camp_disabled = {}; S.camp_cleared = {}; H.save_hud_prefs()
				elseif b.id == "push_all" then H.set_all_mode(S.mode == "push" and "follow" or "push")
				elseif b.id == "stack_all" then H.set_all_mode(S.mode == "stack" and "follow" or "stack") end
				return false
			end
		end
		if H.can_drag_hud() then
			if in_rect(h.status_rect) then h.drag_target = "status"; h.drag_ox = mx - h.status_pos.x; h.drag_oy = my - h.status_pos.y; return false end
			if in_rect(h.pnl_rect) then h.drag_target = "pnl"; h.drag_ox = mx - h.pnl_pos.x; h.drag_oy = my - h.pnl_pos.y; return false end
			if in_rect(h.map_rect) then h.drag_target = "map"; h.drag_ox = mx - h.map_pos.x; h.drag_oy = my - h.map_pos.y; return false end
		end
	elseif is_up and h.drag_target then
		h.drag_target = nil
		H.save_hud_prefs()
		return false
	end
	return true
end

function H.hud_update_drag()
	local h = S.hud
	if not h.drag_target then return end
	if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		h.drag_target = nil; H.save_hud_prefs(); return
	end
	local mx, my = Input.GetCursorPos()
	if h.drag_target == "status" then h.status_pos.x = mx - h.drag_ox; h.status_pos.y = my - h.drag_oy
	elseif h.drag_target == "pnl" then h.pnl_pos.x = mx - h.drag_ox; h.pnl_pos.y = my - h.drag_oy
	elseif h.drag_target == "map" then h.map_pos.x = mx - h.drag_ox; h.map_pos.y = my - h.drag_oy end
end

function H.draw_world(me, scr, now)
	H.ensure_render()
	-- Martyrdom 7.42a floating damage labels
	if ui.z_show and ui.z_show:Get() then
		local z = S.z
		if now >= (z.marker_t or 0) + 0.16 then
			z.marker_t = now
			z.markers = {}
			local pid = Hero.GetPlayerID and Hero.GetPlayerID(me) or S.pid
			Z.scan(me, S.team, pid, nil)
			for _, h in ipairs(Heroes.GetAll() or {}) do
				if H.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
					local _, vis = Render.WorldToScreen(Entity.GetAbsOrigin(h))
					if vis then
						local row = Z.plan(me, h, true)
						row.in_range = Z.plan(me, h, false).amount
						z.markers[#z.markers + 1] = row
					end
				end
			end
		end
		local sc = (ui.z_scale:Get() or 100) / 100
		local fsz = math.max(10, math.floor(14 * sc + 0.5))
		local dx, dy = ui.z_ox:Get() or 0, ui.z_oy:Get() or 92
		local icon = H.img(K.HERO_ICON)
		for _, row in ipairs(z.markers) do
			if H.attackable(row.target) then
				local anc = Entity.GetAbsOrigin(row.target) + Vector(0, 0, NPC.GetHealthBarOffset and NPC.GetHealthBarOffset(row.target) or 180)
				local pos, vis = Render.WorldToScreen(anc)
				if vis then
					local lethal = (row.in_range >= Entity.GetHealth(row.target)) and not NPC.HasState(row.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
					local lbl = tostring(row.amount) .. (lethal and (" • " .. L("chn_lbl_kill")) or "")
					local w = H.text_size(R.font_b, fsz, lbl).x + 34 * sc
					local x, y = math.floor(pos.x + dx - w * 0.5), math.floor(pos.y - dy)
					Render.FilledRect(Vec2(x, y), Vec2(x + w, y + 22 * sc), Color(20, 22, 28, 232), 5 * sc)
					Render.FilledRect(Vec2(x, y + 19 * sc), Vec2(x + w, y + 22 * sc), lethal and Color(255, 72, 84, 255) or Color(204, 45, 59, 255), 2 * sc)
					if icon then Render.Image(icon, Vec2(x + 2 * sc, y + 1 * sc), Vec2(19 * sc, 19 * sc), Color(255, 255, 255, 255), 4 * sc) end
					Render.Text(R.font_b, fsz, lbl, Vec2(x + 25 * sc, y + 2 * sc), lethal and Color(255, 132, 142, 255) or Color(245, 245, 248, 255))
				end
			end
		end
	end

	if not (ui.vis_on and ui.vis_on:Get()) then return end
	if ui.vis_camps:Get() then
		for _, u in ipairs(S.units) do
			local cmp = S.unit_camp[H.idx(u)]
			if H.alive_npc(u) and cmp and cmp.pos then
				local p1, v1 = Render.WorldToScreen(Entity.GetAbsOrigin(u))
				local p2, v2 = Render.WorldToScreen(cmp.pos)
				if v1 and v2 then
					local um = S.unit_mode[H.idx(u)] or S.mode
					Render.Line(p1, p2, (um == "stack") and Color(90, 215, 255, 200) or Color(135, 230, 115, 200), 1.6)
					Render.Text(R.font_b, 11, (um == "stack") and L("chn_lbl_stack") or L("chn_lbl_farm"), Vec2(p2.x - 16, p2.y - 16), Color(255, 255, 255, 235))
				end
			end
		end
	end
	if ui.vis_ranges:Get() then
		local ok_p, pen = H.can_cast(me, "penitence", false)
		local rng = H.cast_range(me, pen, K.SPELLS.penitence)
		local mp_pos = Entity.GetAbsOrigin(me)
		local segs = 40
		local prev_pt, prev_v
		for i = 0, segs do
			local a = (i / segs) * math.pi * 2
			local wp = Vector(mp_pos.x + math.cos(a) * rng, mp_pos.y + math.sin(a) * rng, mp_pos.z)
			local sp, vis = Render.WorldToScreen(wp)
			if i > 0 and prev_v and vis then
				Render.Line(prev_pt, sp, ok_p and Color(90, 215, 255, 130) or Color(180, 185, 195, 75), 1.4)
			end
			prev_pt, prev_v = sp, vis
		end
	end
	if ui.vis_target:Get() and H.attackable(S.active_target) then
		local p1, v1 = Render.WorldToScreen(Entity.GetAbsOrigin(me))
		local p2, v2 = Render.WorldToScreen(Entity.GetAbsOrigin(S.active_target))
		if v1 and v2 then
			Render.Line(p1, p2, Color(255, 95, 95, 185), 1.5)
			Render.Circle(p2, 22, Color(255, 95, 95, 230), 2.0)
		end
	end
	if ui.vis_hog:Get() and S.hog_alert and now < S.hog_alert.until_at then
		local txt = L("chn_lbl_save") .. " • " .. S.hog_alert.text
		local sz = H.text_size(R.font_b, 16, txt)
		local bx = math.floor((scr.x - sz.x - 28) * 0.5)
		local by = math.floor(scr.y * 0.14)
		H.panel_frame(bx, by, sz.x + 28, 34, H.panel_theme(), Color(20, 48, 28, 225), 8, 0.95, false, true)
		Render.Text(R.font_b, 16, txt, Vec2(bx + 14, by + 7), Color(112, 248, 152, 255))
	end
end

function H.draw_inv_badges(me)
	R.inv_hits = {}
	if not (ui.inv_badges and ui.inv_badges:Get()) or not H.alive_npc(me) then return end
	if not (Render.WorldToScreen and NPC.GetItemByIndex) then return end
	if not (Engine and Engine.IsInGame and Engine.IsInGame()) then return end
	if Menu and Menu.Opened and Menu.Opened() then return end
	local th = H.panel_theme()
	local ac = th.primary
	local item_map = {}
	for _, id in ipairs(K.OFF_ITEMS) do local d = K.ITEMS[id]; if d then item_map[d.name] = { w = "off_items", item = d.menu } end end
	for _, id in ipairs(K.SUP_ITEMS) do local d = K.ITEMS[id]; if d then item_map[d.name] = { w = "sup_items", item = d.menu } end end
	for _, id in ipairs(K.NEU_DEF) do local d = K.ITEMS[id]; if d then item_map[d.name] = { w = "neu_def", item = d.menu } end end
	for _, id in ipairs(K.NEU_OFF) do local d = K.ITEMS[id]; if d then item_map[d.name] = { w = "neu_off", item = d.menu } end end
	item_map["item_magic_wand"] = { w = "wand_auto" }
	item_map["item_magic_stick"] = { w = "wand_auto" }
	item_map["item_faerie_fire"] = { w = "wand_auto" }
	local clk = os.clock()
	if clk - (R.inv_badge_cache_at or -1) > 0.35 then
		R.inv_badge_cache_at = clk
		R.inv_badge_cache = {}
		for slot = 0, 16 do
			if slot <= 5 or slot == 16 then
				local it = NPC.GetItemByIndex(me, slot)
				if it and Entity.IsAbility(it) then
					local nm = Ability.GetName(it)
					local info = item_map[nm]
					if info and ui[info.w] then
						local is_on = info.item and (ui[info.w]:Get(info.item) == true) or (ui[info.w]:Get() == true)
						R.inv_badge_cache[slot] = { info = info, on = is_on, nm = nm }
					end
				end
			end
		end
	end
	if not next(R.inv_badge_cache) then return end
	local scr = Render.ScreenSize()
	local row = 0
	for slot = 0, 16 do
		local c = R.inv_badge_cache[slot]
		if c then
			row = row + 1
			local ic = K.ITEMS[c.nm]
			local lbl = c.on and L("chn_badge_on") or L("chn_badge_off")
			local short = c.nm:gsub("^item_", ""):gsub("_", " ")
			if #short > 12 then short = short:sub(1, 12) end
			local txt = short .. ": " .. lbl
			local tsz = H.text_size(R.font_b, 10, txt)
			local bw, bh = tsz.x + 14, 18
			local bx = math.floor(scr.x - bw - 14)
			local by = math.floor(scr.y - 190 - (row - 1) * 21)
			H.panel_fill(bx, by, bw, bh, H.panel_alpha(th.main_background, 0.90), 4)
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), c.on and H.panel_alpha(ac, 0.72) or th.outline, 4, Enum.DrawFlags.RoundCornersAll, 1)
			Render.Text(R.font_b, 10, txt, Vec2(bx + 7, by + 3), c.on and ac or th.primary_widgets_text)
			R.inv_hits[#R.inv_hits + 1] = { x = bx, y = by, w = bw, h = bh, slot = slot, info = c.info }
			local _ = ic
		end
	end
end

function H.inv_badges_on_key(data)
	if not S.is_hero_active or not data or not (ui.inv_badges and ui.inv_badges:Get()) then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if R.inv_swallow_up then R.inv_swallow_up = false; return false end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Input.IsInputCaptured() then return true end
	local mx, my = Input.GetCursorPos()
	for _, h in ipairs(R.inv_hits or {}) do
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			local w = ui[h.info.w]
			if w then
				local new_on
				if h.info.item then
					new_on = not (w:Get(h.info.item) == true)
					w:Set(h.info.item, new_on)
				else
					new_on = not (w:Get() == true)
					w:Set(new_on)
				end
				refresh_disabled()
				R.inv_badge_cache_at = -1
			end
			R.inv_swallow_up = true
			return false
		end
	end
	return true
end

function H.draw_conflict(scr)
	if not S.builtin_conflict then return end
	local t1, t2, t3 = L("chn_warn_title"), L("chn_warn_sub"), L("chn_warn_path")
	local f1, f2, f3 = math.max(30, math.floor(scr.y * 0.044)), math.max(17, math.floor(scr.y * 0.021)), math.max(14, math.floor(scr.y * 0.017))
	local s1, s2, s3 = H.text_size(R.font_b, f1, t1), H.text_size(R.font_n, f2, t2), H.text_size(R.font_n, f3, t3)
	local bw = math.min(math.floor(scr.x * 0.90), math.max(s1.x, s2.x, s3.x) + 80)
	local bh = s1.y + s2.y + s3.y + 64
	local bx, by = math.floor((scr.x - bw) * 0.5), math.floor((scr.y - bh) * 0.40)
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(28, 6, 8, 232), 12)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(255, 52, 52, 248), 12, Enum.DrawFlags.None, 3.0)
	Render.Text(R.font_b, f1, t1, Vec2(math.floor((scr.x - s1.x) * 0.5), by + 22), Color(255, 56, 56, 255))
	Render.Text(R.font_n, f2, t2, Vec2(math.floor((scr.x - s2.x) * 0.5), by + 30 + s1.y), Color(255, 220, 220, 250))
	Render.Text(R.font_n, f3, t3, Vec2(math.floor((scr.x - s3.x) * 0.5), by + 38 + s1.y + s2.y), Color(255, 165, 165, 240))
end

function H.check_conflict()
	local clk = os.clock()
	if clk - S.builtin_t < 0.35 then return end
	S.builtin_t = clk
	if not ui.enable:Get() then S.builtin_conflict = false; return end
	if not S.builtin_widget and Menu and Menu.Find then
		S.builtin_widget = Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Main", "Enable")
	end
	local act = false
	if S.builtin_widget and S.builtin_widget.Get then
		local ok, v = pcall(S.builtin_widget.Get, S.builtin_widget)
		if ok and v == true then act = true end
	end
	S.builtin_conflict = act
end

-- ============================================================================
-- Config Profiles (tinker_pro.lua CHN1 with CRC16)
-- ============================================================================
function H.cfg_schema()
	return {
		{ k = "pf", w = "pen_first" }, { k = "dc", w = "df_combo" }, { k = "hr", w = "hitrun" },
		{ k = "kd", w = "keep_dist" }, { k = "tr", w = "target_rad" }, { k = "mm", w = "move_mode" },
		{ k = "zs", w = "z_show" }, { k = "za", w = "z_autokill" }, { k = "zr", w = "z_resurrect" },
		{ k = "ho", w = "hog_on" }, { k = "ha", w = "hog_ally_hp" }, { k = "hs", w = "hog_self_hp" },
		{ k = "hp", w = "hog_proj" }, { k = "hm", w = "hog_min_allies" }, { k = "da", w = "df_auto" },
		{ k = "dh", w = "df_hp" }, { k = "ug", w = "uc_guard" }, { k = "ub", w = "uc_block_clicks" },
		{ k = "ur", w = "uc_rate" }, { k = "uf", w = "uc_fight" }, { k = "uc", w = "uc_focus" },
		{ k = "us", w = "uc_spells" }, { k = "uh", w = "uc_harpy" }, { k = "hw", w = "uc_hurricane" },
		{ k = "pg", w = "uc_purge" }, { k = "sk", w = "uc_skeletons" }, { k = "pl", w = "push_lane" },
		{ k = "pr", w = "push_rad" }, { k = "lh", w = "push_lasthit" }, { k = "pt", w = "push_tower" },
		{ k = "ss", w = "stack_sec" }, { k = "fh", w = "farm_hp" }, { k = "pa", w = "pers_auto" },
		{ k = "pm", w = "pers_mode" }, { k = "rc", w = "pers_recall" }, { k = "ui", w = "ui_style" },
	}
end

function H.cfg_crc16(s)
	local crc = 0xFFFF
	for i = 1, #s do
		crc = crc ~ string.byte(s, i)
		for _ = 1, 8 do
			if (crc & 1) ~= 0 then crc = (crc >> 1) ~ 0xA001 else crc = crc >> 1 end
		end
	end
	return string.format("%04X", crc & 0xFFFF)
end

function H.cfg_clean_name(n)
	local s = tostring(n or ""):gsub("[\r\n:;=%|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if #s > 28 then s = s:sub(1, 28) end
	return s
end

function H.cfg_status(txt)
	if ui.cfg_status then
		local s = tostring(txt or "")
		ui.cfg_status:ForceLocalization(s)
		ui.cfg_status:Name(s)
	end
end

function H.cfg_capture()
	local snap = {}
	for _, e in ipairs(H.cfg_schema()) do
		local w = ui[e.w]
		if w then snap[e.k] = w:Get() end
	end
	return snap
end

function H.cfg_apply(snap)
	if type(snap) ~= "table" then return end
	for _, e in ipairs(H.cfg_schema()) do
		local w = ui[e.w]
		local v = snap[e.k]
		if w and v ~= nil then pcall(w.Set, w, v) end
	end
	refresh_disabled()
end

function H.cfg_encode(name, snap)
	local parts = {}
	for _, e in ipairs(H.cfg_schema()) do
		local v = snap[e.k]
		if v ~= nil then
			local sv = (type(v) == "boolean") and (v and "1" or "0") or tostring(v)
			parts[#parts + 1] = e.k .. "=" .. sv
		end
	end
	local body = H.cfg_clean_name(name) .. ";" .. table.concat(parts, ",")
	return K.CFG_PREFIX .. ":" .. H.cfg_crc16(body) .. ":" .. body
end

function H.cfg_decode(code)
	local s = tostring(code or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local pfx, crc, body = s:match("^([^:]+):([0-9A-Fa-f]+):(.+)$")
	if pfx ~= K.CFG_PREFIX or not body then return nil, nil end
	if H.cfg_crc16(body) ~= crc:upper() then return nil, nil end
	local nm, kv = body:match("^([^;]*);(.*)$")
	if not kv then return nil, nil end
	local snap = {}
	local sch_map = {}
	for _, e in ipairs(H.cfg_schema()) do sch_map[e.k] = ui[e.w] end
	for k, v in kv:gmatch("([a-z]+)=([^,]+)") do
		local w = sch_map[k]
		if w then
			local cur = w:Get()
			if type(cur) == "boolean" then snap[k] = (v == "1")
			elseif type(cur) == "number" then snap[k] = tonumber(v) end
		end
	end
	return H.cfg_clean_name(nm), snap
end

function H.cfg_refresh_dd(sel)
	local list = { L("chn_cfg_std") }
	for _, n in ipairs(S.cfg.names) do list[#list + 1] = n end
	ui.cfg_list:Update(list)
	local idx = 0
	if sel then
		for i, n in ipairs(S.cfg.names) do if n == sel then idx = i; break end end
	end
	ui.cfg_list:Set(idx)
end

function H.cfg_save_store()
	local lines = {}
	for _, n in ipairs(S.cfg.names) do
		if S.cfg.entries[n] then lines[#lines + 1] = H.cfg_encode(n, S.cfg.entries[n]) end
	end
	if Config and type(Config.WriteString) == "function" then
		Config.WriteString(K.DB_KEY, "presets_v1", table.concat(lines, "\n"))
	end
end

function H.cfg_load_store()
	if S.cfg.loaded then return end
	S.cfg.loaded = true
	if Config and type(Config.ReadString) == "function" then
		local raw = Config.ReadString(K.DB_KEY, "presets_v1", "")
		if type(raw) == "string" and raw ~= "" then
			for ln in raw:gmatch("[^\r\n]+") do
				local nm, snap = H.cfg_decode(ln)
				if nm and nm ~= "" and snap then
					if not S.cfg.entries[nm] then S.cfg.names[#S.cfg.names + 1] = nm end
					S.cfg.entries[nm] = snap
				end
			end
		end
	end
	H.cfg_refresh_dd()
end

ui.cfg_load:SetCallback(function()
	H.cfg_load_store()
	local idx = ui.cfg_list:Get()
	if idx == 0 then H.cfg_status(L("chn_cfg_std")); return end
	local nm = S.cfg.names[idx]
	if nm and S.cfg.entries[nm] then H.cfg_apply(S.cfg.entries[nm]); H.cfg_status(string.format(L("chn_cfg_s_loaded"), nm)) end
end)
ui.cfg_save:SetCallback(function()
	H.cfg_load_store()
	local nm = H.cfg_clean_name(ui.cfg_name:Get())
	if nm == "" then nm = S.cfg.names[ui.cfg_list:Get()] or "Preset" end
	if not S.cfg.entries[nm] then S.cfg.names[#S.cfg.names + 1] = nm end
	S.cfg.entries[nm] = H.cfg_capture()
	H.cfg_save_store()
	H.cfg_refresh_dd(nm)
	H.cfg_status(string.format(L("chn_cfg_s_saved"), nm))
end)
ui.cfg_rename:SetCallback(function()
	H.cfg_load_store()
	local idx = ui.cfg_list:Get()
	local old = S.cfg.names[idx]
	local nm = H.cfg_clean_name(ui.cfg_name:Get())
	if not old or nm == "" or old == nm then return end
	S.cfg.entries[nm] = S.cfg.entries[old]; S.cfg.entries[old] = nil
	S.cfg.names[idx] = nm
	H.cfg_save_store(); H.cfg_refresh_dd(nm)
end)
ui.cfg_del:SetCallback(function()
	H.cfg_load_store()
	local idx = ui.cfg_list:Get()
	local old = S.cfg.names[idx]
	if not old then return end
	S.cfg.entries[old] = nil
	table.remove(S.cfg.names, idx)
	H.cfg_save_store(); H.cfg_refresh_dd()
	H.cfg_status(string.format(L("chn_cfg_s_del"), old))
end)
ui.cfg_export:SetCallback(function()
	local nm = H.cfg_clean_name(ui.cfg_name:Get())
	if nm == "" then nm = "ChenPro" end
	local code = H.cfg_encode(nm, H.cfg_capture())
	if ui.cfg_code then ui.cfg_code:Set(code) end
	H.cfg_status(string.format(L("chn_cfg_s_exp"), #code))
end)
ui.cfg_import:SetCallback(function()
	local raw = ui.cfg_code and ui.cfg_code:Get() or ""
	local nm, snap = H.cfg_decode(raw)
	if not nm or not snap then H.cfg_status(L("chn_cfg_s_err")); return end
	H.cfg_load_store()
	if not S.cfg.entries[nm] then S.cfg.names[#S.cfg.names + 1] = nm end
	S.cfg.entries[nm] = snap
	H.cfg_apply(snap)
	H.cfg_save_store(); H.cfg_refresh_dd(nm)
	H.cfg_status(string.format(L("chn_cfg_s_imp"), nm))
end)

-- ============================================================================
-- GitHub Auto-Updater (puck_pro.lua exact + tinker_pro cross-script stacking)
-- ============================================================================
function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then return nil end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_read_file(path)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local data = f:read("*a")
	f:close()
	return data
end

function H.upd_write_file(path, content)
	if not path or type(content) ~= "string" or not io or type(io.open) ~= "function" then return false end
	local orig = H.upd_read_file(path)
	local bak, tmp = path .. ".backup", path .. ".tmp"
	local bak_ok = false
	if orig and #orig > 0 then
		local fb = io.open(bak, "wb")
		if fb then
			local ow, of, oc = fb:write(orig), fb:flush(), fb:close()
			if ow and of ~= false and oc ~= false and H.upd_read_file(bak) == orig then bak_ok = true end
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local ft = io.open(tmp, "wb")
	if ft then
		local ow, of, oc = ft:write(content), ft:flush(), ft:close()
		if ow and of ~= false and oc ~= false and H.upd_read_file(tmp) == content and has_rm and has_rn then
			local ok_ren = os.rename(tmp, path)
			if not ok_ren then os.remove(path); ok_ren = os.rename(tmp, path) end
			if ok_ren and H.upd_read_file(path) == content then return true end
		end
		if has_rm then os.remove(tmp) end
	end
	local fw = io.open(path, "wb")
	if fw then
		local ow, of, oc = fw:write(content), fw:flush(), fw:close()
		if ow and of ~= false and oc ~= false and H.upd_read_file(path) == content then return true end
	end
	if orig and #orig > 0 and H.upd_read_file(path) ~= orig then
		if not (bak_ok and has_rn and os.rename(bak, path) == true) then
			local fr = io.open(path, "wb")
			if fr then fr:write(orig); fr:flush(); fr:close() end
		end
	end
	return false
end

function H.upd_log(msg)
	if Log and type(Log.Write) == "function" then Log.Write("[Chen Pro] " .. tostring(msg)) end
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
		H.upd_log("Update validate failed: size=" .. tostring(type(body) == "string" and #body or 0)); return false
	end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	if body:find("^%s*<") then H.upd_log("Update validate failed: HTML response"); return false end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t, tv_t = H.upd_parse_ver(rv), H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) < 0 then
		H.upd_log("Update validate failed: expected >= " .. tostring(target_ver) .. ", got " .. tostring(rv)); return false
	end
	if not body:find("return%s+script%s*$") then
		H.upd_log("Update validate failed: missing 'return script' at EOF"); return false
	end
	if type(load) == "function" then
		local ok_p, chunk, lerr = pcall(load, body, "chen_pro_upd", "t")
		if not ok_p or not chunk then H.upd_log("Update validate failed: Lua syntax: " .. tostring(lerr or chunk)); return false end
	end
	return true
end

function H.upd_kv_get(key, def)
	if type(db) == "userdata" or type(db) == "table" then
		local v = db[K.DB_KEY .. "_" .. key]
		if v ~= nil and v ~= "" then return v end
	end
	if Config and type(Config.ReadString) == "function" then
		local cv = Config.ReadString(K.DB_KEY, key, "")
		if cv ~= nil and cv ~= "" then return cv end
	end
	return def
end

function H.upd_kv_set(key, val)
	if type(db) == "userdata" or type(db) == "table" then
		db[K.DB_KEY .. "_" .. key] = (val == nil or val == "") and nil or val
	end
	if Config and type(Config.WriteString) == "function" then
		Config.WriteString(K.DB_KEY, key, val == nil and "" or tostring(val))
	end
end

function H.upd_can_open(path)
	if not path or not io or type(io.open) ~= "function" then return false end
	local f = io.open(path, "rb")
	if not f then return false end
	f:close(); return true
end

function H.upd_scripts_dir()
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if dir ~= "" and (H.upd_can_open(dir .. "/scripts/" .. K.UPD_FILE) or H.upd_can_open(dir .. "/debug.log") or H.upd_can_open(dir .. "/gui.json")) then
		return dir .. "/scripts", dir
	end
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	if dir ~= "" then return dir .. "/scripts", dir end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	if low == "" or low == K.UPD_FILE:lower() then return false end
	if low:match("^chen%s*%(%d+%)") or low:match("^chen[_%-]%d+%.lua$") or low:match("^chen%s*%-") then return true end
	return false
end

function H.upd_inspect_file(path, fname)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local sz, head_txt, tail_txt
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then f:close(); return nil end
			f:seek("set", 0); head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128)); tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a"); tail_txt = head_txt and head_txt:sub(-128) or ""; sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then return nil end
	if not head_txt:find("chn_group_core", 1, true) then return nil end
	if not head_txt:find('HERO_NAME%s*=%s*"npc_dota_hero_chen"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"chen_pro"') then return nil end
	if not tail_txt:find("return%s+script%s*$") then return nil end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	return { name = fname, path = path, size = sz, ver = ver or "v0.0.0", ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }, is_canon = (fname:lower() == K.UPD_FILE:lower()) }
end

function H.upd_scan_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then return {} end
	local cands, seen = {}, {}
	local function add(nm)
		local low = nm:lower()
		if not seen[low] then seen[low] = true; cands[#cands + 1] = nm end
	end
	add(K.UPD_FILE)
	for i = 1, 15 do
		add("chen (" .. i .. ").lua"); add("chen_" .. i .. ".lua"); add("chen-" .. i .. ".lua")
	end
	add("chen - Copy.lua")
	local found = {}
	for _, nm in ipairs(cands) do
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then found[#found + 1] = rec end
	end
	return found
end

function H.upd_consolidate_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then return 0, 0, false end
	local files = H.upd_scan_files()
	if #files <= 1 then return 0, 0, false end
	local best, canon = nil, nil
	for _, f in ipairs(files) do
		if f.is_canon then canon = f end
		if not best then best = f
		else
			local c = H.upd_ver_cmp(f.ver_t, best.ver_t)
			if c > 0 or (c == 0 and f.is_canon and not best.is_canon) then best = f end
		end
	end
	local canon_path = sdir .. "/" .. K.UPD_FILE
	if (not canon) or H.upd_ver_cmp(canon.ver_t, best.ver_t) ~= 0 then
		local b = H.upd_read_file(best.path)
		if not (b and H.upd_validate_script(b, best.ver) and H.upd_write_file(canon_path, b)) then return 0, #files - 1, false end
	end
	local removed, locked = 0, 0
	for _, f in ipairs(files) do
		if not f.is_canon then
			if os and type(os.remove) == "function" then os.remove(f.path) end
			if H.upd_read_file(f.path) == nil then removed = removed + 1 else locked = locked + 1 end
		end
	end
	local my_v = H.upd_parse_ver(K.VERSION)
	return removed, locked, (my_v ~= nil and H.upd_ver_cmp(best.ver_t, my_v) > 0)
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not H.upd_is_browser_dup_name(base) and H.upd_read_file(cand) ~= nil then
				return cand
			end
		end
	end
	return sdir and (sdir .. "/" .. K.UPD_FILE) or nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then return end
	local u = S.upd
	local st, cur, lat = u.st, K.VERSION, u.latest or K.VERSION
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then text = string.format(L("chn_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then text = string.format(L("chn_upd_st_idle"), cur)
	elseif mode == 2 then text = string.format(L("chn_upd_st_off"), cur) end
	if st == "checking" then text = string.format(L("chn_upd_st_checking"), cur)
	elseif st == "downloading" then text = string.format(L("chn_upd_st_downloading"), lat)
	elseif st == "avail" then text = string.format(L("chn_upd_st_avail"), lat)
	elseif st == "ready" then text = string.format(L("chn_upd_st_ready"), lat)
	elseif st == "err" then text = string.format(L("chn_upd_st_err"), cur)
	elseif st == "nowrite" then text = string.format(L("chn_upd_st_nowrite"), lat) end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	ui.upd_status:Name(text)
	if ui.upd_reload then ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil) end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		S.upd.http_seq = (S.upd.http_seq or 0) + 1
		url = url .. "?t=" .. tostring(math.floor(os.time())) .. "_" .. tostring(S.upd.http_seq)
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then on_done(false, "no_http"); return end
	local url = urls[idx]
	if not url then on_done(false, "no_url"); return end
	local u = S.upd
	u.http_seq = (u.http_seq or 0) + 1
	local tag = "chn_upd_" .. tostring(u.http_seq) .. "_" .. tostring(idx)
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-ChenPro" } }, function(res)
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local code = res and tonumber(res.code) or 0
		local ok = (code == 200) and type(body) == "string" and #body > 0
		if ok and validate_fn then ok = (validate_fn(body) == true) end
		if ok then on_done(true, body); return end
		if idx < #urls then H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else on_done(false, (res and (res.error_message or tostring(code))) or "err") end
	end, tag)
	if sent == false then
		if idx < #urls then H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else on_done(false, "send_fail") end
	end
end

function H.upd_parse_changelog_all(body)
	if type(body) ~= "string" or #body == 0 then return nil end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	local sections, cur_sec, cur_lang = {}, nil, nil
	local function ensure(v)
		local s = { ver = v or K.VERSION, ru = {}, en = {} }
		sections[#sections + 1] = s; cur_sec = s; cur_lang = nil
	end
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = H.upd_parse_ver(hdr)
			ensure(hv and string.format("v%d.%d.%d", hv[1], hv[2], hv[3]) or hdr)
		elseif line ~= "" then
			local low = line:lower()
			if low == "ru:" then if not cur_sec then ensure(K.VERSION) end; cur_lang = "ru"
			elseif low == "en:" then if not cur_sec then ensure(K.VERSION) end; cur_lang = "en"
			elseif line:sub(1, 1) == "-" or line:sub(1, 1) == "*" then
				if not cur_sec then ensure(K.VERSION) end
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "en") and cur_sec.en or cur_sec.ru
					if #dst < 20 then dst[#dst + 1] = item end
				end
			end
		end
	end
	local out = {}
	for _, s in ipairs(sections) do
		if #s.ru > 0 or #s.en > 0 then
			if #s.ru == 0 then s.ru = s.en end
			if #s.en == 0 then s.en = s.ru end
			out[#out + 1] = s
		end
	end
	return (#out > 0) and out or nil
end

function H.upd_parse_changelog(body, target_ver)
	local all = H.upd_parse_changelog_all(body)
	if not all then return nil end
	local tv = H.upd_parse_ver(target_ver)
	if tv then
		for _, s in ipairs(all) do
			local hv = H.upd_parse_ver(s.ver)
			if hv and H.upd_ver_cmp(hv, tv) == 0 then return { ru = s.ru, en = s.en } end
		end
	end
	return { ru = all[1].ru, en = all[1].en }
end

function H.upd_resolve_head_ref(on_done, is_stale_fn)
	if not K.UPD_HEAD_API or K.UPD_HEAD_API == "" then on_done("main"); return end
	H.upd_fetch({ K.UPD_HEAD_API }, 1, 5, function(body)
		local sha = type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		return sha ~= nil and #sha == 40
	end, function(ok, body)
		if is_stale_fn and is_stale_fn() then return end
		local sha = ok and type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		if sha and #sha == 40 then S.upd.head_sha = sha; on_done(sha) else on_done("main") end
	end, is_stale_fn)
end

function H.upd_fetch_changelog(target_ver, on_done, pref_ref)
	local function do_fetch(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, "changelog.txt") end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt") end
		H.upd_fetch(urls, 1, 6, function(body) return type(body) == "string" and #body > 0 and not body:find("^%s*<") end, function(ok, body)
			if ok then
				local hist = H.upd_parse_changelog_all(body)
				if hist then S.upd.remote_history = hist; S.upd.layout_cache = nil end
				if on_done then on_done(H.upd_parse_changelog(body, target_ver), hist) end
			elseif on_done then on_done(nil, nil) end
		end)
	end
	if pref_ref then do_fetch(pref_ref) else H.upd_resolve_head_ref(do_fetch) end
end

function H.upd_fetch_remote_history(on_done, pref_ref)
	H.upd_fetch_changelog(nil, function(_, hist) if on_done then on_done(hist) end end, pref_ref)
end

function H.upd_open_card(mode)
	local u = S.upd
	u.card_open, u.card_mode, u.card_opened_at = true, mode or "whatsnew", os.clock()
	u.mouse_down, u.scroll, u.max_scroll, u.sb_rect, u.sb_drag = false, 0, 0, nil, nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines, cur = {}, ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and H.text_size(font, fsz, cand).x > max_w then lines[#lines + 1] = cur; cur = word else cur = cand end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function H.upd_notes_for_card()
	local u, is_ru = S.upd, (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("chn_upd_card_fallback") }
	end
	return (is_ru and K.CHANGELOG.ru or K.CHANGELOG.en) or { L("chn_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u, is_ru = S.upd, (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local hist = (type(u.remote_history) == "table" and #u.remote_history > 0) and u.remote_history or K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for _, e in ipairs(hist) do
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then out[#out + 1] = { ver = e.ver, items = list } end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u, lang = S.upd, localization.GetLanguage()
	local c = u.layout_cache
	if c and c.mode == u.card_mode and c.latest == u.latest and c.notes == u.remote_notes and c.history == u.remote_history and c.lang == lang and c.text_w == text_w then
		return c
	end
	local secs = H.upd_sections_for_card()
	local multi = (#secs > 1)
	local w_secs, y = {}, 0
	for si, sec in ipairs(secs) do
		local sy0 = y
		local vpw = multi and (H.text_size(R.font_b, 11, tostring(sec.ver or "")).x + 12) or 0
		if multi then y = y + 24 end
		local wb = {}
		for _, txt in ipairs(sec.items or {}) do
			local lines = H.upd_wrap_lines(R.font_n, 13, txt, text_w)
			local bh = #lines * 17
			wb[#wb + 1] = { lines = lines, bh = bh, y0 = y, y1 = y + bh }
			y = y + bh + 6
		end
		if multi and si < #secs then y = y + 8 end
		w_secs[#w_secs + 1] = { ver = tostring(sec.ver or ""), vpw = vpw, y0 = sy0, y1 = y, bullets = wb }
	end
	c = { mode = u.card_mode, latest = u.latest, notes = u.remote_notes, history = u.remote_history, lang = lang, text_w = text_w, multi_ver = multi, content_h = y, sections = w_secs }
	u.layout_cache = c
	return c
end

function H.upd_install(target_ver, manual)
	local u = S.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st, u.busy_since, u.latest = "downloading", os.clock(), target_ver
	if manual then
		if not u.card_open then H.upd_open_card("downloading") else u.card_mode = "downloading" end
	end
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	local function dl(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, K.UPD_FILE) end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", K.UPD_FILE) end
		H.upd_fetch(urls, 1, 15, function(body) return H.upd_validate_script(body, target_ver) end, function(ok, body)
			if is_stale() then return end
			if not ok then u.st, u.err = "err", tostring(body or "dl"); H.upd_refresh_ui(); return end
			if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
			local path = H.upd_script_path()
			local wrote = path ~= nil and H.upd_write_file(path, body) and H.upd_read_file(path) == body
			if not wrote then
				local rp = "scripts/" .. K.UPD_FILE
				if H.upd_write_file(rp, body) and H.upd_read_file(rp) == body then path, wrote = rp, true end
			end
			if not wrote then u.st, u.err = "nowrite", "write"; H.upd_refresh_ui(); return end
			H.upd_kv_set("upd_post_ver", target_ver)
			u.st, u.pending_reload = "ready", true
			u.force_reload = (manual and not (Engine and Engine.IsInGame and Engine.IsInGame())) and true or false
			u.reload_at = os.clock() + 1.2
			if u.card_open then u.card_mode = "ready" end
			H.upd_refresh_ui()
			if Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("chn_upd_toast_ready"), target_ver), 5.0)
			end
		end, is_stale)
	end
	if u.head_sha and #u.head_sha == 40 then dl(u.head_sha) else H.upd_resolve_head_ref(dl, is_stale) end
end

function H.upd_check(manual)
	local u, clk = S.upd, os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= (manual and 4 or 30) then return end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st, u.busy_since = "checking", clk
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	H.upd_resolve_head_ref(function(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, "version.txt") end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt") end
		H.upd_fetch(urls, 1, 6, function(body) return H.upd_parse_ver(body) ~= nil and not body:find("<") end, function(ok, body)
			if is_stale() then return end
			if not ok then u.st, u.err = "err", tostring(body or "ver"); H.upd_refresh_ui(); return end
			local rv_t, cv_t = H.upd_parse_ver(body), H.upd_parse_ver(K.VERSION)
			if not rv_t or not cv_t then u.st = "err"; H.upd_refresh_ui(); return end
			local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
			if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
				u.checked_latest = true
				u.st = u.pending_reload and "ready" or "idle"
				H.upd_refresh_ui()
				H.upd_fetch_remote_history(nil, ref)
				if manual and not u.pending_reload and Render and Render.CenteredNotification then
					Render.CenteredNotification(string.format(L("chn_upd_toast_latest"), K.VERSION), 4.0)
				end
				return
			end
			u.latest = rv
			if (ui.upd_mode and ui.upd_mode:Get() or 0) == 1 then H.upd_install(rv, manual); return end
			u.st = "avail"; H.upd_refresh_ui()
			if manual then u.auto_shown = rv; H.upd_open_card("avail") end
			H.upd_fetch_changelog(rv, function(notes)
				if is_stale() then return end
				u.remote_notes, u.layout_cache = notes, nil
				local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
				local in_game = Engine and Engine.IsInGame and Engine.IsInGame()
				if manual then if not u.card_open then H.upd_open_card("avail") end
				elseif (not in_game) and rv ~= skip_ver and u.auto_shown ~= rv then u.auto_shown = rv; H.upd_open_card("avail")
				elseif u.notified ~= rv then
					u.notified = rv
					if Render and Render.CenteredNotification then Render.CenteredNotification(string.format(L("chn_upd_toast_avail"), rv), 6.0) end
				end
			end, ref)
		end, is_stale)
	end, is_stale)
end

function H.upd_dedup_on_load()
	local u = S.upd
	local removed, locked, need_reload = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 and Render and Render.CenteredNotification then
		Render.CenteredNotification(string.format(L("chn_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 and need_reload then
		u.dup_reload_at, u.pending_reload = os.clock() + 1.0, true
	elseif removed > 0 and Render and Render.CenteredNotification then
		Render.CenteredNotification(string.format(L("chn_upd_toast_dedup"), removed), 7.0)
	end
end

function H.upd_stack_clear()
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" then reg[K.DB_KEY] = nil end
	if type(db) == "userdata" or type(db) == "table" then db["__better_uc_" .. K.DB_KEY] = nil end
	S.upd._stack_db_at, S.upd._stack_db_h, S.upd._stack_op_ep = 0, 0, 0
end

function H.upd_stack_pos(w, h, scr, clk)
	local now_ep = (os and os.time and os.time()) or math.floor(clk)
	if (S.upd._stack_op_ep or 0) <= 0 then S.upd._stack_op_ep = now_ep end
	if _G then
		if type(_G.__better_upd_cards) ~= "table" then _G.__better_upd_cards = {} end
		_G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = S.upd._stack_op_ep, ts = clk }
	end
	local list = {}
	if _G and type(_G.__better_upd_cards) == "table" then
		for k, v in pairs(_G.__better_upd_cards) do
			if type(v) == "table" and (clk - (v.ts or 0)) <= 0.45 then list[#list + 1] = v
			else _G.__better_upd_cards[k] = nil end
		end
	end
	table.sort(list, function(a, b)
		if a.opened_at ~= b.opened_at then return (a.opened_at or 0) < (b.opened_at or 0) end
		return tostring(a.id) < tostring(b.id)
	end)
	local col, yc = 0, 64
	for _, it in ipairs(list) do
		if it.id == K.DB_KEY then
			if yc > 64 and yc + h > scr.y - 24 then col, yc = col + 1, 64 end
			break
		end
		if yc > 64 and yc + (it.h or 260) > scr.y - 24 then col, yc = col + 1, 64 end
		yc = yc + (it.h or 260) + 12
	end
	return math.max(12, math.floor(scr.x - w - 20 - col * (w + 14))), yc
end

function H.upd_tick()
	local u, clk = S.upd, os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= mode then H.upd_refresh_ui() end
	local in_game = Engine and Engine.IsInGame and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		if tostring(H.upd_kv_get("upd_post_ver", "") or "") == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done"); H.upd_fetch_remote_history()
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		u.dup_reload_at = nil
		if Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem() end
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at and ((not in_game) or u.force_reload) then
		u.reload_at = nil
		if Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem() end
		return
	end
	if mode == 2 then return end
	if u.first then
		if clk - u.start_clock >= 2.0 then u.first = false; u.next_tick = clk + K.UPD_CHECK_SEC; H.upd_check(false) end
	elseif clk >= u.next_tick then
		u.next_tick = clk + K.UPD_CHECK_SEC; H.upd_check(false)
	end
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	S.upd.btns[#S.upd.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if fill == "primary" then
		bg = Color(math.min(255, ac.r + (hov and 18 or 0)), math.min(255, ac.g + (hov and 18 or 0)), math.min(255, ac.b + (hov and 18 or 0)), math.floor((hov and 245 or 220) * e))
		bdr = H.panel_alpha(ac, e); txt = Color(255, 255, 255, math.floor(255 * e))
	elseif fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e)); txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e)); txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	local sz = H.text_size(R.font_b, 12, label)
	Render.Text(R.font_b, 12, label, Vec2(bx + (bw - sz.x) * 0.5, by + (bh - sz.y) * 0.5), txt)
end

function H.upd_draw_card()
	local u = S.upd
	if not u.card_open then H.upd_stack_clear(); u.card_rect = nil; u.btns = {}; return end
	if Engine and Engine.IsInGame and Engine.IsInGame() and u.card_mode == "done" then
		u.card_open = false; H.upd_stack_clear(); u.card_rect = nil; return
	end
	H.ensure_render()
	local scr = Render.ScreenSize()
	local theme = H.panel_theme()
	local ac, clk = theme.primary, os.clock()
	R.panel_time = clk
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local e = 1 - (1 - t) * (1 - t) * (1 - t)

	local w, pad = 368, 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local view_h = math.min(layout.content_h, math.max(150, math.min(310, math.floor(scr.y * 0.42))))
	u.max_scroll = math.max(0, layout.content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)
	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local h = pad + 46 + 10 + view_h + ((is_dl or is_ready) and 28 or 0) + 10 + 30 + pad
	local px, py_s = H.upd_stack_pos(w, h, scr, clk)
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	H.panel_frame(px, py, w, h, theme, theme.main_background, 10, e * 0.96, false)
	local ih = H.img(K.HERO_ICON)
	if ih then Render.Image(ih, Vec2(px + pad, py + pad + 2), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0) end
	Render.Text(R.font_b, 14, L("chn_upd_card_title"), Vec2(px + pad + 34, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
	local sub_k = (u.card_mode == "done" or is_ready) and "chn_upd_card_sub_done" or (is_avail and "chn_upd_card_sub_avail" or "chn_upd_card_sub_cur")
	Render.Text(R.font_n, 12, L(sub_k), Vec2(px + pad + 34, py + pad + 17), Color(158, 165, 178, math.floor(230 * e)))

	local pill_t = (is_avail or is_dl) and (K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)) or ((is_ready or u.card_mode == "done") and tostring(u.latest or K.VERSION) or K.VERSION)
	local psz = H.text_size(R.font_b, 11, pill_t)
	local cx, cy = px + w - pad - 20, py + pad + 1
	local pbx = cx - (psz.x + 14) - 8
	Render.FilledRect(Vec2(pbx, cy + 1), Vec2(pbx + psz.x + 14, cy + 21), H.panel_alpha((is_ready or u.card_mode == "done") and Color(94, 224, 140) or ac, 0.16 * e), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, pill_t, Vec2(pbx + 7, cy + 4), H.panel_alpha((is_ready or u.card_mode == "done") and Color(94, 224, 140) or ac, e))
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), Color(255, 255, 255, math.floor(16 * e)), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, "X", Vec2(cx + 6, cy + 3), Color(220, 225, 232, math.floor(220 * e)))

	local body_top = py + pad + 56
	local body_bot = body_top + view_h
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	local base_y = body_top - math.floor(u.scroll or 0)
	for si, sec in ipairs(layout.sections) do
		if layout.multi_ver then
			local sy = base_y + sec.y0
			Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + sec.vpw, sy + 18), H.panel_alpha((si == 1) and ac or Color(255, 255, 255), (si == 1) and 0.18 or 0.08), 4, Enum.DrawFlags.RoundCornersAll)
			Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), H.panel_alpha((si == 1) and ac or Color(190, 196, 208), e))
		end
		for _, b in ipairs(sec.bullets) do
			local by = base_y + b.y0
			Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, H.panel_alpha(ac, 0.9 * e))
			for j, ln in ipairs(b.lines) do
				Render.Text(R.font_n, 13, ln, Vec2(px + pad + 14, by + (j - 1) * 17), Color(224, 228, 236, math.floor(245 * e)))
			end
		end
	end
	Render.PopClip()

	if is_dl then
		Render.Text(R.font_n, 12, L("chn_upd_card_dl"), Vec2(px + pad, body_bot), Color(180, 186, 198, math.floor(240 * e)))
		local bw = w - pad * 2
		Render.FilledRect(Vec2(px + pad, body_bot + 17), Vec2(px + pad + bw, body_bot + 21), Color(255, 255, 255, math.floor(20 * e)), 2)
		local sw = math.floor(bw * 0.35)
		local sx = px + pad + math.floor((bw - sw) * ((clk * 1.4) % 1))
		Render.FilledRect(Vec2(sx, body_bot + 17), Vec2(sx + sw, body_bot + 21), H.panel_alpha(ac, 0.95 * e), 2)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("chn_upd_card_ready"), Vec2(px + pad, body_bot + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy, iw = py + h - pad - 30, w - pad * 2
	if is_ready then
		local b1 = math.floor((iw - 8) * 0.6)
		H.upd_draw_btn("reload", px + pad, fy, b1, 30, L("chn_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + b1 + 8, fy, iw - 8 - b1, 30, L("chn_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local b3 = math.floor((iw - 12) * 0.30)
		local b2 = math.floor((iw - 12) * 0.28)
		local b1 = iw - 12 - b2 - b3
		H.upd_draw_btn("update", px + pad, fy, b1, 30, L("chn_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + b1 + 6, fy, b2, 30, L("chn_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + b1 + 6 + b2 + 6, fy, b3, 30, L("chn_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, iw, 30, L("chn_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = S.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then u.card_open = false; return false end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP) or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local dn = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN) or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (up or dn) and inside and (u.max_scroll or 0) > 0 then
		u.scroll = H.clamp((u.scroll or 0) + (up and -42 or 42), 0, u.max_scroll); return false
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and inside then u.mouse_down = true; return false end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and (u.mouse_down or inside) then
		u.mouse_down = false
		if inside then
			for _, b in ipairs(u.btns) do
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then u.card_open = false
					elseif b.id == "skip" then if u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end; u.card_open = false
					elseif b.id == "update" then if u.latest then H.upd_install(u.latest, true) end
					elseif b.id == "reload" and Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem() end
					break
				end
			end
			return false
		end
	end
	return true
end

ui.upd_check:SetCallback(function() H.upd_check(true) end)
ui.upd_changelog:SetCallback(function()
	local u = S.upd
	if u.card_open then u.card_open = false; return end
	local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
	H.upd_open_card(mode)
	if mode == "avail" or mode == "ready" then
		H.upd_fetch_changelog(u.latest, function(notes) if notes then u.remote_notes, u.layout_cache = notes, nil end end)
	else
		H.upd_fetch_remote_history()
	end
end)
ui.upd_reload:SetCallback(function() if Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem() end end)

-- ============================================================================
-- Umbrella API v2.0 Callbacks
-- ============================================================================
local script = {}

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.cfg_load_store()
	refresh_disabled()
end

function script.OnUpdateEx()
	H.upd_tick()
end

function script.OnFrame()
	local clk = os.clock()
	R.hud_dt = H.clamp(clk - (R.hud_last_clk or clk), 0.001, 0.1)
	R.hud_last_clk = clk
	R.panel_time = clk
	H.upd_tick()
	H.upd_draw_card()
end

function script.OnThemeUpdate()
	R.panel_theme = nil
	R.panel_theme_at = 0
end

function script.OnUnitInventoryUpdated()
	R.inv_badge_cache_at = -1
end

function script.OnProjectile(proj)
	if not proj or not proj.target then return end
	local tid = H.idx(proj.target)
	if tid >= 0 and S.allies[tid] then
		local src = proj.source
		local dmg = (src and H.alive_npc(src) and NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(src)) or 60
		local sp = proj.moveSpeed or 900
		local d = (proj.origin and S.allies[tid].pos) and H.dist2d(proj.origin, S.allies[tid].pos) or 400
		local now = H.now()
		S.projs[tostring(tid) .. ":" .. tostring(math.floor(now * 100))] = {
			tgt_idx = tid, dmg = H.mitigate(proj.target, dmg, "phys"), impact_at = now + d / math.max(200, sp),
		}
	end
end

function script.OnPrepareUnitOrders(data)
	if not data or not ui.enable:Get() then return true end
	local me = H.local_chen()
	if not me then return true end
	local now = H.now()
	if ui.protect_scepter:Get() and H.hog_channel(me) then
		if data.order == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET or data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
			return false
		end
	end
	local units = data.npc and { data.npc } or {}
	if data.orderIssuer == ISSUER.DOTA_ORDER_ISSUER_SELECTED_UNITS then
		units = Player.GetSelectedUnits(data.player) or {}
	elseif data.orderIssuer == ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY then
		units = { me }
	end
	local my = H.idx(me)
	local mine, others = 0, 0
	for _, u in ipairs(units) do
		local id = H.idx(u)
		if id == my then
			others = others + 1
			if data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target and not Entity.IsSameTeam(data.target, me) then
				S.hero_target = data.target
			elseif data.order == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_STOP or data.order == ORDER.DOTA_UNIT_ORDER_HOLD_POSITION then
				S.hero_target = nil
			end
			if data.order == ORDER.DOTA_UNIT_ORDER_CAST_TARGET or data.order == ORDER.DOTA_UNIT_ORDER_CAST_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET then
				S.manual_pause_until = now + (ui.manual_pause:Get() or 0.4)
			end
		elseif S.units_map[id] then
			mine = mine + 1
		else
			others = others + 1
		end
	end
	if ui.uc_block_clicks:Get() and mine > 0 and others == 0 then return false end
	return true
end

function script.OnKeyEvent(data)
	if not H.upd_on_key(data) then return false end
	if not S.is_hero_active then return true end
	if not H.inv_badges_on_key(data) then return false end
	if not H.toasts_on_key(data) then return false end
	if not H.hud_on_key(data) then return false end
	return true
end

function script.OnUpdate()
	local in_game = Engine and Engine.IsInGame and Engine.IsInGame()
	local me_raw = in_game and Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me_raw) or (NPC.GetUnitName(me_raw) == K.HERO_NAME)
	if S.last_binds_hero_ok ~= hero_ok then
		S.last_binds_hero_ok = hero_ok
		refresh_disabled()
	end
	S.is_hero_active = (in_game and me_raw ~= nil and NPC.GetUnitName(me_raw) == K.HERO_NAME and Entity.IsAlive(me_raw) and ui.enable:Get())
	H.check_conflict()
	if not S.is_hero_active then return end
	if GameRules and GameRules.IsPaused and GameRules.IsPaused() then return end

	local me = me_raw
	local now = H.now()
	if S.last_game_time and (now + 5.0) < S.last_game_time then script.OnGameEnd() end
	S.last_game_time = now
	S.team = Entity.GetTeamNum(me)
	S.pid = Hero.GetPlayerID and Hero.GetPlayerID(me) or 0

	H.hud_update_drag()
	H.tick_pending_vec(now)
	H.update_trackers(me, now)

	-- Mode hotkeys
	if not Input.IsInputCaptured() then
		local cur_t = Input.GetNearestHeroToCursor and Input.GetNearestHeroToCursor(S.team, Enum.TeamType.TEAM_ENEMY)
			or (Input.GetNearestUnitToCursor and Input.GetNearestUnitToCursor(S.team, Enum.TeamType.TEAM_ENEMY))
		if ui.map_key:IsPressed() then S.hud.map_open = not S.hud.map_open end
		if ui.key_attack:IsPressed() and H.attackable(cur_t) then S.mode, S.cmd_target = "attack", cur_t end
		if ui.key_block:IsPressed() and H.attackable(cur_t) then S.mode, S.cmd_target = "block", cur_t end
		if ui.key_dance:IsPressed() then
			if S.mode == "dance" then S.mode = nil
			else
				S.mode, S.dance_t0, S.cmd_target = "dance", now, H.attackable(cur_t) and cur_t or nil
				S.dance_center = (ui.dance_center:Get() == 1 and Input.GetWorldCursorPos())
					or (ui.dance_center:Get() == 2 and S.cmd_target and Entity.GetAbsOrigin(S.cmd_target))
					or Entity.GetAbsOrigin(me)
			end
		end
		if ui.key_push:IsPressed() then S.mode = (S.mode == "push") and nil or "push" end
		if ui.stack_key:IsPressed() then S.mode = (S.mode == "stack") and nil or "stack" end
		if ui.farm_key:IsPressed() then S.mode = (S.mode == "farm") and nil or "farm" end
		if ui.key_hold:IsPressed() then
			if S.mode == "hold" then S.mode = nil else S.mode, S.hold_stop = "hold", true end
		end
		if ui.key_recall:IsPressed() then S.mode = nil; S.recall_until = now + 4.0 end
		if ui.pers_key:IsPressed() then H.run_persuade(me, now, true) end
	end

	-- Zealot / Martyrdom 7.42a Chain
	Z.tick(me, now)

	-- Global Saves & Auto (respecting manual pause & synergy)
	if not H.synergy_yield(now) and now >= (S.manual_pause_until or 0) then
		if H.run_hog_save(me, now) then return end
		if H.run_wand(me, now) then return end
		if H.run_interrupt(me, now) then return end
		if H.run_killsteal(me, now) then return end
		if not H.stealth(me) then
			if H.run_divine_favor(me, now, false) then return end
			if H.run_support_items(me, now) then return end
			if H.run_recall_742a(me, now) then return end
			H.run_persuade(me, now, false)
		end
	end

	-- Combo / Harass
	if not Input.IsInputCaptured() then
		local combo_dn = ui.combo_key:IsDown()
		local harass_dn = ui.harass_key:IsDown()
		if combo_dn or harass_dn then
			local t = H.combo_target(me)
			if t then H.run_combo(me, t, now, harass_dn and not combo_dn) end
		end
	end

	-- Creep controller & selection guard
	H.tick_creeps(me, now)
	H.guard_selection(me, now)
end

function script.OnDraw()
	if not S.is_hero_active then return end
	if ui.hide_menu and ui.hide_menu:Get() and Menu and Menu.Opened and Menu.Opened() then return end
	local me = H.local_chen()
	if not me then return end
	local scr = Render.ScreenSize()
	local now = H.now()
	H.draw_world(me, scr, now)
	H.draw_status_hud(scr)
	H.draw_unit_panel(scr)
	H.draw_farm_map(scr, now)
	H.draw_inv_badges(me)
	H.draw_toasts(scr, now)
	H.draw_conflict(scr)
end

function script.OnGameEnd()
	S.units, S.units_map, S.scan, S.busy, S.sent, S.slot, S.spells = {}, {}, {}, {}, {}, {}, {}
	S.unit_mode, S.unit_camp, S.camp_cleared = {}, {}, {}
	S.mode, S.cmd_target, S.active_target, S.hero_target, S.dance_center = nil, nil, nil, nil, nil
	S.pending_vec, S.hog_alert, S.toasts, S.projs, S.enemy_mem = nil, nil, {}, {}, {}
	S.z = { creeps = {}, chain = nil, preview = nil, armed = nil, automatic = nil, held = false, scan_at = 0, markers = {}, marker_t = 0 }
	S.last_game_time = nil
end

return script
