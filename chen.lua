-- Chen Pro v1.3.0 (Patch 7.42a / Umbrella API v2.0)
-- Base architecture: tinker_pro.lua (qLocalization, panel_frame/theme, HUD edge dock, toasts, inv badges)
-- Additional Settings layout: invoker_pro.lua (Target Selection, Hit & Run, Unit Controller, Indicators)
-- Auto-updater: puck_pro.lua (HEAD ref SHA resolution, multi-mirror fallback, changelog history card, cross-script stacking, atomic writes)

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
		-- Tabs & Groups (4 tabs; Additional Settings mirrors invoker_pro.lua)
		chn_tab_main = "Main",
		chn_tab_saves = "Saves",
		chn_tab_panels = "Panels",
		chn_tab_extra = "Additional",
		chn_group_core = "Core & Combat",
		chn_group_zealot = "Zealot / Martyrdom",
		chn_group_items = "Item Settings",
		chn_group_upd = "Auto Update",
		chn_group_hog = "Hand of God & Saves",
		chn_group_auto = "Interrupt & Killsteal",
		chn_group_pers = "Holy Persuasion",
		chn_group_uc = "Creep Controller",
		chn_group_target = "Target Selection",
		chn_group_hitrun = "Hit and Run",
		chn_group_hud = "HUD & Unit Panel",
		chn_group_ind = "Indicators & Visuals",

		-- Core
		chn_enable = "Enable Chen Pro",
		chn_enable_tip = "Master switch for Chen Pro v1.3.0 (Patch 7.42a).",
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

		-- Target Selection & Hit and Run (Additional Settings - invoker_pro.lua style)
		chn_target_style = "Target mode",
		chn_target_style_tip = "Locked keeps your current target until it leaves range or dies; Free always follows cursor.",
		chn_ts_locked = "Locked",
		chn_ts_free = "Free cursor",
		chn_target_rad = "Target search radius",
		chn_target_rad_tip = "Maximum range around Chen to pick combo target.",
		chn_vis_target = "Target circle indicator",
		chn_gear_tgt_ind = "Indicator settings",
		chn_tgt_ind_size = "Circle size",
		chn_tgt_ind_alpha = "Opacity %",
		chn_tgt_ind_color = "Color",
		chn_target_tracer = "Line to target",
		chn_target_tracer_tip = "Draw a line from Chen to the active combo target.",
		chn_target_works_on = "Target types",
		chn_hitrun = "Hit & Run",
		chn_hitrun_tip = "Move between attacks while holding Combo key.",
		chn_attack_in_combo = "Attack in combo",
		chn_attack_in_combo_tip = "Weave auto-attacks between casts during combo.",
		chn_move_mode = "Combo movement",
		chn_mv_target = "To target",
		chn_mv_cursor = "To cursor",
		chn_mv_none = "Stand still",
		chn_keep_dist = "Keep distance %",
		chn_kiting = "Kite while attack on CD",
		chn_kiting_tip = "Step away from melee threats between attacks.",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Show chain damage label",
		chn_z_show_tip = "Display exact Anoint + Martyrdom sacrifice damage above visible enemy heroes.",
		chn_gear_z_lbl = "Label settings",
		chn_z_autokill = "Martyrdom auto-killsteal",
		chn_z_autokill_tip = "Auto-sacrifice creep chain when lethal (counts talent HP, amp, armor/MR & barriers).",
		chn_z_resurrect = "Auto Zealot resurrect",
		chn_z_resurrect_tip = "Cast active Zealot resurrect when off cooldown and no live zealot is up.",
		chn_z_ox = "Label X offset (px)",
		chn_z_oy = "Label height (px)",
		chn_z_scale = "Label scale (%)",

		-- Items (4-row panel matching invoker_pro / Umbrella style)
		chn_item_use_lbl = "Item Usage",
		chn_gear_item_use = "Item Usage",
		chn_item_team_lbl = "Team Items",
		chn_gear_team_items = "Team Items",
		chn_item_cond_lbl = "Item Conditions",
		chn_gear_item_cond = "Item Conditions",
		chn_items_on = "Use items",
		chn_items_imp = "Important items",
		chn_items_semi = "Semi-important items",
		chn_items_other = "Other items",
		chn_items_add = "Additional items",
		chn_items_neu = "Neutral items",
		chn_blink_dist = "Blink distance",
		chn_pike_mode = "Pike mode",
		chn_pike_push = "Push away",
		chn_pike_off = "Disabled",
		chn_team_greaves = "If allies",
		chn_team_mek = "If allies",
		chn_team_bearing = "If allies",
		chn_team_drum = "If allies",
		chn_team_pipe = "If allies",
		chn_team_crimson = "If allies",
		chn_team_fmt = "%d nearby",
		chn_bkb_enemies = "BKB: min enemies",
		chn_bkb_hp = "BKB HP%",
		chn_use_in_stun = "Use on stunned",
		chn_bloodstone_hp = "If HP below",
		chn_wand_hp = "If HP below",
		chn_soul_ring_hp = "If HP above",
		chn_neu_save_hp = "Def. neutrals HP%",
		chn_hex_no_overlap = "No Hex / stun overlap",
		chn_root_in_hex = "Use Root in Hex",
		chn_linken_items = "Linken Breaker",

		-- Updater (puck_pro parity)
		chn_upd_mode = "Mode",
		chn_upd_mode_tip = "Ask: shows update card with changelog and choice. Auto: installs silently in menu. Off: manual only.",
		chn_upd_m_ask = "Ask me",
		chn_upd_m_auto = "Auto",
		chn_upd_m_off = "Off",
		chn_upd_status_lbl = "v1.3.0",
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
		chn_gear_hog = "Hand of God settings",
		chn_hog_ally_hp = "Ally save HP%",
		chn_hog_self_hp = "Self save HP%",
		chn_hog_proj = "Predict lethal projectiles",
		chn_hog_min_allies = "Team heal min allies",
		chn_hog_purge = "Purge talent save (Lvl 25)",
		chn_hog_mek_first = "Prefer Mek/Greaves nearby",
		chn_df_auto = "Auto Divine Favor (in danger)",
		chn_gear_df = "Divine Favor settings",
		chn_df_hp = "Divine Favor HP%",
		chn_sup_allies = "Save allies with items",
		chn_gear_sup = "Support item thresholds",
		chn_sup_heal_hp = "Heal / aura HP%",
		chn_sup_save_hp = "Shield / Glimmer HP%",
		chn_sup_aoe_min = "Pipe / Crimson min enemies",
		chn_int_on = "Auto interrupt (Chen + creeps)",
		chn_gear_int = "Interrupt settings",
		chn_int_tp = "Interrupt teleports",
		chn_int_chan = "Interrupt channeled spells",
		chn_int_chan_tip = "Cancels enemy channeled abilities (Black Hole, Freezing Field, Death Ward, Fiend's Grip, Shackles, etc.).",
		chn_int_tools = "Interrupt tools",
		chn_ks_on = "Auto killsteal",
		chn_ks_tools = "Killsteal tools",

		-- Unit Control (compact outside, detailed inside Gears)
		chn_uc_guard = "Keep selection clean",
		chn_uc_guard_tip = "Removes script-driven creeps from selection when Chen is selected.",
		chn_gear_uc = "Order budget",
		chn_uc_block_clicks = "Ignore my clicks on driven creeps",
		chn_uc_block_clicks_tip = "Drops manual orders issued strictly to script-driven creeps.",
		chn_uc_rate = "Order rate (orders/s)",
		chn_uc_rate_tip = "Global order budget respecting Humanizer ticks.",
		chn_uc_fight = "Fight with Chen",
		chn_gear_fight = "Fight settings",
		chn_uc_focus = "Focus priority",
		chn_uc_foc_hero = "Your target",
		chn_uc_foc_low = "Lowest HP",
		chn_uc_foc_near = "Nearest",
		chn_uc_fight_rad = "Fight radius",
		chn_uc_mytarget = "Attack my target",
		chn_uc_mytarget_tip = "Creeps assist whatever Chen right-clicks (including creeps & neutrals).",
		chn_uc_follow = "Escort Chen (formation)",
		chn_gear_follow = "Formation settings",
		chn_uc_spread = "Formation spread",
		chn_uc_spells = "Use creep spells",
		chn_gear_spells = "Spell settings",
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

		-- Holy Persuasion
		chn_pers_auto = "Auto Persuasion",
		chn_pers_mode = "Persuade mode",
		chn_pm_off = "Off",
		chn_pm_prio = "Best priority only",
		chn_pm_fill = "Fill any & upgrade",
		chn_pers_list = "Creep priority (drag)",
		chn_pers_recall = "Safe auto-recall",
		chn_pers_recall_tip = "Self-casts Holy Persuasion on Chen to teleport dying persuaded creeps (>700u away, under threat from heroes/creeps/neutrals/towers) back to safety when no enemy hero is within 600u of Chen.",
		chn_gear_recall = "Recall settings",
		chn_pers_recall_hp = "Recall creep HP%",
		chn_pers_recall_hp_tip = "Recall when a persuaded creep drops to or below this HP%.",
		chn_toast_recall = "Recall",

		-- HUD & Indicators (Additional Settings)
		chn_ui_style = "UI Style",
		chn_st_min = "Minimal",
		chn_st_cls = "Classic",
		chn_st_glow = "Glow",
		chn_st_cyb = "Cyber",
		chn_hide_menu = "Hide HUD when menu open",
		chn_ctrl_drag = "Hold Ctrl to drag HUD",
		chn_toasts = "Event toasts (LMB camera)",
		chn_pnl_on = "Show Unit Control Panel",
		chn_gear_pnl = "Panel settings",
		chn_pnl_compact = "Compact panel rows",
		chn_vis_on = "Show world visuals",
		chn_vis_camps = "Stack / farm camp lines",
		chn_vis_ranges = "Penitence range ring",
		chn_vis_hog = "Hand of God alert pill",
		chn_inv_badges = "Inventory ON/OFF badges",
		chn_badge_on = "ON",
		chn_badge_off = "OFF",

		-- HUD Strings
		chn_pnl_title = "CHEN UNITS",
		chn_pnl_all = "ALL",
		chn_pnl_fol = "Follow",
		chn_pnl_psh = "Push",
		chn_pnl_max = "Max",
		chn_pnl_stk = "Stack",
		chn_pnl_frm = "Farm",
		chn_pnl_empty = "No controlled units",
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

		-- Arc Pro HUD, Keybinds, Ring FX, Profiles & Debug Buffer (v1.3.0)
		chn_group_cfg = "Profiles & Logs",
		chn_hud_hints = "HUD hover hints",
		chn_hud_hints_tip = "Show subtle tooltip after hovering 0.45s over HUD elements.",
		chn_hud_edit = "Arrange panels",
		chn_hud_edit_tip = "Drag panels outside the menu or set X/Y coordinates in %.",
		chn_gear_place = "Panel positions",
		chn_hud_px = "Units Panel X",
		chn_hud_py = "Units Panel Y",
		chn_hud_bx = "Hotkeys X",
		chn_hud_by = "Hotkeys Y",
		chn_kb_panel = "Show Hotkey Panel",
		chn_gear_kb = "Hotkey panel options",
		chn_kb_only_active = "Active only",
		chn_kb_spells = "Dota 2 ability keys",
		chn_kb_umbrella = "Umbrella shortcuts",
		chn_kb_icons = "Action icons",
		chn_kb_modes = "Input modes",
		chn_kb_scale = "Scale",
		chn_kb_hdr = "HOTKEYS",
		chn_kb_empty = "No hotkeys set",
		chn_kb_more = "+%d more",
		chn_kb_sec_chen = "CHEN PRO",
		chn_kb_sec_spells = "DOTA 2",
		chn_kb_sec_umb = "UMBRELLA",
		chn_kb_m_hold = "Hold",
		chn_kb_m_toggle = "Toggle",
		chn_k_combo = "Combo",
		chn_k_harass = "Harass",
		chn_kb_u_aggro = "Creep Aggro",
		chn_kb_u_deaggro = "Creep Deaggro",
		chn_kb_u_block = "Creep Blocker",
		chn_kb_u_lasthit = "Last Hit Helper",
		chn_kb_u_stack = "Auto Stack",
		chn_kb_u_dodger = "Dodger panel",
		chn_kb_u_ks = "Kill Stealer panel",
		chn_hint_drag = "Drag to move the panel",
		chn_hint_ctrl = "Ctrl + drag to move the panel",
		chn_hint_close = "Close unit panel",
		chn_hint_resize = "Drag corner to resize panel",
		chn_hint_all = "Apply mode to all units",
		chn_hint_unit = "Set mode for this unit",
		chn_hint_hold = "Hold to activate",
		chn_hint_toggle = "Press to toggle",
		chn_hint_spell = "Ability key set in Dota 2",
		chn_vis_ring_fx = "Radius Effect",
		chn_rfx_thin = "Thin Line",
		chn_rfx_glow = "Glow",
		chn_rfx_dash = "Dashed",
		chn_rfx_dbl = "Double",
		chn_rfx_part = "Selection",
		chn_rfx_n0 = "Solid",
		chn_rfx_n1 = "Solid Glow",
		chn_rfx_n2 = "Dotted",
		chn_rfx_n3 = "Fade",
		chn_rfx_n4 = "Shimmer",
		chn_rfx_n5 = "Dust",
		chn_rfx_n6 = "Fog",
		chn_rfx_n7 = "Classic",
		chn_cfg_profile = "Profile",
		chn_pre_std = "Standard",
		chn_cfg_load = "Load Profile",
		chn_cfg_save = "Save to Selected",
		chn_cfg_name = "New Profile Name",
		chn_cfg_save_as = "Save As New",
		chn_cfg_delete = "Delete Profile",
		chn_cfg_reset = "Reset to Standard",
		chn_cfg_status_lbl = "Ready",
		chn_cfg_code = "Share Code (CHP1)",
		chn_cfg_export = "Export Code",
		chn_cfg_import = "Import Code",
		chn_cfg_st_loaded = "Loaded: %s",
		chn_cfg_st_saved = "Saved: %s",
		chn_cfg_st_deleted = "Deleted: %s",
		chn_cfg_st_protected = "Built-in preset is read-only",
		chn_cfg_st_bad_name = "Enter a valid profile name",
		chn_cfg_st_exported = "Exported (%d chars)",
		chn_cfg_st_imported = "Imported: %s",
		chn_cfg_st_bad_code = "Invalid or corrupted share code",
		chn_cfg_st_write_fail = "Failed to save profile",
		chn_dbg_dump = "Save debug log",
		chn_dbg_dump_tip = "Saves up to 500 buffered log entries to scripts/chen_pro_debug.log.",
		chn_dump_empty = "Debug buffer is empty",
		chn_dump_saved = "Saved: chen_pro_debug.log",
		chn_dump_fail = "Failed to save debug log",
	},
	ru = {
		-- Tabs & Groups (4 вкладки, Дополнительно как в invoker_pro.lua)
		chn_tab_main = "Основные",
		chn_tab_saves = "Сейвы",
		chn_tab_panels = "Панели",
		chn_tab_extra = "Дополнительно",
		chn_group_core = "Ядро и Комбо",
		chn_group_zealot = "Фанатик / Martyrdom",
		chn_group_items = "Настройки предметов",
		chn_group_upd = "Автообновление",
		chn_group_hog = "Hand of God и Сейвы",
		chn_group_auto = "Сбив и Киллстил",
		chn_group_pers = "Holy Persuasion",
		chn_group_uc = "Контроллер крипов",
		chn_group_target = "Выбор цели",
		chn_group_hitrun = "Атака и движение",
		chn_group_hud = "HUD и Панель юнитов",
		chn_group_ind = "Индикаторы и Визуалы",

		-- Core
		chn_enable = "Включить Chen Pro",
		chn_enable_tip = "Главный переключатель Chen Pro v1.3.0 (патч 7.42a).",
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

		-- Target Selection & Hit and Run (Дополнительно - как в invoker_pro.lua)
		chn_target_style = "Режим цели",
		chn_target_style_tip = "Фиксация держит выбранную цель до выхода из радиуса или смерти; Свободный следует за курсором.",
		chn_ts_locked = "Фиксация",
		chn_ts_free = "Свободный",
		chn_target_rad = "Радиус поиска цели",
		chn_target_rad_tip = "Максимальный радиус вокруг Чена для выбора цели в комбо.",
		chn_vis_target = "Круг на цели",
		chn_gear_tgt_ind = "Настройки индикатора",
		chn_tgt_ind_size = "Размер круга",
		chn_tgt_ind_alpha = "Прозрачность %",
		chn_tgt_ind_color = "Цвет",
		chn_target_tracer = "Линия до цели",
		chn_target_tracer_tip = "Рисует линию от Чена до активной цели комбо.",
		chn_target_works_on = "Доп. типы целей",
		chn_hitrun = "Hit & Run",
		chn_hitrun_tip = "Двигаться между атаками при удержании клавиши комбо.",
		chn_attack_in_combo = "Атаковать в комбо",
		chn_attack_in_combo_tip = "Делать авто-атаки между кастами в комбо.",
		chn_move_mode = "Движение в комбо",
		chn_mv_target = "К цели",
		chn_mv_cursor = "К курсору",
		chn_mv_none = "Стоять",
		chn_keep_dist = "Дистанция %",
		chn_kiting = "Кайтить в откате атаки",
		chn_kiting_tip = "Отходить от врага между тычками.",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Показывать урон цепочки",
		chn_z_show_tip = "Метка точного урона Anoint + Martyrdom над видимыми врагами.",
		chn_gear_z_lbl = "Настройки метки",
		chn_z_autokill = "Авто-киллстил Martyrdom",
		chn_z_autokill_tip = "Автоматически жертвует цепочку крипов при летальном уроне (талант HP, амплификатор, броня/резист и барьеры).",
		chn_z_resurrect = "Авто-воскрешение Zealot",
		chn_z_resurrect_tip = "Использует активку Zealot при откате, если живого фанатика нет.",
		chn_z_ox = "Смещение X (пкс)",
		chn_z_oy = "Высота над врагом (пкс)",
		chn_z_scale = "Размер метки (%)",

		-- Предметы (4 строки как в invoker_pro / Umbrella)
		chn_item_use_lbl = "Использование предметов",
		chn_gear_item_use = "Использование предметов",
		chn_item_team_lbl = "Командные предметы",
		chn_gear_team_items = "Командные предметы",
		chn_item_cond_lbl = "Условия предметов",
		chn_gear_item_cond = "Условия предметов",
		chn_items_on = "Использовать предметы",
		chn_items_imp = "Важные предметы",
		chn_items_semi = "Полу-важные предметы",
		chn_items_other = "Другие предметы",
		chn_items_add = "Дополнительные предметы",
		chn_items_neu = "Нейтральные предметы",
		chn_blink_dist = "Дистанция Blink",
		chn_pike_mode = "Режим Pike",
		chn_pike_push = "Оттолкнуть",
		chn_pike_off = "Выкл",
		chn_team_greaves = "Если союзников",
		chn_team_mek = "Если союзников",
		chn_team_bearing = "Если союзников",
		chn_team_drum = "Если союзников",
		chn_team_pipe = "Если союзников",
		chn_team_crimson = "Если союзников",
		chn_team_fmt = "%d рядом",
		chn_bkb_enemies = "BKB: мин. врагов",
		chn_bkb_hp = "HP для BKB",
		chn_use_in_stun = "Использовать в станы",
		chn_bloodstone_hp = "Если HP меньше чем",
		chn_wand_hp = "Если HP меньше чем",
		chn_soul_ring_hp = "Если HP больше чем",
		chn_neu_save_hp = "Сейв нейтралки",
		chn_hex_no_overlap = "Не стакать Hex / стан",
		chn_root_in_hex = "Использовать Root в Hex",
		chn_linken_items = "Сбитие Линки",

		-- Updater (puck_pro parity)
		chn_upd_mode = "Режим",
		chn_upd_mode_tip = "Спрашивать: показывает карточку обновления с выбором. Авто: ставит сам в меню. Выкл: только вручную.",
		chn_upd_m_ask = "Спрашивать",
		chn_upd_m_auto = "Авто",
		chn_upd_m_off = "Выкл",
		chn_upd_status_lbl = "v1.3.0",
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
		chn_gear_hog = "Настройки Hand of God",
		chn_hog_ally_hp = "HP% союзника",
		chn_hog_self_hp = "HP% себя",
		chn_hog_proj = "Учитывать летящие тычки/спеллы",
		chn_hog_min_allies = "Мин. союзников для хила",
		chn_hog_purge = "Сейв талантом диспела (25 ур.)",
		chn_hog_mek_first = "Сначала Mek/Greaves рядом",
		chn_df_auto = "Авто Divine Favor (в опасности)",
		chn_gear_df = "Настройки Divine Favor",
		chn_df_hp = "Порог HP Divine Favor %",
		chn_sup_allies = "Сейвить союзников предметами",
		chn_gear_sup = "Пороги предметов",
		chn_sup_heal_hp = "HP% для хила / аур",
		chn_sup_save_hp = "HP% для щитов / Glimmer",
		chn_sup_aoe_min = "Мин. врагов для Pipe / Crimson",
		chn_int_on = "Авто-сбив (Чен + крипы)",
		chn_gear_int = "Настройки сбива",
		chn_int_tp = "Сбивать телепорты",
		chn_int_chan = "Сбивать каналы",
		chn_int_chan_tip = "Сбивает вражеские поддерживаемые способности (Black Hole, Freezing Field, Death Ward, Fiend's Grip, Shackles и др.).",
		chn_int_tools = "Инструменты сбива",
		chn_ks_on = "Авто-киллстил",
		chn_ks_tools = "Инструменты добивания",

		-- Unit Control (аккуратное меню, детали внутри шестерёнок)
		chn_uc_guard = "Чистое выделение",
		chn_uc_guard_tip = "Убирает ведомых крипов из выделения, когда выбран Чен.",
		chn_gear_uc = "Бюджет приказов",
		chn_uc_block_clicks = "Игнорировать мои клики по крипам",
		chn_uc_block_clicks_tip = "Гасит ручные приказы, отданные строго ведомым крипам.",
		chn_uc_rate = "Темп приказов (в сек)",
		chn_uc_rate_tip = "Общий бюджет приказов с учётом тиков Humanizer.",
		chn_uc_fight = "Бить вместе с Ченом",
		chn_gear_fight = "Настройки боя",
		chn_uc_focus = "Приоритет фокуса",
		chn_uc_foc_hero = "Цель героя",
		chn_uc_foc_low = "Меньше HP",
		chn_uc_foc_near = "Ближайший",
		chn_uc_fight_rad = "Радиус боя",
		chn_uc_mytarget = "Бить мою цель",
		chn_uc_mytarget_tip = "Крипы подхватывают всё, что атакует Чен (включая крипов и нейтралов).",
		chn_uc_follow = "Строй вокруг Чена",
		chn_gear_follow = "Настройки строя",
		chn_uc_spread = "Разброс строя",
		chn_uc_spells = "Жать способности крипов",
		chn_gear_spells = "Настройки спеллов",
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

		-- Holy Persuasion
		chn_pers_auto = "Авто Holy Persuasion",
		chn_pers_mode = "Режим приручения",
		chn_pm_off = "Выкл",
		chn_pm_prio = "Только приоритетные",
		chn_pm_fill = "Заполнять и улучшать",
		chn_pers_list = "Приоритет крипов",
		chn_pers_recall = "Безопасный отзыв крипов",
		chn_pers_recall_tip = "Автоматически применяет Holy Persuasion на Чена, чтобы телепортировать прирученного крипа к себе, если у него мало HP, он далеко (>700), рядом угроза (вражеские герои, крипы, нейтралы или вышка), а возле Чена нет врагов (в радиусе 600).",
		chn_gear_recall = "Настройки отзыва",
		chn_pers_recall_hp = "Отзывать при HP% крипа",
		chn_pers_recall_hp_tip = "Порог здоровья крипа, при котором он будет отозван к Чену.",
		chn_toast_recall = "Отзыв крипа",

		-- HUD и Индикаторы (Дополнительные настройки)
		chn_ui_style = "Стиль интерфейса",
		chn_st_min = "Минимал",
		chn_st_cls = "Классик",
		chn_st_glow = "Неон",
		chn_st_cyb = "Кибер",
		chn_hide_menu = "Скрывать HUD в меню",
		chn_ctrl_drag = "Тянуть HUD с Ctrl",
		chn_toasts = "Уведомления (ЛКМ — камера)",
		chn_pnl_on = "Показывать панель юнитов",
		chn_gear_pnl = "Настройки панели",
		chn_pnl_compact = "Компактные строки",
		chn_vis_on = "Визуалы в мире",
		chn_vis_camps = "Линии стака / фарма",
		chn_vis_ranges = "Радиус Penitence",
		chn_vis_hog = "Плашка Hand of God",
		chn_inv_badges = "Бейджи ВКЛ/ВЫКЛ в инвентаре",
		chn_badge_on = "ВКЛ",
		chn_badge_off = "ВЫКЛ",

		-- HUD Strings
		chn_pnl_title = "ЮНИТЫ ЧЕНА",
		chn_pnl_all = "ВСЕ",
		chn_pnl_fol = "Строй",
		chn_pnl_psh = "Пуш",
		chn_pnl_max = "Макс",
		chn_pnl_stk = "Стак",
		chn_pnl_frm = "Фарм",
		chn_pnl_empty = "Нет подконтрольных юнитов",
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

		-- Arc Pro HUD, Панель клавиш, Кольца, Профили и Буфер логов (v1.3.0)
		chn_group_cfg = "Профили и Логи",
		chn_hud_hints = "Подсказки при наведении",
		chn_hud_hints_tip = "Показывает подсказку через 0,45 с при наведении на элементы HUD.",
		chn_hud_edit = "Расставить панели",
		chn_hud_edit_tip = "Двигайте панели вне меню или задайте координаты X/Y в %.",
		chn_gear_place = "Позиции панелей",
		chn_hud_px = "Панель юнитов X",
		chn_hud_py = "Панель юнитов Y",
		chn_hud_bx = "Панель клавиш X",
		chn_hud_by = "Панель клавиш Y",
		chn_kb_panel = "Панель клавиш",
		chn_gear_kb = "Настройки панели клавиш",
		chn_kb_only_active = "Только активные",
		chn_kb_spells = "Клавиши способностей Dota 2",
		chn_kb_umbrella = "Клавиши Umbrella",
		chn_kb_icons = "Иконки действий",
		chn_kb_modes = "Режимы клавиш",
		chn_kb_scale = "Масштаб",
		chn_kb_hdr = "КЛАВИШИ",
		chn_kb_empty = "Нет назначенных клавиш",
		chn_kb_more = "ещё %d",
		chn_kb_sec_chen = "CHEN PRO",
		chn_kb_sec_spells = "DOTA 2",
		chn_kb_sec_umb = "UMBRELLA",
		chn_kb_m_hold = "Держать",
		chn_kb_m_toggle = "Вкл/выкл",
		chn_k_combo = "Комбо",
		chn_k_harass = "Харасс",
		chn_kb_u_aggro = "Агр крипов",
		chn_kb_u_deaggro = "Деагр крипов",
		chn_kb_u_block = "Блок крипов",
		chn_kb_u_lasthit = "Ластхит хелпер",
		chn_kb_u_stack = "Авто-стак",
		chn_kb_u_dodger = "Панель доджера",
		chn_kb_u_ks = "Панель Килл-стилера",
		chn_hint_drag = "Зажмите ЛКМ для переноса",
		chn_hint_ctrl = "Ctrl + ЛКМ для переноса",
		chn_hint_close = "Скрыть панель юнитов",
		chn_hint_resize = "Тяните угол для размера",
		chn_hint_all = "Применить ко всем юнитам",
		chn_hint_unit = "Задать режим юниту",
		chn_hint_hold = "Работает при удержании",
		chn_hint_toggle = "Нажатие переключает",
		chn_hint_spell = "Клавиша из настроек Dota 2",
		chn_vis_ring_fx = "Эффект радиуса",
		chn_rfx_thin = "Тонкая линия",
		chn_rfx_glow = "Свечение",
		chn_rfx_dash = "Пунктир",
		chn_rfx_dbl = "Двойное",
		chn_rfx_part = "Выделение",
		chn_rfx_n0 = "Сплошная",
		chn_rfx_n1 = "Сияние",
		chn_rfx_n2 = "Точки",
		chn_rfx_n3 = "Затухание",
		chn_rfx_n4 = "Перелив",
		chn_rfx_n5 = "Пыль",
		chn_rfx_n6 = "Туман",
		chn_rfx_n7 = "Классика",
		chn_cfg_profile = "Профиль",
		chn_pre_std = "Стандарт",
		chn_cfg_load = "Загрузить профиль",
		chn_cfg_save = "Сохранить в выбранный",
		chn_cfg_name = "Имя нового профиля",
		chn_cfg_save_as = "Сохранить как новый",
		chn_cfg_delete = "Удалить профиль",
		chn_cfg_reset = "Сброс на Стандарт",
		chn_cfg_status_lbl = "Готово",
		chn_cfg_code = "Код профиля (CHP1)",
		chn_cfg_export = "Экспорт кода",
		chn_cfg_import = "Импорт кода",
		chn_cfg_st_loaded = "Загружен: %s",
		chn_cfg_st_saved = "Сохранён: %s",
		chn_cfg_st_deleted = "Удалён: %s",
		chn_cfg_st_protected = "Встроенный пресет защищён",
		chn_cfg_st_bad_name = "Введите корректное имя",
		chn_cfg_st_exported = "Экспортирован (%d симв.)",
		chn_cfg_st_imported = "Импортирован: %s",
		chn_cfg_st_bad_code = "Неверный или битый код",
		chn_cfg_st_write_fail = "Ошибка записи профиля",
		chn_dbg_dump = "Сохранить журнал",
		chn_dbg_dump_tip = "Сохраняет до 500 последних событий в scripts/chen_pro_debug.log.",
		chn_dump_empty = "Буфер журнала пуст",
		chn_dump_saved = "Сохранено: chen_pro_debug.log",
		chn_dump_fail = "Ошибка записи журнала",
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
	VERSION = "v1.3.0",
	DUP_GUARD_MIN_VER = { 1, 3, 0 },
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
	SLOTS = 8,
	MY_TARGET_RANGE = 1600,
	FOUNTAIN_RAD = Vector(-7150, -6600, 392),
	FOUNTAIN_DIRE = Vector(7150, 6600, 392),
	CHANGELOG = {
		ru = {
			"Адаптивная контрастная палитра (под светлую/тёмную тему Umbrella), кэш TextSize, точная UTF-8 обрезка, пропорциональные иконки и плавные анимации HUD (smoothstep, сглаженные HP-бары, fade появления)",
			"Панель «ЮНИТЫ ЧЕНА» и новая опциональная «Панель клавиш» (бинды Chen Pro, клавиши Dota 2, Umbrella) работают прямо при открытом меню вне его окна + режим «Расставить панели» (X/Y в % с отложенной записью) и отложенные подсказки при наведении (0,45 с)",
			"13 стилей колец на карте (кэш геометрии + обрезка за экраном) и анти-перекрытие плашек/таймеров по спирали",
			"Профили и экспорт/импорт CHP1 (с CRC16 и списками MultiSelect) + кольцевой буфер логов на 500 строк с дампом в scripts/chen_pro_debug.log",
		},
		en = {
			"Adaptive WCAG contrast palette (light/dark Umbrella themes), cached TextSize, accurate UTF-8 fit_text, aspect-preserving icons, and smooth HUD animations (smoothstep, damped HP bars, fade-in/out)",
			"Chen Units panel and optional Hotkey Panel (Chen Pro binds, Dota 2 spell keys, Umbrella shortcuts) now work outside the open menu window + Arrange panels (X/Y % with deferred DB writes) and 0.45s hover hints",
			"13 world ring styles (cached geometry + screen clipping) and spiral anti-overlap placement for world labels/timers",
			"Profiles & CHP1 export/import (CRC16 + MultiSelect lists) + 500-entry ring log buffer dumping to scripts/chen_pro_debug.log",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.3.0",
			ru = {
				"Крупный апгрейд из arc_pro: контрастная палитра, анимации, панель клавиш, хоткеи Dota 2, работа при открытом меню, 13 стилей колец, анти-перекрытие меток, профили CHP1 и дамп логов",
			},
			en = {
				"Major arc_pro upgrade: contrast palette, smooth animations, hotkey panel, Dota 2 spell keys, open-menu drag, 13 ring styles, anti-overlap labels, CHP1 profiles, and log buffer dump",
			},
		},
		{
			ver = "v1.2.3",
			ru = {
				"Плавное перетягивание в OnDraw + защита от случайных кликов по кнопкам",
			},
			en = {
				"Smooth OnDraw dragging + drag-threshold click protection on buttons",
			},
		},
		{
			ver = "v1.2.2",
			ru = {
				"Фикс наложения строк + полный редизайн панели «ЮНИТЫ ЧЕНА»",
			},
			en = {
				"Fixed row overlap + full redesign of Chen Units panel",
			},
		},
		{
			ver = "v1.2.1",
			ru = {
				"Растягиваемая панель юнитов + полные читаемые названия действий",
			},
			en = {
				"Resizable Unit Panel + full readable action labels",
			},
		},
		{
			ver = "v1.2.0",
			ru = {
				"Крипы подбегают и сбивают TP/каналы рядом (до 1100 ед., с проверкой успевания)",
			},
			en = {
				"Creeps sprint to cancel nearby TPs/channels (up to 1100u with arrival-time check)",
			},
		},
		{
			ver = "v1.1.9",
			ru = {
				"Добавлены спеллы крипов в «Инструменты сбива» + фикс обрезки «Авто-киллстил»",
			},
			en = {
				"Added creep interrupt spells to Interrupt tools + shortened Auto killsteal label",
			},
		},
		{
			ver = "v1.1.8",
			ru = {
				"Поднята метка урона Martyrdom над врагом (+42 пкс)",
			},
			en = {
				"Raised Martyrdom damage label clearance (+42px)",
			},
		},
		{
			ver = "v1.1.7",
			ru = {
				"Удалён бинд «Фиксировать / отменить цепочку»",
			},
			en = {
				"Removed Lock / cancel chain key bind",
			},
		},
		{
			ver = "v1.1.6",
			ru = {
				"Фикс бинда «Фиксировать / отменить цепочку» (IsPressed, поиск цели, PlayerID, уведомления и метка ФИКС)",
			},
			en = {
				"Fixed Lock / cancel chain key bind (IsPressed, cursor target, PlayerID, toasts, LOCK badge)",
			},
		},
		{
			ver = "v1.1.5",
			ru = {
				"Возвращён бинд «Фиксировать / отменить цепочку»",
			},
			en = {
				"Restored Lock / cancel chain key bind",
			},
		},
		{
			ver = "v1.1.4",
			ru = {
				"Фикс «Безопасный отзыв крипов» + подробные подсказки",
			},
			en = {
				"Fixed Safe auto-recall + added tooltips",
			},
		},
		{
			ver = "v1.1.3",
			ru = {
				"Фикс отображения уведомлений: имена крипов, выравнивание иконок, цвет и защита от дублей",
			},
			en = {
				"Fixed toast display: pretty creep names, icon alignment, accent color, and dedup",
			},
		},
		{
			ver = "v1.1.2",
			ru = {
				"Удалён бинд «Фиксировать / отменить цепочку»",
			},
			en = {
				"Removed Lock / cancel chain key bind",
			},
		},
		{
			ver = "v1.1.1",
			ru = {
				"Убрана подпись (7.42a) в разделе Фанатик / Martyrdom",
			},
			en = {
				"Removed (7.42a) label in Zealot / Martyrdom section",
			},
		},
		{
			ver = "v1.1.0",
			ru = {
				"4-вкладочное меню: Основные (+Holy Persuasion), Сейвы, Панели (+Индикаторы), Дополнительно; управление юнитами только через панель",
			},
			en = {
				"4-tab menu: Main (+Holy Persuasion), Saves, Panels (+Indicators), Additional; unit modes controlled via Unit Panel only",
			},
		},
		{
			ver = "v1.0.9",
			ru = {
				"Исправлен кайт на 100% дистанции: нет перелёта за радиус атаки и бега туда-обратно",
			},
			en = {
				"Fixed kiting at 100% distance: no overshoot past attack range or ping-pong loop",
			},
		},
		{
			ver = "v1.0.8",
			ru = {
				"Плавный Hit & Run и кайт с синхронизацией OnProjectile, без спама приказов и отмены тычек",
				"Исправлен режим «К цели» + добавлены проверки проходимости GridNav",
			},
			en = {
				"Smooth OnProjectile-synced Hit & Run and kiting with zero order spam or cancelled swings",
				"Fixed To Target mode and added GridNav traversability checks",
			},
		},
		{
			ver = "v1.0.7",
			ru = {
				"Удалён статус-бар и прилипание к краю; панель юнитов работает независимо",
			},
			en = {
				"Removed Status Bar and edge dock; Unit Control Panel works standalone",
			},
		},
		{
			ver = "v1.0.6",
			ru = {
				"Фикс локализации заголовков Gear-окон и подписей в панели «Настройки предметов»",
				"Укорочены длинные подписи для защиты от обрезания текста",
			},
			en = {
				"Fixed Gear popup titles and Item Settings row label localization",
				"Shortened long labels to prevent UI text clipping",
			},
		},
		{
			ver = "v1.0.5",
			ru = {
				"4-строчная панель «Настройки предметов» (73 предмета в 5 категориях, пороги командных предметов, условия, сбитие Линки на 19 слотов)",
				"Развёрнутый «Приоритет крипов» (21 крип, возвращены Ghost, Ancient Frog, Warpine Raider)",
			},
			en = {
				"4-row Item Settings panel (73 items in 5 categories, team item sliders, conditions, 19-slot Linken Breaker)",
				"Expanded Creep Priority list (21 creeps, restored Ghost, Ancient Frog, Warpine Raider)",
			},
		},
		{
			ver = "v1.0.4",
			ru = {
				"5-вкладочная структура меню: Основные, Сейвы, Юниты, Панели, Дополнительно",
				"Компактная панель «Предметы» (свёрнутые списки как в invoker_pro.lua), перенос Сбива/Киллстила, Holy Persuasion и Контроллера крипов",
			},
			en = {
				"5-tab menu layout: Main, Saves, Units, Panels, Additional",
				"Compact invoker_pro.lua-style Items panel (collapsed lists), relocated Interrupt/KS, Holy Persuasion, and Creep Controller",
			},
		},
		{
			ver = "v1.0.3",
			ru = {
				"Исправлено стакание кемпов (точки вне бокса + wait/aggro/pull) и мгновенное переключение всех юнитов на Пуш",
				"Полноценная вкладка «Дополнительно» как в invoker_pro.lua; удалён ручной призыв под курсором",
			},
			en = {
				"Fixed camp stacking (outside-box wait/aggro/pull) and instant switching to Push for all units",
				"Full invoker_pro.lua-style Additional Settings tab; removed manual cursor persuade bind",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Фикс краша load_camps (userdata), фикс панели юнитов и HUD",
				"Удалены профили, карта леса и лишние режимы; чистый раздел «Дополнительно» как в invoker_pro.lua",
			},
			en = {
				"Fixed load_camps userdata crash, Unit Panel UTF-8 truncation, and Status HUD",
				"Removed profiles, jungle map, and extra modes; invoker_pro.lua-style Additional Settings",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"Начальный релиз Chen Pro v1.0.1 (патч 7.42a / Umbrella API v2.0)",
			},
			en = {
				"Initial release of Chen Pro v1.0.1 (Patch 7.42a / Umbrella API v2.0)",
			},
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
		-- Important
		bkb = { name = "item_black_king_bar", menu = "item_black_king_bar", icon = "panorama/images/items/black_king_bar_png.vtex_c", range = 0, target = "none", def = false },
		hex = { name = "item_sheepstick", menu = "item_sheepstick", icon = "panorama/images/items/sheepstick_png.vtex_c", range = 800, target = "unit", int = true, linken = true },
		nullifier = { name = "item_nullifier", menu = "item_nullifier", icon = "panorama/images/items/nullifier_png.vtex_c", range = 900, target = "unit", linken = true },
		abyssal = { name = "item_abyssal_blade", menu = "item_abyssal_blade", icon = "panorama/images/items/abyssal_blade_png.vtex_c", range = 160, target = "unit", int = true, linken = true },
		orchid = { name = "item_orchid", menu = "item_orchid", icon = "panorama/images/items/orchid_png.vtex_c", range = 900, target = "unit", linken = true },
		bloodthorn = { name = "item_bloodthorn", menu = "item_bloodthorn", icon = "panorama/images/items/bloodthorn_png.vtex_c", range = 900, target = "unit", linken = true },
		blink = { name = "item_blink", aliases = { "item_arcane_blink", "item_swift_blink", "item_overwhelming_blink", "item_blink" }, menu = "item_blink", icon = "panorama/images/items/blink_png.vtex_c", range = 1200, target = "pos", def = false },
		refresher = { name = "item_refresher", aliases = { "item_refresher", "item_refresher_shard" }, menu = "item_refresher", icon = "panorama/images/items/refresher_png.vtex_c", range = 0, target = "none", def = false },
		-- Semi-important
		atos = { name = "item_rod_of_atos", menu = "item_rod_of_atos", icon = "panorama/images/items/rod_of_atos_png.vtex_c", range = 1100, target = "unit", linken = true },
		gungnir = { name = "item_gungir", menu = "item_gungir", icon = "panorama/images/items/gungir_png.vtex_c", range = 1100, target = "pos" },
		halberd = { name = "item_heavens_halberd", menu = "item_heavens_halberd", icon = "panorama/images/items/heavens_halberd_png.vtex_c", range = 500, target = "unit", linken = true },
		harpoon = { name = "item_harpoon", menu = "item_harpoon", icon = "panorama/images/items/harpoon_png.vtex_c", range = 700, target = "unit", linken = true },
		diffusal = { name = "item_diffusal_blade", menu = "item_diffusal_blade", icon = "panorama/images/items/diffusal_blade_png.vtex_c", range = 600, target = "unit", linken = true },
		disperser = { name = "item_disperser", menu = "item_disperser", icon = "panorama/images/items/disperser_png.vtex_c", range = 600, target = "unit", linken = true },
		ethereal = { name = "item_ethereal_blade", menu = "item_ethereal_blade", icon = "panorama/images/items/ethereal_blade_png.vtex_c", range = 800, target = "unit", linken = true },
		dagon = { name = "item_dagon_5", aliases = { "item_dagon", "item_dagon_2", "item_dagon_3", "item_dagon_4", "item_dagon_5" }, menu = "item_dagon_5", icon = "panorama/images/items/dagon_5_png.vtex_c", range = 700, target = "unit", ks = true, linken = true },
		shiva = { name = "item_shivas_guard", menu = "item_shivas_guard", icon = "panorama/images/items/shivas_guard_png.vtex_c", range = 900, target = "none" },
		veil = { name = "item_veil_of_discord", menu = "item_veil_of_discord", icon = "panorama/images/items/veil_of_discord_png.vtex_c", range = 1000, target = "pos" },
		hurricane_pike = { name = "item_hurricane_pike", menu = "item_hurricane_pike", icon = "panorama/images/items/hurricane_pike_png.vtex_c", range = 650, target = "unit", linken = true },
		force = { name = "item_force_staff", menu = "item_force_staff", icon = "panorama/images/items/force_staff_png.vtex_c", range = 750, target = "unit", linken = true },
		-- Other
		eul = { name = "item_cyclone", menu = "item_cyclone", icon = "panorama/images/items/cyclone_png.vtex_c", range = 550, target = "unit", int = true, linken = true },
		wind_waker = { name = "item_wind_waker", menu = "item_wind_waker", icon = "panorama/images/items/wind_waker_png.vtex_c", range = 550, target = "unit", int = true, save = true, linken = true },
		vessel = { name = "item_spirit_vessel", menu = "item_spirit_vessel", icon = "panorama/images/items/spirit_vessel_png.vtex_c", range = 950, target = "unit" },
		urn = { name = "item_urn_of_shadows", menu = "item_urn_of_shadows", icon = "panorama/images/items/urn_of_shadows_png.vtex_c", range = 950, target = "unit" },
		essence_distiller = { name = "item_essence_distiller", menu = "item_essence_distiller", icon = "panorama/images/items/essence_distiller_png.vtex_c", range = 850, target = "unit" },
		crellas_crozier = { name = "item_crellas_crozier", menu = "item_crellas_crozier", icon = "panorama/images/items/crellas_crozier_png.vtex_c", range = 850, target = "none" },
		bloodslinger = { name = "item_bloodslinger", menu = "item_bloodslinger", icon = "panorama/images/items/bloodslinger_png.vtex_c", range = 1200, target = "pos" },
		blood_grenade = { name = "item_blood_grenade", menu = "item_blood_grenade", icon = "panorama/images/items/blood_grenade_png.vtex_c", range = 900, target = "pos" },
		meteor_hammer = { name = "item_meteor_hammer", menu = "item_meteor_hammer", icon = "panorama/images/items/meteor_hammer_png.vtex_c", range = 600, target = "pos", def = false },
		starforge = { name = "item_starforge", menu = "item_starforge", icon = "panorama/images/items/starforge_png.vtex_c", range = 600, target = "pos", def = false },
		skypiercer = { name = "item_skypiercer", menu = "item_skypiercer", icon = "panorama/images/items/skypiercer_png.vtex_c", range = 500, target = "unit", linken = true },
		caduceus = { name = "item_caduceus", menu = "item_caduceus", icon = "panorama/images/items/caduceus_png.vtex_c", range = 850, target = "unit", linken = true },
		bloodstone = { name = "item_bloodstone", menu = "item_bloodstone", icon = "panorama/images/items/bloodstone_png.vtex_c", range = 0, target = "none", def = false },
		blade_mail = { name = "item_blade_mail", menu = "item_blade_mail", icon = "panorama/images/items/blade_mail_png.vtex_c", range = 0, target = "none", def = false },
		manta = { name = "item_manta", menu = "item_manta", icon = "panorama/images/items/manta_png.vtex_c", range = 0, target = "none", def = false },
		mjollnir = { name = "item_mjollnir", menu = "item_mjollnir", icon = "panorama/images/items/mjollnir_png.vtex_c", range = 900, target = "ally", def = false },
		ghost = { name = "item_ghost", menu = "item_ghost", icon = "panorama/images/items/ghost_png.vtex_c", range = 0, target = "none", def = false },
		-- Additional (support / aura / utility / consumables)
		greaves = { name = "item_guardian_greaves", menu = "item_guardian_greaves", icon = "panorama/images/items/guardian_greaves_png.vtex_c", range = 1200, target = "none", heal = true, team = "team_greaves_n" },
		mekansm = { name = "item_mekansm", menu = "item_mekansm", icon = "panorama/images/items/mekansm_png.vtex_c", range = 1200, target = "none", heal = true, team = "team_mek_n" },
		locket = { name = "item_holy_locket", menu = "item_holy_locket", icon = "panorama/images/items/holy_locket_png.vtex_c", range = 500, target = "ally", heal = true },
		glimmer = { name = "item_glimmer_cape", menu = "item_glimmer_cape", icon = "panorama/images/items/glimmer_cape_png.vtex_c", range = 600, target = "ally", save = true },
		lotus = { name = "item_lotus_orb", menu = "item_lotus_orb", icon = "panorama/images/items/lotus_orb_png.vtex_c", range = 900, target = "ally", save = true },
		solar_crest = { name = "item_solar_crest", menu = "item_solar_crest", icon = "panorama/images/items/solar_crest_png.vtex_c", range = 1000, target = "ally", save = true },
		pavise = { name = "item_pavise", menu = "item_pavise", icon = "panorama/images/items/pavise_png.vtex_c", range = 1000, target = "ally", save = true },
		pipe = { name = "item_pipe", menu = "item_pipe", icon = "panorama/images/items/pipe_png.vtex_c", range = 1200, target = "none", aoe = true, team = "team_pipe_n" },
		crimson = { name = "item_crimson_guard", menu = "item_crimson_guard", icon = "panorama/images/items/crimson_guard_png.vtex_c", range = 1200, target = "none", aoe = true, team = "team_crimson_n" },
		drum = { name = "item_ancient_janggo", menu = "item_ancient_janggo", icon = "panorama/images/items/ancient_janggo_png.vtex_c", range = 1200, target = "none", team = "team_drum_n" },
		bearing = { name = "item_boots_of_bearing", menu = "item_boots_of_bearing", icon = "panorama/images/items/boots_of_bearing_png.vtex_c", range = 1200, target = "none", team = "team_bearing_n" },
		soul_ring = { name = "item_soul_ring", menu = "item_soul_ring", icon = "panorama/images/items/soul_ring_png.vtex_c", range = 0, target = "none" },
		phase_boots = { name = "item_phase_boots", menu = "item_phase_boots", icon = "panorama/images/items/phase_boots_png.vtex_c", range = 0, target = "none" },
		wand = { name = "item_magic_wand", aliases = { "item_magic_stick", "item_magic_wand" }, menu = "item_magic_wand", icon = "panorama/images/items/magic_wand_png.vtex_c", range = 0, target = "none" },
		faerie = { name = "item_faerie_fire", menu = "item_faerie_fire", icon = "panorama/images/items/faerie_fire_png.vtex_c", range = 0, target = "none" },
		-- Neutral Items (verified 7.42a/7.38+)
		n_jidi = { name = "item_jidi_pollen_bag", menu = "item_jidi_pollen_bag", icon = "panorama/images/items/jidi_pollen_bag_png.vtex_c", range = 850, target = "none", neutral = true },
		n_crip = { name = "item_crippling_crossbow", menu = "item_crippling_crossbow", icon = "panorama/images/items/crippling_crossbow_png.vtex_c", range = 700, target = "unit", neutral = true },
		n_fallen = { name = "item_fallen_sky", menu = "item_fallen_sky", icon = "panorama/images/items/fallen_sky_png.vtex_c", range = 1200, target = "pos", neutral = true, def = false },
		n_brick = { name = "item_brick", menu = "item_brick", icon = "panorama/images/items/brick_png.vtex_c", range = 600, target = "unit", neutral = true },
		n_heavy = { name = "item_heavy_blade", menu = "item_heavy_blade", icon = "panorama/images/items/heavy_blade_png.vtex_c", range = 700, target = "pos", neutral = true },
		n_demon = { name = "item_demonicon", menu = "item_demonicon", icon = "panorama/images/items/demonicon_png.vtex_c", range = 900, target = "none", neutral = true },
		n_rift = { name = "item_riftshadow_prism", menu = "item_riftshadow_prism", icon = "panorama/images/items/riftshadow_prism_png.vtex_c", range = 900, target = "none", neutral = true },
		n_kobold = { name = "item_kobold_cup", menu = "item_kobold_cup", icon = "panorama/images/items/kobold_cup_png.vtex_c", range = 1000, target = "none", neutral = true },
		n_ash = { name = "item_ash_legion_shield", menu = "item_ash_legion_shield", icon = "panorama/images/items/ash_legion_shield_png.vtex_c", range = 800, target = "none", neutral = true, save = true },
		n_seeds = { name = "item_seeds_of_serenity", menu = "item_seeds_of_serenity", icon = "panorama/images/items/seeds_of_serenity_png.vtex_c", range = 350, target = "pos", neutral = true, heal = true },
		n_polly = { name = "item_polliwog_charm", menu = "item_polliwog_charm", icon = "panorama/images/items/polliwog_charm_png.vtex_c", range = 1000, target = "ally", neutral = true, heal = true },
		n_safety = { name = "item_safety_bubble", menu = "item_safety_bubble", icon = "panorama/images/items/safety_bubble_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_ess = { name = "item_essence_ring", menu = "item_essence_ring", icon = "panorama/images/items/essence_ring_png.vtex_c", range = 0, target = "none", neutral = true, heal = true },
		n_mana = { name = "item_mana_draught", menu = "item_mana_draught", icon = "panorama/images/items/mana_draught_png.vtex_c", range = 0, target = "none", neutral = true },
		n_mino = { name = "item_minotaur_horn", menu = "item_minotaur_horn", icon = "panorama/images/items/minotaur_horn_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_psychic = { name = "item_psychic_headband", menu = "item_psychic_headband", icon = "panorama/images/items/psychic_headband_png.vtex_c", range = 650, target = "unit", neutral = true },
		n_idol = { name = "item_idol_of_screeauk", menu = "item_idol_of_screeauk", icon = "panorama/images/items/idol_of_screeauk_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_mandible = { name = "item_metamorphic_mandible", menu = "item_metamorphic_mandible", icon = "panorama/images/items/metamorphic_mandible_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_flicker = { name = "item_flicker", menu = "item_flicker", icon = "panorama/images/items/flicker_png.vtex_c", range = 0, target = "none", neutral = true, save = true, def = false },
		n_asc = { name = "item_ascetic_cap", menu = "item_ascetic_cap", icon = "panorama/images/items/ascetic_cap_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
		n_dazz = { name = "item_dandelion_amulet", menu = "item_dandelion_amulet", icon = "panorama/images/items/dandelion_amulet_png.vtex_c", range = 0, target = "none", neutral = true, save = true },
	},
	ITEMS_IMP = { "bkb", "hex", "nullifier", "abyssal", "orchid", "bloodthorn", "blink", "refresher" },
	ITEMS_SEMI = { "atos", "gungnir", "halberd", "harpoon", "diffusal", "disperser", "ethereal", "dagon", "shiva", "veil", "hurricane_pike", "force" },
	ITEMS_OTHER = { "eul", "wind_waker", "vessel", "urn", "essence_distiller", "crellas_crozier", "bloodslinger", "blood_grenade", "meteor_hammer", "starforge", "skypiercer", "caduceus", "bloodstone", "blade_mail", "manta", "mjollnir", "ghost" },
	ITEMS_ADD = { "greaves", "mekansm", "locket", "glimmer", "lotus", "solar_crest", "pavise", "pipe", "crimson", "drum", "bearing", "soul_ring", "phase_boots", "wand", "faerie" },
	ITEMS_NEU = { "n_jidi", "n_crip", "n_fallen", "n_brick", "n_heavy", "n_demon", "n_rift", "n_kobold", "n_ash", "n_seeds", "n_polly", "n_safety", "n_ess", "n_mana", "n_mino", "n_psychic", "n_idol", "n_mandible", "n_flicker", "n_asc", "n_dazz" },
	OFF_ITEMS = {
		"hex", "abyssal", "bloodthorn", "orchid", "nullifier", "shiva", "veil",
		"ethereal", "dagon", "gungnir", "atos", "eul", "wind_waker",
		"vessel", "urn", "essence_distiller", "crellas_crozier", "bloodslinger", "blood_grenade",
		"meteor_hammer", "starforge", "skypiercer", "caduceus", "diffusal", "disperser",
		"halberd", "harpoon", "hurricane_pike", "drum", "bearing", "soul_ring", "phase_boots",
		"bkb", "blink", "bloodstone", "blade_mail", "manta", "mjollnir", "ghost", "refresher",
	},
	SUP_ITEMS = { "greaves", "mekansm", "locket", "glimmer", "lotus", "solar_crest", "pavise", "pipe", "crimson", "wind_waker" },
	LINKEN_ITEMS = {
		"force", "hurricane_pike", "caduceus", "atos", "eul", "wind_waker",
		"nullifier", "diffusal", "disperser", "halberd", "harpoon", "skypiercer",
		"orchid", "bloodthorn", "abyssal", "ethereal", "dagon", "hex",
	},
	INT_ITEMS = { "hex", "eul", "wind_waker", "abyssal" },
	KS_ITEMS = { "dagon" },
	NEU_OFF = { "n_jidi", "n_crip", "n_fallen", "n_brick", "n_heavy", "n_demon", "n_rift", "n_kobold", "n_psychic" },
	NEU_DEF = { "n_ash", "n_seeds", "n_polly", "n_safety", "n_ess", "n_mana", "n_mino", "n_idol", "n_mandible", "n_flicker", "n_asc", "n_dazz" },
	USE_IN_STUN_ITEMS = { "orchid", "bloodthorn", "hex", "nullifier" },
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
	INT_CREEP_LIST = {
		{ name = "centaur_khan_war_stomp", icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c" },
		{ name = "mud_golem_hurl_boulder", icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c" },
		{ name = "ogre_bruiser_ogre_smash", icon = "panorama/images/spellicons/ogre_bruiser_ogre_smash_png.vtex_c" },
		{ name = "enraged_wildkin_hurricane", icon = "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c" },
		{ name = "enraged_wildkin_tornado", icon = "panorama/images/spellicons/enraged_wildkin_tornado_png.vtex_c" },
		{ name = "spawnlord_master_stomp", icon = "panorama/images/spellicons/spawnlord_master_stomp_png.vtex_c" },
		{ name = "dark_troll_warlord_ensnare", icon = "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c", tp_only = true },
		{ name = "spawnlord_master_freeze", icon = "panorama/images/spellicons/spawnlord_master_freeze_png.vtex_c", tp_only = true },
	},
	INT_CREEP_SPELLS = {
		centaur_khan_war_stomp = true,
		mud_golem_hurl_boulder = true,
		mud_golem_hurl_big_boulder = true,
		ogre_bruiser_ogre_smash = true,
		spawnlord_master_stomp = true,
		spawnlord_master_freeze = true,
		dark_troll_warlord_ensnare = true,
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
		{ unit = "npc_dota_neutral_ghost", menu = "ghost", lvl = 3, anc = false, icon = "panorama/images/spellicons/ghost_frost_attack_png.vtex_c" },
		{ unit = "npc_dota_neutral_ancient_frog", menu = "ancient_frog", lvl = 5, anc = false, icon = "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c" },
		{ unit = "npc_dota_neutral_warpine_raider", menu = "warpine_raider", lvl = 5, anc = false, icon = "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c" },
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
	last_recall_t = 0,
	last_zealot_t = 0,
	last_int_t = 0,
	last_ks_t = 0,
	last_wand_t = 0,
	last_sup_t = 0,
	last_cast_t = 0,
	last_atk_at = 0,
	last_atk_launch_at = 0,
	last_atk_target = nil,
	last_move_at = 0,
	last_move_pos = nil,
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
	unit_mode = {}, -- per-unit override: "follow"|"push"|"push_max"|"stack"|"farm"
	unit_camp = {},
	stack_st = {},  -- per-unit 3-phase stack FSM: { camp_id, min, phase, aggro_at }
	int_chase = {}, -- per-unit sprint-to-cancel-TP lock: { target, until_t }
	force_mode_tick = false,
	combo_locked = nil,
	mode = nil,     -- global mode: "push"|"push_max"|"stack"|"farm"|nil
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
	-- Jungle Camps (for Auto-Stack / Auto-Farm)
	camps = {},
	camps_loaded = false,
	camp_cleared = {},
	last_min = -1,
	enemies = {},
	allies = {},
	projs = {},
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
	-- Debug Ring Buffer & Profiles
	dbg = {
		buf = {},
		head = 0,
		count = 0,
		last_msg = nil,
		last_at = 0,
	},
	dump_message = nil,
	cfg = {
		loaded = false,
		applying = false,
		user_map = {},
		names = {},
	},
	-- HUD / Toasts / Drag
	toasts = {},
	hud = {
		pnl_pos = { x = 22, y = 260 },
		pnl_w = 560,
		pnl_row_h = 40,
		pnl_rect = nil,
		pnl_grip = nil,
		pnl_btns = {},
		pnl_x_percent = nil,
		pnl_y_percent = nil,
		drag_target = nil,
		drag_ox = 0,
		drag_oy = 0,
		pending_btn = nil,
		press_x0 = 0,
		press_y0 = 0,
		press_ox = 0,
		press_oy = 0,
		click_at = 0,
		rs_x0 = 0,
		rs_y0 = 0,
		rs_w0 = 560,
		rs_rh0 = 40,
		rs_min_w = 480,
		rs_rows = 1,
		kb_x = nil,
		kb_y = nil,
		kb_drag = nil,
		kb_rect = nil,
		kb_auto_place = false,
		kb_x_percent = nil,
		kb_y_percent = nil,
		menu_lmb = nil,
		menu_press = nil,
		prefs_loaded = false,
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
	clone_hud_font = nil,
	clone_hud_icons = nil,
	imgs = {},
	tsz_cache = {},
	tsz_count = 0,
	last_cut = nil,
	hud_ratios = {},
	clone_colors = nil,
	pnl_motion = nil,
	kb_motion = nil,
	hint_motion = nil,
	hover_id = nil,
	hover_at = 0,
	pending_axes = nil,
	kb_anim = {},
	kb_visible = {},
	kb_drawn = 0,
	kb_entries = nil,
	kb_entries_at = -999,
	kb_umb_defs = nil,
	kb_umb_cache = nil,
	kb_umb_probed_at = -999,
	kb_lh_cache = nil,
	kb_lh_probed_at = -999,
	spell_keys = nil,
	key_names = nil,
	ring_steps = {},
	ring_edges = {},
	ring_pts = {},
	ring_world = {},
	fx_frame = 0,
	timer_boxes = {},
	timer_count = 0,
	scr_w = 1920,
	scr_h = 1080,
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
}

local H = {}
local Z = {}
local ui = {}

-- ============================================================================
-- Menu Construction (4 tabs; Additional Settings mirrors invoker_pro.lua)
-- ============================================================================
do
	local tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	if tab and tab.Image then
		tab:Image(K.HERO_ICON)
	elseif tab and tab.Icon then
		tab:Icon("\u{f521}")
	end

	local p_main = tab:Create(L("chn_tab_main"))
	local p_saves = tab:Create(L("chn_tab_saves"))
	local p_panels = tab:Create(L("chn_tab_panels"))
	local p_extra = tab:Create(L("chn_tab_extra"))

	-- Tab 1: Main (Core Hero Combat, Zealot/Martyrdom, Holy Persuasion, Item Settings, Interrupt & KS, Auto-Update)
	local g_core = p_main:Create(K.FINGERPRINT_KEY, Enum.GroupSide.Left)
	local g_zealot = p_main:Create("chn_group_zealot", Enum.GroupSide.Left)
	local g_pers = p_main:Create("chn_group_pers", Enum.GroupSide.Left)
	local g_items = p_main:Create("chn_group_items", Enum.GroupSide.Right)
	local g_auto = p_main:Create("chn_group_auto", Enum.GroupSide.Right)
	local g_upd = p_main:Create("chn_group_upd", Enum.GroupSide.Right)

	ui.enable = g_core:Switch("chn_enable", true, "\u{f00c}")
	ui.enable:ToolTip("chn_enable_tip")
	local g_ext = ui.enable:Gear(L("chn_gear_extra"))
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

	ui.z_show = g_zealot:Switch("chn_z_show", true, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_show:ToolTip("chn_z_show_tip")
	local g_z_lbl = ui.z_show:Gear(L("chn_gear_z_lbl"))
	ui.z_ox = g_z_lbl:Slider("chn_z_ox", -250, 250, 0, "%d")
	ui.z_oy = g_z_lbl:Slider("chn_z_oy", -150, 300, 92, "%d")
	ui.z_scale = g_z_lbl:Slider("chn_z_scale", 50, 220, 100, "%d%%")
	ui.z_autokill = g_zealot:Switch("chn_z_autokill", false, "\u{f54c}")
	ui.z_autokill:ToolTip("chn_z_autokill_tip")
	ui.z_resurrect = g_zealot:Switch("chn_z_resurrect", false, "panorama/images/spellicons/chen_zealot_png.vtex_c")
	ui.z_resurrect:ToolTip("chn_z_resurrect_tip")

	local function build_item_list(ids)
		local list = {}
		for _, id in ipairs(ids) do
			local d = K.ITEMS[id]
			if d then list[#list + 1] = { d.menu, d.icon, d.def ~= false } end
		end
		return list
	end
	local team_fmt = L("chn_team_fmt")
	-- 4 compact rows matching invoker_pro / Umbrella style
	local l_item_use = g_items:Label(L("chn_item_use_lbl"), "\u{f009}")
	local g_item_use = l_item_use:Gear(L("chn_gear_item_use"))
	ui.items_imp = g_item_use:MultiSelect("chn_items_imp", build_item_list(K.ITEMS_IMP), true)
	ui.items_imp:DragAllowed(true)
	ui.items_semi = g_item_use:MultiSelect("chn_items_semi", build_item_list(K.ITEMS_SEMI), true)
	ui.items_semi:DragAllowed(true)
	ui.items_other = g_item_use:MultiSelect("chn_items_other", build_item_list(K.ITEMS_OTHER), true)
	ui.items_other:DragAllowed(true)
	ui.items_add = g_item_use:MultiSelect("chn_items_add", build_item_list(K.ITEMS_ADD), true)
	ui.items_add:DragAllowed(true)
	ui.items_neu = g_item_use:MultiSelect("chn_items_neu", build_item_list(K.ITEMS_NEU), true)
	ui.items_neu:DragAllowed(true)
	ui.blink_dist = g_item_use:Slider("chn_blink_dist", 100, 900, 450, "%d")
	ui.blink_dist:Image(K.ITEMS.blink.icon)
	ui.pike_mode = g_item_use:Combo("chn_pike_mode", { "chn_pike_push", "chn_pike_off" }, 0)
	ui.pike_mode:Image(K.ITEMS.hurricane_pike.icon)

	local l_item_team = g_items:Label(L("chn_item_team_lbl"), "\u{f4c2}")
	local g_item_team = l_item_team:Gear(L("chn_gear_team_items"))
	ui.team_greaves_n = g_item_team:Slider("chn_team_greaves", 1, 5, 2, team_fmt)
	ui.team_greaves_n:Image(K.ITEMS.greaves.icon)
	ui.team_mek_n = g_item_team:Slider("chn_team_mek", 1, 5, 2, team_fmt)
	ui.team_mek_n:Image(K.ITEMS.mekansm.icon)
	ui.team_bearing_n = g_item_team:Slider("chn_team_bearing", 1, 5, 2, team_fmt)
	ui.team_bearing_n:Image(K.ITEMS.bearing.icon)
	ui.team_drum_n = g_item_team:Slider("chn_team_drum", 1, 5, 2, team_fmt)
	ui.team_drum_n:Image(K.ITEMS.drum.icon)
	ui.team_pipe_n = g_item_team:Slider("chn_team_pipe", 1, 5, 2, team_fmt)
	ui.team_pipe_n:Image(K.ITEMS.pipe.icon)
	ui.team_crimson_n = g_item_team:Slider("chn_team_crimson", 1, 5, 2, team_fmt)
	ui.team_crimson_n:Image(K.ITEMS.crimson.icon)

	local l_item_cond = g_items:Label(L("chn_item_cond_lbl"), "\u{f1de}")
	local g_item_cond = l_item_cond:Gear(L("chn_gear_item_cond"))
	ui.items_on = g_item_cond:Switch("chn_items_on", true, "\u{f290}")
	ui.bkb_enemies = g_item_cond:Slider("chn_bkb_enemies", 1, 5, 2, "%d")
	ui.bkb_enemies:Image(K.ITEMS.bkb.icon)
	ui.bkb_hp = g_item_cond:Slider("chn_bkb_hp", 10, 90, 45, "%d%%")
	ui.bkb_hp:Image(K.ITEMS.bkb.icon)
	ui.use_in_stun = g_item_cond:MultiSelect("chn_use_in_stun", build_item_list(K.USE_IN_STUN_ITEMS), true)
	ui.use_in_stun:Icon("\u{f556}")
	ui.bloodstone_hp = g_item_cond:Slider("chn_bloodstone_hp", 10, 80, 35, "%d%%")
	ui.bloodstone_hp:Image(K.ITEMS.bloodstone.icon)
	ui.wand_hp = g_item_cond:Slider("chn_wand_hp", 10, 70, 32, "%d%%")
	ui.wand_hp:Image(K.ITEMS.wand.icon)
	ui.soul_ring_hp = g_item_cond:Slider("chn_soul_ring_hp", 15, 85, 30, "%d%%")
	ui.soul_ring_hp:Image(K.ITEMS.soul_ring.icon)
	ui.neu_save_hp = g_item_cond:Slider("chn_neu_save_hp", 15, 85, 45, "%d%%")
	ui.neu_save_hp:Icon("\u{f132}")
	ui.hex_no_overlap = g_item_cond:Switch("chn_hex_no_overlap", true, "\u{f017}")
	ui.root_in_hex = g_item_cond:Switch("chn_root_in_hex", false, K.ITEMS.atos.icon)

	local linken_list = {
		{ K.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
	}
	for _, id in ipairs(K.LINKEN_ITEMS) do
		local d = K.ITEMS[id]
		if d then linken_list[#linken_list + 1] = { d.menu, d.icon, true } end
	end
	ui.linken_items = g_items:MultiSelect("chn_linken_items", linken_list, false)
	ui.linken_items:Image("panorama/images/items/sphere_png.vtex_c")
	ui.linken_items:DragAllowed(true)

	ui.int_on = g_auto:Switch("chn_int_on", true, "\u{f05e}")
	local g_int_cfg = ui.int_on:Gear(L("chn_gear_int"))
	ui.int_tp = g_int_cfg:Switch("chn_int_tp", true, "panorama/images/items/tpscroll_png.vtex_c")
	ui.int_chan = g_int_cfg:Switch("chn_int_chan", true, "\u{f017}")
	ui.int_chan:ToolTip("chn_int_chan_tip")
	local int_list = build_item_list(K.INT_ITEMS)
	for _, cs in ipairs(K.INT_CREEP_LIST) do
		int_list[#int_list + 1] = { cs.name, cs.icon, true }
	end
	ui.int_tools = g_auto:MultiSelect("chn_int_tools", int_list, false)
	ui.int_tools:Icon("\u{f05e}")
	ui.int_tools:DragAllowed(true)
	ui.ks_on = g_auto:Switch("chn_ks_on", true, "\u{f54c}")
	ui.ks_tools = g_auto:MultiSelect("chn_ks_tools", {
		{ K.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
		{ K.ITEMS.dagon.menu, K.ITEMS.dagon.icon, true },
	}, false)
	ui.ks_tools:Icon("\u{f54c}")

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

	-- Tab 2: Saves (Hand of God, Divine Favor, Support Items)
	local g_hog = p_saves:Create("chn_group_hog", Enum.GroupSide.Left)

	ui.hog_on = g_hog:Switch("chn_hog_on", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	local g_hog_cfg = ui.hog_on:Gear(L("chn_gear_hog"))
	ui.hog_ally_hp = g_hog_cfg:Slider("chn_hog_ally_hp", 10, 60, 28, "%d%%")
	ui.hog_self_hp = g_hog_cfg:Slider("chn_hog_self_hp", 10, 65, 32, "%d%%")
	ui.hog_proj = g_hog_cfg:Switch("chn_hog_proj", true, "\u{f0e7}")
	ui.hog_min_allies = g_hog_cfg:Slider("chn_hog_min_allies", 2, 5, 3, "%d")
	ui.hog_purge = g_hog_cfg:Switch("chn_hog_purge", true, "\u{f132}")
	ui.hog_mek_first = g_hog_cfg:Switch("chn_hog_mek_first", true, "panorama/images/items/guardian_greaves_png.vtex_c")

	ui.df_auto = g_hog:Switch("chn_df_auto", true, "panorama/images/spellicons/chen_divine_favor_png.vtex_c")
	local g_df_cfg = ui.df_auto:Gear(L("chn_gear_df"))
	ui.df_hp = g_df_cfg:Slider("chn_df_hp", 20, 90, 62, "%d%%")

	ui.sup_allies = g_hog:Switch("chn_sup_allies", true, "\u{f004}")
	local g_sup_cfg = ui.sup_allies:Gear(L("chn_gear_sup"))
	ui.sup_heal_hp = g_sup_cfg:Slider("chn_sup_heal_hp", 25, 90, 60, "%d%%")
	ui.sup_save_hp = g_sup_cfg:Slider("chn_sup_save_hp", 15, 75, 42, "%d%%")
	ui.sup_aoe_min = g_sup_cfg:Slider("chn_sup_aoe_min", 1, 5, 2, "%d")

	-- Tab 3: Panels (HUD & Unit Panel + Indicators & Visuals)
	local g_hud = p_panels:Create("chn_group_hud", Enum.GroupSide.Left)
	local g_ind = p_panels:Create("chn_group_ind", Enum.GroupSide.Right)

	ui.ui_style = g_hud:Combo("chn_ui_style", { "chn_st_min", "chn_st_cls", "chn_st_glow", "chn_st_cyb" }, 1)
	ui.hide_menu = g_hud:Switch("chn_hide_menu", false, "\u{f070}")
	ui.ctrl_drag = g_hud:Switch("chn_ctrl_drag", false, "\u{f047}")
	ui.hud_hints = g_hud:Switch("chn_hud_hints", true, "\u{f059}")
	ui.hud_hints:ToolTip("chn_hud_hints_tip")
	ui.hud_edit = g_hud:Switch("chn_hud_edit", false, "\u{f0b2}")
	ui.hud_edit:ToolTip("chn_hud_edit_tip")
	local g_place = ui.hud_edit:Gear(L("chn_gear_place"))
	ui.hud_px = g_place:Slider("chn_hud_px", 0, 100, 2, "%d%%")
	ui.hud_py = g_place:Slider("chn_hud_py", 0, 100, 24, "%d%%")
	ui.hud_bx = g_place:Slider("chn_hud_bx", 0, 100, 2, "%d%%")
	ui.hud_by = g_place:Slider("chn_hud_by", 0, 100, 56, "%d%%")
	ui.toasts = g_hud:Switch("chn_toasts", true, "\u{f0f3}")
	ui.pnl_on = g_hud:Switch("chn_pnl_on", true, "\u{f0c0}")
	local g_pnl_cfg = ui.pnl_on:Gear(L("chn_gear_pnl"))
	ui.pnl_compact = g_pnl_cfg:Switch("chn_pnl_compact", false, "\u{f066}")
	ui.kb_panel = g_hud:Switch("chn_kb_panel", false, "\u{f11c}")
	local g_kb = ui.kb_panel:Gear(L("chn_gear_kb"))
	ui.kb_only_active = g_kb:Switch("chn_kb_only_active", false, "\u{f06e}")
	ui.kb_spells = g_kb:Switch("chn_kb_spells", true, "\u{f890}")
	ui.kb_umbrella = g_kb:Switch("chn_kb_umbrella", true, "\u{f0e9}")
	ui.kb_icons = g_kb:Switch("chn_kb_icons", true, "\u{f03e}")
	ui.kb_modes = g_kb:Switch("chn_kb_modes", true, "\u{f11c}")
	ui.kb_scale = g_kb:Slider("chn_kb_scale", 75, 150, 100, "%d%%")

	ui.inv_badges = g_ind:Switch("chn_inv_badges", true, "\u{f205}")
	ui.vis_on = g_ind:Switch("chn_vis_on", true, "\u{f06e}")
	ui.vis_camps = g_ind:Switch("chn_vis_camps", true, "\u{f5fd}")
	ui.vis_ranges = g_ind:Switch("chn_vis_ranges", false, "\u{f1ce}")
	ui.vis_hog = g_ind:Switch("chn_vis_hog", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	ui.vis_ring_fx = g_ind:Combo("chn_vis_ring_fx", {
		"chn_rfx_thin", "chn_rfx_glow", "chn_rfx_dash", "chn_rfx_dbl", "chn_rfx_part",
		"chn_rfx_n0", "chn_rfx_n1", "chn_rfx_n2", "chn_rfx_n3", "chn_rfx_n4", "chn_rfx_n5", "chn_rfx_n6", "chn_rfx_n7",
	}, 1)
	ui.vis_ring_fx:Icon("\u{f1ce}")

	-- Tab 4: Additional Settings (mirrors invoker_pro.lua + Creep Controller + Profiles/Logs)
	local g_tgt = p_extra:Create("chn_group_target", Enum.GroupSide.Left)
	local g_uc = p_extra:Create("chn_group_uc", Enum.GroupSide.Left)
	local g_hr = p_extra:Create("chn_group_hitrun", Enum.GroupSide.Right)
	local g_cfg = p_extra:Create("chn_group_cfg", Enum.GroupSide.Right)

	ui.pers_auto = g_pers:Switch("chn_pers_auto", false, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c")
	ui.pers_mode = g_pers:Combo("chn_pers_mode", { "chn_pm_off", "chn_pm_prio", "chn_pm_fill" }, 2)
	local p_items = {}
	for _, r in ipairs(K.PERS_LIST) do
		p_items[#p_items + 1] = { r.menu, r.icon, true }
	end
	ui.pers_list = g_pers:MultiSelect("chn_pers_list", p_items, true)
	ui.pers_list:Icon("\u{f0c0}")
	ui.pers_list:DragAllowed(true)
	ui.pers_recall = g_pers:Switch("chn_pers_recall", false, "\u{f015}")
	ui.pers_recall:ToolTip("chn_pers_recall_tip")
	local g_rec = ui.pers_recall:Gear(L("chn_gear_recall"))
	ui.pers_recall_hp = g_rec:Slider("chn_pers_recall_hp", 10, 55, 25, "%d%%")
	ui.pers_recall_hp:ToolTip("chn_pers_recall_hp_tip")

	ui.target_style = g_tgt:Combo("chn_target_style", { "chn_ts_locked", "chn_ts_free" }, 0)
	ui.target_style:Icon("\u{f05b}")
	ui.target_style:ToolTip("chn_target_style_tip")
	ui.target_rad = g_tgt:Slider("chn_target_rad", 500, 1800, 1100, "%d")
	ui.target_rad:Icon("\u{f1ce}")
	ui.target_rad:ToolTip("chn_target_rad_tip")
	ui.vis_target = g_tgt:Switch("chn_vis_target", true, "\u{f06e}")
	local g_t_ind = ui.vis_target:Gear(L("chn_gear_tgt_ind"))
	ui.tgt_ind_size = g_t_ind:Slider("chn_tgt_ind_size", 12, 44, 22, "%d")
	ui.tgt_ind_alpha = g_t_ind:Slider("chn_tgt_ind_alpha", 25, 100, 95, "%d%%")
	ui.tgt_ind_color = g_t_ind:ColorPicker("chn_tgt_ind_color", Color(235, 92, 86, 225), "\u{f53f}")
	ui.target_tracer = g_tgt:Switch("chn_target_tracer", true, "\u{f124}")
	ui.target_tracer:ToolTip("chn_target_tracer_tip")
	ui.target_works_on = g_tgt:MultiSelect("chn_target_works_on", {
		{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", false },
		{ "Clones", "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c", true },
		{ "Spirit Bear", "panorama/images/spellicons/lone_druid_spirit_bear_png.vtex_c", true },
	}, false)
	ui.target_works_on:Icon("\u{f0c0}")

	ui.uc_guard = g_uc:Switch("chn_uc_guard", true, "\u{f245}")
	ui.uc_guard:ToolTip("chn_uc_guard_tip")
	local g_uc_cfg = ui.uc_guard:Gear(L("chn_gear_uc"))
	ui.uc_rate = g_uc_cfg:Slider("chn_uc_rate", 2, 30, 12, "%d/s")
	ui.uc_rate:ToolTip("chn_uc_rate_tip")
	ui.uc_block_clicks = g_uc:Switch("chn_uc_block_clicks", false, "\u{f05e}")
	ui.uc_block_clicks:ToolTip("chn_uc_block_clicks_tip")
	ui.uc_fight = g_uc:Switch("chn_uc_fight", true, "\u{f71c}")
	local g_fight = ui.uc_fight:Gear(L("chn_gear_fight"))
	ui.uc_focus = g_fight:Combo("chn_uc_focus", { "chn_uc_foc_hero", "chn_uc_foc_low", "chn_uc_foc_near" }, 0)
	ui.uc_fight_rad = g_fight:Slider("chn_uc_fight_rad", 600, 2000, 1100, "%d")
	ui.uc_mytarget = g_uc:Switch("chn_uc_mytarget", true, "\u{f140}")
	ui.uc_mytarget:ToolTip("chn_uc_mytarget_tip")
	ui.uc_follow = g_uc:Switch("chn_uc_follow", true, "\u{f4d7}")
	local g_follow = ui.uc_follow:Gear(L("chn_gear_follow"))
	ui.uc_spread = g_follow:Slider("chn_uc_spread", 120, 700, 260, "%d")
	ui.uc_spells = g_uc:Switch("chn_uc_spells", true, "\u{f0e7}")
	local g_sp = ui.uc_spells:Gear(L("chn_gear_spells"))
	ui.uc_spells_enemy = g_sp:Switch("chn_uc_spells_enemy", true, "\u{f05b}")
	ui.uc_spells_ally = g_sp:Switch("chn_uc_spells_ally", true, "\u{f004}")
	ui.uc_spells_ally_hp = g_sp:Slider("chn_uc_spells_ally_hp", 20, 95, 72, "%d%%")
	ui.uc_spells_rad = g_sp:Slider("chn_uc_spells_rad", 200, 900, 420, "%d")
	ui.uc_spells_gap = g_sp:Slider("chn_uc_spells_gap", 0.1, 2.0, 0.35, "%.2f s")
	ui.uc_spells_save = g_sp:Switch("chn_uc_spells_save", true, "\u{f3ed}")
	ui.uc_harpy = g_sp:Switch("chn_uc_harpy", true, "panorama/images/spellicons/harpy_scout_take_off_png.vtex_c")
	ui.uc_hurricane = g_sp:Switch("chn_uc_hurricane", true, "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c")
	ui.uc_hurricane:ToolTip("chn_uc_hurricane_tip")
	ui.uc_purge = g_sp:Switch("chn_uc_purge", true, "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c")
	ui.uc_purge:ToolTip("chn_uc_purge_tip")
	ui.uc_skeletons = g_sp:Switch("chn_uc_skeletons", true, "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c")

	ui.hitrun = g_hr:Switch("chn_hitrun", true, "\u{f70c}")
	ui.hitrun:ToolTip("chn_hitrun_tip")
	ui.attack_in_combo = g_hr:Switch("chn_attack_in_combo", true, "\u{f0e7}")
	ui.attack_in_combo:ToolTip("chn_attack_in_combo_tip")
	ui.move_mode = g_hr:Combo("chn_move_mode", { "chn_mv_target", "chn_mv_cursor", "chn_mv_none" }, 0)
	ui.move_mode:Icon("\u{f4d7}")
	ui.keep_dist = g_hr:Slider("chn_keep_dist", 40, 100, 82, "%d%%")
	ui.keep_dist:Icon("\u{f337}")
	ui.kiting = g_hr:Switch("chn_kiting", false, "\u{f70c}")
	ui.kiting:ToolTip("chn_kiting_tip")

	ui.cfg_profile = g_cfg:Combo("chn_cfg_profile", { "chn_pre_std" }, 0)
	ui.cfg_profile:Icon("\u{f07c}")
	ui.cfg_load = g_cfg:Button("chn_cfg_load", function() end)
	ui.cfg_load:Icon("\u{f07c}")
	ui.cfg_save = g_cfg:Button("chn_cfg_save", function() end)
	ui.cfg_save:Icon("\u{f0c7}")
	ui.cfg_name = g_cfg:Input("chn_cfg_name", "", "\u{f304}")
	ui.cfg_save_as = g_cfg:Button("chn_cfg_save_as", function() end)
	ui.cfg_save_as:Icon("\u{f055}")
	ui.cfg_delete = g_cfg:Button("chn_cfg_delete", function() end)
	ui.cfg_delete:Icon("\u{f2ed}")
	ui.cfg_reset = g_cfg:Button("chn_cfg_reset", function() end)
	ui.cfg_reset:Icon("\u{f0e2}")
	ui.cfg_status = g_cfg:Label("chn_cfg_status_lbl", "\u{f05a}")
	ui.cfg_code = g_cfg:Input("chn_cfg_code", "", "\u{f121}")
	ui.cfg_export = g_cfg:Button("chn_cfg_export", function() end)
	ui.cfg_export:Icon("\u{f0c5}")
	ui.cfg_import = g_cfg:Button("chn_cfg_import", function() end)
	ui.cfg_import:Icon("\u{f090}")
	ui.dbg_dump = g_cfg:Button("chn_dbg_dump", function() end)
	ui.dbg_dump:Icon("\u{f0c7}")
	ui.dbg_dump:ToolTip("chn_dbg_dump_tip")
	ui.dbg_status = g_cfg:Label("chn_dump_empty", "\u{f05a}")
	ui.dbg_status:Visible(false)
end

local function refresh_disabled()
	local on = ui.enable and ui.enable:Get()
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	local me = in_game and Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me) or (NPC.GetUnitName(me) == K.HERO_NAME)
	local binds_on = on and hero_ok

	for _, wk in ipairs({ "combo_key", "harass_key" }) do
		if ui[wk] then ui[wk]:Disabled(not binds_on) end
	end
	if ui.uc_spells_ally_hp then ui.uc_spells_ally_hp:Disabled(not on or not ui.uc_spells:Get() or not ui.uc_spells_ally:Get()) end
	if ui.uc_focus then ui.uc_focus:Disabled(not on or not ui.uc_fight:Get()) end
	if ui.uc_fight_rad then ui.uc_fight_rad:Disabled(not on or not ui.uc_fight:Get()) end
	if ui.uc_spread then ui.uc_spread:Disabled(not on or not ui.uc_follow:Get()) end
	if ui.df_hp then ui.df_hp:Disabled(not on or not ui.df_auto:Get()) end
	if ui.z_ox then ui.z_ox:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_oy then ui.z_oy:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_scale then ui.z_scale:Disabled(not on or not ui.z_show:Get()) end
	if ui.keep_dist then ui.keep_dist:Disabled(not on or not ui.hitrun:Get()) end
	local can_edit = on and ui.hide_menu and (not ui.hide_menu:Get())
	if (not can_edit) and ui.hud_edit and ui.hud_edit:Get() then ui.hud_edit:Set(false) end
	if ui.hud_edit then ui.hud_edit:Disabled(not can_edit) end
	local editing = can_edit and ui.hud_edit and ui.hud_edit:Get()
	if ui.hud_px then ui.hud_px:Disabled(not (editing and ui.pnl_on and ui.pnl_on:Get())) end
	if ui.hud_py then ui.hud_py:Disabled(not (editing and ui.pnl_on and ui.pnl_on:Get())) end
	if ui.hud_bx then ui.hud_bx:Disabled(not (editing and ui.kb_panel and ui.kb_panel:Get())) end
	if ui.hud_by then ui.hud_by:Disabled(not (editing and ui.kb_panel and ui.kb_panel:Get())) end
	local kb_on = on and ui.kb_panel and ui.kb_panel:Get()
	if ui.kb_only_active then ui.kb_only_active:Disabled(not kb_on) end
	if ui.kb_spells then ui.kb_spells:Disabled(not kb_on) end
	if ui.kb_umbrella then ui.kb_umbrella:Disabled(not kb_on) end
	if ui.kb_icons then ui.kb_icons:Disabled(not kb_on) end
	if ui.kb_modes then ui.kb_modes:Disabled(not kb_on) end
	if ui.kb_scale then ui.kb_scale:Disabled(not kb_on) end
	if ui.hud_hints then ui.hud_hints:Disabled(not (on and ((ui.pnl_on and ui.pnl_on:Get()) or (ui.kb_panel and ui.kb_panel:Get())))) end
	if ui.vis_ring_fx then ui.vis_ring_fx:Disabled(not (on and ui.vis_on and ui.vis_on:Get())) end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.uc_spells:SetCallback(refresh_disabled)
ui.uc_spells_ally:SetCallback(refresh_disabled)
ui.uc_fight:SetCallback(refresh_disabled)
ui.uc_follow:SetCallback(refresh_disabled)
ui.df_auto:SetCallback(refresh_disabled)
ui.z_show:SetCallback(refresh_disabled)
ui.hitrun:SetCallback(refresh_disabled)
ui.hide_menu:SetCallback(refresh_disabled)
ui.hud_edit:SetCallback(refresh_disabled)
ui.pnl_on:SetCallback(refresh_disabled)
ui.kb_panel:SetCallback(refresh_disabled)
ui.vis_on:SetCallback(refresh_disabled)

-- ============================================================================
-- Core Helpers, Safety, Humanizer Gate & Mitigation
-- ============================================================================
function H.dbg_push(line)
	local d = S.dbg
	local cap = 500
	local idx = ((d.head or 0) % cap) + 1
	d.buf[idx] = line
	d.head = idx
	local cnt = (d.count or 0) + 1
	if cnt > cap then cnt = cap end
	d.count = cnt
end

function H.log(msg)
	local dt = math.floor(math.max(0, H.dota_time()))
	local s_msg = tostring(msg)
	local d = S.dbg
	local clk = os.clock()
	if s_msg ~= d.last_msg or (clk - (d.last_at or 0)) >= 0.8 then
		d.last_msg, d.last_at = s_msg, clk
		H.dbg_push(string.format("[%02d:%02d] %s", math.floor(dt / 60), dt % 60, s_msg))
	end
	if ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function" then
		Log.Write("[Chen Pro] " .. s_msg)
	end
end

function H.dump_debug_log()
	local d = S.dbg
	local cnt = d.count or 0
	if cnt == 0 then
		S.dump_message = "chn_dump_empty"
		ui.dbg_status:ForceLocalization(L(S.dump_message))
		ui.dbg_status:Visible(true)
		return
	end
	local sdir = H.upd_scripts_dir() or "scripts"
	local path = sdir .. "/chen_pro_debug.log"
	local hdr = {
		"Chen Pro " .. K.VERSION .. " Debug Dump",
		"Units=" .. tostring(#(S.units or {})) .. " Mode=" .. tostring(S.mode or "follow"),
		"Events=" .. tostring(cnt),
		"----------------------------------------",
	}
	local cap = 500
	local start = ((d.head or 0) - cnt) % cap
	for i = 1, cnt do
		local line = d.buf[((start + i - 1) % cap) + 1]
		if line then hdr[#hdr + 1] = line end
	end
	local ok = H.upd_write_file(path, table.concat(hdr, "\n") .. "\n")
	S.dump_message = ok and "chn_dump_saved" or "chn_dump_fail"
	ui.dbg_status:ForceLocalization(L(S.dump_message))
	ui.dbg_status:Visible(true)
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

function H.clamp_traversable(origin, dst)
	if not origin or not dst then return dst or origin end
	if not (GridNav and type(GridNav.IsTraversable) == "function") then return dst end
	local ok, trav = pcall(GridNav.IsTraversable, dst)
	if ok and trav then return dst end
	local dx, dy = dst.x - origin.x, dst.y - origin.y
	for i = 4, 1, -1 do
		local f = i / 5
		local p = Vector(origin.x + dx * f, origin.y + dy * f, origin.z)
		local ok2, t2 = pcall(GridNav.IsTraversable, p)
		if ok2 and t2 then return p end
	end
	return origin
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
	if not force then
		if s and s.key == tag and NPC.IsAttacking(u) then return end
		if s and ((s.key == tag and (now - s.t) < (hold or 0.8)) or (now - s.t) < 0.42) then return end
	end
	if not H.can_order() then return end
	S.sent[idx] = { key = tag, t = now }
	H.issue_unit(kind, target, pos, u, nil, force == true)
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
	S.last_atk_target = nil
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
	local medium = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	local icons = Render.LoadFont("FontAwesomeEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 400)
	R.clone_hud_font = (medium and medium ~= -1) and medium or R.font_n
	R.clone_hud_icons = (icons and icons ~= -1) and icons or R.font_fa
end

function H.ensure_clone_hud()
	H.ensure_render()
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

function H.hud_image(tex, pos, size, tint, radius)
	if not tex or size.x <= 0 or size.y <= 0 then return end
	local cache = R.hud_ratios
	if not cache then cache = {}; R.hud_ratios = cache end
	local ratio = cache[tex]
	if not ratio and Render.ImageSize then
		local pixels = Render.ImageSize(tex)
		if pixels and pixels.x > 0 and pixels.y > 0 then
			ratio = pixels.x / pixels.y
			cache[tex] = ratio
		end
	end
	local fit = ratio and (size.x / size.y) / ratio or 1
	local u = (1 - math.min(1, fit)) * 0.5
	local v = (1 - math.min(1, 1 / fit)) * 0.5
	Render.Image(tex, pos, size, tint, radius or 0, Enum.DrawFlags.RoundCornersAll, Vec2(u, v), Vec2(1 - u, 1 - v), 0)
end

function H.text_size(font, sz, txt)
	if not font then return Vec2(#tostring(txt or "") * sz * 0.55, sz) end
	local s = tostring(txt or "")
	local k = tostring(font) .. ":" .. tostring(sz) .. ":" .. s
	local cache = R.tsz_cache
	if cache then
		local v = cache[k]
		if v then return v end
		if (R.tsz_count or 0) > 512 then
			cache = {}
			R.tsz_cache = cache
			R.tsz_count = 0
		end
	else
		cache = {}
		R.tsz_cache = cache
		R.tsz_count = 0
	end
	local v = Render.TextSize(font, sz, s)
	cache[k] = v
	R.tsz_count = (R.tsz_count or 0) + 1
	return v
end

function H.fit_text(font, sz, txt, width)
	txt = tostring(txt or "")
	if width <= 8 or H.text_size(font, sz, txt).x <= width then return txt end
	local last = R.last_cut
	if last and last.txt == txt and last.font == font and last.sz == sz and last.w == width then return last.cut end
	local suffix = "…"
	if H.text_size(font, sz, suffix).x > width then return "" end
	local i = #txt
	while i > 0 do
		while i > 1 and txt:byte(i) >= 128 and txt:byte(i) < 192 do i = i - 1 end
		i = i - 1
		local cut = txt:sub(1, i) .. suffix
		if H.text_size(font, sz, cut).x <= width then
			R.last_cut = { txt = txt, font = font, sz = sz, w = width, cut = cut }
			return cut
		end
	end
	return suffix
end

function H.hud_luminance(bg)
	local function linear(v)
		v = v / 255
		if v <= 0.04045 then return v / 12.92 end
		return ((v + 0.055) / 1.055) ^ 2.4
	end
	return linear(bg.r or 0) * 0.2126 + linear(bg.g or 0) * 0.7152 + linear(bg.b or 0) * 0.0722
end

function H.clone_palette(theme)
	if R.clone_colors and R.clone_colors.theme == theme then return R.clone_colors end
	local surface = theme.main_background or Color(14, 16, 21, 240)
	local bg = Color(surface.r or 14, surface.g or 16, surface.b or 21, 246)
	local base = H.hud_luminance(bg)
	local edge = (base >= 0.179) and Color(0, 0, 0, 255) or Color(255, 255, 255, 255)
	local function readable(ink, lum)
		local backdrop = (lum or base) + 0.05
		local original = Color((ink and ink.r) or 255, (ink and ink.g) or 255, (ink and ink.b) or 255, 255)
		for i = 0, 10 do
			local c = (i == 0) and original or H.panel_lerp_col(original, edge, i / 10)
			local fg = H.hud_luminance(c) + 0.05
			if math.max(fg, backdrop) >= 4.5 * math.min(fg, backdrop) then return c end
		end
		return edge
	end
	local function wash(ink, amount)
		local light = (edge.r == 255)
		for i = 4, 1, -1 do
			local mixed = H.panel_lerp_col(bg, ink, amount * i / 4)
			local lum = H.hud_luminance(mixed)
			if (light and lum <= 0.18) or ((not light) and lum >= 0.175) then return mixed end
		end
		return bg
	end
	local primary = readable(theme.primary or Color(80, 175, 255, 255))
	local normal = readable(theme.active_widgets_text or edge)
	local secondary = theme.primary_widgets_text or normal
	local good = theme.indication_active or Color(98, 224, 138, 240)
	local is_dark = (edge.r == 255)
	local colors = {
		theme = theme,
		bg = bg,
		is_dark = is_dark,
		text = normal,
		muted = readable(secondary),
		accent = primary,
		rail = H.panel_lerp_col(bg, edge, is_dark and 0.09 or 0.10),
		card = H.panel_lerp_col(bg, edge, is_dark and 0.045 or 0.05),
		card_bdr = H.panel_alpha(edge, is_dark and 0.08 or 0.12),
		strip = H.panel_lerp_col(bg, edge, is_dark and 0.035 or 0.04),
		btn_idle = H.panel_lerp_col(bg, edge, is_dark and 0.06 or 0.065),
		btn_hov = H.panel_lerp_col(bg, edge, is_dark and 0.12 or 0.11),
		btn_bdr = H.panel_alpha(edge, is_dark and 0.10 or 0.14),
		divider = H.panel_alpha(edge, is_dark and 0.08 or 0.11),
		hot = wash(primary, 0.19),
		farm = readable(good),
		warn = readable(Color(255, 188, 72, 255)),
		danger = readable(Color(248, 108, 108, 255)),
		readable = readable,
		wash = wash,
	}
	R.clone_colors = colors
	return colors
end

function H.hud_tween(a, key, target, time, duration, initial)
	local v = a[key]
	if not v then
		local x = (initial ~= nil) and initial or target
		v = { from = x, value = x, goal = target, start = time }
		a[key] = v
	end
	if v.goal ~= target then
		v.from, v.goal, v.start = v.value, target, time
	end
	if v.value ~= target then
		local p = (time - v.start) / math.max(0.01, duration)
		if p >= 1 or p < 0 then
			v.value = target
		else
			v.value = v.from + (target - v.from) * (p * p * (3 - 2 * p))
		end
	end
	return v.value
end

function H.hud_swap(a, key, time, duration)
	if a.key ~= key then
		a.change = a.key and time or nil
		a.key = key
	end
	if not a.change then return 1 end
	local p = (time - a.change) / math.max(0.01, duration)
	if p >= 1 or p < 0 then a.change = nil; return 1 end
	return 1 - (1 - p) * (1 - p)
end

function H.hud_art(a, key, art, x, y, w, h, alpha, time, radius)
	if a[key] ~= art then
		a.previous, a.since, a[key] = a[key], time, art
	end
	local p = a.previous and H.clamp((time - a.since) / 0.16, 0, 1) or 1
	local pos, size = Vec2(math.floor(x + 0.5), math.floor(y + 0.5)), Vec2(w, h)
	if p < 1 and a.previous then
		H.hud_image(a.previous, pos, size, Color(255, 255, 255, math.floor(255 * alpha * (1 - p))), radius or 0)
	else
		a.previous = nil
	end
	if art then
		H.hud_image(art, pos, size, Color(255, 255, 255, math.floor(255 * alpha * p)), radius or 0)
	end
end

function H.hud_contains(r, x, y)
	return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

function H.hud_menu_area(mx, my)
	if Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then return false end
	if not (Menu and Menu.Pos and Menu.Size) then return false end
	local pos, size = Menu.Pos(), Menu.Size()
	if not pos or not size or size.x <= 0 or size.y <= 0 then return false end
	return mx < pos.x or mx > pos.x + size.x or my < pos.y or my > pos.y + size.y
end

function H.hud_editing()
	return ui.hud_edit and ui.hud_edit:Get() and (not (ui.hide_menu and ui.hide_menu:Get())) and Menu and Menu.Opened and Menu.Opened()
end

function H.flush_hud_axes(force)
	local pending = R.pending_axes
	if not pending or (not force and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)) then return end
	if Config and type(Config.WriteString) == "function" then
		for key, coord in pairs(pending) do
			Config.WriteString(K.DB_KEY, key, tostring(math.floor(coord)))
		end
	end
	R.pending_axes = nil
end

function H.hud_place_axis(tbl, name, widget, key, span)
	if not tbl or not widget then return end
	local cache = name .. "_percent"
	local p = widget:Get()
	span = math.max(1, span - 12)
	local cur_val = (name == "pnl_x") and tbl.pnl_pos.x or ((name == "pnl_y") and tbl.pnl_pos.y or tbl[name])
	if tbl[cache] == nil or (tbl[cache .. "_span"] ~= span and tbl[cache] == p) then
		local value = H.clamp(math.floor(((cur_val or 6) - 6) * 100 / span + 0.5), 0, 100)
		if p ~= value then widget:Set(value) end
		tbl[cache] = value
		tbl[cache .. "_span"] = span
	elseif tbl[cache] ~= p then
		tbl[cache] = p
		local nv = 6 + math.floor(span * p / 100 + 0.5)
		if name == "pnl_x" then tbl.pnl_pos.x = nv
		elseif name == "pnl_y" then tbl.pnl_pos.y = nv
		else
			tbl[name] = nv
			if name == "kb_x" or name == "kb_y" then tbl.kb_auto_place = false end
		end
		tbl[cache .. "_span"] = span
		R.pending_axes = R.pending_axes or {}
		R.pending_axes[key] = nv
	end
end

function H.utf8_trunc(s, max_chars)
	s = tostring(s or "")
	if utf8 and type(utf8.offset) == "function" then
		local off = utf8.offset(s, max_chars + 1)
		if off then return s:sub(1, off - 1) end
	elseif #s > max_chars then
		return s:sub(1, max_chars)
	end
	return s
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
		R.clone_colors = nil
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

function H.pretty_unit_name(un)
	if not un or un == "" then return "Unit" end
	local map = {
		npc_dota_neutral_centaur_khan = "Centaur Conqueror",
		npc_dota_neutral_dark_troll_warlord = "Dark Troll Summoner",
		npc_dota_neutral_satyr_hellcaller = "Satyr Tormenter",
		npc_dota_neutral_polar_furbolg_ursa_warrior = "Hellbear Smasher",
		npc_dota_neutral_enraged_wildkin = "Wildwing Ripper",
		npc_dota_neutral_alpha_wolf = "Alpha Wolf",
		npc_dota_neutral_mud_golem = "Mud Golem",
		npc_dota_neutral_ogre_mauler = "Ogre Bruiser",
		npc_dota_neutral_ogre_magi = "Ogre Frostmage",
		npc_dota_neutral_harpy_storm = "Harpy Stormcrafter",
		npc_dota_neutral_harpy_scout = "Harpy Scout",
		npc_dota_neutral_forest_troll_high_priest = "Hill Troll Priest",
		npc_dota_neutral_satyr_trickster = "Satyr Banisher",
		npc_dota_neutral_ghost = "Ghost",
		npc_dota_neutral_ancient_frog = "Ancient Frog",
		npc_dota_neutral_warpine_raider = "Warpine Raider",
		npc_dota_neutral_black_dragon = "Black Dragon",
		npc_dota_neutral_big_thunder_lizard = "Thunderhide",
		npc_dota_neutral_granite_golem = "Granite Golem",
		npc_dota_neutral_prowler_shaman = "Prowler Shaman",
		npc_dota_neutral_ice_shaman = "Ice Shaman",
		npc_dota_neutral_forest_troll_berserker = "Hill Troll",
		npc_dota_neutral_dark_troll = "Hill Troll",
		npc_dota_neutral_kobold_taskmaster = "Kobold Foreman",
		npc_dota_neutral_kobold = "Kobold",
		npc_dota_neutral_gnoll_assassin = "Vhoul Assassin",
		npc_dota_neutral_fel_beast = "Fell Spirit",
		npc_dota_neutral_giant_wolf = "Giant Wolf",
		npc_dota_neutral_centaur_outrunner = "Centaur Courser",
		npc_dota_neutral_polar_furbolg_champion = "Hellbear",
		npc_dota_neutral_wildkin = "Wildwing",
		npc_dota_neutral_satyr_soulstealer = "Satyr Mindstealer",
		npc_dota_chen_zealot = "Chen Zealot",
	}
	if map[un] then return map[un] end
	local s = un:gsub("^npc_dota_neutral_", ""):gsub("^npc_dota_hero_", ""):gsub("^npc_dota_", ""):gsub("_", " ")
	return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

function H.push_toast(kind, title, sub, pos, hero_uname, icon_path, dur, now, left_icon)
	if not (ui.toasts and ui.toasts:Get()) then return end
	local t_now = now or H.now()
	local list = S.toasts
	for i = #list, 1, -1 do
		local cur = list[i]
		local same_ent = (hero_uname ~= nil and cur.hero_uname == hero_uname) or (hero_uname == nil and cur.sub == sub)
		if cur.kind == kind and cur.title == title and same_ent and (t_now - cur.at) < 3.0 then
			cur.expire_at = t_now + (dur or 4.0)
			cur.sub = sub or cur.sub
			if pos then cur.pos = pos end
			if icon_path then cur.icon_path = icon_path end
			if left_icon then cur.left_icon = left_icon end
			return
		end
	end
	if #list >= 3 then table.remove(list, 1) end
	list[#list + 1] = {
		kind = kind, title = title or "", sub = sub or "", pos = pos,
		hero_uname = hero_uname, icon_path = icon_path, left_icon = left_icon,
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
	local tw, th = 236, 50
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
		H.panel_frame(base_x, ty, tw, th, theme, theme.main_background, 7, fade * 0.94, false, true)
		if hov then
			Render.Rect(Vec2(base_x, ty), Vec2(base_x + tw, ty + th), H.panel_alpha(ac, fade * 0.95), 7, Enum.DrawFlags.RoundCornersAll, 1.5)
		end
		local a_fg = math.floor(255 * fade + 0.5)
		local col_k = (t.kind == "kill") and Color(255, 110, 120, 255)
			or ((t.kind == "save") and Color(94, 224, 140, 255)
			or Color(90, 200, 250, 255))
		local cx = base_x + 10
		local left_path = t.left_icon or (t.hero_uname and ("panorama/images/heroes/icons/" .. tostring(t.hero_uname) .. "_png.vtex_c")) or t.icon_path
		local li = left_path and H.img(left_path) or nil
		if li then
			local ly = math.floor(ty + (th - 30) * 0.5) - 1
			Render.Image(li, Vec2(cx, ly), Vec2(30, 30), Color(255, 255, 255, a_fg), 6, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
			cx = cx + 38
		end
		local ab_ic = (t.icon_path and t.icon_path ~= left_path) and H.img(t.icon_path) or nil
		if ab_ic then
			local ry = math.floor(ty + (th - 26) * 0.5) - 1
			Render.Image(ab_ic, Vec2(base_x + tw - 36, ry), Vec2(26, 26), Color(255, 255, 255, a_fg), 6, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
		end
		local title_txt = H.utf8_trunc(tostring(t.title or ""), ab_ic and 18 or 22)
		local sub_txt = H.utf8_trunc(tostring(t.sub or ""), ab_ic and 20 or 24)
		Render.Text(R.font_b, 12, title_txt, Vec2(cx, ty + 8), H.panel_alpha(theme.active_widgets_text, fade))
		Render.Text(R.font_n, 11, sub_txt, Vec2(cx, ty + 25), H.panel_alpha(col_k, fade))
		local bw = math.max(2, math.floor((tw - 16) * pct + 0.5))
		H.panel_fill(base_x + 8, ty + th - 5, bw, 2, H.panel_alpha(col_k, fade * 0.85), 1)
	end
end

function H.load_hud_prefs()
	local h = S.hud
	if h.prefs_loaded then return end
	h.prefs_loaded = true
	if Config and type(Config.ReadString) == "function" then
		local px = tonumber(Config.ReadString(K.DB_KEY, "pnl_x", ""))
		local py = tonumber(Config.ReadString(K.DB_KEY, "pnl_y", ""))
		if px and py then h.pnl_pos.x, h.pnl_pos.y = px, py end
		local pw = tonumber(Config.ReadString(K.DB_KEY, "pnl_w", ""))
		local rh = tonumber(Config.ReadString(K.DB_KEY, "pnl_rh", ""))
		if pw then h.pnl_w = H.clamp(pw, 480, 980) end
		if rh then h.pnl_row_h = H.clamp(rh, 30, 56) end
		local kx = tonumber(Config.ReadString(K.DB_KEY, "kb_x", ""))
		local ky = tonumber(Config.ReadString(K.DB_KEY, "kb_y", ""))
		if kx and ky then h.kb_x, h.kb_y = kx, ky; h.kb_auto_place = false else h.kb_auto_place = true end
	end
end

function H.save_hud_prefs()
	if not (Config and type(Config.WriteString) == "function") then return end
	local h = S.hud
	Config.WriteString(K.DB_KEY, "pnl_x", tostring(math.floor(h.pnl_pos.x)))
	Config.WriteString(K.DB_KEY, "pnl_y", tostring(math.floor(h.pnl_pos.y)))
	Config.WriteString(K.DB_KEY, "pnl_w", tostring(math.floor(h.pnl_w or 560)))
	Config.WriteString(K.DB_KEY, "pnl_rh", tostring(math.floor(h.pnl_row_h or 40)))
	if h.kb_x and h.kb_y then
		Config.WriteString(K.DB_KEY, "kb_x", tostring(math.floor(h.kb_x)))
		Config.WriteString(K.DB_KEY, "kb_y", tostring(math.floor(h.kb_y)))
	end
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

function H.push_units(me, list, now, lane_override, force_cmd)
	local r = 950
	local low_first = true
	local hit_tw = true
	local flee_hp = 18
	local pack_t = nil
	for _, u in ipairs(list) do
		local up = Entity.GetAbsOrigin(u)
		if flee_hp > 0 and H.hp_pct(u) <= flee_hp then
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "pflee", 1.2, nil, true)
		else
			local lk = lane_override or H.pick_lane(me, up, 1)
			local g_unit, g_pos = H.lane_goal_for(me, lk)
			local best, bv = nil, nil
			for _, n in ipairs(NPCs.InRadius(up, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
				if H.attackable(n) and not NPC.IsStructure(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) and not (NPC.IsNeutral and NPC.IsNeutral(n)) then
					local v = low_first and Entity.GetHealth(n) or H.dist2d(up, Entity.GetAbsOrigin(n))
					if not bv or v < bv then best, bv = n, v end
				end
			end
			if best then
				pack_t = pack_t or best
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(best), "p" .. H.idx(best), 1.0, best, force_cmd)
			elseif g_pos then
				if hit_tw and g_unit and H.alive_npc(g_unit) and H.dist2d(up, g_pos) <= r then
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, "ptw", 2.0, g_unit, force_cmd)
				else
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, g_pos, "pm" .. H.cell(g_pos), 1.5, nil, true)
				end
			end
		end
	end
	if pack_t then
		H.cast_creep_spells(me, list, pack_t, now, true)
	end
	return pack_t
end

function H.attack_all(list, t)
	local tp, tag = Entity.GetAbsOrigin(t), "t" .. H.idx(t)
	for _, u in ipairs(list) do
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.2, t)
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
function H.in_camp_box(p, box, pad)
	if not p or not box then return false end
	local pd = pad or 0
	return p.x >= (box.min_x - pd) and p.x <= (box.max_x + pd)
		and p.y >= (box.min_y - pd) and p.y <= (box.max_y + pd)
end

function H.compute_camp_points(pos, box, fpos)
	local b = box or { min_x = pos.x - 360, min_y = pos.y - 360, max_x = pos.x + 360, max_y = pos.y + 360 }
	local fdx, fdy = H.norm2d((fpos and fpos.x or 0) - pos.x, (fpos and fpos.y or 0) - pos.y)
	local function walkable(pt)
		if not GridNav or type(GridNav.IsTraversable) ~= "function" then return true end
		local ok, v = pcall(GridNav.IsTraversable, pt)
		return (not ok) or (v == true)
	end
	local stand_pos, pull_pos, best_dir_x, best_dir_y = nil, nil, fdx, fdy
	local best_sc = -1e9
	local angs = { 0, 0.39, -0.39, 0.78, -0.78, 1.18, -1.18, 1.57, -1.57, 1.96, -1.96, 2.35, -2.35, 2.75, -2.75, math.pi }
	for _, a in ipairs(angs) do
		local c, s = math.cos(a), math.sin(a)
		local dx, dy = fdx * c - fdy * s, fdx * s + fdy * c
		for _, dist_s in ipairs({ 520, 580, 640 }) do
			local st = Vector(pos.x + dx * dist_s, pos.y + dy * dist_s, pos.z or 128)
			if (not H.in_camp_box(st, b, 65)) and walkable(st) then
				local pl = Vector(pos.x + dx * 920, pos.y + dy * 920, pos.z or 128)
				local pl_ok = (not H.in_camp_box(pl, b, 240)) and walkable(pl)
				local sc = (pl_ok and 1000 or 0) + (dx * fdx + dy * fdy) * 180 - dist_s * 0.25
				if sc > best_sc then
					best_sc = sc
					stand_pos = st
					pull_pos = pl_ok and pl or Vector(pos.x + dx * 860, pos.y + dy * 860, pos.z or 128)
					best_dir_x, best_dir_y = dx, dy
				end
				break
			end
		end
	end
	if not stand_pos then
		stand_pos = Vector(pos.x + best_dir_x * 580, pos.y + best_dir_y * 580, pos.z or 128)
		pull_pos = Vector(pos.x + best_dir_x * 920, pos.y + best_dir_y * 920, pos.z or 128)
	end
	return stand_pos, pull_pos, b
end

function H.load_camps()
	if S.camps_loaded and #S.camps > 0 then return end
	local fpos = H.fountain(S.team)
	local out = {}
	if Camps and type(Camps.GetAll) == "function" then
		local ok, raw = pcall(Camps.GetAll)
		if ok and type(raw) == "table" and #raw > 0 then
			for i = 1, #raw do
				local ec = raw[i]
				if ec then
					local pos, tier, box = nil, 1, nil
					if type(ec) == "table" then
						pos = ec.pos
						if type(ec.tier) == "number" then tier = H.clamp(ec.tier, 0, 3) end
					else
						if Entity and type(Entity.GetAbsOrigin) == "function" then
							local ok_p, p = pcall(Entity.GetAbsOrigin, ec)
							if ok_p and p then pos = p end
						end
						if Camp and type(Camp.GetType) == "function" then
							local ok_t, ct = pcall(Camp.GetType, ec)
							if ok_t and type(ct) == "number" then tier = H.clamp(ct, 0, 3) end
						end
						if Camp and type(Camp.GetCampBox) == "function" then
							local ok_b, bx = pcall(Camp.GetCampBox, ec)
							if ok_b and bx then
								local ok_m, bmin, bmax = pcall(function() return bx.min, bx.max end)
								if ok_m and bmin and bmax then
									box = { min_x = bmin.x, min_y = bmin.y, max_x = bmax.x, max_y = bmax.y }
								end
							end
						end
					end
					if pos then
						local stand, pull, b = H.compute_camp_points(pos, box, fpos)
						out[#out + 1] = { id = i, pos = pos, tier = tier, box = b, stand_pos = stand, pull_pos = pull }
					end
				end
			end
		end
	end
	if #out == 0 then
		for i, fc in ipairs(K.FALLBACK_CAMPS) do
			local pos = Vector(fc.x, fc.y, fc.z)
			local box = (fc.bmin and fc.bmax) and { min_x = fc.bmin[1], min_y = fc.bmin[2], max_x = fc.bmax[1], max_y = fc.bmax[2] } or nil
			local stand, pull, b = H.compute_camp_points(pos, box, fpos)
			out[#out + 1] = { id = i, pos = pos, tier = fc.tier, box = b, stand_pos = stand, pull_pos = pull }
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
		if not used[c.id] then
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

function H.run_stack_unit(u, used, cur_min, force_cmd)
	local idx = H.idx(u)
	local up = Entity.GetAbsOrigin(u)
	local now = H.now()
	local dt = H.dota_time()
	if dt < 56 then
		return
	end
	local camp = S.unit_camp[idx]
	if (not camp) or used[camp.id] then
		camp = H.pick_camp(up, used, false, cur_min)
		S.unit_camp[idx] = camp
		S.stack_st[idx] = nil
	end
	if not camp or not camp.stand_pos or not camp.pull_pos then return end
	used[camp.id] = true

	local sec = dt % 60
	local st = S.stack_st[idx]
	if (not st) or st.camp_id ~= camp.id or st.min ~= cur_min then
		st = { camp_id = camp.id, min = cur_min, phase = "wait", aggro_at = 0 }
		S.stack_st[idx] = st
	end

	local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(u)) or 150
	local is_ranged = atk_r > 250
	local ms = math.max(240, (NPC.GetMoveSpeed and NPC.GetMoveSpeed(u)) or 300)
	local base_sec = 53
	-- Adjust pull second for ranged projectile vs melee walk time from stand_pos to camp
	local pull_sec = base_sec + (is_ranged and 0.45 or -0.35)
	if ms < 295 then pull_sec = pull_sec - 0.35 end
	pull_sec = H.clamp(pull_sec, 49.0, 56.2)

	if sec < 45 then
		st.phase = "wait"
	end

	if st.phase == "wait" then
		if sec >= pull_sec and sec < 57.8 then
			st.phase = "aggro"
			st.aggro_at = now
		else
			local d_wait = H.dist2d(up, camp.stand_pos)
			if d_wait > 95 then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, camp.stand_pos, "stkwait" .. camp.id, 1.0, nil, force_cmd or (d_wait > 260))
			else
				-- Hold position outside spawn box so creep NEVER auto-attacks early or blocks spawn!
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, camp.stand_pos, "stkhold" .. camp.id, 3.0, nil, force_cmd)
			end
			return
		end
	end

	if st.phase == "aggro" then
		local neut = H.camp_neutrals(camp)
		if #neut == 0 then
			-- No vision or camp empty: run close to trigger spawn check, then pull
			if H.dist2d(up, camp.pos) > 260 and sec < pull_sec + 1.0 then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, camp.pos, "stkin" .. camp.id, 0.5, nil, true)
			else
				st.phase = "pull"
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, camp.pull_pos, "stkpull" .. camp.id, 0.5, nil, true)
			end
			return
		end
		table.sort(neut, function(a, b) return H.dist2d(up, Entity.GetAbsOrigin(a)) < H.dist2d(up, Entity.GetAbsOrigin(b)) end)
		local tgt = neut[1]
		local d_tgt = H.dist2d(up, Entity.GetAbsOrigin(tgt))
		local hit_started = NPC.IsAttacking(u) and (now - st.aggro_at) >= 0.18
		if hit_started or (now - st.aggro_at) >= 0.65 or (d_tgt <= (is_ranged and (atk_r - 15) or 190) and (now - st.aggro_at) >= 0.25) or sec >= 56.8 then
			st.phase = "pull"
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, camp.pull_pos, "stkpull" .. camp.id, 0.5, nil, true)
		else
			H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(tgt), "stkhit" .. camp.id, 0.8, tgt, true)
		end
		return
	end

	-- phase == "pull": sprint all the way out of spawn box, NEVER fight back!
	if H.dist2d(up, camp.pull_pos) > 95 then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, camp.pull_pos, "stkpull" .. camp.id, 0.6, nil, true)
	else
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, camp.pull_pos, "stkdone" .. camp.id, 2.0, nil, false)
	end
end

function H.run_farm_unit(me, u, used, now, cur_min)
	local idx = H.idx(u)
	local up = Entity.GetAbsOrigin(u)
	local flee_hp = 22
	if flee_hp > 0 and H.hp_pct(u) <= flee_hp then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "frmflee", 1.2, nil, true)
		return
	end
	if H.count_enemies(up, 850) > 0 then
		H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.fountain(S.team), "frmsafe", 1.0, nil, true)
		return
	end
	local camp = S.unit_camp[idx]
	if (not camp) or used[camp.id] or S.camp_cleared[camp.id] == cur_min then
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
		H.cast_creep_spells(me, { u }, tgt, now, true)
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

function Z.player_id(hero)
	local pl = Players and Players.GetLocal and Players.GetLocal() or nil
	if pl and Player and Player.GetPlayerID then
		local ok, id = pcall(Player.GetPlayerID, pl)
		if ok and type(id) == "number" then return id end
	end
	if hero and Hero and Hero.GetPlayerID then
		local ok, id = pcall(Hero.GetPlayerID, hero)
		if ok and type(id) == "number" then return id end
	end
	return S.pid or 0
end

function Z.target_near_cursor(me)
	local cur = Input and Input.GetWorldCursorPos and Input.GetWorldCursorPos() or nil
	if cur then
		local best, bd = nil, 420
		for _, h in ipairs(Heroes.GetAll() or {}) do
			if H.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
				local d = H.dist2d(Entity.GetAbsOrigin(h), cur)
				if d < bd then best, bd = h, d end
			end
		end
		if best then return best end
	end
	if Input and Input.GetNearestHeroToCursor then
		local h = Input.GetNearestHeroToCursor(S.team, Enum.TeamType.TEAM_ENEMY)
		if h and H.attackable(h) and not NPC.IsIllusion(h) then return h end
	end
	return nil
end

function Z.tick(me, now)
	local z = S.z

	-- Optional active Zealot resurrect when no zealot is alive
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

	if z.automatic and not (ui.z_autokill and ui.z_autokill:Get()) then
		z.armed, z.chain, z.automatic = nil, nil, nil
	end
	if z.chain then
		Z.advance(now)
		if not z.chain and not z.armed then z.automatic = nil end
		return
	end
	if (now - (z.scan_at or 0)) < 0.16 then return end
	z.scan_at = now
	local pid = Z.player_id(me)
	local tgt = z.armed or Z.target_near_cursor(me)
	if not z.armed and ui.z_autokill and ui.z_autokill:Get() then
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
		H.push_toast("kill", L("chn_toast_kill"), H.pretty_unit_name(NPC.GetUnitName(tgt) or ""), Entity.GetAbsOrigin(tgt), NPC.GetUnitName(tgt), "panorama/images/spellicons/chen_martyrdom_png.vtex_c", 3.5, now)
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

function H.item_widget_for(id)
	for _, grp in ipairs({
		{ "items_imp", K.ITEMS_IMP },
		{ "items_semi", K.ITEMS_SEMI },
		{ "items_other", K.ITEMS_OTHER },
		{ "items_add", K.ITEMS_ADD },
		{ "items_neu", K.ITEMS_NEU },
	}) do
		for _, k in ipairs(grp[2]) do
			if k == id then return grp[1] end
		end
	end
	return nil
end

function H.item_enabled(id)
	local def = K.ITEMS[id]
	if not def then return false end
	local wk = H.item_widget_for(id)
	local w = wk and ui[wk]
	return (w ~= nil) and w:Get(def.menu) or false
end

function H.team_count_allies(pos, rad)
	local cnt = 0
	if not pos then return 0 end
	for _, atr in pairs(S.allies) do
		if atr.alive and atr.pos and H.dist2d(pos, atr.pos) <= rad then
			cnt = cnt + 1
		end
	end
	return cnt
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
						if ui.items_on:Get() and H.item_enabled(mid) and H.cast_hero(me, mid) then return true end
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
	local neu_hp = (ui.neu_save_hp and ui.neu_save_hp:Get()) or save_hp
	local allies_n = H.team_count_allies(mp, 1200)
	for _, id in ipairs(K.SUP_ITEMS) do
		local def = K.ITEMS[id]
		if def and H.item_enabled(id) then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local cr = H.cast_range(me, ent, def)
				local req_team = (def.team and ui[def.team] and ui[def.team]:Get()) or 1
				if def.aoe then
					if H.count_enemies(mp, 950) >= aoe_min and allies_n >= req_team and H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.heal and def.target == "none" then
					if allies_n >= req_team then
						for _, atr in pairs(S.allies) do
							if atr.alive and atr.pos and H.dist2d(mp, atr.pos) <= 1150 and atr.hp_pct <= heal_hp and H.count_enemies(atr.pos, 950) > 0 then
								if H.cast_hero(me, id) then S.last_sup_t = now; return true end
							end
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
		if def and H.item_enabled(id) then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				if id == "n_mana" and (NPC.GetMana(me) * 100 / math.max(1, NPC.GetMaxMana(me))) <= 35 then
					if H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.target == "none" and H.hp_pct(me) <= neu_hp and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id) then S.last_sup_t = now; return true end
				elseif def.target == "ally" and H.hp_pct(me) <= math.max(neu_hp, heal_hp) and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id, me, mp) then S.last_sup_t = now; return true end
				elseif def.target == "pos" and H.hp_pct(me) <= math.max(neu_hp, heal_hp) and H.count_enemies(mp, 900) > 0 then
					if H.cast_hero(me, id, nil, mp) then S.last_sup_t = now; return true end
				end
			end
		end
	end
	return false
end

function H.run_wand(me, now)
	if not ui.items_on:Get() or (now - S.last_wand_t) < 0.35 then return false end
	if H.hp_pct(me) > ui.wand_hp:Get() or H.count_enemies(Entity.GetAbsOrigin(me), 1000) == 0 then return false end
	for _, id in ipairs({ "wand", "faerie" }) do
		if H.item_enabled(id) then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local chg = (id == "faerie") or ((Ability.GetCurrentCharges and Ability.GetCurrentCharges(ent) or 0) > 0)
				if chg and H.cast_hero(me, id) then S.last_wand_t = now; return true end
			end
		end
	end
	return false
end

function H.run_interrupt(me, now)
	if not ui.int_on:Get() or (now - S.last_int_t) < 0.12 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(S.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln then
			local is_tp = NPC.HasModifier(etr.u, "modifier_teleporting")
			local is_ch = NPC.IsChannellingAbility(etr.u)
			if (is_tp and ui.int_tp:Get()) or (is_ch and ui.int_chan:Get()) then
				-- 1. Hero interrupt items
				for _, id in ipairs(K.INT_ITEMS) do
					if ui.items_on:Get() and ui.int_tools:Get(K.ITEMS[id].menu) then
						local ok, ent = H.can_cast(me, id, false)
						if ok and ent and H.dist2d(mp, etr.pos) <= H.cast_range(me, ent, K.ITEMS[id]) then
							if H.cast_hero(me, id, etr.u, etr.pos) then
								S.last_int_t = now
								H.push_toast("save", L("chn_toast_int"), H.pretty_unit_name(NPC.GetUnitName(etr.u) or ""), etr.pos, NPC.GetUnitName(etr.u), K.ITEMS[id].icon, 3.0, now)
								return true
							end
						end
					end
				end

				-- 2. Compute remaining TP/channel time so creeps only chase reachable interrupts
				local rem_t = 3.0
				if is_tp and NPC.GetModifier and Modifier and Modifier.GetDieTime then
					local mod = NPC.GetModifier(etr.u, "modifier_teleporting")
					if mod then
						local ok_d, dt_end = pcall(Modifier.GetDieTime, mod)
						if ok_d and type(dt_end) == "number" and dt_end > now then
							rem_t = H.clamp(dt_end - now, 0.35, 5.0)
						end
					end
				end

				-- 3. In-range instant cast (exec_fast = true), track closest reachable sprint candidate
				local best_chase, best_d = nil, 1101
				for _, u in ipairs(S.units) do
					if H.alive_npc(u) and not H.muted(u) then
						local up = Entity.GetAbsOrigin(u)
						local uid = H.idx(u)
						if ui.int_tools:Get("enraged_wildkin_hurricane") and H.try_hurricane_vector(me, u, etr.u, now) then
							S.last_int_t = now
							S.int_chase[uid] = nil
							return true
						end
						for _, sp in ipairs(H.unit_spells(u, uid, now)) do
							if K.INT_CREEP_SPELLS[sp.name] and Ability.IsCastable(sp.ab, NPC.GetMana(u)) then
								local mkey = (sp.name == "mud_golem_hurl_big_boulder") and "mud_golem_hurl_boulder" or sp.name
								local is_root = (K.DISABLE_KIND[sp.name] == "root")
								local listed = false
								for _, cs in ipairs(K.INT_CREEP_LIST) do
									if cs.name == mkey then listed = true; break end
								end
								local allowed = (not listed) or (ui.int_tools:Get(mkey) == true)
								if is_root and not (is_tp and ui.int_tp:Get()) then allowed = false end
								if allowed then
									local cr = (sp.cr and sp.cr > 0) and sp.cr or 350
									local d = H.dist2d(up, etr.pos)
									if d <= cr and sp.name ~= "enraged_wildkin_hurricane" and H.can_order() then
										S.last_int_t = now
										S.int_chase[uid] = nil
										if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
											H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, etr.u, etr.pos, u, sp.ab, true)
										elseif H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
											H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, etr.pos, u, sp.ab, true)
										else
											H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, up, u, sp.ab, true)
										end
										H.push_toast("save", L("chn_toast_int"), H.pretty_unit_name(NPC.GetUnitName(etr.u) or ""), etr.pos, NPC.GetUnitName(etr.u), "panorama/images/spellicons/" .. mkey .. "_png.vtex_c", 3.0, now)
										return true
									elseif d > cr and d <= 1100 and d < best_d then
										local ms = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(u)) or 320
										if ((d - cr) / math.max(200, ms)) <= (rem_t + 0.35) then
											best_chase, best_d = u, d
										end
									end
								end
							end
						end
					end
				end

				-- 4. No hero item / in-range creep -> sprint closest capable creep to cancel!
				if best_chase then
					local buid = H.idx(best_chase)
					S.int_chase[buid] = { target = etr.u, until_t = now + 0.55 }
					H.order_one(best_chase, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, etr.pos, "intmv" .. H.idx(etr.u), 0.25, nil, true)
					return true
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
		local bun = NPC.GetUnitName(best) or ""
		local pi_t = K.PERS_BY_UNIT[bun]
		local creep_ic = pi_t and pi_t.rec and pi_t.rec.icon or nil
		H.push_toast("info", L("chn_toast_pers"), H.pretty_unit_name(bun), Entity.GetAbsOrigin(best), nil, creep_ic, 3.0, now, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c")
		return true
	end
	return false
end

function H.run_recall_742a(me, now)
	if not ui.pers_recall:Get() or H.hog_channel(me) then return false end
	if (now - (S.last_recall_t or 0)) < 2.5 then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	if H.count_enemies(mp, 600) > 0 then return false end
	local ok, p = H.can_cast(me, "persuasion", false)
	if not ok or not p then return false end
	local thr = ui.pers_recall_hp:Get()
	for _, u in ipairs(S.units) do
		if H.alive_npc(u) then
			local un = NPC.GetUnitName(u) or ""
			local is_pers = NPC.HasModifier(u, "modifier_chen_holy_persuasion")
				or (NPC.IsNeutral and NPC.IsNeutral(u))
				or (un:find("^npc_dota_neutral_") ~= nil)
			if is_pers and H.hp_pct(u) <= thr then
				local up = Entity.GetAbsOrigin(u)
				if up and H.dist2d(mp, up) > 700 then
					local danger = H.count_enemies(up, 1100) > 0
					if not danger and NPCs and NPCs.InRadius then
						for _, n in ipairs(NPCs.InRadius(up, 750, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
							if H.alive_npc(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) then
								danger = true; break
							end
						end
					end
					if danger and H.cast_hero(me, "persuasion", me, mp) then
						S.last_recall_t = now
						local pi_t = K.PERS_BY_UNIT[un]
						local creep_ic = pi_t and pi_t.rec and pi_t.rec.icon or nil
						local pname = H.pretty_unit_name(un)
						H.log("recall -> " .. pname .. string.format(" (%.0f%% HP)", H.hp_pct(u)))
						H.push_toast("info", L("chn_toast_recall"), pname, up, nil, creep_ic, 3.0, now, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c")
						return true
					end
				end
			end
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
	local allow_ill = ui.target_works_on and ui.target_works_on:Get("Illusions")
	local allow_clone = (not ui.target_works_on) or ui.target_works_on:Get("Clones")
	local allow_bear = (not ui.target_works_on) or ui.target_works_on:Get("Spirit Bear")
	if ui.target_style and ui.target_style:Get() == 0 and H.attackable(S.combo_locked) then
		if H.dist2d(mp, Entity.GetAbsOrigin(S.combo_locked)) <= r then
			return S.combo_locked
		end
	end
	local cur = Input.GetWorldCursorPos()
	local best, bsc = nil, math.huge
	for _, h in ipairs(Heroes.InRadius(mp, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.attackable(h) then
			local is_ill = NPC.IsIllusion and NPC.IsIllusion(h)
			local is_clone = NPC.IsTempestDouble and NPC.IsTempestDouble(h)
			local is_bear = (NPC.GetUnitName and (NPC.GetUnitName(h) or ""):find("spirit_bear", 1, true) ~= nil)
			if (not is_ill or allow_ill) and (not is_clone or allow_clone) and (not is_bear or allow_bear) then
				local d = cur and H.dist2d(cur, Entity.GetAbsOrigin(h)) or H.dist2d(mp, Entity.GetAbsOrigin(h))
				if d < bsc then bsc = d; best = h end
			end
		end
	end
	S.combo_locked = best
	return best
end

function H.hitrun(me, t, now)
	if not H.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	if not mp or not tp then return end
	local pl = Players.GetLocal()
	if not pl then return end

	local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(me) or 600) + (NPC.GetAttackRangeBonus and NPC.GetAttackRangeBonus(me) or 0)
	local hr_on = (ui.hitrun and ui.hitrun:Get() == true)
	local kite_on = hr_on and (ui.kiting and ui.kiting:Get() == true)
	local keep_pct = (ui.keep_dist and ui.keep_dist:Get()) or 82
	local eff_keep = math.min(atk_r - 25, atk_r * (keep_pct / 100.0))
	local mv = (ui.move_mode and ui.move_mode:Get()) or 0 -- 0=To target, 1=To cursor, 2=Stand still
	local d = H.dist2d(mp, tp)

	local function do_move(dst, min_gap)
		if not dst then return end
		if (now - (S.last_move_at or 0)) < (min_gap or 0.14) then return end
		dst = H.clamp_traversable(mp, dst)
		if H.dist2d(mp, dst) < 28 then return end
		if S.last_move_pos and H.dist2d(dst, S.last_move_pos) < 35 and (now - (S.last_move_at or 0)) < 0.40 then return end
		Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, nil,
			ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
		S.last_move_at = now
		S.last_move_pos = Vector(dst.x, dst.y, dst.z)
	end

	local function move_step()
		if mv == 2 then return end -- Stand still
		-- 1. True Hit -> Step Away -> Hit -> Step Away Kiting (strictly bounded by eff_keep!)
		if kite_on then
			local target_ring = math.max(100, eff_keep)
			local back_max = target_ring - 25
			local chase_min = math.max(target_ring + 45, atk_r)
			-- 1a. Too close to enemy -> step back ONLY to target_ring (never overshoot past atk_r!)
			if d < back_max then
				local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
				if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
				local nx, ny = ax, ay
				if mv == 1 then
					local cp = Input.GetWorldCursorPos()
					if cp then
						local cx, cy, cl = H.norm2d(cp.x - mp.x, cp.y - mp.y)
						if cl > 45 and (cx * ax + cy * ay) > 0.15 then
							nx, ny = cx, cy
						end
					end
				end
				local step_d = H.clamp(target_ring - d, 65, 220)
				local away = H.clamp_traversable(mp, Vector(mp.x + nx * step_d, mp.y + ny * step_d, mp.z))
				if H.dist2d(mp, away) < 55 then
					local c45, s45 = 0.70710678, 0.70710678
					local a1 = H.clamp_traversable(mp, Vector(mp.x + (nx * c45 - ny * s45) * step_d, mp.y + (nx * s45 + ny * c45) * step_d, mp.z))
					local a2 = H.clamp_traversable(mp, Vector(mp.x + (nx * c45 + ny * s45) * step_d, mp.y + (-nx * s45 + ny * c45) * step_d, mp.z))
					away = (H.dist2d(a1, tp) >= H.dist2d(a2, tp)) and a1 or a2
				end
				do_move(away, 0.14)
				return
			end
			-- 1b. Enemy left attack range -> chase cleanly back to target_ring
			if mv == 0 and d > chase_min then
				local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
				local dst = (math.abs(ax) >= 0.01 or math.abs(ay) >= 0.01)
					and Vector(tp.x + ax * target_ring, tp.y + ay * target_ring, tp.z) or tp
				do_move(dst, 0.14)
				return
			end
			-- 1c. Inside [back_max, chase_min]: hold target_ring cleanly (no ping-pong!)
			if mv == 1 then
				do_move(Input.GetWorldCursorPos(), 0.14)
			end
			return
		end

		-- 2. Move to cursor
		if mv == 1 then
			do_move(Input.GetWorldCursorPos(), 0.14)
			return
		end

		-- 3. Move to target (respects Keep Distance % with 45u hysteresis — ZERO oscillation!)
		local stop_r = hr_on and math.min(atk_r - 25, math.max(eff_keep, 100)) or math.min(atk_r - 35, 510)
		if hr_on and eff_keep > 90 and d < (eff_keep - 45) then
			local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
			if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
			do_move(Vector(tp.x + ax * stop_r, tp.y + ay * stop_r, tp.z), 0.16)
			return
		end
		local chase_r = math.max(stop_r + 25, atk_r - 20)
		if d > chase_r then
			local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
			local dst = (stop_r > 60 and (math.abs(ax) >= 0.01 or math.abs(ay) >= 0.01))
				and Vector(tp.x + ax * stop_r, tp.y + ay * stop_r, tp.z) or tp
			do_move(dst, 0.16)
		end
	end

	-- Strict OnProjectile-Synced Attack / Move FSM (zero cancelled swings, zero order spam!)
	local can_atk = (not ui.attack_in_combo or ui.attack_in_combo:Get())
		and not (NPC.HasState and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE))
		and not (NPC.HasState and NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED))
	local chase_atk_r = (mv == 0) and (atk_r + 200) or (atk_r + 45)
	if (not can_atk) or d > chase_atk_r then
		move_step()
		return
	end

	local atk_cd = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 0.90
	local since_launch = now - (S.last_atk_launch_at or 0)
	local since_cmd = now - (S.last_atk_at or 0)
	local target_changed = (S.last_atk_target ~= t)
	local attacking_now = (NPC.IsAttacking and NPC.IsAttacking(me) == true)

	if hr_on then
		local atk_pt = H.clamp(atk_cd * 0.28, 0.14, 0.34)
		local ready = since_launch >= math.max(0.16, atk_cd - atk_pt)
		local atk_pending = (S.last_atk_at or 0) > (S.last_atk_launch_at or 0)
		local swing_wait = H.clamp(atk_cd * 0.60 + 0.35, 0.55, 1.35)

		-- RULE #1: NEVER move/kite while attack swing is pending or hero is mid-animation!
		if atk_pending and (not target_changed) then
			if attacking_now or since_cmd < swing_wait then
				return
			end
		end

		-- RULE #2: Attack cooldown ready -> issue AttackTarget ONCE and wait for OnProjectile launch!
		if ready and (not attacking_now or target_changed or since_cmd >= swing_wait) and since_cmd >= 0.14 then
			Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, t, tp, nil,
				ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
			S.last_atk_at = now
			S.last_atk_target = t
			S.last_move_pos = nil
			return
		end

		-- RULE #3: Projectile launched and attack on cooldown -> cancel backswing & kite smoothly!
		if (not ready) and (not atk_pending) and since_launch >= 0.02 then
			move_step()
		end
	else
		if (not attacking_now or target_changed) and since_cmd >= 0.25 then
			Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, t, tp, nil,
				ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
			S.last_atk_at = now
			S.last_atk_target = t
			S.last_move_pos = nil
		end
	end
end

function H.run_combo(me, t, now, harass)
	if not H.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	-- Linken breaker (respects drag priority, includes Penitence + 18 items)
	if (not harass) and ui.items_on:Get() and NPC.IsLinkensProtected and NPC.IsLinkensProtected(t) then
		local link_by_menu = { [K.SPELLS.penitence.menu] = "penitence" }
		for _, id in ipairs(K.LINKEN_ITEMS) do
			if K.ITEMS[id] then link_by_menu[K.ITEMS[id].menu] = id end
		end
		for _, mname in ipairs(ui.linken_items:ListEnabled() or {}) do
			local id = link_by_menu[mname]
			local def = id and (id == "penitence" and K.SPELLS.penitence or K.ITEMS[id])
			if id and def and (id ~= "hurricane_pike" or not ui.pike_mode or ui.pike_mode:Get() == 0) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and H.dist2d(mp, tp) <= H.cast_range(me, ent, def) then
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
		local dist_t = H.dist2d(mp, tp)
		local my_hp = H.hp_pct(me)
		local my_mp = NPC.GetMana(me) * 100 / math.max(1, NPC.GetMaxMana(me))
		local n_en = H.count_enemies(mp, 950)
		local n_al = H.team_count_allies(mp, 1200)
		local t_stun = NPC.HasState and (NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED) or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_HEXED))
		local t_hex = NPC.HasState and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_HEXED)
		local no_ov = ui.hex_no_overlap and ui.hex_no_overlap:Get()
		for _, id in ipairs(K.OFF_ITEMS) do
			local def = K.ITEMS[id]
			if def and H.item_enabled(id) then
				local skip = false
				if id == "bkb" then
					skip = (n_en < ui.bkb_enemies:Get()) and (my_hp > ui.bkb_hp:Get())
				elseif id == "blink" then
					local bd = ui.blink_dist:Get()
					skip = dist_t <= (bd + 220)
				elseif id == "hurricane_pike" then
					skip = ui.pike_mode and ui.pike_mode:Get() ~= 0
				elseif id == "soul_ring" then
					skip = (my_hp < ui.soul_ring_hp:Get()) or (my_mp >= 75)
				elseif id == "bloodstone" or id == "ghost" or id == "blade_mail" or id == "manta" then
					skip = (my_hp > ui.bloodstone_hp:Get()) or (n_en == 0)
				elseif id == "phase_boots" then
					skip = not (NPC.IsRunning and NPC.IsRunning(me))
				elseif id == "refresher" then
					local ok_h, hog = H.get_action(me, "hand_of_god")
					local hcd = (ok_h and Ability.GetCooldownTimeRemaining) and Ability.GetCooldownTimeRemaining(ok_h) or 0
					skip = (hcd < 20) or (n_en == 0)
				elseif def.team and ui[def.team] then
					skip = n_al < ui[def.team]:Get()
				elseif (id == "hex" or id == "abyssal") and no_ov and t_stun then
					skip = not (id == "abyssal" and ui.use_in_stun and ui.use_in_stun:Get(def.menu))
				elseif (id == "orchid" or id == "bloodthorn" or id == "nullifier") and t_stun then
					skip = not (ui.use_in_stun and ui.use_in_stun:Get(def.menu))
				elseif (id == "atos" or id == "gungnir") and t_hex then
					skip = not (ui.root_in_hex and ui.root_in_hex:Get())
				end
				if not skip then
					local ok, ent = H.can_cast(me, id, false)
					if ok and ent then
						local cr = H.cast_range(me, ent, def)
						if (def.target == "none" and (def.range or 0) == 0) or dist_t <= cr then
							if id == "blink" then
								local bp = H.extend2d(tp, mp, ui.blink_dist:Get())
								if H.cast_hero(me, id, nil, bp) then return end
							elseif id == "mjollnir" then
								if H.cast_hero(me, id, me, mp) then return end
							else
								if H.cast_hero(me, id, t, tp) then return end
							end
						end
					end
				end
			end
		end
		for _, id in ipairs(K.NEU_OFF) do
			local def = K.ITEMS[id]
			if def and H.item_enabled(id) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and ((def.target == "none" and (def.range or 0) == 0) or dist_t <= H.cast_range(me, ent, def)) then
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
	S.unit_mode = {}
	S.unit_camp = {}
	S.stack_st = {}
	S.sent = {}
	S.tick_t = 0
	S.force_mode_tick = true
	S.budget = math.max(S.budget or 0, #S.units + 6)
end

function H.set_one_mode(u_idx, mode)
	S.unit_mode[u_idx] = (mode == "follow") and nil or mode
	S.unit_camp[u_idx] = nil
	S.stack_st[u_idx] = nil
	S.sent[u_idx] = nil
	S.tick_t = 0
	S.force_mode_tick = true
	S.budget = math.max(S.budget or 0, 6)
end

function H.tick_creeps(me, now)
	if (not S.force_mode_tick) and now < S.tick_t then return end
	local force_cmd = S.force_mode_tick
	S.force_mode_tick = false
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
		S.stack_st = {}
	end
	local used_camps = {}
	local auto_list = {}
	for _, u in ipairs(list) do
		local id = H.idx(u)
		local ic = S.int_chase[id]
		if ic and now < (ic.until_t or 0) and H.attackable(ic.target)
			and (NPC.HasModifier(ic.target, "modifier_teleporting") or NPC.IsChannellingAbility(ic.target)) then
			S.busy[id] = true
		else
			if ic then S.int_chase[id] = nil end
			local um = S.unit_mode[id]
			if um == "push" then
				H.push_units(me, { u }, now, H.pick_lane(me, Entity.GetAbsOrigin(u), 0), force_cmd)
			elseif um == "push_max" then
				H.push_units(me, { u }, now, H.pick_lane(me, Entity.GetAbsOrigin(u), 1), force_cmd)
			elseif um == "stack" then
				H.run_stack_unit(u, used_camps, cur_min, force_cmd)
			elseif um == "farm" then
				H.run_farm_unit(me, u, used_camps, now, cur_min)
			else
				auto_list[#auto_list + 1] = u
			end
		end
	end
	if #auto_list == 0 then return end
	if S.mode == "push" then
		S.active_target = H.push_units(me, auto_list, now, nil, force_cmd)
		return
	end
	if S.mode == "push_max" then
		S.active_target = H.push_units(me, auto_list, now, H.pick_lane(me, Entity.GetAbsOrigin(me), 1), force_cmd)
		return
	end
	if S.mode == "stack" then
		for _, u in ipairs(auto_list) do H.run_stack_unit(u, used_camps, cur_min, force_cmd) end
		return
	end
	if S.mode == "farm" then
		for _, u in ipairs(auto_list) do H.run_farm_unit(me, u, used_camps, now, cur_min) end
		return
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
-- Visuals: Unit Control Panel, Badges & Conflict Banner
-- ============================================================================
function H.draw_unit_panel(scr, now_t)
	local h = S.hud
	local enabled = (ui.pnl_on and ui.pnl_on:Get() == true)
	if not enabled and not R.pnl_motion then
		h.pnl_rect = nil; h.pnl_grip = nil; h.pnl_btns = {}; h.drag_target = nil; h.pending_btn = nil
		h.pnl_x_percent, h.pnl_y_percent = nil, nil
		return
	end
	local clk = os.clock()
	local motion = R.pnl_motion or {}
	R.pnl_motion = motion
	local presence = H.hud_tween(motion, "presence", enabled and 1 or 0, clk, enabled and 0.18 or 0.14, 0)
	if presence < 1 then
		h.pnl_rect = nil; h.pnl_grip = nil; h.pnl_btns = {}
	end
	if presence <= 0 then
		if not enabled then
			R.pnl_motion = nil
			h.drag_target = nil; h.pending_btn = nil
			h.pnl_x_percent, h.pnl_y_percent = nil, nil
		end
		return
	end
	H.load_hud_prefs()
	H.hud_update_drag(scr)
	H.ensure_render()
	local allow_hov = (presence >= 1 and h.drag_target == nil and (not (Menu and Menu.Opened and Menu.Opened()) or H.hud_editing()))
	local th = H.panel_theme()
	local pal = H.clone_palette(th)
	local ac = pal.accent
	local compact = (ui.pnl_compact and ui.pnl_compact:Get() == true)
	local base_rh = H.clamp(math.floor((h.pnl_row_h or 40) + 0.5), 30, 56)
	local row_h = compact and math.max(30, base_rh - 6) or base_rh
	local row_gap = compact and 4 or 6
	local pad_x = 12
	local hdr_h = 34
	local all_h = H.clamp(row_h - 10, 24, 34)
	local bot_pad = 16
	local fs_btn = H.clamp(math.floor(row_h * 0.29 + 0.5), 10, 13)
	local fs_name = H.clamp(math.floor(row_h * 0.30 + 0.5), 11, 14)
	local fs_hp = H.clamp(math.floor(row_h * 0.26 + 0.5), 9, 12)
	local btn_gap = 5
	local modes = {
		{ k = "follow", lbl = L("chn_pnl_fol"), col = Color(86, 178, 255, 255) },
		{ k = "push", lbl = L("chn_pnl_psh"), col = Color(255, 168, 66, 255) },
		{ k = "push_max", lbl = L("chn_pnl_max"), col = Color(242, 96, 98, 255) },
		{ k = "stack", lbl = L("chn_pnl_stk"), col = Color(178, 132, 255, 255) },
		{ k = "farm", lbl = L("chn_pnl_frm"), col = Color(96, 214, 138, 255) },
	}
	local max_lw = 38
	for _, m in ipairs(modes) do
		local lw = H.text_size(R.font_b, fs_btn, m.lbl).x
		if lw > max_lw then max_lw = lw end
	end
	local min_btn_w = math.max(54, math.ceil(max_lw + 18))
	local min_left = 186
	local min_w = min_left + (#modes * min_btn_w) + ((#modes - 1) * btn_gap) + pad_x * 2 + 6
	h.rs_min_w = min_w
	local w = math.floor(H.clamp(h.pnl_w or 560, min_w, math.max(min_w, math.min(980, scr.x - 24))))
	local extra_w = math.max(0, w - min_w)
	local left_col = math.floor(min_left + extra_w * 0.42)
	local right_w = w - left_col - pad_x - 5
	local btn_w = math.floor((right_w - (#modes - 1) * btn_gap) / #modes)
	local btn_x0 = w - pad_x - 5 - (#modes * btn_w + (#modes - 1) * btn_gap)

	local n_rows = math.max(1, math.min(8, #S.units))
	local top_h = hdr_h + 8 + all_h + 10
	local list_h = n_rows * row_h + math.max(0, n_rows - 1) * row_gap
	local hh = top_h + list_h + bot_pad

	if H.hud_editing() and h.drag_target ~= "pnl" and h.drag_target ~= "pnl_resize" then
		H.hud_place_axis(h, "pnl_x", ui.hud_px, "pnl_x", scr.x - w)
		H.hud_place_axis(h, "pnl_y", ui.hud_py, "pnl_y", scr.y - hh)
	else
		h.pnl_x_percent, h.pnl_y_percent = nil, nil
	end

	local px = math.floor(H.clamp(h.pnl_pos.x, 6, math.max(6, scr.x - w - 6)))
	local py = math.floor(H.clamp(h.pnl_pos.y, 6, math.max(6, scr.y - hh - 6)))
	h.pnl_pos.x, h.pnl_pos.y = px, py
	local vis_h = math.max(1, math.floor(hh * presence + 0.5))
	if enabled and presence == 1 then
		h.pnl_rect = { x = px, y = py, w = w, h = hh }
		h.pnl_grip = { x = px + w - 20, y = py + hh - 20, w = 20, h = 20 }
	end
	h.pnl_btns = {}
	h.rs_rows = n_rows

	-- Panel frame with smooth fade & adaptive WCAG contrast palette
	local bg_col = H.panel_alpha(pal.bg, 0.96 * presence)
	H.panel_frame(px, py, w, vis_h, th, bg_col, math.min(10, vis_h * 0.5), 0.96 * presence, false, presence < 1)
	if H.hud_editing() and presence >= 1 then
		Render.Rect(Vec2(px - 1, py - 1), Vec2(px + w + 1, py + hh + 1), H.panel_alpha(ac, 0.65), 11, Enum.DrawFlags.RoundCornersAll, 1.5)
	end
	if presence < 1 then
		Render.PushClip(Vec2(px, py), Vec2(px + w, py + vis_h), false)
	end

	-- Header bar
	local hx = px + pad_x
	local h_ic = H.img(K.HERO_ICON)
	if h_ic then
		H.hud_image(h_ic, Vec2(hx, py + 8), Vec2(18, 18), Color(255, 255, 255, math.floor(245 * presence)), 4)
		hx = hx + 25
	end
	local title_txt = L("chn_pnl_title")
	local t_sz = H.text_size(R.font_b, 12, title_txt)
	Render.Text(R.font_b, 12, title_txt, Vec2(hx, math.floor(py + (hdr_h - t_sz.y) * 0.5)), H.panel_alpha(pal.text, presence))
	-- Count pill badge
	local cnt_txt = tostring(#S.units)
	local c_sz = H.text_size(R.font_b, 10, cnt_txt)
	local pill_w = math.max(20, math.ceil(c_sz.x + 12))
	local pill_x = math.floor(hx + t_sz.x + 8)
	local pill_y = py + math.floor((hdr_h - 17) * 0.5)
	H.panel_fill(pill_x, pill_y, pill_w, 17, H.panel_alpha(pal.wash(ac, 0.25), presence), 9)
	Render.Rect(Vec2(pill_x, pill_y), Vec2(pill_x + pill_w, pill_y + 17), H.panel_alpha(ac, 0.62 * presence), 9, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(R.font_b, 10, cnt_txt, Vec2(math.floor(pill_x + (pill_w - c_sz.x) * 0.5), math.floor(pill_y + (17 - c_sz.y) * 0.5)), H.panel_alpha(ac, presence))

	-- Vector close button with smooth hover tween
	local cb_sz = 20
	local cx_x, cx_y = px + w - pad_x - cb_sz, py + math.floor((hdr_h - cb_sz) * 0.5)
	local xhov = allow_hov and Input.IsCursorInRect(cx_x, cx_y, cb_sz, cb_sz)
	local x_t = H.hud_tween(motion, "hov_close", xhov and 1 or 0, clk, 0.11, 0)
	local xbg = H.panel_lerp_col(pal.btn_idle, Color(242, 96, 98, 72), x_t)
	local xbdr = H.panel_lerp_col(pal.btn_bdr, Color(242, 96, 98, 190), x_t)
	H.panel_fill(cx_x, cx_y, cb_sz, cb_sz, H.panel_alpha(xbg, presence), 5)
	Render.Rect(Vec2(cx_x, cx_y), Vec2(cx_x + cb_sz, cx_y + cb_sz), H.panel_alpha(xbdr, presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
	local ccx, ccy = cx_x + cb_sz * 0.5, cx_y + cb_sz * 0.5
	local xcol = H.panel_alpha(H.panel_lerp_col(pal.muted, Color(255, 220, 220, 255), x_t), presence)
	Render.Line(Vec2(ccx - 3.5, ccy - 3.5), Vec2(ccx + 3.5, ccy + 3.5), xcol, 1.5)
	Render.Line(Vec2(ccx + 3.5, ccy - 3.5), Vec2(ccx - 3.5, ccy + 3.5), xcol, 1.5)
	if enabled and presence == 1 then
		h.pnl_btns[#h.pnl_btns + 1] = { id = "close_pnl", x = cx_x, y = cx_y, w = cb_sz, h = cb_sz }
	end

	-- Divider below header
	Render.FilledRect(Vec2(px + pad_x, py + hdr_h), Vec2(px + w - pad_x, py + hdr_h + 1), H.panel_alpha(pal.divider, presence))

	-- Helper to draw a crisp animated mode button
	local function draw_mode_btn(key_id, bx, by, bw, bh, lbl, mc, act, hov)
		local ht = H.hud_tween(motion, "hv_" .. key_id, hov and 1 or 0, clk, 0.10, 0)
		local at = H.hud_tween(motion, "ac_" .. key_id, act and 1 or 0, clk, 0.14, act and 1 or 0)
		local m_read = pal.readable(mc)
		local idle_bg = H.panel_lerp_col(pal.btn_idle, pal.btn_hov, ht)
		local act_bg = H.panel_alpha(mc, 0.24 + 0.12 * ht)
		local fill_c = H.panel_lerp_col(idle_bg, act_bg, at)
		local bdr_idle = H.panel_lerp_col(pal.btn_bdr, H.panel_alpha(mc, 0.58), ht)
		local bdr_act = H.panel_alpha(mc, 0.85 + 0.15 * ht)
		local bdr_c = H.panel_lerp_col(bdr_idle, bdr_act, at)
		H.panel_fill(bx, by, bw, bh, H.panel_alpha(fill_c, presence), 5)
		Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), H.panel_alpha(bdr_c, presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
		local lsz = H.text_size(R.font_b, fs_btn, lbl)
		local tc_idle = H.panel_lerp_col(pal.muted, pal.text, ht)
		local tc_act = pal.is_dark and Color(255, 255, 255, 255) or m_read
		local tc = H.panel_alpha(H.panel_lerp_col(tc_idle, tc_act, at), presence)
		Render.Text(R.font_b, fs_btn, lbl, Vec2(math.floor(bx + (bw - lsz.x) * 0.5), math.floor(by + (bh - lsz.y) * 0.5)), tc)
	end

	-- Recessed ALL control strip
	local all_y = py + hdr_h + 8
	H.panel_fill(px + pad_x - 2, all_y - 3, w - pad_x * 2 + 4, all_h + 6, H.panel_alpha(pal.strip, presence), 7)
	Render.Rect(Vec2(px + pad_x - 2, all_y - 3), Vec2(px + w - pad_x + 2, all_y + all_h + 3), H.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)
	local all_txt = L("chn_pnl_all")
	local all_sz = H.text_size(R.font_b, fs_btn, all_txt)
	Render.Text(R.font_b, fs_btn, all_txt, Vec2(px + pad_x + 8, math.floor(all_y + (all_h - all_sz.y) * 0.5)), H.panel_alpha(pal.muted, presence))
	for i, m in ipairs(modes) do
		local bx = px + btn_x0 + (i - 1) * (btn_w + btn_gap)
		local act = (m.k == "follow" and S.mode == nil) or (S.mode == m.k)
		local hov = allow_hov and Input.IsCursorInRect(bx, all_y, btn_w, all_h)
		draw_mode_btn("all_" .. m.k, bx, all_y, btn_w, all_h, m.lbl, m.col, act, hov)
		if enabled and presence == 1 then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "all", mode = m.k, x = bx, y = all_y, w = btn_w, h = all_h }
		end
	end

	local function draw_grip()
		if not h.pnl_grip then return end
		local ghov = (h.drag_target == "pnl_resize") or (allow_hov and Input.IsCursorInRect(h.pnl_grip.x, h.pnl_grip.y, h.pnl_grip.w, h.pnl_grip.h))
		local gt = H.hud_tween(motion, "hv_grip", ghov and 1 or 0, clk, 0.10, 0)
		local gcol = H.panel_alpha(H.panel_lerp_col(pal.muted, ac, gt), (0.52 + 0.48 * gt) * presence)
		local rx, ry = px + w - 5, py + hh - 4
		Render.Line(Vec2(rx - 9, ry), Vec2(rx, ry - 9), gcol, 1.3)
		Render.Line(Vec2(rx - 5, ry), Vec2(rx, ry - 5), gcol, 1.3)
		Render.Line(Vec2(rx - 1, ry), Vec2(rx, ry - 1), gcol, 1.3)
	end

	-- Absolute screen Y start for unit rows (prevents overlapping ALL bar)
	local list_y = py + top_h

	-- Empty state
	if #S.units == 0 then
		H.panel_fill(px + pad_x - 2, list_y, w - pad_x * 2 + 4, row_h, H.panel_alpha(pal.card, presence), 7)
		Render.Rect(Vec2(px + pad_x - 2, list_y), Vec2(px + w - pad_x + 2, list_y + row_h), H.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)
		local esz = H.text_size(R.font_n, 11, L("chn_pnl_empty"))
		Render.Text(R.font_n, 11, L("chn_pnl_empty"), Vec2(math.floor(px + (w - esz.x) * 0.5), math.floor(list_y + (row_h - esz.y) * 0.5)), H.panel_alpha(pal.muted, presence))
		draw_grip()
		if presence < 1 then Render.PopClip() end
		return
	end

	-- Damped HP bars smoothing factor (exponential decay, 1 - exp(-22 * dt))
	local dt = H.clamp(R.hud_dt or 0.016, 0.001, 0.1)
	local hp_damp = 1 - math.exp(-22 * dt)
	local bh = H.clamp(row_h - 12, 22, 34)
	local ic_sz = H.clamp(row_h - 14, 18, 28)
	local seen_hp = {}
	for i = 1, n_rows do
		local u = S.units[i]
		local uid = H.idx(u)
		seen_hp[uid] = true
		local ry = list_y + (i - 1) * (row_h + row_gap)
		local un = NPC.GetUnitName(u) or "unit"
		local hp_raw = H.clamp(H.hp_pct(u), 0, 100)
		local hp_key = "hp_" .. tostring(uid)
		local hp_prev = motion[hp_key]
		if hp_prev == nil then hp_prev = hp_raw end
		local hp_p = hp_prev + (hp_raw - hp_prev) * hp_damp
		if math.abs(hp_raw - hp_p) < 0.05 then hp_p = hp_raw end
		motion[hp_key] = hp_p
		local hc_raw = (hp_p > 55) and Color(96, 214, 138, 255) or ((hp_p > 28) and Color(255, 198, 72, 255) or Color(242, 96, 98, 255))
		local hc = pal.readable(hc_raw)

		-- Row card background
		local r_hov = allow_hov and Input.IsCursorInRect(px + pad_x - 2, ry, w - pad_x * 2 + 4, row_h)
		local r_t = H.hud_tween(motion, "rh_" .. tostring(uid), r_hov and 1 or 0, clk, 0.10, 0)
		local r_bg = H.panel_lerp_col(pal.card, pal.btn_idle, r_t * 0.55)
		H.panel_fill(px + pad_x - 2, ry, w - pad_x * 2 + 4, row_h, H.panel_alpha(r_bg, presence), 7)
		Render.Rect(Vec2(px + pad_x - 2, ry), Vec2(px + w - pad_x + 2, ry + row_h), H.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)

		-- Left icon (aspect-preserving UV crop via H.hud_image)
		local ix = px + pad_x + 5
		local iy = ry + math.floor((row_h - ic_sz) * 0.5)
		local pi_t = K.PERS_BY_UNIT[un]
		local ic_path = (pi_t and pi_t.rec and pi_t.rec.icon)
			or (un:find("zealot") and "panorama/images/spellicons/chen_zealot_png.vtex_c")
			or "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c"
		local ic_img = H.img(ic_path)
		if ic_img then
			H.hud_image(ic_img, Vec2(ix, iy), Vec2(ic_sz, ic_sz), Color(255, 255, 255, math.floor(242 * presence)), 5)
			Render.Rect(Vec2(ix, iy), Vec2(ix + ic_sz, iy + ic_sz), H.panel_alpha(hc, 0.52 * presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
		else
			H.panel_fill(ix, iy, ic_sz, ic_sz, H.panel_alpha(pal.btn_idle, presence), 5)
			Render.FilledCircle(Vec2(ix + ic_sz * 0.5, iy + ic_sz * 0.5), 3.5, H.panel_alpha(hc, presence))
		end

		-- Name, HP% and damped HP bar
		local tx = ix + ic_sz + 8
		local tx_end = px + btn_x0 - 12
		local info_w = math.max(60, tx_end - tx)
		local hp_txt = string.format("%.0f%%", hp_raw)
		local hsz = H.text_size(R.font_b, fs_hp, hp_txt)
		local nm = H.fit_text(R.font_b, fs_name, H.pretty_unit_name(un), info_w - hsz.x - 6)
		local nsz = H.text_size(R.font_b, fs_name, nm)
		local bar_h = 4
		local block_h = nsz.y + 4 + bar_h
		local line_y = ry + math.floor((row_h - block_h) * 0.5)
		Render.Text(R.font_b, fs_name, nm, Vec2(tx, line_y), H.panel_alpha(pal.text, presence))
		Render.Text(R.font_b, fs_hp, hp_txt, Vec2(tx_end - hsz.x, line_y + math.max(0, math.floor((nsz.y - hsz.y) * 0.5))), H.panel_alpha(hc, presence))

		local bar_y = line_y + nsz.y + 4
		H.panel_fill(tx, bar_y, info_w, bar_h, H.panel_alpha(pal.rail, presence), 2)
		if hp_p > 0.2 then
			local fill_w = math.max(3, math.floor(info_w * (hp_p / 100) + 0.5))
			H.panel_fill(tx, bar_y, fill_w, bar_h, H.panel_alpha(hc_raw, presence), 2)
		end

		-- Mode buttons aligned strictly under ALL bar
		local cur_m = S.unit_mode[uid] or S.mode or "follow"
		for j, m in ipairs(modes) do
			local bx = px + btn_x0 + (j - 1) * (btn_w + btn_gap)
			local by = ry + math.floor((row_h - bh) * 0.5)
			local act = (cur_m == m.k)
			local hov = allow_hov and Input.IsCursorInRect(bx, by, btn_w, bh)
			draw_mode_btn("u" .. tostring(uid) .. "_" .. m.k, bx, by, btn_w, bh, m.lbl, m.col, act, hov)
			if enabled and presence == 1 then
				h.pnl_btns[#h.pnl_btns + 1] = { id = "one", uid = uid, mode = m.k, x = bx, y = by, w = btn_w, h = bh }
			end
		end
	end
	draw_grip()
	if presence < 1 then Render.PopClip() end
end

function H.hud_on_key(data, in_menu)
	if not data then return true end
	local h = S.hud
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local mx, my = Input.GetCursorPos()
	local is_down = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_up = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP)
	local function in_rect(r) return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h end
	if in_menu and is_down and not H.hud_menu_area(mx, my) then return true end
	if is_down then
		if h.drag_target or h.pending_btn then return false end
		local clk = os.clock()
		if in_rect(h.pnl_grip) then
			h.pending_btn = nil
			h.drag_target = "pnl_resize"
			h.rs_x0, h.rs_y0 = mx, my
			h.rs_w0 = h.pnl_rect and h.pnl_rect.w or (h.pnl_w or 560)
			h.rs_rh0 = h.pnl_row_h or 40
			return false
		end
		-- Holding Ctrl or arranging panels always prioritizes smooth dragging over buttons
		if (H.ctrl_held() or H.hud_editing()) and in_rect(h.pnl_rect) then
			h.pending_btn = nil
			h.drag_target = "pnl"
			h.drag_ox = mx - h.pnl_pos.x
			h.drag_oy = my - h.pnl_pos.y
			return false
		end
		-- Defer button click until MOUSE1 UP so dragging from anywhere never misclicks
		if not in_menu then
			for _, b in ipairs(h.pnl_btns or {}) do
				if in_rect(b) then
					if (clk - (h.click_at or 0)) < 0.08 then return false end
					h.pending_btn = b
					h.press_x0, h.press_y0 = mx, my
					h.press_ox = mx - h.pnl_pos.x
					h.press_oy = my - h.pnl_pos.y
					return false
				end
			end
		end
		if (H.can_drag_hud() or in_menu) and in_rect(h.pnl_rect) then
			h.pending_btn = nil
			h.drag_target = "pnl"
			h.drag_ox = mx - h.pnl_pos.x
			h.drag_oy = my - h.pnl_pos.y
			return false
		end
	elseif is_up then
		if h.drag_target then
			h.drag_target = nil
			h.pending_btn = nil
			H.save_hud_prefs()
			return false
		end
		if h.pending_btn then
			local b = h.pending_btn
			h.pending_btn = nil
			local dx, dy = mx - (h.press_x0 or mx), my - (h.press_y0 or my)
			if (dx * dx + dy * dy) < 25 then
				h.click_at = os.clock()
				if b.id == "close_pnl" then
					if ui.pnl_on then ui.pnl_on:Set(false) end
				elseif b.id == "all" then H.set_all_mode(b.mode)
				elseif b.id == "one" then H.set_one_mode(b.uid, b.mode) end
			end
			return false
		end
	end
	return true
end

function H.hud_update_drag(scr)
	local h = S.hud
	if not h.drag_target and not h.pending_btn then return end
	if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		local was_drag = (h.drag_target ~= nil)
		h.drag_target = nil
		h.pending_btn = nil
		if was_drag then H.save_hud_prefs() end
		return
	end
	local mx, my = Input.GetCursorPos()
	if h.pending_btn and (H.can_drag_hud() or H.hud_editing()) then
		local dx, dy = mx - (h.press_x0 or mx), my - (h.press_y0 or my)
		if (dx * dx + dy * dy) >= 25 then
			h.pending_btn = nil
			h.drag_target = "pnl"
			h.drag_ox = h.press_ox or (mx - h.pnl_pos.x)
			h.drag_oy = h.press_oy or (my - h.pnl_pos.y)
		else
			return
		end
	end
	if h.drag_target == "pnl" then
		local nx = mx - h.drag_ox
		local ny = my - h.drag_oy
		if scr and h.pnl_rect then
			nx = H.clamp(nx, 6, math.max(6, scr.x - h.pnl_rect.w - 6))
			ny = H.clamp(ny, 6, math.max(6, scr.y - h.pnl_rect.h - 6))
		end
		h.pnl_pos.x = nx
		h.pnl_pos.y = ny
	elseif h.drag_target == "pnl_resize" then
		local min_w = h.rs_min_w or 480
		local max_w = scr and math.max(min_w, math.min(980, scr.x - h.pnl_pos.x - 6)) or 980
		h.pnl_w = H.clamp((h.rs_w0 or 560) + (mx - (h.rs_x0 or mx)), min_w, max_w)
		local rows = math.max(1, h.rs_rows or 1)
		h.pnl_row_h = H.clamp((h.rs_rh0 or 40) + (my - (h.rs_y0 or my)) / rows, 30, 56)
	end
end

function H.hud_menu_drag(data)
	local h = S.hud
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if not (Menu and Menu.Opened and Menu.Opened()) then
		h.menu_press = nil
		return true
	end
	local is_down = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_up = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP)
	if is_up then
		h.menu_press = nil
		if h.kb_drag and h.kb_drag.menu then
			h.kb_drag = nil
			H.save_hud_prefs()
			return false
		end
		if h.drag_target then
			h.drag_target = nil
			h.pending_btn = nil
			H.save_hud_prefs()
			return false
		end
		return true
	end
	if not is_down then return true end
	local mx, my = Input.GetCursorPos()
	if not H.hud_menu_area(mx, my) then return true end
	h.menu_press = true
	if H.hud_contains(h.kb_rect, mx, my) then
		h.kb_auto_place = false
		h.kb_drag = { ox = mx - (h.kb_x or 0), oy = my - (h.kb_y or 0), editing = H.hud_editing(), menu = true }
		return false
	end
	return H.hud_on_key(data, true)
end

function H.poll_panel_input(menu_open)
	local h = S.hud
	if not menu_open then
		h.menu_lmb = nil
		h.menu_press = nil
		return
	end
	local down = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)
	if h.menu_lmb == nil then
		h.menu_lmb = down
		return
	end
	if down == h.menu_lmb then return end
	h.menu_lmb = down
	if not down then
		h.menu_press = nil
		if h.kb_drag and h.kb_drag.menu then
			h.kb_drag = nil
			H.save_hud_prefs()
		end
		if h.drag_target or h.pending_btn then
			local was_drag = (h.drag_target ~= nil)
			h.drag_target = nil
			h.pending_btn = nil
			if was_drag then H.save_hud_prefs() end
		end
		return
	end
	local mx, my = Input.GetCursorPos()
	if not H.hud_menu_area(mx, my) then return end
	if h.drag_target or h.kb_drag then return end
	if H.hud_contains(h.kb_rect, mx, my) then
		h.kb_auto_place = false
		h.kb_drag = { ox = mx - (h.kb_x or 0), oy = my - (h.kb_y or 0), editing = H.hud_editing(), menu = true }
	elseif H.hud_contains(h.pnl_grip, mx, my) then
		h.drag_target = "pnl_resize"
		h.rs_x0, h.rs_y0 = mx, my
		h.rs_w0 = h.pnl_rect and h.pnl_rect.w or (h.pnl_w or 560)
		h.rs_rh0 = h.pnl_row_h or 40
	elseif H.hud_contains(h.pnl_rect, mx, my) then
		h.drag_target = "pnl"
		h.drag_ox = mx - h.pnl_pos.x
		h.drag_oy = my - h.pnl_pos.y
	end
end

-- ============================================================================
-- Hotkey Panel (Chen Pro binds + Dota 2 spell keys + Umbrella shortcuts)
-- ============================================================================
function H.key_code_name(code)
	if not code or code <= 0 then return nil end
	if not R.key_names then
		local map = {}
		local bc = Enum and Enum.ButtonCode
		if bc then
			local chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
			for ci = 1, #chars do
				local ch = chars:sub(ci, ci)
				local kv = bc["KEY_" .. ch]
				if type(kv) == "number" and kv > 0 then map[kv] = ch end
			end
			for fi = 1, 24 do
				local fn = "F" .. tostring(fi)
				local kv = bc["KEY_" .. fn]
				if type(kv) == "number" and kv > 0 then map[kv] = fn end
			end
			for i = 0, 9 do
				local kv = bc["KEY_PAD_" .. i]
				if type(kv) == "number" and kv > 0 then map[kv] = "NUM" .. i end
			end
			local custom = {
				{ bc.KEY_MOUSE1, "LMB" }, { bc.KEY_MOUSE2, "RMB" }, { bc.KEY_MOUSE3, "MMB" },
				{ bc.KEY_MOUSE4, "M4" }, { bc.KEY_MOUSE5, "M5" },
				{ bc.KEY_MWHEELUP, "MWU" }, { bc.KEY_MWHEELDOWN, "MWD" },
				{ bc.KEY_LCONTROL, "LCTRL" }, { bc.KEY_RCONTROL, "RCTRL" },
				{ bc.KEY_LSHIFT, "LSHFT" }, { bc.KEY_RSHIFT, "RSHFT" },
				{ bc.KEY_LALT, "LALT" }, { bc.KEY_RALT, "RALT" },
				{ bc.KEY_SPACE, "SPACE" }, { bc.KEY_TAB, "TAB" }, { bc.KEY_CAPSLOCK, "CAPS" },
				{ bc.KEY_BACKQUOTE, "~" }, { bc.KEY_MINUS, "-" }, { bc.KEY_EQUAL, "=" },
				{ bc.KEY_LBRACKET, "[" }, { bc.KEY_RBRACKET, "]" },
				{ bc.KEY_COMMA, "," }, { bc.KEY_PERIOD, "." }, { bc.KEY_SLASH, "/" },
				{ bc.KEY_UP, "UP" }, { bc.KEY_DOWN, "DOWN" }, { bc.KEY_LEFT, "LEFT" }, { bc.KEY_RIGHT, "RIGHT" },
				{ bc.KEY_HOME, "HOME" }, { bc.KEY_END, "END" }, { bc.KEY_PAGEUP, "PGUP" }, { bc.KEY_PAGEDOWN, "PGDN" },
				{ bc.KEY_INSERT, "INS" }, { bc.KEY_DELETE, "DEL" }, { bc.KEY_BACKSPACE, "BACK" }, { bc.KEY_ENTER, "ENTER" },
				{ bc.KEY_PAD_PLUS, "NUM+" }, { bc.KEY_PAD_MINUS, "NUM-" }, { bc.KEY_PAD_DIVIDE, "NUM/" }, { bc.KEY_PAD_MULTIPLY, "NUM*" },
				{ bc.KEY_PAD_DECIMAL, "NUM." }, { bc.KEY_PAD_ENTER, "NUMENT" }, { bc.KEY_NUMLOCK, "NUM" }, { bc.KEY_ESCAPE, "ESC" },
			}
			for i = 1, #custom do
				if type(custom[i][1]) == "number" and custom[i][1] > 0 then
					map[custom[i][1]] = custom[i][2]
				end
			end
		end
		R.key_names = map
	end
	return R.key_names[code] or ("K" .. tostring(code))
end

function H.format_bind_keys(w)
	if not w or type(w.Buttons) ~= "function" then return nil end
	local b1, b2 = w:Buttons()
	local k1 = (b1 and b1 > 0) and H.key_code_name(b1) or nil
	local k2 = (b2 and b2 > 0) and H.key_code_name(b2) or nil
	if k1 and k2 and b1 ~= b2 then return k1 .. "+" .. k2 end
	return k1 or k2
end

function H.spell_key(id, me)
	if not (Ability and type(Ability.GetKeybind) == "function" and NPC and type(NPC.GetAbility) == "function") then return nil end
	me = me or (Heroes and Heroes.GetLocal and Heroes.GetLocal())
	if not me then return nil end
	local cache = R.spell_keys
	if not cache or cache.hero ~= me then
		cache = { hero = me }
		R.spell_keys = cache
	end
	local now, item = os.clock(), cache[id]
	if item and now >= item.at and now - item.at < 0.25 then return item.key end
	local ab = NPC.GetAbility(me, id)
	local key = ab and Ability.GetKeybind(ab)
	if type(key) == "string" and not key:find("%c") then
		key = key:match("^%s*(.-)%s*$"):upper():gsub("^KEY_", ""):gsub("^MOUSE_?(%d+)$", "M%1")
		if key == "" or key == "NONE" or key == "UNBOUND" or key == "UNASSIGNED" or key == "INVALID" or key == "UNKNOWN" or key == "N/A" then key = nil end
	else
		key = nil
	end
	item = item or {}
	item.at, item.key = now, key
	cache[id] = item
	return key
end

function H.last_hit_toggle(c)
	local m = c.mode and type(c.mode.Get) == "function" and c.mode:Get()
	if c.toggles and c.toggles[m] ~= nil then return c.toggles[m] end
	return m == 1 or m == true
end

function H.last_hit_bind(now)
	local ttl = (Menu and Menu.Opened and Menu.Opened()) and 0.65 or 3.0
	local dt = now - (R.kb_lh_probed_at or -999)
	if R.kb_lh_cache ~= nil and dt >= 0 and dt < ttl then return R.kb_lh_cache end
	R.kb_lh_probed_at, R.kb_lh_cache = now, false
	if not Menu or type(Menu.Find) ~= "function" then return false end
	for i = 1, 2 do
		local name = (i == 1) and "[v2]Last Hit Helper" or "Last Hit Helper"
		local en = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Enable")
		if not (en and type(en.Get) == "function" and en:Get() == false) then
			local key = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Key")
			if key and type(key.Buttons) == "function" then
				local mode = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Key", "Key", "Bind Type")
				if not mode or type(mode.Get) ~= "function" or type(mode.Buttons) == "function" then
					mode = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Bind Type")
				end
				local candidate = { en = en, w = key, mode = mode }
				if mode and type(mode.List) == "function" then
					local options = mode:List()
					if type(options) == "table" then
						candidate.toggles = {}
						for index, option in ipairs(options) do
							local label = tostring(option):lower()
							if label:find("hold", 1, true) or label:find("держ", 1, true) or label:find("заж", 1, true) then
								candidate.toggles[index - 1] = false
							elseif label:find("toggle", 1, true) or label:find("switch", 1, true) or label:find("перекл", 1, true) or label:find("нажат", 1, true) then
								candidate.toggles[index - 1] = true
							end
						end
					end
				end
				if H.format_bind_keys(key) or (H.last_hit_toggle(candidate) and type(key.IsToggled) == "function" and key:IsToggled()) then
					R.kb_lh_cache = candidate
					break
				end
				if not R.kb_lh_cache then R.kb_lh_cache = candidate end
			end
		end
	end
	return R.kb_lh_cache
end

function H.is_umbrella_lh_busy(now, c, captured)
	c = c or H.last_hit_bind(os.clock())
	if type(c) ~= "table" or not c.w then return false, false end
	local toggle = H.last_hit_toggle(c)
	if c.en and type(c.en.Get) == "function" and c.en:Get() == false then return false, toggle end
	if captured == nil then captured = Input.IsInputCaptured() end
	if captured then return false, toggle end
	if toggle then
		return type(c.w.IsToggled) == "function" and (c.w:IsToggled() == true), true
	end
	return type(c.w.IsDown) == "function" and (c.w:IsDown() == true), false
end

function H.probe_umbrella_binds(now)
	local ttl = (Menu and Menu.Opened and Menu.Opened()) and 0.65 or 3.0
	if R.kb_umb_cache and (now - (R.kb_umb_probed_at or -999)) < ttl and now >= (R.kb_umb_probed_at or 0) then
		return R.kb_umb_cache
	end
	R.kb_umb_probed_at = now
	if not Menu or type(Menu.Find) ~= "function" then
		R.kb_umb_cache = {}
		return R.kb_umb_cache
	end
	if not R.kb_umb_defs then
		R.kb_umb_defs = {
			{ lk = "chn_kb_u_aggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Aggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "chn_kb_u_deaggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Deaggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "chn_kb_u_block", mode = "hold", p = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Key" }, en = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Enable" } },
			{ lk = "chn_kb_u_lasthit" },
			{ lk = "chn_kb_u_stack", mode = "hold", p = { "Creeps", "Main", "Auto Stack", "Main", "General", "Stack Key" }, en = { "Creeps", "Main", "Auto Stack", "Main", "General", "Enable" } },
			{ lk = "chn_kb_u_dodger", mode = "toggle", p = { "General", "Main", "Dodger", "Main", "General", "Panel Key" }, fb = { "General", "Main", "Dodger", "Main", "General", "Open Panel" }, en = { "General", "Main", "Dodger", "Main", "General", "Enable" } },
			{ lk = "chn_kb_u_ks", mode = "toggle", p = { "General", "Main", "Kill Stealer", "Main", "Panel Settings", "Panel" }, en = { "General", "Main", "Kill Stealer", "Main", "Main Settings", "Enable" } },
		}
	end
	local function f_bind(p)
		if not p then return nil end
		local w = Menu.Find(p[1], p[2], p[3], p[4], p[5], p[6])
		return (w and type(w.Buttons) == "function") and w or nil
	end
	local function mod_on(p)
		if not p then return true end
		local sw = Menu.Find(p[1], p[2], p[3], p[4], p[5], p[6])
		return not (sw and type(sw.Get) == "function" and sw:Get() == false)
	end
	local out = {}
	for i = 1, #R.kb_umb_defs do
		local sp = R.kb_umb_defs[i]
		local w, m, lh = nil, sp.mode, nil
		if sp.lk == "chn_kb_u_lasthit" then
			local c = H.last_hit_bind(now)
			if c and not (c.en and type(c.en.Get) == "function" and c.en:Get() == false) then
				w, m, lh = c.w, H.last_hit_toggle(c) and "toggle" or "hold", c
			end
		else
			w = mod_on(sp.en) and f_bind(sp.p) or nil
			if sp.fb and (not w or not H.format_bind_keys(w)) then
				local w2 = mod_on(sp.en) and f_bind(sp.fb) or nil
				if w2 and (not w or H.format_bind_keys(w2)) then w = w2 end
			end
		end
		if w then out[#out + 1] = { id = "u_" .. i, label_key = sp.lk, w = w, mode = m, lh = lh } end
	end
	R.kb_umb_cache = out
	return out
end

function H.refresh_kb_entries(now)
	local lang = localization.GetLanguage()
	local icons = ui.kb_icons and ui.kb_icons:Get()
	local spells = ui.kb_spells and ui.kb_spells:Get()
	local ext = ui.kb_umbrella and ui.kb_umbrella:Get()
	local hero = spells and Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	if R.kb_entries and R.kb_spells == spells and R.kb_spell_hero == hero and R.kb_lang == lang and R.kb_icons == icons and R.kb_ext == ext and (now - (R.kb_entries_at or -999)) < 0.25 and now >= (R.kb_entries_at or 0) then
		return R.kb_entries
	end
	R.kb_entries_at = now
	R.kb_spells, R.kb_spell_hero, R.kb_lang, R.kb_icons, R.kb_ext = spells, hero, lang, icons, ext
	local out = {}
	local chen_binds = {
		{ id = "b_combo", sec = "chen", w = ui.combo_key, lk = "chn_k_combo", mode = "hold", icon = "panorama/images/spellicons/chen_penitence_png.vtex_c" },
		{ id = "b_harass", sec = "chen", w = ui.harass_key, lk = "chn_k_harass", mode = "hold", icon = "panorama/images/spellicons/chen_divine_favor_png.vtex_c" },
	}
	for _, b in ipairs(chen_binds) do
		local keys = H.format_bind_keys(b.w)
		if keys then
			out[#out + 1] = {
				id = b.id, sec = "chen", label = L(b.lk), keys = keys, w = b.w, mode = b.mode,
				hint = L(b.mode == "toggle" and "chn_kb_m_toggle" or "chn_kb_m_hold"),
				icon = icons and b.icon or nil,
			}
		end
	end
	if spells and hero then
		local sp_list = {
			{ id = "chen_penitence", name = "Penitence", icon = "panorama/images/spellicons/chen_penitence_png.vtex_c" },
			{ id = "chen_divine_favor", name = "Divine Favor", icon = "panorama/images/spellicons/chen_divine_favor_png.vtex_c" },
			{ id = "chen_holy_persuasion", name = "Holy Persuasion", icon = "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c" },
			{ id = "chen_hand_of_god", name = "Hand of God", icon = "panorama/images/spellicons/chen_hand_of_god_png.vtex_c" },
			{ id = "chen_zealot", name = "Zealot", icon = "panorama/images/spellicons/chen_zealot_png.vtex_c" },
		}
		for _, sp in ipairs(sp_list) do
			local k = H.spell_key(sp.id, hero)
			if k then
				out[#out + 1] = {
					id = "sp_" .. sp.id, sec = "spell", label = sp.name, keys = k, mode = "spell",
					hint = nil, icon = icons and sp.icon or nil,
				}
			end
		end
	end
	if ext then
		for _, u in ipairs(H.probe_umbrella_binds(now)) do
			local keys = H.format_bind_keys(u.w)
			if keys then
				out[#out + 1] = {
					id = u.id, sec = "umb", label = L(u.label_key), keys = keys, w = u.w, mode = u.mode, lh = u.lh,
					hint = L(u.mode == "toggle" and "chn_kb_m_toggle" or "chn_kb_m_hold"),
				}
			end
		end
	end
	R.kb_entries = out
	return out
end

function H.kb_default_pos(cp, scr, w, h)
	if cp then
		local nx = cp.x
		local ny = cp.y + cp.h + 10
		if ny + h > scr.y - 12 then ny = math.max(12, cp.y - h - 10) end
		return H.clamp(nx, 6, math.max(6, scr.x - w - 6)), H.clamp(ny, 6, math.max(6, scr.y - h - 6))
	end
	return math.floor(scr.x * 0.02), math.floor(scr.y * 0.56)
end

function H.draw_keybinds_panel(scr, now)
	local h = S.hud
	local enabled = (ui.kb_panel and ui.kb_panel:Get() == true)
	if not enabled then
		h.kb_x_percent, h.kb_y_percent = nil, nil
		h.kb_rect = nil
		R.kb_drawn = 0
		if not R.kb_motion then return end
	end
	local clk = os.clock()
	local motion = R.kb_motion or {}
	R.kb_motion = motion
	local presence = H.hud_tween(motion, "presence", enabled and 1 or 0, clk, enabled and 0.18 or 0.14, 0)
	if presence < 1 then h.kb_rect, R.kb_drawn = nil, 0 end
	if presence <= 0 then
		if not enabled then R.kb_motion = nil end
		return
	end
	H.load_hud_prefs()
	H.ensure_render()
	local entries = H.refresh_kb_entries(clk)
	local only_active = (not H.hud_editing()) and ui.kb_only_active and ui.kb_only_active:Get()
	local captured = Input.IsInputCaptured()
	local dt_r = (R.hud_dt or 0.016) / 0.14
	local rows, active_cnt, row_n = R.kb_visible or {}, 0, 0
	R.kb_visible = rows
	for i = 1, #entries do
		local e = entries[i]
		local is_tog = (e.mode == "toggle")
		local active = false
		if e.lh then
			active, is_tog = H.is_umbrella_lh_busy(now, e.lh, captured)
			local mode = is_tog and "toggle" or "hold"
			if e.mode ~= mode then
				e.mode = mode
				e.hint = L(is_tog and "chn_kb_m_toggle" or "chn_kb_m_hold")
				e.scale = nil
			end
		elseif e.mode == "spell" then
			active = false
		elseif is_tog then
			active = e.w and type(e.w.IsToggled) == "function" and e.w:IsToggled() == true
		else
			active = e.w and (not captured) and type(e.w.IsDown) == "function" and e.w:IsDown() == true
		end
		if active then active_cnt = active_cnt + 1 end
		local a = H.clamp((R.kb_anim[e.id] or 0) + (active and dt_r or -dt_r), 0, 1)
		if e.lh and not active then a = 0 end
		R.kb_anim[e.id] = a
		if (not only_active) or active or a > 0.03 then
			e.anim = a * a * (3 - 2 * a)
			row_n = row_n + 1
			rows[row_n] = e
		end
	end
	for i = #rows, row_n + 1, -1 do rows[i] = nil end
	if only_active and #rows == 0 and not h.kb_drag then
		h.kb_rect = nil
		R.kb_drawn = 0
		return
	end

	local sc = H.clamp((ui.kb_scale and ui.kb_scale:Get() or 100) * 0.01, 0.75, 1.5)
	local pad = math.max(5, math.floor(7 * sc))
	local hdr_h = math.max(20, math.floor(24 * sc))
	local row_h = math.max(18, math.floor(21 * sc))
	local row_gap = math.max(2, math.floor(3 * sc))
	local sec_h = math.max(14, math.floor(16 * sc))
	local f_ttl = math.max(10, math.floor(12 * sc + 0.5))
	local f_row = math.max(10, math.floor(11 * sc + 0.5))
	local f_sm = math.max(8, math.floor(10 * sc + 0.5))
	local show_secs = #rows > 0 and (rows[1].sec == "spell" or rows[1].sec ~= rows[#rows].sec)
	local icon_sz = math.max(12, math.floor(14 * sc + 0.5))
	local gutter = (ui.kb_icons and ui.kb_icons:Get()) and (icon_sz + math.floor(5 * sc)) or 0
	local max_w = math.min(math.floor(325 * sc + 0.5), math.max(80, scr.x - 12))
	local req_w = math.floor(215 * sc + 0.5)
	local show_mode = ui.kb_modes and ui.kb_modes:Get()
	local hint_pad = math.floor(6 * sc + 0.5)
	for i = 1, #rows do
		local r = rows[i]
		if r.scale ~= sc or r.max_w ~= max_w then
			r.scale, r.max_w = sc, max_w
			r.kw = math.min(math.floor(max_w * 0.48), math.max(math.floor(22 * sc), math.ceil(H.text_size(R.font_b, f_sm, r.keys).x) + math.floor(12 * sc)))
			r.label_width = H.text_size(R.font_n, f_row, r.label).x
			r.mode_size = r.hint and H.text_size(R.font_n, f_sm, r.hint) or nil
			r.key_text = H.fit_text(R.font_b, f_sm, r.keys, r.kw - 4)
			r.key_size = H.text_size(R.font_b, f_sm, r.key_text)
		end
		local need = pad * 2 + 17 + (r.sec ~= "umb" and gutter or 0) + r.label_width + r.kw
		local extra = (show_mode and r.mode_size) and (r.mode_size.x + hint_pad * 2) or 0
		r.hint_width = (need + extra <= max_w) and extra or 0
		req_w = math.max(req_w, need + r.hint_width)
	end
	local w = math.ceil(math.min(req_w, max_w))
	local max_body_h = math.max(row_h * 2, scr.y - 24 - hdr_h - pad * 2)
	local hidden_cnt, visible_n, body_h = 0, #rows, (#rows == 0) and row_h or 0
	if #rows > 0 then
		local prev_s, used_h = nil, 0
		for i = 1, #rows do
			local add_h = row_h
			if show_secs and rows[i].sec ~= prev_s then
				if i > 1 then add_h = add_h + row_gap end
				add_h = add_h + sec_h + row_gap
				prev_s = rows[i].sec
			elseif i > 1 then
				add_h = add_h + row_gap
			end
			if used_h + add_h + (i < #rows and row_gap + row_h or 0) > max_body_h then
				visible_n = i - 1
				hidden_cnt = #rows - visible_n
				used_h = used_h + (visible_n > 0 and row_gap or 0) + row_h
				break
			end
			used_h = used_h + add_h
		end
		body_h = used_h
	end
	local hh = hdr_h + pad + body_h + pad

	if h.kb_x == nil or h.kb_y == nil then
		h.kb_x, h.kb_y = H.kb_default_pos(h.pnl_rect, scr, w, hh)
		h.kb_auto_place = true
	end
	if h.kb_auto_place and not h.kb_drag and not H.hud_editing() then
		h.kb_x, h.kb_y = H.kb_default_pos(h.pnl_rect, scr, w, hh)
	end
	if H.hud_editing() and not h.kb_drag then
		H.hud_place_axis(h, "kb_x", ui.hud_bx, "kb_x", scr.x - w)
		H.hud_place_axis(h, "kb_y", ui.hud_by, "kb_y", scr.y - hh)
	else
		h.kb_x_percent, h.kb_y_percent = nil, nil
	end
	if h.kb_drag then
		h.kb_auto_place = false
		if (not h.kb_drag.editing or H.hud_editing()) and (not h.kb_drag.menu or (Menu and Menu.Opened and Menu.Opened())) and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			local mx, my = Input.GetCursorPos()
			h.kb_x = H.clamp(mx - h.kb_drag.ox, 6, math.max(6, scr.x - w - 6))
			h.kb_y = H.clamp(my - h.kb_drag.oy, 6, math.max(6, scr.y - hh - 6))
		else
			H.save_hud_prefs()
			h.kb_drag = nil
		end
	end

	local px = math.floor(H.clamp(h.kb_x, 6, math.max(6, scr.x - w - 6)))
	local py = math.floor(H.clamp(h.kb_y, 6, math.max(6, scr.y - hh - 6)))
	if enabled and presence == 1 then
		h.kb_rect = { x = px, y = py, w = w, h = hh }
		R.kb_drawn = visible_n
	end

	local th = H.panel_theme()
	local pal = H.clone_palette(th)
	local ac = pal.accent
	local function mid(y0, h0, ch) return math.floor(y0 + (h0 - ch) * 0.5 + 0.5) end
	local vis_h = math.max(1, math.floor(hh * presence + 0.5))
	H.panel_frame(px, py, w, vis_h, th, H.panel_alpha(pal.bg, 0.94 * presence), math.min(7, vis_h * 0.5), 0.94 * presence, false, presence < 1)
	if H.hud_editing() and presence >= 1 then
		Render.Rect(Vec2(px - 1, py - 1), Vec2(px + w + 1, py + hh + 1), H.panel_alpha(ac, 0.65), 8, Enum.DrawFlags.RoundCornersAll, 1.5)
	end
	if presence < 1 then Render.PushClip(Vec2(px, py), Vec2(px + w, py + vis_h), false) end
	H.panel_fill(px, py, w, hdr_h, H.panel_alpha(pal.rail, presence), 7)
	local hts = H.text_size(R.font_b, f_ttl, L("chn_kb_hdr"))
	Render.Text(R.font_b, f_ttl, L("chn_kb_hdr"), Vec2(px + pad, mid(py, hdr_h, hts.y)), H.panel_alpha(pal.text, presence))
	if active_cnt > 0 then
		local ct = tostring(active_cnt)
		local cts = H.text_size(R.font_b, f_sm, ct)
		local cw = math.max(math.floor(16 * sc), cts.x + 8)
		local ch = math.max(math.floor(13 * sc), cts.y + 2)
		local cx = px + w - pad - cw
		local cy0 = mid(py, hdr_h, ch)
		H.panel_fill(cx, cy0, cw, ch, H.panel_alpha(pal.wash(ac, 0.25), presence), 4)
		Render.Text(R.font_b, f_sm, ct, Vec2(mid(cx, cw, cts.x), mid(cy0, ch, cts.y)), H.panel_alpha(ac, presence))
	end

	local cy = py + hdr_h + pad
	if #rows == 0 then
		local empty = H.fit_text(R.font_n, f_row, L("chn_kb_empty"), w - pad * 2)
		local ets = H.text_size(R.font_n, f_row, empty)
		Render.Text(R.font_n, f_row, empty, Vec2(mid(px, w, ets.x), mid(cy, row_h, ets.y)), H.panel_alpha(pal.muted, presence))
		if presence < 1 then Render.PopClip() end
		return
	end
	local prev_s = nil
	for i = 1, visible_n do
		local r = rows[i]
		if show_secs and r.sec ~= prev_s then
			if i > 1 then cy = cy + row_gap end
			local sl = (r.sec == "spell") and L("chn_kb_sec_spells") or ((r.sec == "umb") and L("chn_kb_sec_umb") or L("chn_kb_sec_chen"))
			Render.Text(R.font_b, f_sm, sl, Vec2(px + pad, mid(cy, sec_h, H.text_size(R.font_b, f_sm, sl).y)), H.panel_alpha(pal.muted, presence))
			cy = cy + sec_h + row_gap
			prev_s = r.sec
		elseif i > 1 then
			cy = cy + row_gap
		end
		r.y, r.h = cy, row_h
		local anim = r.anim or 0
		if anim > 0.01 then
			H.panel_fill(px + pad - 2, cy, w - pad * 2 + 4, row_h, H.panel_alpha(pal.hot, anim * presence), 4)
			H.panel_fill(px + pad - 2, cy + 3, 2, row_h - 6, H.panel_alpha(ac, anim * presence), 1)
		end
		local rx = px + pad + 4
		if r.sec ~= "umb" and gutter > 0 then
			if r.icon then
				local ic = H.img(r.icon)
				if ic then
					H.hud_image(ic, Vec2(rx, mid(cy, row_h, icon_sz)), Vec2(icon_sz, icon_sz), Color(255, 255, 255, math.floor((220 + 35 * anim) * presence)), 3)
				end
			end
			rx = rx + gutter
		end
		local kx = px + w - pad - r.kw
		local lbl_max = math.max(16, kx - rx - r.hint_width - 6)
		local lbl_txt = H.fit_text(R.font_n, f_row, r.label, lbl_max)
		local lsz = H.text_size(R.font_n, f_row, lbl_txt)
		Render.Text(R.font_n, f_row, lbl_txt, Vec2(rx, mid(cy, row_h, lsz.y)), H.panel_alpha(H.panel_lerp_col(pal.text, ac, anim * 0.45), presence))
		if r.hint_width > 0 and r.hint and r.mode_size then
			Render.Text(R.font_n, f_sm, r.hint, Vec2(kx - r.hint_width + hint_pad, mid(cy, row_h, r.mode_size.y)), H.panel_alpha(pal.muted, 0.85 * presence))
		end
		H.panel_fill(kx, cy + 2, r.kw, row_h - 4, H.panel_alpha(H.panel_lerp_col(pal.btn_idle, pal.wash(ac, 0.28), anim), presence), 4)
		Render.Rect(Vec2(kx, cy + 2), Vec2(kx + r.kw, cy + row_h - 2), H.panel_alpha(H.panel_lerp_col(pal.btn_bdr, ac, anim), presence), 4, Enum.DrawFlags.RoundCornersAll, 1)
		Render.Text(R.font_b, f_sm, r.key_text, Vec2(mid(kx, r.kw, r.key_size.x), mid(cy, row_h, r.key_size.y)), H.panel_alpha(H.panel_lerp_col(pal.text, ac, anim), presence))
		cy = cy + row_h
	end
	if hidden_cnt > 0 then
		local mt = string.format(L("chn_kb_more"), hidden_cnt)
		local msz = H.text_size(R.font_n, f_sm, mt)
		Render.Text(R.font_n, f_sm, mt, Vec2(mid(px, w, msz.x), mid(cy + row_gap, row_h, msz.y)), H.panel_alpha(pal.muted, presence))
	end
	if presence < 1 then Render.PopClip() end
end

function H.kb_panel_on_key(data)
	local h = S.hud
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if h.kb_drag then
			h.kb_drag = nil
			H.save_hud_prefs()
			return false
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if not h.kb_rect or not (H.can_drag_hud() or H.hud_editing()) then return true end
	local mx, my = Input.GetCursorPos()
	if H.hud_contains(h.kb_rect, mx, my) then
		h.kb_auto_place = false
		h.kb_drag = { ox = mx - (h.kb_x or 0), oy = my - (h.kb_y or 0), editing = H.hud_editing(), menu = false }
		return false
	end
	return true
end

-- ============================================================================
-- Delayed Hover Hints (0.45s delay, smooth fade, edge-aware)
-- ============================================================================
function H.draw_hud_hint(scr, clk)
	local h = S.hud
	if not (ui.hud_hints and ui.hud_hints:Get()) or h.kb_drag or h.drag_target
		or (Menu and Menu.Opened and Menu.Opened())
		or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then
		R.hover_id, R.hint_motion = nil, nil
		return
	end
	local mx, my = Input.GetCursorPos()
	local id, line, note
	if H.hud_contains(h.kb_rect, mx, my) then
		id = (ui.ctrl_drag and ui.ctrl_drag:Get()) and "chn_hint_ctrl" or "chn_hint_drag"
		for i = 1, R.kb_drawn or 0 do
			local row = R.kb_visible[i]
			if row and row.y and row.h and my >= row.y and my < row.y + row.h then
				id, line = "kb_" .. tostring(row.id), row.label .. "  ·  " .. row.keys
				note = (row.mode == "spell") and L("chn_hint_spell") or ((row.mode == "toggle") and L("chn_hint_toggle") or L("chn_hint_hold"))
				break
			end
		end
	elseif H.hud_contains(h.pnl_grip, mx, my) then
		id = "chn_hint_resize"
	elseif H.hud_contains(h.pnl_rect, mx, my) then
		id = (ui.ctrl_drag and ui.ctrl_drag:Get()) and "chn_hint_ctrl" or "chn_hint_drag"
		for _, b in ipairs(h.pnl_btns or {}) do
			if H.hud_contains(b, mx, my) then
				if b.id == "close_pnl" then id = "chn_hint_close"
				elseif b.id == "all" then id = "chn_hint_all"
				elseif b.id == "one" then id = "chn_hint_unit" end
				break
			end
		end
	end
	if R.hover_id ~= id or (id and (not R.hover_at or clk < R.hover_at)) then
		R.hover_id, R.hover_at = id, clk
	end
	local visible = id and (clk - R.hover_at >= 0.45)
	if not visible and not R.hint_motion then return end
	local a = R.hint_motion or { opacity = { from = 0, value = 0, goal = 1, start = R.hover_at + 0.45 } }
	R.hint_motion = a
	local fade = H.hud_tween(a, "opacity", visible and 1 or 0, clk, visible and 0.11 or 0.085, 0)
	if visible then
		a.text, a.note, a.mx, a.my = line or L(id), note, mx, my
	elseif fade <= 0 then
		R.hint_motion = nil
		return
	end
	line, note, mx, my = a.text, a.note, a.mx, a.my
	local th = H.panel_theme()
	local pal = H.clone_palette(th)
	line = H.fit_text(R.font_b, 11, line, scr.x - 36)
	if note then note = H.fit_text(R.font_n, 10, note, scr.x - 36) end
	local w = math.ceil(math.max(H.text_size(R.font_b, 11, line).x, note and H.text_size(R.font_n, 10, note).x or 0)) + 20
	local hh = note and 40 or 25
	local x = math.floor(H.clamp(mx + 14, 6, math.max(6, scr.x - w - 6)))
	local y = (my + hh + 22 < scr.y) and (my + 16) or math.max(6, my - hh - 10)
	y = math.floor(H.clamp(y + (1 - fade) * 3, 5, math.max(5, scr.y - hh - 5)))
	H.panel_fill(x, y, w, hh, H.panel_alpha(pal.bg, 0.98 * fade), 5)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + hh), H.panel_alpha(pal.card_bdr, fade), 5, Enum.DrawFlags.RoundCornersAll, 1)
	H.panel_fill(x + 2, y + 5, 2, hh - 10, H.panel_alpha(pal.accent, fade), 1)
	Render.Text(R.font_b, 11, line, Vec2(x + 10, y + 5), H.panel_alpha(pal.text, fade))
	if note then Render.Text(R.font_n, 10, note, Vec2(x + 10, y + 21), H.panel_alpha(pal.muted, fade)) end
end

-- ============================================================================
-- 13-Style World Rings & Spiral Anti-Overlap Label Placement
-- ============================================================================
function H.resolve_ring_fx(ov_w)
	local ov = ov_w and ov_w:Get() or 0
	if ov > 0 and ov <= 13 then return ov - 1 end
	local fx = ui.vis_ring_fx and ui.vis_ring_fx:Get() or 1
	return (fx >= 0 and fx <= 12) and fx or 1
end

function H.prune_ring_cache(frame_id)
	if not R.ring_world then return end
	for k, rec in pairs(R.ring_world) do
		if rec.seen ~= frame_id then R.ring_world[k] = nil end
	end
end

function H.ring_clip(a, b, w, h)
	local ax, ay, bx, by = a.x, a.y, b.x, b.y
	if (ax < 0 and bx < 0) or (ay < 0 and by < 0) or (ax > w and bx > w) or (ay > h and by > h) then return nil end
	local dx, dy = bx - ax, by - ay
	local lo, hi = 0, 1
	if dx > 0 then
		lo, hi = math.max(lo, -ax / dx), math.min(hi, (w - ax) / dx)
	elseif dx < 0 then
		lo, hi = math.max(lo, (w - ax) / dx), math.min(hi, -ax / dx)
	end
	if dy > 0 then
		lo, hi = math.max(lo, -ay / dy), math.min(hi, (h - ay) / dy)
	elseif dy < 0 then
		lo, hi = math.max(lo, (h - ay) / dy), math.min(hi, -ay / dy)
	end
	if hi <= lo then return nil end
	if lo > 0 then a = Vec2(ax + dx * lo, ay + dy * lo) end
	if hi < 1 then b = Vec2(ax + dx * hi, ay + dy * hi) end
	return a, b
end

function H.ring_boundary(from, to, screen, w, h)
	local lo, hi = 0, 1
	for _ = 1, 6 do
		local t = (lo + hi) * 0.5
		local v = Vector(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, from.z)
		local p, vis = Render.WorldToScreen(v)
		if vis and p and p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
			screen, lo = p, t
		else
			hi = t
		end
	end
	return screen
end

function H.ring_project(rec, unit, radius, offset)
	local pts, arcs, n = R.ring_pts, R.ring_edges, #unit
	local w, h = R.scr_w or 1920, R.scr_h or 1080
	for i = #pts + 1, n do pts[i] = false end
	local count, stride, full = 0, math.max(1, math.floor(n / 8)), true
	local xmin, xmax, ymin, ymax = math.huge, -math.huge, math.huge, -math.huge
	for pass = 1, 2 do
		for i = 1, n, (pass == 1) and stride or 1 do
			if pass == 1 or (i - 1) % stride ~= 0 then
				local v = rec[offset + i]
				if not v then
					local u = unit[i]
					v = Vector(rec.x + u[1] * radius, rec.y + u[2] * radius, rec.z)
					rec[offset + i] = v
				end
				local s, on = Render.WorldToScreen(v)
				local x, y = s and s.x, s and s.y
				local valid = x and y and math.abs(x) < 16 * w and math.abs(y) < 16 * h
				local inside = valid and x >= 0 and x <= w and y >= 0 and y <= h
				if valid and (on or (not inside and not (x == -1 and y == -1))) then
					pts[i] = s
					if pass == 1 then
						count = count + 1
						xmin, xmax = math.min(xmin, x), math.max(xmax, x)
						ymin, ymax = math.min(ymin, y), math.max(ymax, y)
					end
					if not inside then full = false end
				else
					pts[i], full = false, false
				end
			end
		end
		if pass == 1 and count == 8 then
			local px, py = 16 + (xmax - xmin) * 0.15, 16 + (ymax - ymin) * 0.15
			if xmax < -px or xmin > w + px or ymax < -py or ymin > h + py then return nil end
		end
	end
	for i = #pts, n + 1, -1 do pts[i] = nil end
	if full then return true end
	local any, budget = false, 8
	for i = 1, n do
		local j = i % n + 1
		local a, b = pts[i], pts[j]
		if a and b then
			a, b = H.ring_clip(a, b, w, h)
		elseif (a or b) and budget > 0 then
			local p = a or b
			if p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
				budget = budget - 1
				if a then
					b = H.ring_boundary(rec[offset + i], rec[offset + j], a, w, h)
				else
					a = H.ring_boundary(rec[offset + j], rec[offset + i], b, w, h)
				end
			end
		end
		if a and b and a ~= b then
			arcs[i], arcs[i + n], any = a, b, true
		else
			arcs[i], arcs[i + n] = false, false
		end
	end
	if any then return false end
end

function H.ring_stroke(n, full, color, thickness)
	if full and Render.PolyLine then
		Render.PolyLine(R.ring_pts, color, thickness)
		local p1, pn = R.ring_pts[1], R.ring_pts[n]
		if p1 and pn then Render.Line(pn, p1, color, thickness) end
	elseif full then
		for i = 1, n do
			local a, b = R.ring_pts[i], R.ring_pts[i % n + 1]
			if a and b then Render.Line(a, b, color, thickness) end
		end
	else
		local arcs = R.ring_edges
		for i = 1, n do
			if arcs[i] then Render.Line(arcs[i], arcs[i + n], color, thickness) end
		end
	end
end

function H.ring_marks(n, full, color, th, fx, radius, rec, unit)
	local pts, arcs = R.ring_pts, R.ring_edges
	local w, h = R.scr_w or 1920, R.scr_h or 1080
	local steps = (fx == 7) and (radius > 1600 and 3 or (radius >= 800 and 2 or 1)) or 1
	local c, s, ramp
	if fx == 8 or fx == 9 then
		local phase = (fx == 9) and ((R.panel_time or os.clock()) * 1.8) or (-math.pi * 0.5)
		c, s = math.cos(phase), math.sin(phase)
		ramp = rec.ramp
		if not ramp or ramp.fx ~= fx or ramp.r ~= color.r or ramp.g ~= color.g or ramp.b ~= color.b or ramp.a ~= color.a then
			ramp = { fx = fx, r = color.r, g = color.g, b = color.b, a = color.a }
			for k = 0, 24 do
				local t = k / 24
				if fx == 8 then
					ramp[k] = H.panel_alpha(color, 0.30 + 0.70 * t)
				else
					local mix = 0.72 * (t ^ 5)
					ramp[k] = Color(
						math.floor(color.r + (255 - color.r) * mix),
						math.floor(color.g + (255 - color.g) * mix),
						math.floor(color.b + (255 - color.b) * mix),
						math.floor(color.a * (0.56 + 0.44 * t))
					)
				end
			end
			rec.ramp = ramp
		end
	end
	local quarter = math.max(1, math.floor(n / 4))
	local twelfth = math.max(1, math.floor(n / 12))
	for i = 1, n do
		local j = i % n + 1
		local a, b
		if full then a, b = pts[i], pts[j] else a, b = arcs[i], arcs[i + n] end
		if a and b then
			if fx == 2 then
				if i % 2 == 1 then Render.Line(a, b, color, th) end
			elseif fx == 4 or fx == 12 then
				local k = (i - 1) % quarter
				local span = (fx == 4) and twelfth or 1
				if k < span or k >= quarter - span then Render.Line(a, b, color, th + 1.8) end
			elseif fx == 7 or fx == 10 then
				local p, q = pts[i], pts[j]
				if p and q then
					local dx, dy = q.x - p.x, q.y - p.y
					for m = 0, steps - 1 do
						local t, jitter, size = m / steps, 0, th + 0.7
						if fx == 10 then
							local seed = (i * 73 + m * 41 + i * i * 7) % 101
							t = (m + seed / 101) / steps
							jitter, size = (seed % 11) - 5, 0.85 + (seed % 5) * 0.18
						end
						local x = p.x + dx * t + unit[i][1] * jitter
						local y = p.y + dy * t + unit[i][2] * jitter
						if x >= 0 and x <= w and y >= 0 and y <= h then
							Render.FilledCircle((t == 0 and jitter == 0) and p or Vec2(x, y), size, color, 0, 1, 10)
						end
					end
				elseif pts[i] then
					Render.FilledCircle(pts[i], (fx == 7) and (th + 0.7) or 1, color, 0, 1, 10)
				end
			elseif ramp then
				local u = unit[i]
				local k = H.clamp(math.floor(12.5 + 12 * (u[1] * c + u[2] * s)), 0, 24)
				Render.Line(a, b, ramp[k], th + 0.6)
			end
		end
	end
end

function H.draw_world_ring(cx, cy, cz, radius, color, thickness, fx_mode, pkey, frame_id)
	if not (radius and radius > 0 and radius < math.huge) or not color or (color.a or 255) == 0 then return end
	local fx = fx_mode or H.resolve_ring_fx()
	if fx < 0 or fx > 12 then fx = 1 end
	local n = (radius <= 120) and 24 or ((radius <= 500) and 48 or ((radius <= 1200) and 72 or 96))
	local unit = R.ring_steps[n]
	if not unit then
		unit = {}
		for i = 1, n do
			local a = (i - 1) * 2 * math.pi / n
			unit[i] = { math.cos(a), math.sin(a) }
		end
		R.ring_steps[n] = unit
	end
	R.ring_world = R.ring_world or {}
	local rec = pkey and R.ring_world[pkey]
	if not rec or rec.x ~= cx or rec.y ~= cy or rec.z ~= cz or rec.rad ~= radius then
		rec = { x = cx, y = cy, z = cz, rad = radius, ramp = rec and rec.ramp }
		if pkey then R.ring_world[pkey] = rec end
	end
	rec.seen = frame_id or R.fx_frame
	local full = H.ring_project(rec, unit, radius, 0)
	if full == nil then return end
	local th = thickness or 1.6
	if fx == 0 or fx == 5 then
		H.ring_stroke(n, full, color, (fx == 0) and 1 or (th + 1))
	elseif fx == 1 or fx == 6 or fx == 11 then
		local soft = (fx == 11)
		H.ring_stroke(n, full, H.panel_alpha(color, soft and 0.10 or 0.20), th + (soft and 13 or 5))
		H.ring_stroke(n, full, H.panel_alpha(color, soft and 0.18 or 0.42), th + (soft and 7 or 2))
		H.ring_stroke(n, full, soft and H.panel_alpha(color, 0.56) or color, soft and (th + 2) or th)
		if fx == 6 then H.ring_stroke(n, full, Color(255, 255, 255, math.floor((color.a or 255) * 0.65)), 1) end
	elseif fx == 3 then
		H.ring_stroke(n, full, color, th)
		local inner = H.ring_project(rec, unit, radius * 0.94, n)
		if inner ~= nil then H.ring_stroke(n, inner, H.panel_alpha(color, 0.65), th) end
	else
		if fx == 4 or fx == 10 then
			H.ring_stroke(n, full, H.panel_alpha(color, 0.46), 1)
		elseif fx == 12 then
			H.ring_stroke(n, full, Color(0, 0, 0, math.floor((color.a or 255) * 0.72)), th + 2)
			H.ring_stroke(n, full, color, th)
		end
		H.ring_marks(n, full, color, th, fx, radius, rec, unit)
	end
end

function H.timer_position(x, y, w, h)
	local sw, sh = R.scr_w or 1920, R.scr_h or 1080
	x = math.floor(H.clamp(x, 2, math.max(2, sw - w - 2)))
	y = math.floor(H.clamp(y, 2, math.max(2, sh - h - 2)))
	local boxes = R.timer_boxes
	if not boxes then boxes = {}; R.timer_boxes = boxes end
	local n = R.timer_count or 0
	local bx, by, found = x, y, false
	for ring = 0, math.min(8, n + 1) do
		for i = 0, ring * 2 do
			local col = math.ceil(i / 2)
			local tx = x + ((i % 2 == 1) and -col or col) * (w + 6)
			if tx >= 2 and tx + w <= sw - 2 then
				local step = (ring - col) * (h + 3)
				for side = 1, (step == 0) and 1 or 2 do
					local ty = y + ((side == 1) and -step or step)
					if ty >= 2 and ty + h <= sh - 2 then
						local free = true
						for j = 1, n do
							local b = boxes[j]
							if tx < b.x2 + 2 and tx + w + 2 > b.x and ty < b.y2 + 2 and ty + h + 2 > b.y then
								free = false
								break
							end
						end
						if free then bx, by, found = tx, ty, true; break end
					end
				end
				if found then break end
			end
		end
		if found then break end
	end
	local b = boxes[n + 1] or {}
	b.x, b.y, b.x2, b.y2 = bx, by, bx + w, by + h
	boxes[n + 1], R.timer_count = b, n + 1
	return bx, by
end

function H.draw_world(me, scr, now)
	H.ensure_render()
	R.fx_frame = (R.fx_frame or 0) + 1
	R.timer_count = 0
	local fid = R.fx_frame
	local th = H.panel_theme()
	local pal = H.clone_palette(th)

	-- Martyrdom 7.42a floating damage labels (anti-overlap spiral placement)
	if ui.z_show and ui.z_show:Get() then
		local z = S.z
		if now >= (z.marker_t or 0) + 0.16 then
			z.marker_t = now
			z.markers = {}
			local pid = Z.player_id(me)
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
					local w = math.ceil(H.text_size(R.font_b, fsz, lbl).x + 34 * sc)
					local bh = math.ceil(22 * sc)
					local x, y = H.timer_position(pos.x + dx - w * 0.5, pos.y - dy - 42, w, bh)
					H.panel_fill(x, y, w, bh, H.panel_alpha(pal.bg, 0.92), 5 * sc)
					H.panel_fill(x, y + 19 * sc, w, 3 * sc, lethal and Color(255, 72, 84, 255) or Color(204, 45, 59, 255), 2 * sc)
					if icon then H.hud_image(icon, Vec2(x + 2 * sc, y + 1 * sc), Vec2(19 * sc, 19 * sc), Color(255, 255, 255, 255), 4 * sc) end
					Render.Text(R.font_b, fsz, lbl, Vec2(x + 25 * sc, y + 2 * sc), lethal and pal.danger or pal.text)
				end
			end
		end
	end

	if not (ui.vis_on and ui.vis_on:Get()) then
		H.prune_ring_cache(fid)
		return
	end
	if ui.vis_camps:Get() then
		for _, u in ipairs(S.units) do
			local uid = H.idx(u)
			local cmp = S.unit_camp[uid]
			if H.alive_npc(u) and cmp and cmp.pos then
				local um = S.unit_mode[uid] or S.mode
				local p1, v1 = Render.WorldToScreen(Entity.GetAbsOrigin(u))
				if um == "stack" and cmp.stand_pos and cmp.pull_pos then
					local ps, vs = Render.WorldToScreen(cmp.stand_pos)
					local pp, vp = Render.WorldToScreen(cmp.pull_pos)
					local pc, vc = Render.WorldToScreen(cmp.pos)
					if v1 and vs then Render.Line(p1, ps, Color(90, 215, 255, 200), 1.6) end
					if vs and vp then Render.Line(ps, pp, Color(255, 205, 75, 220), 2.0) end
					if vs then Render.Circle(ps, 12, Color(90, 215, 255, 230), 1.8) end
					if vp then Render.FilledCircle(pp, 5, Color(255, 205, 75, 240)) end
					if vc then
						local st = S.stack_st[uid]
						local ph = st and st.phase:upper() or "WAIT"
						local txt = L("chn_lbl_stack") .. " • " .. ph
						local tsz = H.text_size(R.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = H.timer_position(pc.x - lw * 0.5, pc.y - 18, lw, lh)
						H.panel_fill(lx, ly, lw, lh, H.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(R.font_b, 11, txt, Vec2(lx + 6, ly + 3), Color(135, 228, 255, 245))
					end
				else
					local p2, v2 = Render.WorldToScreen(cmp.pos)
					if v1 and v2 then
						Render.Line(p1, p2, Color(135, 230, 115, 200), 1.6)
						local txt = L("chn_lbl_farm")
						local tsz = H.text_size(R.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = H.timer_position(p2.x - lw * 0.5, p2.y - 18, lw, lh)
						H.panel_fill(lx, ly, lw, lh, H.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(R.font_b, 11, txt, Vec2(lx + 6, ly + 3), Color(155, 245, 135, 240))
					end
				end
			end
		end
	end
	if ui.vis_ranges:Get() then
		local ok_p, pen = H.can_cast(me, "penitence", false)
		local rng = H.cast_range(me, pen, K.SPELLS.penitence)
		local mp_pos = Entity.GetAbsOrigin(me)
		local col = ok_p and Color(90, 215, 255, 155) or Color(180, 185, 195, 95)
		H.draw_world_ring(mp_pos.x, mp_pos.y, mp_pos.z, rng, col, 1.5, nil, "pen_rng", fid)
	end
	if H.attackable(S.active_target) then
		local tp = Entity.GetAbsOrigin(S.active_target)
		local p1, v1 = Render.WorldToScreen(Entity.GetAbsOrigin(me))
		local p2, v2 = Render.WorldToScreen(tp)
		local base_col = (ui.tgt_ind_color and ui.tgt_ind_color:Get()) or Color(235, 92, 86, 225)
		local al = ((ui.tgt_ind_alpha and ui.tgt_ind_alpha:Get()) or 95) / 100
		local tcol = H.panel_alpha(base_col, al)
		if v1 and v2 and ((not ui.target_tracer) or ui.target_tracer:Get()) then
			Render.Line(p1, p2, H.panel_alpha(base_col, al * 0.78), 1.6)
		end
		if ui.vis_target and ui.vis_target:Get() then
			local r_ind = (ui.tgt_ind_size and ui.tgt_ind_size:Get()) or 22
			H.draw_world_ring(tp.x, tp.y, tp.z, r_ind * 2.4, tcol, 2.0, nil, "tgt_rng", fid)
			if v2 then Render.Circle(p2, r_ind, tcol, 2.0) end
		end
	end
	if ui.vis_hog:Get() and S.hog_alert and now < S.hog_alert.until_at then
		local txt = L("chn_lbl_save") .. " • " .. S.hog_alert.text
		local sz = H.text_size(R.font_b, 16, txt)
		local bx = math.floor((scr.x - sz.x - 28) * 0.5)
		local by = math.floor(scr.y * 0.14)
		H.panel_frame(bx, by, sz.x + 28, 34, th, Color(20, 48, 28, 225), 8, 0.95, false, true)
		Render.Text(R.font_b, 16, txt, Vec2(bx + 14, by + 7), Color(112, 248, 152, 255))
	end
	H.prune_ring_cache(fid)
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
	for _, grp in ipairs({
		{ "items_imp", K.ITEMS_IMP },
		{ "items_semi", K.ITEMS_SEMI },
		{ "items_other", K.ITEMS_OTHER },
		{ "items_add", K.ITEMS_ADD },
		{ "items_neu", K.ITEMS_NEU },
	}) do
		for _, id in ipairs(grp[2]) do
			local d = K.ITEMS[id]
			if d then
				local entry = { w = grp[1], item = d.menu }
				item_map[d.name] = entry
				if d.aliases then
					for _, al in ipairs(d.aliases) do item_map[al] = entry end
				end
			end
		end
	end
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
-- Profiles & CHP1 Export/Import (CRC16 + MultiSelect Lists)
-- ============================================================================
function H.cfg_schema()
	if K._cfg_schema then return K._cfg_schema end
	K._cfg_schema = {
		{ k = "en", w = "enable", t = "b", def = true },
		{ k = "dbg", w = "debug", t = "b", def = false },
		{ k = "mp", w = "manual_pause", t = "f", def = 0.4, min = 0.0, max = 2.0 },
		{ k = "ps", w = "protect_scepter", t = "b", def = true },
		{ k = "syn", w = "synergy", t = "b", def = true },
		{ k = "pf", w = "pen_first", t = "b", def = true },
		{ k = "dfc", w = "df_combo", t = "b", def = true },
		{ k = "zs", w = "z_show", t = "b", def = true },
		{ k = "zox", w = "z_ox", t = "i", def = 0, min = -250, max = 250 },
		{ k = "zoy", w = "z_oy", t = "i", def = 92, min = -150, max = 300 },
		{ k = "zsc", w = "z_scale", t = "i", def = 100, min = 50, max = 220 },
		{ k = "zak", w = "z_autokill", t = "b", def = false },
		{ k = "zrs", w = "z_resurrect", t = "b", def = false },
		{ k = "bd", w = "blink_dist", t = "i", def = 450, min = 100, max = 900 },
		{ k = "pm", w = "pike_mode", t = "i", def = 0, min = 0, max = 1 },
		{ k = "tgr", w = "team_greaves_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "tmk", w = "team_mek_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "tbr", w = "team_bearing_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "tdr", w = "team_drum_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "tpi", w = "team_pipe_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "tcr", w = "team_crimson_n", t = "i", def = 2, min = 1, max = 5 },
		{ k = "io", w = "items_on", t = "b", def = true },
		{ k = "be", w = "bkb_enemies", t = "i", def = 2, min = 1, max = 5 },
		{ k = "bh", w = "bkb_hp", t = "i", def = 45, min = 10, max = 90 },
		{ k = "bsh", w = "bloodstone_hp", t = "i", def = 35, min = 10, max = 80 },
		{ k = "wh", w = "wand_hp", t = "i", def = 32, min = 10, max = 70 },
		{ k = "srh", w = "soul_ring_hp", t = "i", def = 30, min = 15, max = 85 },
		{ k = "nsh", w = "neu_save_hp", t = "i", def = 45, min = 15, max = 85 },
		{ k = "hno", w = "hex_no_overlap", t = "b", def = true },
		{ k = "rih", w = "root_in_hex", t = "b", def = false },
		{ k = "ino", w = "int_on", t = "b", def = true },
		{ k = "itp", w = "int_tp", t = "b", def = true },
		{ k = "ich", w = "int_chan", t = "b", def = true },
		{ k = "kso", w = "ks_on", t = "b", def = true },
		{ k = "hgo", w = "hog_on", t = "b", def = true },
		{ k = "hga", w = "hog_ally_hp", t = "i", def = 28, min = 10, max = 60 },
		{ k = "hgs", w = "hog_self_hp", t = "i", def = 32, min = 10, max = 65 },
		{ k = "hgp", w = "hog_proj", t = "b", def = true },
		{ k = "hgm", w = "hog_min_allies", t = "i", def = 3, min = 2, max = 5 },
		{ k = "hgu", w = "hog_purge", t = "b", def = true },
		{ k = "hgf", w = "hog_mek_first", t = "b", def = true },
		{ k = "dfa", w = "df_auto", t = "b", def = true },
		{ k = "dfh", w = "df_hp", t = "i", def = 62, min = 20, max = 90 },
		{ k = "sa", w = "sup_allies", t = "b", def = true },
		{ k = "shh", w = "sup_heal_hp", t = "i", def = 60, min = 25, max = 90 },
		{ k = "ssh", w = "sup_save_hp", t = "i", def = 42, min = 15, max = 75 },
		{ k = "sam", w = "sup_aoe_min", t = "i", def = 2, min = 1, max = 5 },
		{ k = "us", w = "ui_style", t = "i", def = 1, min = 0, max = 3 },
		{ k = "hm", w = "hide_menu", t = "b", def = false },
		{ k = "cd", w = "ctrl_drag", t = "b", def = false },
		{ k = "hh", w = "hud_hints", t = "b", def = true },
		{ k = "ts", w = "toasts", t = "b", def = true },
		{ k = "po", w = "pnl_on", t = "b", def = true },
		{ k = "pc", w = "pnl_compact", t = "b", def = false },
		{ k = "kbp", w = "kb_panel", t = "b", def = false },
		{ k = "kba", w = "kb_only_active", t = "b", def = false },
		{ k = "kbs", w = "kb_spells", t = "b", def = true },
		{ k = "kbu", w = "kb_umbrella", t = "b", def = true },
		{ k = "kbi", w = "kb_icons", t = "b", def = true },
		{ k = "kbm", w = "kb_modes", t = "b", def = true },
		{ k = "kbc", w = "kb_scale", t = "i", def = 100, min = 75, max = 150 },
		{ k = "ib", w = "inv_badges", t = "b", def = true },
		{ k = "vo", w = "vis_on", t = "b", def = true },
		{ k = "vc", w = "vis_camps", t = "b", def = true },
		{ k = "vr", w = "vis_ranges", t = "b", def = false },
		{ k = "vh", w = "vis_hog", t = "b", def = true },
		{ k = "vrf", w = "vis_ring_fx", t = "i", def = 1, min = 0, max = 12 },
		{ k = "pa", w = "pers_auto", t = "b", def = false },
		{ k = "pmd", w = "pers_mode", t = "i", def = 2, min = 0, max = 2 },
		{ k = "prc", w = "pers_recall", t = "b", def = false },
		{ k = "prh", w = "pers_recall_hp", t = "i", def = 25, min = 10, max = 55 },
		{ k = "tst", w = "target_style", t = "i", def = 0, min = 0, max = 1 },
		{ k = "trd", w = "target_rad", t = "i", def = 1100, min = 500, max = 1800 },
		{ k = "vt", w = "vis_target", t = "b", def = true },
		{ k = "tis", w = "tgt_ind_size", t = "i", def = 22, min = 12, max = 44 },
		{ k = "tia", w = "tgt_ind_alpha", t = "i", def = 95, min = 25, max = 100 },
		{ k = "tic", w = "tgt_ind_color", t = "i", def = 235 * 65536 + 92 * 256 + 86, min = 0, max = 16777215, rgb = true },
		{ k = "ttr", w = "target_tracer", t = "b", def = true },
		{ k = "ug", w = "uc_guard", t = "b", def = true },
		{ k = "ur", w = "uc_rate", t = "i", def = 12, min = 2, max = 30 },
		{ k = "ub", w = "uc_block_clicks", t = "b", def = false },
		{ k = "uf", w = "uc_fight", t = "b", def = true },
		{ k = "ufo", w = "uc_focus", t = "i", def = 0, min = 0, max = 2 },
		{ k = "ufr", w = "uc_fight_rad", t = "i", def = 1100, min = 600, max = 2000 },
		{ k = "umt", w = "uc_mytarget", t = "b", def = true },
		{ k = "ufl", w = "uc_follow", t = "b", def = true },
		{ k = "usp", w = "uc_spread", t = "i", def = 260, min = 120, max = 700 },
		{ k = "use", w = "uc_spells", t = "b", def = true },
		{ k = "ue", w = "uc_spells_enemy", t = "b", def = true },
		{ k = "ua", w = "uc_spells_ally", t = "b", def = true },
		{ k = "uah", w = "uc_spells_ally_hp", t = "i", def = 72, min = 20, max = 95 },
		{ k = "usr", w = "uc_spells_rad", t = "i", def = 420, min = 200, max = 900 },
		{ k = "usg", w = "uc_spells_gap", t = "f", def = 0.35, min = 0.1, max = 2.0 },
		{ k = "uss", w = "uc_spells_save", t = "b", def = true },
		{ k = "uhy", w = "uc_harpy", t = "b", def = true },
		{ k = "uhu", w = "uc_hurricane", t = "b", def = true },
		{ k = "upr", w = "uc_purge", t = "b", def = true },
		{ k = "usk", w = "uc_skeletons", t = "b", def = true },
		{ k = "hr", w = "hitrun", t = "b", def = true },
		{ k = "aic", w = "attack_in_combo", t = "b", def = true },
		{ k = "mm", w = "move_mode", t = "i", def = 0, min = 0, max = 2 },
		{ k = "kd", w = "keep_dist", t = "i", def = 82, min = 40, max = 100 },
		{ k = "kt", w = "kiting", t = "b", def = false },
	}
	return K._cfg_schema
end

function H.cfg_ms_specs()
	if K._cfg_ms_specs then return K._cfg_ms_specs end
	local function item_rows(ids)
		local r = {}
		for _, id in ipairs(ids) do
			local d = K.ITEMS[id]
			if d then r[#r + 1] = { d.menu, d.icon, d.def ~= false } end
		end
		return r
	end
	local linken_rows = { { K.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true } }
	for _, id in ipairs(K.LINKEN_ITEMS) do
		local d = K.ITEMS[id]
		if d then linken_rows[#linken_rows + 1] = { d.menu, d.icon, true } end
	end
	local int_rows = item_rows(K.INT_ITEMS)
	for _, cs in ipairs(K.INT_CREEP_LIST) do
		int_rows[#int_rows + 1] = { cs.name, cs.icon, true }
	end
	local pers_rows = {}
	for _, pr in ipairs(K.PERS_LIST) do
		pers_rows[#pers_rows + 1] = { pr.menu, pr.icon, true }
	end
	K._cfg_ms_specs = {
		ii = { w = "items_imp", rows = item_rows(K.ITEMS_IMP), expanded = true },
		is = { w = "items_semi", rows = item_rows(K.ITEMS_SEMI), expanded = true },
		io = { w = "items_other", rows = item_rows(K.ITEMS_OTHER), expanded = true },
		ia = { w = "items_add", rows = item_rows(K.ITEMS_ADD), expanded = true },
		in_ = { w = "items_neu", rows = item_rows(K.ITEMS_NEU), expanded = true },
		us = { w = "use_in_stun", rows = item_rows(K.USE_IN_STUN_ITEMS), expanded = true },
		lk = { w = "linken_items", rows = linken_rows, expanded = false },
		it = { w = "int_tools", rows = int_rows, expanded = false },
		kt = { w = "ks_tools", rows = {
			{ K.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
			{ K.ITEMS.dagon.menu, K.ITEMS.dagon.icon, true },
		}, expanded = false },
		pl = { w = "pers_list", rows = pers_rows, expanded = true },
		tw = { w = "target_works_on", rows = {
			{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", false },
			{ "Clones", "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c", true },
			{ "Spirit Bear", "panorama/images/spellicons/lone_druid_spirit_bear_png.vtex_c", true },
		}, expanded = false },
	}
	K._cfg_ms_order = { "ii", "is", "io", "ia", "in_", "us", "lk", "it", "kt", "pl", "tw" }
	return K._cfg_ms_specs
end

function H.cfg_default_lists()
	local specs = H.cfg_ms_specs()
	local out = {}
	for lk, spec in pairs(specs) do
		local arr = {}
		for i = 1, #spec.rows do
			arr[i] = { id = spec.rows[i][1], on = (spec.rows[i][3] == true) }
		end
		out[lk] = arr
	end
	return out
end

function H.cfg_capture_lists()
	local specs = H.cfg_ms_specs()
	local out = {}
	for lk, spec in pairs(specs) do
		local w = ui[spec.w]
		local arr = {}
		if w and type(w.List) == "function" then
			local ok, list = pcall(w.List, w)
			if ok and type(list) == "table" and #list > 0 then
				for i = 1, #list do
					local id = list[i]
					if type(id) == "table" then id = id[1] end
					arr[#arr + 1] = { id = id, on = (w:Get(id) == true) }
				end
			end
		end
		if #arr ~= #spec.rows then
			arr = {}
			for i = 1, #spec.rows do
				local id = spec.rows[i][1]
				local on = (w and type(w.Get) == "function") and (w:Get(id) == true) or (spec.rows[i][3] == true)
				arr[i] = { id = id, on = on }
			end
		end
		out[lk] = arr
	end
	return out
end

function H.cfg_apply_lists(lists)
	if type(lists) ~= "table" then return end
	local specs = H.cfg_ms_specs()
	for lk, spec in pairs(specs) do
		local w = ui[spec.w]
		local arr = lists[lk]
		if w and type(arr) == "table" and #arr == #spec.rows then
			local by_id = {}
			for i = 1, #spec.rows do by_id[spec.rows[i][1]] = spec.rows[i] end
			local rows = {}
			for i = 1, #arr do
				local r = arr[i]
				local base = r and by_id[r.id]
				if base then rows[#rows + 1] = { base[1], base[2], r.on == true } end
			end
			if #rows == #spec.rows then
				if type(w.Update) == "function" then
					pcall(w.Update, w, rows, spec.expanded == true, true)
				else
					for i = 1, #rows do pcall(w.Set, w, rows[i][1], rows[i][3]) end
				end
			end
		end
	end
end

function H.cfg_encode_lists(lists)
	local specs = H.cfg_ms_specs()
	local order = K._cfg_ms_order or {}
	local out = {}
	for _, lk in ipairs(order) do
		local spec = specs[lk]
		local arr = lists and lists[lk]
		if spec and type(arr) == "table" and #arr == #spec.rows then
			local idx_map = {}
			for i = 1, #spec.rows do idx_map[spec.rows[i][1]] = i end
			local toks, same = {}, true
			for i = 1, #arr do
				local r = arr[i]
				local idn = r and idx_map[r.id]
				if idn then
					toks[#toks + 1] = (r.on and "+" or "-") .. tostring(idn)
					if idn ~= i or (r.on == true) ~= (spec.rows[i][3] == true) then same = false end
				end
			end
			if not same and #toks == #spec.rows then
				out[#out + 1] = "@" .. lk .. "=" .. table.concat(toks, ",")
			end
		end
	end
	return out
end

function H.cfg_decode_list(lk, raw)
	local spec = H.cfg_ms_specs()[lk]
	if not spec or type(raw) ~= "string" then return nil end
	local n, seen, arr = #spec.rows, {}, {}
	for tok in raw:gmatch("[^,]+") do
		local sign, num_s = tok:match("^([%+%-])(%d+)$")
		local idn = num_s and tonumber(num_s) or nil
		if not sign or not idn or idn < 1 or idn > n or seen[idn] then return nil end
		seen[idn] = true
		arr[#arr + 1] = { id = spec.rows[idn][1], on = (sign == "+") }
	end
	if #arr ~= n then return nil end
	return arr
end

function H.cfg_crc16(s)
	-- Pure-arithmetic CRC16 (IBM/Modbus 0xA001), compatible with all Lua versions
	local function bxor(a, b)
		local r, bit = 0, 1
		while a > 0 or b > 0 do
			local aa, bb = a % 2, b % 2
			if aa ~= bb then r = r + bit end
			a = math.floor(a / 2)
			b = math.floor(b / 2)
			bit = bit * 2
		end
		return r
	end
	local crc = 65535
	for i = 1, #s do
		crc = bxor(crc, string.byte(s, i))
		for _ = 1, 8 do
			if crc % 2 == 1 then
				crc = bxor(math.floor(crc / 2), 40961)
			else
				crc = math.floor(crc / 2)
			end
		end
	end
	return string.format("%04X", crc % 65536)
end

function H.cfg_is_builtin(nm)
	return nm == "Standard"
end

function H.cfg_clean_name(name)
	return tostring(name or ""):gsub("[#;|=\r\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
end

function H.cfg_unique_user_name(base_nm)
	if not S.cfg.user_map[base_nm] and not H.cfg_is_builtin(base_nm) then return base_nm end
	for i = 2, 99 do
		local cand = base_nm .. " (" .. tostring(i) .. ")"
		if not S.cfg.user_map[cand] and not H.cfg_is_builtin(cand) then return cand end
	end
	return base_nm .. " (copy)"
end

function H.cfg_set_status(msg)
	if not ui.cfg_status then return end
	local s = tostring(msg or "")
	ui.cfg_status:ForceLocalization(s)
	ui.cfg_status:Name(s)
end

function H.cfg_capture_current()
	local snap = {}
	for _, sc in ipairs(H.cfg_schema()) do
		local w = ui[sc.w]
		if w and type(w.Get) == "function" then
			local val = w:Get()
			if sc.rgb and type(val) ~= "number" and val then
				val = (val.r or 0) * 65536 + (val.g or 0) * 256 + (val.b or 0)
			end
			snap[sc.k] = val
		else
			snap[sc.k] = sc.def
		end
	end
	return snap
end

function H.cfg_apply_snapshot(snap, lists)
	if type(snap) ~= "table" then return end
	S.cfg.applying = true
	for _, sc in ipairs(H.cfg_schema()) do
		local w = ui[sc.w]
		local val = snap[sc.k]
		if val == nil then val = sc.def end
		if w and type(w.Set) == "function" and val ~= nil then
			if sc.t == "b" then
				w:Set(val == true or val == 1 or val == "1")
			elseif sc.t == "i" then
				local nv = math.floor(tonumber(val) or sc.def)
				if sc.min and nv < sc.min then nv = sc.min end
				if sc.max and nv > sc.max then nv = sc.max end
				if sc.rgb then
					w:Set(Color(math.floor(nv / 65536) % 256, math.floor(nv / 256) % 256, nv % 256, 255))
				else
					w:Set(nv)
				end
			else
				local nv = tonumber(val) or sc.def
				if sc.min and nv < sc.min then nv = sc.min end
				if sc.max and nv > sc.max then nv = sc.max end
				w:Set(nv)
			end
		end
	end
	if lists then H.cfg_apply_lists(lists) end
	R.inv_badge_cache_at = -1
	R.clone_colors = nil
	S.cfg.applying = false
	refresh_disabled()
end

function H.cfg_encode(name, snap, lists)
	local parts = {}
	for _, sc in ipairs(H.cfg_schema()) do
		local v = snap[sc.k]
		if v ~= nil and v ~= sc.def then
			if sc.t == "b" then
				parts[#parts + 1] = sc.k .. "=" .. (v and "1" or "0")
			elseif sc.t == "f" then
				parts[#parts + 1] = sc.k .. "=" .. string.format("%.2f", tonumber(v) or sc.def)
			else
				parts[#parts + 1] = sc.k .. "=" .. tostring(math.floor(tonumber(v) or sc.def))
			end
		end
	end
	if lists then
		for _, lp in ipairs(H.cfg_encode_lists(lists)) do parts[#parts + 1] = lp end
	end
	local clean_name = H.cfg_clean_name(name)
	if clean_name == "" then clean_name = "Custom" end
	local body = "CHP1#" .. clean_name .. "#" .. table.concat(parts, ";")
	return body .. "#" .. H.cfg_crc16(body)
end

function H.cfg_decode(code)
	if type(code) ~= "string" or #code > 8192 then return nil, nil, nil, false end
	local s = code:gsub("^%s+", ""):gsub("%s+$", "")
	local hdr, nm_raw, payload, crc = s:match("^(CHP1)#([^#]+)#([^#]*)#([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f])$")
	if not hdr then return nil, nil, nil, false end
	local body = hdr .. "#" .. nm_raw .. "#" .. payload
	if H.cfg_crc16(body) ~= crc:upper() then return nil, nil, nil, false end
	local nm = H.cfg_clean_name(nm_raw)
	if nm == "" then return nil, nil, nil, false end
	local by_k, snap = {}, {}
	for _, sc in ipairs(H.cfg_schema()) do
		by_k[sc.k] = sc
		snap[sc.k] = sc.def
	end
	local lists = H.cfg_default_lists()
	local seen_k = {}
	for tok in payload:gmatch("[^;]+") do
		if tok:sub(1, 1) == "@" then
			local lk, raw_l = tok:match("^@([%w_]+)=(.+)$")
			if not lk or seen_k["@" .. lk] then return nil, nil, nil, false end
			seen_k["@" .. lk] = true
			local dec = H.cfg_decode_list(lk, raw_l)
			if not dec then return nil, nil, nil, false end
			lists[lk] = dec
		else
			local k, v = tok:match("^([%w_]+)=(.+)$")
			if not k or seen_k[k] then return nil, nil, nil, false end
			seen_k[k] = true
			local sc = by_k[k]
			if sc then
				if sc.t == "b" then
					snap[k] = (v == "1" or v == "true")
				elseif sc.t == "i" then
					local nv = tonumber(v)
					if nv then
						nv = math.floor(nv)
						if sc.min and nv < sc.min then nv = sc.min end
						if sc.max and nv > sc.max then nv = sc.max end
						snap[k] = nv
					end
				else
					local nv = tonumber(v)
					if nv then
						if sc.min and nv < sc.min then nv = sc.min end
						if sc.max and nv > sc.max then nv = sc.max end
						snap[k] = nv
					end
				end
			end
		end
	end
	return nm, snap, lists, true
end

function H.cfg_save_store(name, record)
	if name == "" or H.cfg_is_builtin(name) then return false end
	local chunks = {}
	local raw = tostring(H.upd_kv_get("cfg_profiles_v1", "") or "")
	for line in raw:gmatch("[^\r\n]+") do
		if H.cfg_decode(line) ~= name then chunks[#chunks + 1] = line end
	end
	if record then
		local code = H.cfg_encode(name, record.snap, record.lists)
		if H.cfg_decode(code) ~= name then return false end
		chunks[#chunks + 1] = code
	end
	local updated = table.concat(chunks, "\n")
	H.upd_kv_set("cfg_profiles_v1", updated)
	if tostring(H.upd_kv_get("cfg_profiles_v1", "") or "") ~= updated then return false end
	S.cfg.user_map[name] = record
	return true
end

function H.cfg_rebuild_combo(select_name)
	local names = { "Standard" }
	local disp = { "chn_pre_std" }
	local ulist = {}
	for nm in pairs(S.cfg.user_map) do ulist[#ulist + 1] = nm end
	table.sort(ulist)
	for i = 1, #ulist do
		names[#names + 1] = ulist[i]
		disp[#disp + 1] = ulist[i]
	end
	S.cfg.names = names
	local idx = 0
	if select_name then
		for i = 1, #names do
			if names[i] == select_name then idx = i - 1; break end
		end
	end
	if ui.cfg_profile and type(ui.cfg_profile.Update) == "function" then
		pcall(ui.cfg_profile.Update, ui.cfg_profile, disp, idx)
	end
end

function H.cfg_init()
	if S.cfg.loaded then return end
	S.cfg.loaded = true
	local raw = tostring(H.upd_kv_get("cfg_profiles_v1", "") or "")
	if raw ~= "" then
		for line in raw:gmatch("[^\r\n]+") do
			local nm, snap, lists = H.cfg_decode(line)
			if nm and snap and not H.cfg_is_builtin(nm) then
				S.cfg.user_map[nm] = { snap = snap, lists = lists }
			end
		end
	end
	H.cfg_rebuild_combo("Standard")
end

function H.cfg_selected_name()
	local idx = (ui.cfg_profile and ui.cfg_profile:Get() or 0) + 1
	return S.cfg.names[idx] or "Standard"
end

function H.cfg_load_by_name(nm)
	if H.cfg_is_builtin(nm) then
		local base = {}
		for _, sc in ipairs(H.cfg_schema()) do base[sc.k] = sc.def end
		H.cfg_apply_snapshot(base, H.cfg_default_lists())
		H.cfg_set_status(string.format(L("chn_cfg_st_loaded"), L("chn_pre_std")))
		return
	end
	local rec = S.cfg.user_map[nm]
	if rec then
		H.cfg_apply_snapshot(rec.snap or rec, rec.lists)
		H.cfg_set_status(string.format(L("chn_cfg_st_loaded"), nm))
	end
end

function H.wire_cfg_buttons()
	if ui.dbg_dump then
		ui.dbg_dump:SetCallback(function() H.dump_debug_log() end)
	end
	if ui.cfg_load then
		ui.cfg_load:SetCallback(function() H.cfg_load_by_name(H.cfg_selected_name()) end)
	end
	if ui.cfg_save then
		ui.cfg_save:SetCallback(function()
			local nm = H.cfg_selected_name()
			if H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("chn_cfg_st_protected"))
				return
			end
			local rec = { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }
			if H.cfg_save_store(nm, rec) then
				H.cfg_set_status(string.format(L("chn_cfg_st_saved"), nm))
			else
				H.cfg_set_status(L("chn_cfg_st_write_fail"))
			end
		end)
	end
	if ui.cfg_save_as then
		ui.cfg_save_as:SetCallback(function()
			local raw_nm = ui.cfg_name and ui.cfg_name:Get() or ""
			local nm = H.cfg_clean_name(raw_nm)
			if nm == "" then
				H.cfg_set_status(L("chn_cfg_st_bad_name"))
				return
			end
			if H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("chn_cfg_st_protected"))
				return
			end
			local rec = { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }
			if H.cfg_save_store(nm, rec) then
				H.cfg_rebuild_combo(nm)
				if ui.cfg_name then ui.cfg_name:Set("") end
				H.cfg_set_status(string.format(L("chn_cfg_st_saved"), nm))
			else
				H.cfg_set_status(L("chn_cfg_st_write_fail"))
			end
		end)
	end
	if ui.cfg_delete then
		ui.cfg_delete:SetCallback(function()
			local nm = H.cfg_selected_name()
			if H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("chn_cfg_st_protected"))
				return
			end
			if H.cfg_save_store(nm, nil) then
				H.cfg_rebuild_combo("Standard")
				H.cfg_set_status(string.format(L("chn_cfg_st_deleted"), nm))
			else
				H.cfg_set_status(L("chn_cfg_st_write_fail"))
			end
		end)
	end
	if ui.cfg_reset then
		ui.cfg_reset:SetCallback(function()
			H.cfg_rebuild_combo("Standard")
			H.cfg_load_by_name("Standard")
		end)
	end
	if ui.cfg_export then
		ui.cfg_export:SetCallback(function()
			local nm = H.cfg_selected_name()
			if H.cfg_is_builtin(nm) then nm = "Chen" end
			local code = H.cfg_encode(nm, H.cfg_capture_current(), H.cfg_capture_lists())
			if ui.cfg_code then ui.cfg_code:Set(code) end
			H.cfg_set_status(string.format(L("chn_cfg_st_exported"), #code))
		end)
	end
	if ui.cfg_import then
		ui.cfg_import:SetCallback(function()
			local code = ui.cfg_code and ui.cfg_code:Get() or ""
			local nm, snap, lists = H.cfg_decode(code)
			if not nm or not snap then
				H.cfg_set_status(L("chn_cfg_st_bad_code"))
				return
			end
			local uniq = H.cfg_unique_user_name(nm)
			if H.cfg_save_store(uniq, { snap = snap, lists = lists }) then
				H.cfg_rebuild_combo(uniq)
				H.cfg_apply_snapshot(snap, lists)
				H.cfg_set_status(string.format(L("chn_cfg_st_imported"), uniq))
			else
				H.cfg_set_status(L("chn_cfg_st_write_fail"))
			end
		end)
	end
end

-- ============================================================================
-- Umbrella API v2.0 Callbacks
-- ============================================================================
local script = {}

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.wire_cfg_buttons()
	H.cfg_init()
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
	R.clone_colors = nil
end

function script.OnUnitInventoryUpdated()
	R.inv_badge_cache_at = -1
end

function script.OnProjectile(proj)
	if not proj then return end
	local now = H.now()
	-- Track Chen's own attack projectile launch for exact Hit & Run / Kite backswing cancelling
	local me = H.local_chen()
	if me and proj.source and H.same(proj.source, me) and (proj.isAttack == true or (proj.isAttack == nil and proj.ability == nil)) then
		S.last_atk_launch_at = now
	end
	if not proj.target then return end
	local tid = H.idx(proj.target)
	if tid >= 0 and S.allies[tid] then
		local src = proj.source
		local dmg = (src and H.alive_npc(src) and NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(src)) or 60
		local sp = proj.moveSpeed or 900
		local d = (proj.origin and S.allies[tid].pos) and H.dist2d(proj.origin, S.allies[tid].pos) or 400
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
	if Menu and Menu.Opened and Menu.Opened() then
		if not (ui.hide_menu and ui.hide_menu:Get()) then
			if not H.hud_menu_drag(data) then return false end
		end
		return true
	end
	if S.hud.menu_press then
		S.hud.menu_press = nil
		if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			if S.hud.kb_drag and S.hud.kb_drag.menu then S.hud.kb_drag = nil; H.save_hud_prefs() end
			if S.hud.drag_target then S.hud.drag_target = nil; S.hud.pending_btn = nil; H.save_hud_prefs() end
			return false
		end
	end
	if (S.hud.drag_target or S.hud.pending_btn) and not H.hud_on_key(data, false) then return false end
	if S.hud.kb_drag and not H.kb_panel_on_key(data) then return false end
	if not H.inv_badges_on_key(data) then return false end
	if not H.toasts_on_key(data) then return false end
	if not H.kb_panel_on_key(data) then return false end
	if not H.hud_on_key(data, false) then return false end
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

	H.hud_update_drag(Render.ScreenSize())
	H.tick_pending_vec(now)
	H.update_trackers(me, now)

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
		else
			S.combo_locked = nil
			S.last_atk_target = nil
		end
	end

	-- Creep controller & selection guard
	H.tick_creeps(me, now)
	H.guard_selection(me, now)
end

function script.OnDraw()
	if R.pending_axes then H.flush_hud_axes(not H.hud_editing()) end
	if not S.is_hero_active then
		R.pnl_motion, R.kb_motion, R.hint_motion = nil, nil, nil
		return
	end
	local menu_open = (Menu and Menu.Opened and Menu.Opened()) or false
	local hide_menu = (ui.hide_menu and ui.hide_menu:Get() == true)
	if menu_open and hide_menu then
		H.poll_panel_input(false)
		return
	end
	local me = H.local_chen()
	if not me then return end
	local scr = Render.ScreenSize()
	R.scr_w, R.scr_h = scr.x, scr.y
	local now = H.now()
	H.poll_panel_input(menu_open)
	if not menu_open then
		H.draw_world(me, scr, now)
		H.draw_inv_badges(me)
		H.draw_toasts(scr, now)
		H.draw_conflict(scr)
	end
	H.draw_unit_panel(scr, now)
	H.draw_keybinds_panel(scr, now)
	H.draw_hud_hint(scr, os.clock())
end

function script.OnGameEnd()
	S.units, S.units_map, S.scan, S.busy, S.sent, S.slot, S.spells = {}, {}, {}, {}, {}, {}, {}
	S.unit_mode, S.unit_camp, S.camp_cleared, S.stack_st, S.int_chase = {}, {}, {}, {}, {}
	S.mode, S.active_target, S.hero_target, S.combo_locked = nil, nil, nil, nil
	S.last_atk_at, S.last_atk_launch_at, S.last_atk_target = 0, 0, nil
	S.last_move_at, S.last_move_pos = 0, nil
	S.force_mode_tick = false
	S.pending_vec, S.hog_alert, S.toasts, S.projs = nil, nil, {}, {}
	S.z = { creeps = {}, chain = nil, preview = nil, armed = nil, automatic = nil, held = false, scan_at = 0, markers = {}, marker_t = 0 }
	S.last_game_time = nil
	S.hud.menu_lmb, S.hud.menu_press, S.hud.drag_target, S.hud.pending_btn, S.hud.kb_drag = nil, nil, nil, nil, nil
	R.pnl_motion, R.kb_motion, R.hint_motion, R.ring_world = nil, nil, nil, {}
	R.hover_id, R.timer_count = nil, 0
end

return script
