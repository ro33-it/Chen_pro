-- Chen Pro v1.6.4 (Patch 7.42a / Umbrella API v2.0)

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
		chn_tab_main = "Main",
		chn_tab_stk = "Auto-Stacker",
		chn_tab_saves = "Saves",
		chn_tab_panels = "Panel Settings",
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
		chn_group_units_combo = "Unit Control",
		chn_group_hud = "HUD & Unit Panel",
		chn_group_stk = "Auto-Stacker",
		chn_group_ind = "Indicators & Visuals",

		-- Core
		chn_enable = "Enable Chen Pro",
		chn_enable_tip = "Master switch for Chen Pro v1.6.4 (Patch\n7.42a).",
		chn_gear_extra = "Extra",
		chn_debug = "Debug log",
		chn_debug_tip = "Write detailed actions and diagnostics to\nUmbrella debug.log.",
		chn_manual_pause = "Manual cast pause",
		chn_manual_pause_tip = "Pause passive hero auto-casts briefly after\nyour own cast order.",
		chn_protect_scepter = "Protect Scepter ult channel",
		chn_protect_scepter_tip = "Block accidental move/attack orders during\nHand of God 6s channel.",
		chn_synergy = "Yield to Umbrella built-ins",
		chn_synergy_tip = "Briefly yield cast/move orders while another\nUmbrella module casts.",
		chn_combo_key = "Combo key",
		chn_combo_key_tip = "Hold: Penitence, Divine Favor, items, hit &\nrun, creeps focus & spells.",
		chn_harass_key = "Harass key",
		chn_harass_key_tip = "Hold: Penitence + creep harass spells without\nfull item dump.",
		chn_z_burst_key = "Sacrifice creeps Anoint + Martyrdom",
		chn_z_burst_key_tip = "Press/hold: combo + killsteal check + casts\nAnoint + Martyrdom sequentially up to the\nconfigured creep count.",
		chn_gear_z_burst = "Martyrdom key limit",
		chn_z_burst_creeps = "Creeps to sacrifice",
		chn_z_burst_creeps_tip = "How many creeps to sacrifice when pressing\nthe Anoint + Martyrdom key (1-5).",
		chn_pen_first = "Penitence first",
		chn_pen_first_tip = "Cast Penitence (60/120/180/240 pure) before\nitem burst & creep swings.",
		chn_df_combo = "Divine Favor in combo",
		chn_df_combo_tip = "Cast Divine Favor on Chen or threatened nearby\nally during combo.",

		-- Target Selection & Hit and Run
		chn_target_alt = "Alternative mode",
		chn_target_alt_tip = "On: search around the cursor first.\nOff: pick the enemy closest to Chen.",
		chn_target_style = "Style",
		chn_target_style_tip = "Locked keeps your current target until it\nleaves range or dies; Free follows cursor.",
		chn_ts_locked = "Locked",
		chn_ts_free = "Free",
		chn_target_rad2 = "Search radius",
		chn_target_rad2_tip = "Maximum range for target acquisition\n(around cursor or hero).",
		chn_vis_target = "Target indicator",
		chn_gear_tgt_ind = "Indicator settings",
		chn_tgt_ind_size = "Circle size",
		chn_tgt_ind_alpha = "Opacity %",
		chn_tgt_ind_color = "Color",
		chn_target_tracer = "Line to target",
		chn_target_tracer_tip = "Draw a line from Chen to the active combo\ntarget.",
		chn_target_move_cursor = "Move to cursor",
		chn_target_move_cursor_tip = "While holding Combo with no target in range,\nwalk Chen toward the cursor.",
		chn_target_works_on2 = "Works on",
		chn_target_works_on2_tip = "Additional unit types eligible as combo\ntargets (Spirit Bear, Clones, Illusions).",
		chn_target_unsafe = "Unsafe target select",
		chn_target_unsafe_tip = "Prefer closest enemy hero to Chen even when\noutside the cursor search radius.",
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
		chn_unit_control = "Units in Combo",
		chn_unit_control_tip = "Command illusions and non-persuaded summons\nin combo; yields illusions to Illusion\nController when its Auto Control is enabled.",
		chn_unit_types = "Controlled Unit Types",
		chn_unit_attack = "Attack Combo Target",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Show chain damage label",
		chn_z_show_tip = "Display exact Anoint + Martyrdom sacrifice\ndamage (incl. ready Zealot summon) above\nvisible enemy heroes.",
		chn_gear_z_lbl = "Label settings",
		chn_z_autokill = "Martyrdom auto-killsteal",
		chn_z_autokill_tip = "Auto-sacrifice creep chain when lethal (counts\ntalent HP, amp, armor/MR & barriers).",
		chn_gear_z_ak = "Martyrdom limit",
		chn_z_max_creeps = "Max creeps to sacrifice",
		chn_z_max_creeps_tip = "Maximum creeps sacrificed for Martyrdom.\nAlso caps the damage preview label and KILL\nindicator.",
		chn_z_resurrect = "Auto Zealot resurrect",
		chn_z_resurrect_tip = "Cast active Zealot resurrect when off cooldown\nand no live zealot is up.",
		chn_z_ox = "Label X offset (px)",
		chn_z_oy = "Label height (px)",
		chn_z_scale = "Label scale (%)",

		-- Items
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

		-- Updater
		chn_upd_mode = "Mode",
		chn_upd_mode_tip = "Ask: shows update card with changelog and\nchoice. Auto: installs silently in menu. Off:\nmanual only.",
		chn_upd_m_ask = "Ask me",
		chn_upd_m_auto = "Auto",
		chn_upd_m_off = "Off",
		chn_upd_status_lbl = "v1.6.4",
		chn_upd_check = "Check / Update",
		chn_upd_check_tip = "Check GitHub (ro33-it/Chen_pro) for a newer\nversion and open the update card.",
		chn_upd_changelog = "What's New",
		chn_upd_changelog_tip = "Open the scrollable changelog card for current\nand past versions.",
		chn_upd_reload = "Reload Scripts",
		chn_upd_reload_tip = "Reload Umbrella scripts now to apply the\ndownloaded update.",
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
		chn_int_chan_tip = "Cancels enemy channeled abilities (Black Hole,\nFreezing Field, Death Ward, Fiend's Grip,\nShackles, etc.).",
		chn_int_tools = "Interrupt tools",
		chn_ks_on = "Auto killsteal",
		chn_ks_tools = "Killsteal tools",

		-- Unit Control
		chn_uc_guard = "Keep selection clean",
		chn_uc_guard_tip = "Removes script-driven creeps from selection\nwhen Chen is selected.",
		chn_gear_uc = "Order budget",
		chn_uc_block_clicks = "Ignore my clicks on driven creeps",
		chn_uc_block_clicks_tip = "Drops manual orders issued strictly to\nscript-driven creeps.",
		chn_uc_rate = "Order rate (orders/s)",
		chn_uc_rate_tip = "Global order budget respecting Humanizer\nticks.",
		chn_uc_fight = "Fight with Chen",
		chn_uc_fight_tip = "Follow-mode creeps attack when Chen attacks\nand stop immediately when Chen stops.",
		chn_gear_fight = "Fight settings",
		chn_uc_focus = "Focus priority",
		chn_uc_focus_tip = "How creeps pick a target when fighting:\nyour target, lowest HP, or nearest enemy.",
		chn_uc_foc_hero = "Your target",
		chn_uc_foc_low = "Lowest HP",
		chn_uc_foc_near = "Nearest",
		chn_uc_fight_rad = "Fight radius",
		chn_uc_fight_rad_tip = "Max distance from Chen to engage enemies\nin Fight and Autonomous modes.",
		chn_uc_stance = "Tactical stance",
		chn_uc_stance_tip = "Follow-mode creep AI:\n• Defensive: peel divers & cover retreat\n• Aggressive: rescue close dive & focus\n• Autonomous: mass fight, split CC & dmg\n• Standard: legacy Fight with Chen only",
		chn_gear_stance = "Tactical stance settings",
		chn_st_def = "Defensive",
		chn_st_agg = "Aggressive",
		chn_st_auto = "Autonomous",
		chn_st_norm = "Standard",
		chn_uc_protect_rad = "Threat radius",
		chn_uc_protect_rad_tip = "Range around Chen to detect divers,\nchannelers, and chasing enemies.",
		chn_uc_retreat_cover = "Cover retreat",
		chn_uc_retreat_cover_tip = "When Chen retreats (low HP or moving away),\ncreeps stay back to CC and block pursuers.",
		chn_uc_smart_cc = "Smart CC distribution",
		chn_uc_smart_cc_tip = "Reserves stun/root targets so creeps never\nstack CC on one hero (except channels).\nNukes focus stunned or low-HP enemies.",
		chn_uc_protect_block = "Bodyblock divers",
		chn_uc_protect_block_tip = "Moves up to 2 non-CC creeps between a\ndiver/pursuer and Chen while CC is on CD.",
		chn_uc_mytarget = "Attack my target",
		chn_uc_mytarget_tip = "Creeps assist whatever Chen right-clicks\n(including creeps & neutrals).",
		chn_uc_follow = "Escort Chen (formation)",
		chn_gear_follow = "Formation settings",
		chn_uc_bodyblock = "Combo enemy bodyblock",
		chn_uc_bodyblock_tip = "While holding the combo key, uses the best\nFollow-mode creep to bodyblock fleeing enemy\nheroes along their escape vector (~0.18s\ncadence).",
		chn_gear_bb = "Combo enemy bodyblock",
		chn_uc_bodyblock_surround = "Surround enemy",
		chn_uc_bodyblock_surround_tip = "Assigns up to 4 Follow-mode creeps to block\nthe target front, flanks, and rear.",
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
		chn_uc_hurricane_tip = "2-step vector cast (EF:0, 0.075s delay)\npushing enemies toward your team or tower.",
		chn_uc_purge = "Smart Satyr dispel/purge",
		chn_uc_purge_tip = "Dispel Ghost/Windrun/Surge/Ion Shell on\nenemies or slows/silences on allies.",
		chn_uc_skeletons = "Auto Troll skeletons",

		-- Holy Persuasion
		chn_pers_auto = "Auto Persuasion",
		chn_pers_mode = "Persuade mode",
		chn_pm_off = "Off",
		chn_pm_prio = "Best priority only",
		chn_pm_fill = "Fill any & upgrade",
		chn_pers_list = "Creep priority (drag)",
		chn_pers_recall = "Safe auto-recall",
		chn_pers_recall_tip = "Self-casts Holy Persuasion on Chen to teleport\ndying persuaded creeps (>700u away, under\nthreat from heroes/creeps/neutrals/towers)\nback to safety when no enemy hero is within\n600u of Chen.",
		chn_gear_recall = "Recall settings",
		chn_pers_recall_hp = "Recall creep HP%",
		chn_pers_recall_hp_tip = "Recall when a persuaded creep drops to or\nbelow this HP%.",

		-- HUD & Indicators (Additional Settings)
		chn_ui_style = "UI Style",
		chn_st_min = "Minimal",
		chn_st_glow = "Glow",
		chn_st_cyb = "Cyber",
		chn_hide_menu = "Hide HUD when menu open",
		chn_ctrl_drag = "Hold Ctrl to drag HUD",
		chn_pnl_on = "Show Unit Control Panel",
		chn_gear_pnl = "Panel settings",
		chn_pnl_compact = "Compact panel rows",
		chn_pnl_auto_compact = "Auto-shrink Unit Panel",
		chn_pnl_auto_compact_tip = "Collapse 'Chen Units' panel to a header pill\nwhen the mouse is not hovering over it.",
		chn_vis_on = "Show world visuals",
		chn_vis_camps = "Stack / farm camp lines",
		chn_vis_ranges = "Penitence range ring",
		chn_vis_hog = "Hand of God alert pill",
		chn_group_hud_ind = "Item Indicators",
		chn_inv_badges = "HUD Inventory Item Toggle (On/Off)",
		chn_inv_badges_tip = "Click On/Off directly on inventory item slots\nto enable/disable in combo.",
		chn_inv_hotkey_toggle = "Quick Alt + Click Anywhere on Slot",
		chn_inv_hotkey_toggle_tip = "Allow Alt+LMB anywhere on an inventory slot to\ntoggle combo usage.",
		chn_inv_ctrl_toggle = "Misclick Guard (Require Ctrl + Click)",
		chn_inv_ctrl_toggle_tip = "Prevents accidental toggling when dragging\nitems between inventory slots. Hold Ctrl and\nclick an item to toggle it.",
		chn_badge_on = "ON",
		chn_badge_off = "OFF",

		-- Auto-Stacker (Panels tab)
		chn_stk_mode = "Timing mode",
		chn_stk_mode_tip = "Auto: solver window with late-safe pull.\nClassic (x2-x6): multi-stack table\n(:55/:54/:53/:52/:51.5).",
		chn_stk_m_auto = "Auto",
		chn_stk_m_cls = "Classic (x2-x6)",
		chn_stk_offset = "Timing offset",
		chn_stk_offset_tip = "Shift pull time earlier (<0) or later (>0) in\nseconds.",
		chn_stk_double = "Double stacks (ranged)",
		chn_stk_double_tip = "Allow ranged Chen creeps to stack 2 visible\nadjacent camps at once.",
		chn_stk_learn = "Auto-learn timing",
		chn_stk_learn_tip = "Adjust camp timing automatically after\nobserving failed pulls.",
		chn_stk_avoid = "Avoid enemies (850u)",
		chn_stk_avoid_tip = "Skip camps and pull routes near visible enemy\nheroes.",
		chn_stk_own_side = "Own side camps only",
		chn_stk_own_side_tip = "Auto-detect your team and default your 14\ncamps to Stack while setting the 14 enemy\ncamps to Skip (manual clicks are kept).",
		chn_stk_box = "Show spawn boxes",
		chn_stk_route = "Show route & exit",
		chn_stk_reset = "Reset learned timings",
		chn_stk_reset_tip = "Clear automatic timing adjustments learned in\nthis match.",
		chn_stk_max4 = "Max stacks per camp",
		chn_stk_max4_tip = "Stop stacking a camp once it reaches this\ncount and move to the next camp.",
		chn_stk_sticky = "Stay on camp until full",
		chn_stk_sticky_tip = "Keep each unit stacking the same camp until it\nreaches the stack limit.",
		chn_stk_arc = "Arc exit on x4+",
		chn_stk_arc_tip = "Briefly arc sideways after aggro on x4+ stacks\nso rear creeps flow around front creeps.",
		chn_stk_time = "Show pull time",
		chn_stk_time_tip = "Display the calculated pull second (e.g.\n:53.4) above the camp being stacked.",
		chn_stk_count = "Show stack count",
		chn_stk_count_tip = "Display current stacks vs limit (e.g. x4/5) on\nactive and stacked camps.",
		chn_stk_ret_delay = "Return delay after pull",
		chn_stk_ret_delay_tip = "Wait this many seconds after X:00 before\nreturning to the camp so returning neutrals do\nnot re-aggro and kill the unit.",
		chn_stk_all_key = "Send all to stack",
		chn_stk_all_key_tip = "Hotkey to switch ALL controlled NPCs to Stack\nmode and update the Unit Control Panel.",
		chn_stk_all_toast = "Chen Pro: All NPCs -> Stack",
		chn_stk_camp_btns = "Camp action buttons",
		chn_stk_camp_btns_tip = "Show clickable Stack / Skip / Block buttons\ndirectly on every visible neutral camp.",
		chn_cm_stack = "Stack",
		chn_cm_skip = "Skip",
		chn_cm_block = "Block",
		chn_cm_skip_lbl = "SKIP",
		chn_cm_block_lbl = "BLOCK",
		chn_cm_block_wait = "BLOCK (NO FOLLOW UNIT)",
		chn_cm_block_time = "BLOCK · %ds",
		chn_cm_block_creeps = "BLOCK · CREEPS",

		-- HUD Strings
		chn_pnl_title = "CHEN UNITS",
		chn_pnl_all = "ALL",
		chn_pnl_fol = "Follow",
		chn_pnl_psh = "Push",
		chn_pnl_max = "Max",
		chn_pnl_stk = "Stack",
		chn_pnl_frm = "Farm",
		chn_pnl_empty = "No controlled units",
		chn_pnl_show_spells = "Show abilities & target",
		chn_pnl_show_spells_tip = "Adds up to 3 spell chips (gold=ready CC,\ngreen=ready, dim+num=CD, blue=no mana) and\nthe live attack target in each HUD row.",
		chn_pnl_compact_tip = "Uses tighter row height in the Chen Units\npanel.",
		chn_pnl_st_def = "DEF",
		chn_pnl_st_agg = "AGG",
		chn_pnl_st_auto = "AUTO",
		chn_pnl_st_norm = "STD",
		chn_hint_stance = "Click to switch creep stance (DEF / AGG / AUTO / STD)",
		chn_lbl_kill = "KILL",
		chn_lbl_stack = "STACK",
		chn_lbl_farm = "FARM",
		chn_lbl_save = "HAND OF GOD",
		chn_warn_title = "DISABLE BUILT-IN CHEN SCRIPT",
		chn_warn_sub = "Both scripts are sending conflicting orders.",
		chn_warn_path = "Turn off: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- HUD Hints & Ring FX
		chn_hud_hints = "HUD hover hints",
		chn_hud_hints_tip = "Show subtle tooltip after hovering 0.45s over\nHUD elements.",
		chn_hint_drag = "Drag to move the panel",
		chn_hint_ctrl = "Ctrl + drag to move the panel",
		chn_hint_close = "Close unit panel",
		chn_hint_resize = "Drag corner to resize panel",
		chn_hint_all = "Apply mode to all units",
		chn_hint_unit = "Set mode for this unit",
		chn_hint_select_unit = "Select this unit",
		chn_hint_m_follow = "Follow: stay near Chen, assist his target & bodyblock in combo",
		chn_hint_m_push = "Push: move with allied lane wave and push towers safely",
		chn_hint_m_push_max = "Max: aggressively shove lane waves and pressure towers",
		chn_hint_m_stack = "Stack: auto-pull and stack camps on your side",
		chn_hint_m_farm = "Farm: clear Small camps in pairs and help nearby allies",
		chn_hint_all_pfx = "ALL • ",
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
	},
	ru = {
		-- Tabs & Groups
		chn_tab_main = "Основные",
		chn_tab_stk = "Автостакер",
		chn_tab_saves = "Сейвы",
		chn_tab_panels = "Настройки Панели",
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
		chn_group_units_combo = "Контроль юнитов",
		chn_group_hud = "HUD и Панель юнитов",
		chn_group_stk = "Автостакер",
		chn_group_ind = "Индикаторы и Визуалы",

		-- Core
		chn_enable = "Включить Chen Pro",
		chn_enable_tip = "Главный переключатель Chen Pro v1.6.4 (патч\n7.42a).",
		chn_gear_extra = "Дополнительно",
		chn_debug = "Отладка в лог",
		chn_debug_tip = "Писать подробные действия и диагностику в\ndebug.log.",
		chn_manual_pause = "Пауза после ручного каста",
		chn_manual_pause_tip = "Кратко ставить на паузу пассивные автокасты\nгероя после твоего клика.",
		chn_protect_scepter = "Защита канала Аганима (6с)",
		chn_protect_scepter_tip = "Блокирует случайные приказы движения/атаки во\nвремя канала Hand of God.",
		chn_synergy = "Уступать встроенным модулям",
		chn_synergy_tip = "Кратко уступать каст/движение, когда работает\nдругой модуль Umbrella.",
		chn_combo_key = "Клавиша комбо",
		chn_combo_key_tip = "Удерживать: Penitence, Divine Favor, предметы,\nхит-энд-ран, фокус и спеллы крипов.",
		chn_harass_key = "Клавиша харасса",
		chn_harass_key_tip = "Удерживать: Penitence + спеллы крипов без\nполного слива предметов.",
		chn_z_burst_key = "Слив крипов Anoint + Martyrdom",
		chn_z_burst_key_tip = "Нажатие/удержание: комбо + проверка\nкиллстила + поочерёдный Anoint + Martyrdom\nзаданным числом крипов.",
		chn_gear_z_burst = "Лимит кнопки Martyrdom",
		chn_z_burst_creeps = "Крипов для слива",
		chn_z_burst_creeps_tip = "Сколько крипов пожертвовать по нажатию\nклавиши Anoint + Martyrdom (1-5).",
		chn_pen_first = "Сначала Penitence",
		chn_pen_first_tip = "Сначала накладывать Penitence (60/120/180/240\nчистый) перед уроном и крипами.",
		chn_df_combo = "Divine Favor в комбо",
		chn_df_combo_tip = "Давать Divine Favor на Чена или раненого\nсоюзника рядом в комбо.",

		-- Target Selection & Hit and Run
		chn_target_alt = "Альтернативный режим",
		chn_target_alt_tip = "Вкл: искать цель сначала возле курсора.\nВыкл: брать ближайшего врага к Чену.",
		chn_target_style = "Стиль",
		chn_target_style_tip = "Фиксированный держит цель до смерти или\nвыхода из радиуса; Свободный — за курсором.",
		chn_ts_locked = "Фиксированный",
		chn_ts_free = "Свободный",
		chn_target_rad2 = "Радиус поиска",
		chn_target_rad2_tip = "Максимальный радиус поиска цели (вокруг\nкурсора или вокруг Чена).",
		chn_vis_target = "Индикатор цели",
		chn_gear_tgt_ind = "Настройки индикатора",
		chn_tgt_ind_size = "Размер круга",
		chn_tgt_ind_alpha = "Прозрачность %",
		chn_tgt_ind_color = "Цвет",
		chn_target_tracer = "Линия до цели",
		chn_target_tracer_tip = "Рисует линию от Чена до активной цели комбо.",
		chn_target_move_cursor = "Перемещение к курсору",
		chn_target_move_cursor_tip = "Если в комбо нет цели в радиусе, двигать\nЧена к курсору.",
		chn_target_works_on2 = "Работает на",
		chn_target_works_on2_tip = "Дополнительные цели для комбо (медведь,\nклоны, иллюзии).",
		chn_target_unsafe = "Небезопасный выбор",
		chn_target_unsafe_tip = "Брать ближайшего к Чену врага даже далеко\nот курсора.",
		chn_hitrun = "Hit & Run",
		chn_hitrun_tip = "Двигаться между атаками при удержании клавиши\nкомбо.",
		chn_attack_in_combo = "Атаковать в комбо",
		chn_attack_in_combo_tip = "Делать авто-атаки между кастами в комбо.",
		chn_move_mode = "Движение в комбо",
		chn_mv_target = "К цели",
		chn_mv_cursor = "К курсору",
		chn_mv_none = "Стоять",
		chn_keep_dist = "Дистанция %",
		chn_kiting = "Кайтить в откате атаки",
		chn_kiting_tip = "Отходить от врага между тычками.",
		chn_unit_control = "Юниты в комбо",
		chn_unit_control_tip = "Управлять иллюзиями и сторонним призывом в\nкомбо; автоматически уступает иллюзии,\nесли включён Автоконтроль иллюзий.",
		chn_unit_types = "Типы юнитов",
		chn_unit_attack = "Атаковать цель комбо",

		-- Zealot / Martyrdom 7.42a
		chn_z_show = "Показывать урон цепочки",
		chn_z_show_tip = "Метка точного урона Anoint + Martyrdom над\nврагами (учитывает готовый призыв Zealot).",
		chn_gear_z_lbl = "Настройки метки",
		chn_z_autokill = "Авто-киллстил Martyrdom",
		chn_z_autokill_tip = "Автоматически жертвует цепочку крипов при\nлетальном уроне (талант HP, амплификатор,\nброня/резист и барьеры).",
		chn_gear_z_ak = "Лимит Martyrdom",
		chn_z_max_creeps = "Макс. крипов для жертвы",
		chn_z_max_creeps_tip = "Сколько максимум крипов жертвовать для\nMartyrdom. Также ограничивает расчёт метки\nурона цепочки и отметку УБЬЁТ.",
		chn_z_resurrect = "Авто-воскрешение Zealot",
		chn_z_resurrect_tip = "Использует активку Zealot при откате, если\nживого фанатика нет.",
		chn_z_ox = "Смещение X (пкс)",
		chn_z_oy = "Высота над врагом (пкс)",
		chn_z_scale = "Размер метки (%)",

		-- Предметы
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

		-- Updater
		chn_upd_mode = "Режим",
		chn_upd_mode_tip = "Спрашивать: показывает карточку обновления с\nвыбором. Авто: ставит сам в меню. Выкл: только\nвручную.",
		chn_upd_m_ask = "Спрашивать",
		chn_upd_m_auto = "Авто",
		chn_upd_m_off = "Выкл",
		chn_upd_status_lbl = "v1.6.4",
		chn_upd_check = "Проверить / Обновить",
		chn_upd_check_tip = "Проверить новую версию на GitHub\n(ro33-it/Chen_pro) и открыть карточку.",
		chn_upd_changelog = "Что нового",
		chn_upd_changelog_tip = "Открыть прокручиваемую историю изменений\nтекущей и прошлых версий.",
		chn_upd_reload = "Перезагрузить скрипты",
		chn_upd_reload_tip = "Перезагрузить скрипты Umbrella для применения\nскачанного обновления.",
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
		chn_int_chan_tip = "Сбивает вражеские поддерживаемые способности\n(Black Hole, Freezing Field, Death Ward,\nFiend's Grip, Shackles и др.).",
		chn_int_tools = "Инструменты сбива",
		chn_ks_on = "Авто-киллстил",
		chn_ks_tools = "Инструменты добивания",

		-- Unit Control
		chn_uc_guard = "Чистое выделение",
		chn_uc_guard_tip = "Убирает ведомых крипов из выделения, когда\nвыбран Чен.",
		chn_gear_uc = "Бюджет приказов",
		chn_uc_block_clicks = "Игнорировать мои клики по крипам",
		chn_uc_block_clicks_tip = "Гасит ручные приказы, отданные строго ведомым\nкрипам.",
		chn_uc_rate = "Темп приказов (в сек)",
		chn_uc_rate_tip = "Общий бюджет приказов с учётом тиков\nHumanizer.",
		chn_uc_fight = "Бить вместе с Ченом",
		chn_uc_fight_tip = "Крипы в «Строю» атакуют, когда бьёт Чен,\nи сразу останавливаются вместе с ним.",
		chn_gear_fight = "Настройки боя",
		chn_uc_focus = "Приоритет фокуса",
		chn_uc_focus_tip = "Выбор цели крипами в бою: цель героя,\nвраг с меньшим HP или ближайший.",
		chn_uc_foc_hero = "Цель героя",
		chn_uc_foc_low = "Меньше HP",
		chn_uc_foc_near = "Ближайший",
		chn_uc_fight_rad = "Радиус боя",
		chn_uc_fight_rad_tip = "Макс. дистанция от Чена для боя крипов\nи самостоятельного файта.",
		chn_uc_stance = "Тактика крипов",
		chn_uc_stance_tip = "ИИ крипов в «Строю»:\n• Защитный: ловит дайв и кроет отход\n• Агрессивный: фокус и сейв вплотную\n• Самостоятельный: файт, делит CC/урон\n• Обычный: только «Бить с Ченом»",
		chn_gear_stance = "Настройки тактики",
		chn_st_def = "Защитный",
		chn_st_agg = "Агрессивный",
		chn_st_auto = "Самостоятельный",
		chn_st_norm = "Обычный",
		chn_uc_protect_rad = "Радиус угрозы",
		chn_uc_protect_rad_tip = "Радиус вокруг Чена для реакции на дайв,\nченнелинг и преследователей.",
		chn_uc_retreat_cover = "Прикрытие отступления",
		chn_uc_retreat_cover_tip = "При отходе Чена (лоу-HP или бег назад)\nкрипы держат и блочат врагов сзади.",
		chn_uc_smart_cc = "Умное распределение CC",
		chn_uc_smart_cc_tip = "Резервирует цели станов/рутов, не сливая\nCC в одного героя (кроме ченнелинга).\nУрон идёт по застаненным и лоу-HP.",
		chn_uc_protect_block = "Блочить инициаторов",
		chn_uc_protect_block_tip = "Ставит до 2 крипов без готового CC\nмежду врагом-дайвером и Ченом.",
		chn_uc_mytarget = "Бить мою цель",
		chn_uc_mytarget_tip = "Крипы подхватывают всё, что атакует Чен\n(включая крипов и нейтралов).",
		chn_uc_follow = "Строй вокруг Чена",
		chn_gear_follow = "Настройки строя",
		chn_uc_bodyblock = "Блок врагов в комбо",
		chn_uc_bodyblock_tip = "Во время удержания клавиши комбо берёт лучшего\nкрипа из «Строя» и стопит убегающего врага по\nего вектору движения (~0.18с).",
		chn_gear_bb = "Блок врагов в комбо",
		chn_uc_bodyblock_surround = "Окружать врага",
		chn_uc_bodyblock_surround_tip = "Берёт до 4 крипов из «Строя», чтобы перекрыть\nврагу пути отхода спереди, по бокам и сзади.",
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
		chn_uc_hurricane_tip = "2-шаговый векторный каст (EF:0, задержка\n0.075с) — задувает врагов к союзникам или\nвышке.",
		chn_uc_purge = "Умный диспел Сатира",
		chn_uc_purge_tip = "Снимает Ghost/Windrun/Surge/Ion Shell с врагов\nили замедления/сало с союзников.",
		chn_uc_skeletons = "Авто-скелеты Тролля",

		-- Holy Persuasion
		chn_pers_auto = "Авто Holy Persuasion",
		chn_pers_mode = "Режим приручения",
		chn_pm_off = "Выкл",
		chn_pm_prio = "Только приоритетные",
		chn_pm_fill = "Заполнять и улучшать",
		chn_pers_list = "Приоритет крипов",
		chn_pers_recall = "Безопасный отзыв крипов",
		chn_pers_recall_tip = "Автоматически применяет Holy Persuasion на\nЧена, чтобы телепортировать прирученного крипа\nк себе, если у него мало HP, он далеко (>700),\nрядом угроза (вражеские герои, крипы, нейтралы\nили вышка), а возле Чена нет врагов (в радиусе\n600).",
		chn_gear_recall = "Настройки отзыва",
		chn_pers_recall_hp = "Отзывать при HP% крипа",
		chn_pers_recall_hp_tip = "Порог здоровья крипа, при котором он будет\nотозван к Чену.",

		-- HUD и Индикаторы (Дополнительные настройки)
		chn_ui_style = "Стиль интерфейса",
		chn_st_min = "Минимал",
		chn_st_glow = "Неон",
		chn_st_cyb = "Кибер",
		chn_hide_menu = "Скрывать HUD в меню",
		chn_ctrl_drag = "Тянуть HUD с Ctrl",
		chn_pnl_on = "Показывать панель юнитов",
		chn_gear_pnl = "Настройки панели",
		chn_pnl_compact = "Компактные строки",
		chn_pnl_auto_compact = "Уменьшать «Юниты Чена» без наведения",
		chn_pnl_auto_compact_tip = "Сворачивать «Юниты Чена» в компактную плашку,\nкогда мышь не наведена на панель.",
		chn_vis_on = "Визуалы в мире",
		chn_vis_camps = "Линии стака / фарма",
		chn_vis_ranges = "Радиус Penitence",
		chn_vis_hog = "Плашка Hand of God",
		chn_group_hud_ind = "Индикаторы предметов",
		chn_inv_badges = "Индикатор предметов (Вкл/Выкл в инвентаре)",
		chn_inv_badges_tip = "Кликабельные кнопки Вкл/Выкл прямо на слотах\nпредметов справа снизу.",
		chn_inv_hotkey_toggle = "Быстрый Alt + ЛКМ по всему слоту",
		chn_inv_hotkey_toggle_tip = "Разрешить переключать Вкл/Выкл по Alt+ЛКМ на\nлюбом месте слота.",
		chn_inv_ctrl_toggle = "Защита от мисклика (Ctrl + ЛКМ)",
		chn_inv_ctrl_toggle_tip = "Предотвращает случайное переключение при\nперетаскивании предметов. Удерживайте Ctrl и\nкликните по слоту.",
		chn_badge_on = "ВКЛ",
		chn_badge_off = "ВЫКЛ",

		-- Автостакер (вкладка Панели)
		chn_stk_mode = "Расчёт тайминга",
		chn_stk_mode_tip = "Авто: окно солвера с поздним безопасным\nпуллом. Классика (x2–x6): таблица\nмультистаков (:55/:54/:53/:52/:51.5).",
		chn_stk_m_auto = "Авто",
		chn_stk_m_cls = "Классика (x2–x6)",
		chn_stk_offset = "Поправка тайминга",
		chn_stk_offset_tip = "Сдвинуть удар раньше (<0) или позже (>0) в\nсекундах.",
		chn_stk_double = "Двойные стаки (дальники)",
		chn_stk_double_tip = "Разрешить дальнобойным крипам Чена стакать 2\nсоседних видимых кемпа сразу.",
		chn_stk_learn = "Самообучение тайминга",
		chn_stk_learn_tip = "Автоматически подправлять тайминг кемпа после\nнаблюдения за неудачным стаком.",
		chn_stk_avoid = "Обходить врагов (850u)",
		chn_stk_avoid_tip = "Избегать кемпов и маршрутов отвода рядом с\nвидимыми вражескими героями.",
		chn_stk_own_side = "Только своя сторона",
		chn_stk_own_side_tip = "Определяет вашу сторону: 14 своих кемпов\nпо умолчанию «Стакать», 14 вражеских —\n«Не стакать» (ручные клики сохраняются).",
		chn_stk_box = "Границы спавн-боксов",
		chn_stk_route = "Маршрут и выход",
		chn_stk_reset = "Сбросить обучение",
		chn_stk_reset_tip = "Очистить накопленные поправки тайминга за\nтекущий матч.",
		chn_stk_max4 = "Лимит стаков на кемпе",
		chn_stk_max4_tip = "После достижения этого числа стаков крип\nавтоматически перейдёт на следующий кемп.",
		chn_stk_sticky = "Добивать кемп до лимита",
		chn_stk_sticky_tip = "Удерживать крипа на одном кемпе, пока не\nнаберётся заданное число стаков.",
		chn_stk_arc = "Отвод по дуге на x4+",
		chn_stk_arc_tip = "На x4+ слегка уходить в сторону после агра,\nчтобы задние крипы обходили передних.",
		chn_stk_time = "Показывать время стака",
		chn_stk_time_tip = "Отображать расчётную секунду отвода (например,\n:53.4) над кемпом.",
		chn_stk_count = "Показывать кол-во стаков",
		chn_stk_count_tip = "Отображать текущее число стаков (например,\nx4/5) на активных и уже застаканных кемпах.",
		chn_stk_ret_delay = "Задержка возврата к кемпу",
		chn_stk_ret_delay_tip = "Сколько секунд после X:00 ждать снаружи перед\nвозвратом, чтобы не сагрить возвращающихся\nкрипов и не умереть.",
		chn_stk_all_key = "Отправить всех стакать",
		chn_stk_all_key_tip = "Кнопка/бинд, который отправляет всех\nподконтрольных НПЦ стакать кемпы и переключает\nкоманду в панели управления.",
		chn_stk_all_toast = "Chen Pro: Все НПЦ -> Стак",
		chn_stk_camp_btns = "Кнопки выбора на кемпах",
		chn_stk_camp_btns_tip = "Показывать кликабельные кнопки Стакать / Не\nстакать / Блок прямо на каждом видимом кемпе.",
		chn_cm_stack = "Стакать",
		chn_cm_skip = "Не стакать",
		chn_cm_block = "Блок",
		chn_cm_skip_lbl = "ПРОПУСК",
		chn_cm_block_lbl = "БЛОК",
		chn_cm_block_wait = "БЛОК (НЕТ В СТРОЮ)",
		chn_cm_block_time = "БЛОК · %d С",
		chn_cm_block_creeps = "БЛОК · КРИПЫ",

		-- HUD Strings
		chn_pnl_title = "ЮНИТЫ ЧЕНА",
		chn_pnl_all = "ВСЕ",
		chn_pnl_fol = "Строй",
		chn_pnl_psh = "Пуш",
		chn_pnl_max = "Макс",
		chn_pnl_stk = "Стак",
		chn_pnl_frm = "Фарм",
		chn_pnl_empty = "Нет подконтрольных юнитов",
		chn_pnl_show_spells = "Показывать спеллы и цель",
		chn_pnl_show_spells_tip = "До 3 иконок спеллов (золото=готов CC,\nзелёный=готов, число=КД, синий=нет маны)\nи живая цель атаки в строке крипа.",
		chn_pnl_compact_tip = "Уменьшает высоту строк в панели\n«Юниты Чена».",
		chn_pnl_st_def = "ЗАЩ",
		chn_pnl_st_agg = "АГР",
		chn_pnl_st_auto = "САМ",
		chn_pnl_st_norm = "ОБЫЧ",
		chn_hint_stance = "Клик: сменить тактику (ЗАЩ / АГР / САМ / ОБЫЧ)",
		chn_lbl_kill = "УБЬЁТ",
		chn_lbl_stack = "СТАК",
		chn_lbl_farm = "ФАРМ",
		chn_lbl_save = "HAND OF GOD",
		chn_warn_title = "ВЫКЛЮЧИ ОСНОВНОЙ СКРИПТ CHEN!",
		chn_warn_sub = "Оба скрипта отдают конфликтующие приказы.",
		chn_warn_path = "Отключи: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- Подсказки HUD и стили колец
		chn_hud_hints = "Подсказки при наведении",
		chn_hud_hints_tip = "Показывает подсказку через 0,45 с при\nнаведении на элементы HUD.",
		chn_hint_drag = "Зажмите ЛКМ для переноса",
		chn_hint_ctrl = "Ctrl + ЛКМ для переноса",
		chn_hint_close = "Скрыть панель юнитов",
		chn_hint_resize = "Тяните угол для размера",
		chn_hint_all = "Применить ко всем юнитам",
		chn_hint_unit = "Задать режим юниту",
		chn_hint_select_unit = "Выбрать этого юнита",
		chn_hint_m_follow = "Строй: держаться у Чена, бить его цель и стопить в комбо",
		chn_hint_m_push = "Пуш: идти со своей пачкой крипов и давить вышку",
		chn_hint_m_push_max = "Макс: агрессивно пушить линию до сноса вышек",
		chn_hint_m_stack = "Стак: автоматически отводить и стакать свои кемпы",
		chn_hint_m_farm = "Фарм: бить маленькие кемпы парами и помогать по пути",
		chn_hint_all_pfx = "ВСЕ • ",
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
	VERSION = "v1.6.4",
	DUP_GUARD_MIN_VER = { 1, 5, 49 },
	UPD_HEAD_ATOM = "https://github.com/ro33-it/Chen_pro/commits/main.atom",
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
			"Тактические режимы крипов (Защитный / Агрессивный / Самостоятельный / Обычный) в меню и кнопкой ЗАЩ / АГР / САМ / ОБЫЧ в шапке HUD «Юниты Чена»: защита от дайва, блок до 2 крипами без CC, умное распределение станов S.cc_claim и прикрытие отступления",
			"В HUD «Юниты Чена» добавлены мини-иконки готовности/КД спеллов (до 3 на крипа) и живая цель атаки справа; полные описания (RU/EN) и hover-подсказка для кнопки тактики",
			"Пуш и Макс: приоритетный снос всех зданий по пути к Трону (fort > T1-T3 > казармы > T4 > остальные, кроме фонтана), движение строго по дорогам лайнов (K.LANE_PTS + проекция сегментов H.lane_next_wp без пинг-понга), фиксация линии S.unit_lane, убран стоп в HOLD_POSITION",
			"Оптимизация FPS и стабильности: culling в окне «Что нового», кэши text_size/fit_text, строк HUD (10 Гц), кнопок/подписей кемпов и tower_tanked, троттлинг update_trackers (0.05с), полные сбросы в OnGameEnd, nil-защиты и чистка мёртвого кода; при выборе «Обычный» smart_cc полностью отключён",
		},
		en = {
			"Tactical creep stances (Defensive / Aggressive / Autonomous / Standard) in menu and via a clickable DEF / AGG / AUTO / STD pill in the Chen Units HUD header: dive protection, up to 2 non-CC bodyblockers, smart CC distribution (S.cc_claim), and retreat cover",
			"Added up to 3 spell readiness/CD chips and live attack target display per row in the Chen Units HUD; full RU/EN tooltips and stance pill hover hint",
			"Push & Max: prioritize all vulnerable structures toward the Ancient (fort > T1-T3 > rax > T4 > other, skipping fountain), strict lane-road pathing via segment projection (K.LANE_PTS + H.lane_next_wp, zero ping-pong), per-unit lane lock (S.unit_lane), removed HOLD_POSITION stall",
			"FPS & stability: vertical culling in What's New, text_size/fit_text, 10 Hz HUD row, camp button/label, and tower_tanked caches, 0.05s update_trackers throttle, full OnGameEnd resets, nil-safety guards, dead-code cleanup; Standard stance now fully disables smart_cc",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.6.4",
			ru = {
				"Релиз v1.6.4: тактики крипов, спеллы/цель в HUD, пуш всех зданий строго по лайнам, culling «Что нового», аудит/оптимизация FPS и чистка мёртвого кода",
			},
			en = {
				"Release v1.6.4: creep stances, HUD spell CD/target, full-structure lane-road push, What's New culling, FPS/audit fixes, and dead-code cleanup",
			},
		},
		{
			ver = "v1.6.3",
			ru = {
				"Оптимизация FPS и GC в OnDraw / HUD / draw_world (кэш text_size/fit_text, спеллов строк 10 Гц, кнопок кемпов)",
			},
			en = {
				"FPS & GC optimization in OnDraw / HUD / draw_world (text_size/fit_text cache, 10 Hz row cache, camp button cache)",
			},
		},
		{
			ver = "v1.6.2",
			ru = {
				"Тактические режимы крипов (Защитный/Агрессивный/Самостоятельный), умный CC, прикрытие отступления и КД спеллов + цель в HUD",
			},
			en = {
				"Tactical creep stances (Defensive/Aggressive/Autonomous), smart CC, retreat cover, and HUD spell CD + target display",
			},
		},
		{
			ver = "v1.6.1",
			ru = {
				"Улучшено ожидание Zealot (2.00с, поиск вокруг Чена, лог dt/cd/tgt_d) и сглажена остановка ucstop (лимит 2/тик)",
			},
			en = {
				"Improved Zealot summon wait (2.00s, Chen fallback scan, dt/cd/tgt_d log) and smoothed ucstop (2/tick cap)",
			},
		},
		{
			ver = "v1.6.0",
			ru = {
				"Убран лаг очереди ордеров в H.control_combo_units() (лимит 3/тик, H.can_order/S.budget, пропуск уже атакующих)",
			},
			en = {
				"Fixed ProcessOrders lag spike in H.control_combo_units() (3/tick cap, H.can_order/S.budget, skip already attacking)",
			},
		},
		{
			ver = "v1.5.99",
			ru = {
				"Пуш и Макс: приоритетный фокус ближайшего уязвимого Трона (fort) и T4 на базе врага",
			},
			en = {
				"Push & Max: auto-target vulnerable nearby Ancient (fort) and T4 towers",
			},
		},
		{
			ver = "v1.5.98",
			ru = {
				"Фанатики и Martyrdom: z_autokill учитывает и сам призывает готового Zealot + диагностика [Z] ak_diag",
			},
			en = {
				"Zealot & Martyrdom: z_autokill now counts & summons ready Zealot + [Z] ak_diag logging",
			},
		},
		{
			ver = "v1.5.97",
			ru = {
				"Пуш и Макс: возвращено движение с пачкой крипов + непрерывный пуш на T3/T4/Троне",
			},
			en = {
				"Push & Max: restored allied wave escort + continuous push at T3/T4/Ancient",
			},
		},
		{
			ver = "v1.5.96",
			ru = {
				"«Показывать урон цепочки» учитывает готовый призыв Zealot",
			},
			en = {
				"Chain damage label now includes ready Zealot summon",
			},
		},
		{
			ver = "v1.5.95",
			ru = {
				"«Сбивать телепорты» и «Сбивать каналы» перенесены в шестерёнку «Авто-сбив (Чен + крипы)»",
			},
			en = {
				"Moved Interrupt teleports & channels into Auto interrupt gear",
			},
		},
		{
			ver = "v1.5.94",
			ru = {
				"Пуш и Макс: непрерывный пуш к вражескому фонтану на T3/T4/Троне без HOLD_POSITION на месте",
			},
			en = {
				"Push & Max: continuous push toward enemy fountain at T3/T4/Ancient without stalling",
			},
		},
		{
			ver = "v1.5.93",
			ru = {
				"Фикс цикличного бега между углами кемпа в автостакере (avoidCampDetour) и микро-дёрганья до :50",
			},
			en = {
				"Fixed Auto-Stacker camp-box corner ping-pong (avoidCampDetour) and pre-pull staging jitter",
			},
		},
		{
			ver = "v1.5.92",
			ru = {
				"«Слив крипов Anoint + Martyrdom»: добавлены комбо и учёт киллстиллера",
			},
			en = {
				"Sacrifice creeps Anoint + Martyrdom: added combo and killsteal integration",
			},
		},
		{
			ver = "v1.5.91",
			ru = {
				"«Слив крипов Anoint + Martyrdom»: цель как в комбо, каст крипов по очереди и фикс martyr_retry",
			},
			en = {
				"Sacrifice creeps Anoint + Martyrdom: combo target, sequential casts, martyr_retry fix",
			},
		},
		{
			ver = "v1.5.90",
			ru = {
				"Вынесены «Сбивать телепорты» и «Сбивать каналы» из шестерёнки в «Сбив и киллстил»",
			},
			en = {
				"Moved Interrupt teleports & Interrupt channels out of gear into Interrupt & Killsteal",
			},
		},
		{
			ver = "v1.5.89",
			ru = {
				"Кнопка запуска цепочки Anoint + Martyrdom в «Ядро и комбо» с шестерёнкой лимита крипов (1–5)",
			},
			en = {
				"Added Anoint + Martyrdom hotkey in Core & Combo with gear creep-count limit (1-5)",
			},
		},
		{
			ver = "v1.5.88",
			ru = {
				"Фарм: убрано метание между frmmv и frmwait (S.farm_skip) и добавлено деление 3 + 2 для 5 крипов",
			},
			en = {
				"Farm: eliminated frmmv/frmwait jitter (S.farm_skip) and added 3 + 2 split for 5 creeps",
			},
		},
		{
			ver = "v1.5.87",
			ru = {
				"Фикс фарма: только свои маленькие кемпы, стабильное спаривание и учёт кемпа кобольдов (5 крипов)",
			},
			en = {
				"Farm fix: own-side small camps only, guaranteed pairing, and unstacked Kobold camp support",
			},
		},
		{
			ver = "v1.5.86",
			ru = {
				"Крипы больше не кастуют атакующие спеллы и диспел по врагам, пока Чен не атакует цель",
			},
			en = {
				"Creeps no longer cast offensive spells or enemy Purge while Chen is not attacking",
			},
		},
		{
			ver = "v1.5.85",
			ru = {
				"Фикс цепочки Anoint + Martyrdom (все крипы, учёт снарядов в полёте) и тайминг кемпа #19 (-0.35с)",
			},
			en = {
				"Fixed Anoint + Martyrdom full creep chain (in-flight damage tracking) and camp #19 timing (-0.35s)",
			},
		},
		{
			ver = "v1.5.84",
			ru = {
				"Точная проверка попадания спеллами крипов + отмена каста в замахе при промахе",
			},
			en = {
				"Strict creep spell hit verification + mid-windup cancel when target dodges",
			},
		},
		{
			ver = "v1.5.83",
			ru = {
				"Фикс сброса цели автоатаки в «Бить вместе с Ченом» (изоляция S.hero_proj_target от комбо)",
			},
			en = {
				"Fixed auto-attack target reset in Fight with Chen (isolated S.hero_proj_target)",
			},
		},
		{
			ver = "v1.5.82",
			ru = {
				"«Бить вместе с Ченом» работает и без ПКМ (по автоатаке / выстрелам OnProjectile)",
			},
			en = {
				"Fight with Chen now triggers on auto-attacks / OnProjectile without right-click",
			},
		},
		{
			ver = "v1.5.81",
			ru = {
				"«Бить вместе с Ченом»: крипы атакуют только когда бьёт Чен и сразу останавливаются вместе с ним",
			},
			en = {
				"Fight with Chen: creeps only attack while Chen attacks and stop immediately when Chen stops",
			},
		},
		{
			ver = "v1.5.80",
			ru = {
				"Убран спам EF:1 ордеров в H.order_one() (фикс забивания очереди приказов и лагов героя)",
			},
			en = {
				"Eliminated EF:1 order spam in H.order_one() (fixes ProcessOrders queue flooding)",
			},
		},
		{
			ver = "v1.5.79",
			ru = {
				"Панель «Юниты Чена» больше не исчезает при смерти героя",
			},
			en = {
				"Keep Unit Control Panel visible and interactive while Chen is dead",
			},
		},
		{
			ver = "v1.5.78",
			ru = {
				"Авто-уступка иллюзий при включённом Автоконтроле иллюзий + фильтр иллюзий в Z.scan()",
			},
			en = {
				"Auto-yield illusions when Illusion Controller Auto Control is enabled + Z.scan() guard",
			},
		},
		{
			ver = "v1.5.77",
			ru = {
				"Оптимизация и чистка кода, улучшена читаемость",
			},
			en = {
				"Code cleanup and formatting improvements",
			},
		},
		{
			ver = "v1.5.76",
			ru = {
				"Убрано растягивание худа «Юниты Чена» с краю/угла",
			},
			en = {
				"Disabled edge/corner resizing on the Unit Control Panel",
			},
		},
		{
			ver = "v1.5.75",
			ru = {
				"Переключатель авто-сворачивания «Юниты Чена», русские имена крипов, выбор юнита кликом",
			},
			en = {
				"Auto-shrink Unit Panel toggle, Russian creep names, click-to-select unit",
			},
		},
		{
			ver = "v1.5.74",
			ru = {
				"Все 7 крипов 7.42a в K.PERS_LIST/pretty_unit_name + фикс 3 спеллов по pak01_724.vpk",
			},
			en = {
				"All 7 patch 7.42a neutral creeps added + 3 spell specs fixed from pak01_724.vpk",
			},
		},
		{
			ver = "v1.5.73",
			ru = {
				"Удалён стиль интерфейса «Классик» (остались Минимал / Неон / Кибер)",
			},
			en = {
				"Removed Classic UI style (Minimal / Glow / Cyber remain)",
			},
		},
		{
			ver = "v1.5.72",
			ru = {
				"«Отправить всех стакать» перенесено в «Автостакер» над «Расчёт тайминга»",
			},
			en = {
				"Moved 'Send all to stack' into Auto-Stacker above Timing mode",
			},
		},
		{
			ver = "v1.5.71",
			ru = {
				"Авто-компакт панели «Юниты Чена» без наведения мыши + описания для каждой кнопки режима",
			},
			en = {
				"Auto-compact Unit Panel when unhovered + descriptive per-mode button hints",
			},
		},
		{
			ver = "v1.5.70",
			ru = {
				"Фарм строго по маленьким кемпам (tier == 0), без средних/больших/древних и сильных стаков",
			},
			en = {
				"Farm strictly targets Small camps only (tier == 0), skipping medium/large/ancient & heavy stacks",
			},
		},
		{
			ver = "v1.5.69",
			ru = {
				"Фарм парами (2 на кемп) и помощь соседнему крипу по пути",
			},
			en = {
				"Pair-farming (2 per camp) and passing-by assist for friendly farm creeps",
			},
		},
		{
			ver = "v1.5.68",
			ru = {
				"CAMP_SIDE: #27 → Radiant, #21 → Dire",
			},
			en = {
				"CAMP_SIDE: #27 → Radiant, #21 → Dire",
			},
		},
		{
			ver = "v1.5.67",
			ru = {
				"Автостакер: «Только своя сторона» (14 своих — Стакать, 14 вражеских — Не стакать)",
			},
			en = {
				"Auto-Stacker: Own side camps only (14 own Stack, 14 enemy Skip)",
			},
		},
		{
			ver = "v1.5.66",
			ru = {
				"Лимит жертв Martyrdom исправлен: 1–5 (было 1–8)",
			},
			en = {
				"Fixed Martyrdom sacrifice cap: 1-5 (was 1-8)",
			},
		},
		{
			ver = "v1.5.65",
			ru = {
				"Шестерёнка Martyrdom: лимит крипов для жертвы (1–8, учёт в метке урона цепочки)",
			},
			en = {
				"Martyrdom gear: max creeps to sacrifice (1-8, respected by damage label)",
			},
		},
		{
			ver = "v1.5.64",
			ru = {
				"«Контроль юнитов» отделён от прирученных крипов (S.units_map) и кастов",
			},
			en = {
				"Unit Control skips persuaded creeps (S.units_map) and casting units",
			},
		},
		{
			ver = "v1.5.63",
			ru = {
				"Фикс автообновления: SHA через commits/main.atom вместо 403 api.github.com + no-cache",
			},
			en = {
				"Fixed auto-updater: commit SHA via commits/main.atom (no 403 rate limit) + no-cache",
			},
		},
		{
			ver = "v1.5.62",
			ru = {
				"«Контроль юнитов» под «Атака и движение» (иллюзии/призыв в комбо)",
			},
			en = {
				"Added Unit Control below Hit and Run (illusions/summons in combo)",
			},
		},
		{
			ver = "v1.5.61",
			ru = {
				"Полный рабочий блок «Выбор цели» (Альтернативный режим, 800, Перемещение к курсору, все 3 типа целей, Небезопасный выбор)",
			},
			en = {
				"Full Target Selection card (Alternative mode, radius 800, Move to cursor, all 3 target types, Unsafe select)",
			},
		},
		{
			ver = "v1.5.60",
			ru = {
				"Перенос строк (<=46 симв.) во всех 96 длинных подсказках меню (EN/RU)",
			},
			en = {
				"Wrapped all 96 long menu tooltips (EN/RU) to <=46 chars per line",
			},
		},
		{
			ver = "v1.5.59",
			ru = {
				"«Блок врагов в комбо» + «Окружать врага» в «Дополнительно → Контроллер крипов»",
			},
			en = {
				"Combo enemy bodyblock + Surround enemy in Additional -> Creep Controller",
			},
		},
		{
			ver = "v1.5.58",
			ru = {
				"«Панели» → «Настройки Панели»; добавлена вкладка «Автостакер» между «Основные» и «Настройки Панели»",
			},
			en = {
				"Panels → Panel Settings; added Auto-Stacker tab between Main and Panel Settings",
			},
		},
		{
			ver = "v1.5.57",
			ru = {
				"«Hand of God и Сейвы» перенесена в «Основные» (между «Сбив и Киллстил» и «Автообновление»)",
			},
			en = {
				"Moved Hand of God & Saves into Main tab (between Interrupt & KS and Auto-Update)",
			},
		},
		{
			ver = "v1.5.56",
			ru = {
				"Секция «Индикаторы предметов» (Alt+ЛКМ, защита от мисклика Ctrl+ЛКМ) + фикс кликов на кемпах при выборе крипа",
			},
			en = {
				"Added Item Indicators (Alt+LMB, Ctrl+LMB misclick guard) + fixed camp button clicks with creep selected",
			},
		},
		{
			ver = "v1.5.55",
			ru = {
				"Метки кемпов перенесены выше иконки золота, кнопки — ниже (без перекрытия)",
			},
			en = {
				"Moved camp labels above and action buttons below the gold value badge",
			},
		},
		{
			ver = "v1.5.54",
			ru = {
				"Ключ слайдера «Лимит стаков на кемпе» обновлён на chn_stk_max4 (сразу ставит дефолт 4)",
			},
			en = {
				"Updated Max stacks per camp slider key to chn_stk_max4 (applies default 4 immediately)",
			},
		},
		{
			ver = "v1.5.53",
			ru = {
				"«Лимит стаков на кемпе»: максимум 5, по умолчанию 4",
			},
			en = {
				"Max stacks per camp: max 5, default 4",
			},
		},
		{
			ver = "v1.5.52",
			ru = {
				"Откат глобального -0.02 s; поправка -0.02 s оставлена только для кемпа #25",
			},
			en = {
				"Reverted global -0.02 s default; applied -0.02 s only to camp #25",
			},
		},
		{
			ver = "v1.5.51",
			ru = {
				"«Поправка тайминга» по умолчанию: -0.02 s",
			},
			en = {
				"Default Timing offset: -0.02 s",
			},
		},
		{
			ver = "v1.5.50",
			ru = {
				"Бейджи ВКЛ/ВЫКЛ скрываются при выборе крипа/другого юнита (H.is_my_hero_hud_active + lower_hud)",
			},
			en = {
				"Hide inventory ON/OFF badges when another unit is selected (H.is_my_hero_hud_active + lower_hud)",
			},
		},
		{
			ver = "v1.5.49",
			ru = {
				"Бейджи ВКЛ/ВЫКЛ предметов переведены на координаты Panorama слотов",
			},
			en = {
				"Inventory ON/OFF badges moved onto live Panorama slot bounds",
			},
		},
		{
			ver = "v1.5.48",
			ru = {
				"Кемп #25: восточный выход S40 (252.0, -3457.59) + стандартная дуга",
			},
			en = {
				"Camp #25: S40 East exit (252.0, -3457.59) + standard arc",
			},
		},
		{
			ver = "v1.5.47",
			ru = {
				"Кемп #25: возвращена обычная стандартная дуга (как на остальных кемпах)",
			},
			en = {
				"Camp #25: restored standard arc pull (same as all other camps)",
			},
		},
		{
			ver = "v1.5.46",
			ru = {
				"Кемп #25: ЮВ-выход (-194.73, -4530.46) + ext_out, без дуги, x4 :54.96",
			},
			en = {
				"Camp #25: SE exit (-194.73, -4530.46) + ext_out, no arc, x4 :54.96",
			},
		},
		{
			ver = "v1.5.45",
			ru = {
				"Кемп #25: вывод №3 из S40 ((-708.48, -3430.84) -> (252.0, -3457.59), x4 :54.75)",
			},
			en = {
				"Camp #25: #3 exit from S40 ((-708.48, -3430.84) -> (252.0, -3457.59), x4 :54.75)",
			},
		},
		{
			ver = "v1.5.44",
			ru = {
				"Реальное разделение режимов «Авто» и «Классика (x2–x6)» + метка [auto]/[cls] в логе",
			},
			en = {
				"Separated Auto vs Classic (x2–x6) modes + [auto]/[cls] log tag",
			},
		},
		{
			ver = "v1.5.43",
			ru = {
				"Кемп #25: потолки удара x3 :54.75 / x4 :54.45 / x5 :54.05 (из debug.log)",
			},
			en = {
				"Camp #25: pull caps x3 :54.75 / x4 :54.45 / x5 :54.05 (from debug.log)",
			},
		},
		{
			ver = "v1.5.42",
			ru = {
				"Кемп #25: фикс обрыва дуги (if/else вместо and/or) и потолок удара x4 :54.85 / x5 :54.35",
			},
			en = {
				"Camp #25: fixed arc cutoff (if/else instead of and/or) and x4 :54.85 / x5 :54.35 cap",
			},
		},
		{
			ver = "v1.5.41",
			ru = {
				"Защита H.alive_npc(u) в H.run_persuade() и H.draw_unit_panel() (2 ошибки из debug.log)",
			},
			en = {
				"H.alive_npc(u) guards in H.run_persuade() and H.draw_unit_panel() (2 debug.log errors)",
			},
		},
		{
			ver = "v1.5.40",
			ru = {
				"Кемп #25: широкая дуга (320/260/200u), без раннего сброса на :56.4 и синхронный визуал",
			},
			en = {
				"Camp #25: wider arc (320/260/200u), no :56.4 cutoff, and synced visual line",
			},
		},
		{
			ver = "v1.5.39",
			ru = {
				"Кемп #25: дуга (arcPoint) после 3 стаков (x4+) до (252.0, -3457.59)",
			},
			en = {
				"Camp #25: arc pull (arcPoint) after 3 stacks (x4+) to (252.0, -3457.59)",
			},
		},
		{
			ver = "v1.5.38",
			ru = {
				"Кемп #25: конечная точка из v1.5.34 (252.0, -3457.59) + старые точки ожидания",
			},
			en = {
				"Camp #25: exact v1.5.34 endpoint (252.0, -3457.59) + original staging points",
			},
		},
		{
			ver = "v1.5.37",
			ru = {
				"Кемп #25: точная конечная точка (162.63, -4046.80) без ext_out и без pairsOfCamps",
			},
			en = {
				"Camp #25: exact endpoint (162.63, -4046.80) with no ext_out or pairsOfCamps override",
			},
		},
		{
			ver = "v1.5.36",
			ru = {
				"Жёсткая фиксация маршрута #25 (pin_out=true) в reference()/window()/exitCamp() на (162.63, -4046.80)",
			},
			en = {
				"Locked camp #25 route (pin_out=true) across reference()/window()/exitCamp() to (162.63, -4046.80)",
			},
		},
		{
			ver = "v1.5.35",
			ru = {
				"Кемп #25: старые точки ожидания + новое направление вывода (162.63, -4046.80)",
			},
			en = {
				"Camp #25: original staging points + new exit direction (162.63, -4046.80)",
			},
		},
		{
			ver = "v1.5.34",
			ru = {
				"Кемп #25: вывод в сторону (162.63, -4046.80) по координатам со скриншота",
			},
			en = {
				"Camp #25: pull exit set to (162.63, -4046.80) from user coordinates",
			},
		},
		{
			ver = "v1.5.33",
			ru = {
				"Калибровка таймингов всех кемпов (x2–x5) и особенно #25 по debug.log, защита классики через min_aim, мягкий learn()",
			},
			en = {
				"Calibrated x2–x5 pull timings across all camps (especially #25) from debug.log, Classic min_aim floor, smoother learn()",
			},
		},
		{
			ver = "v1.5.32",
			ru = {
				"Фикс мигания панели «Юниты Чена»: убран краш OnDraw в H.draw_inv_badges() (строка 9581)",
			},
			en = {
				"Fixed Unit Control Panel flicker: resolved OnDraw error in H.draw_inv_badges() (line 9581)",
			},
		},
		{
			ver = "v1.5.31",
			ru = {
				"Возвращён исходный эталонный маршрут кемпа #25",
			},
			en = {
				"Restored camp #25 original preset route",
			},
		},
		{
			ver = "v1.5.30",
			ru = {
				"Динамический кратчайший выход GridNav для кемпа #25 (вместо диагонального ЮВ-пресета)",
			},
			en = {
				"Dynamic shortest GridNav exit for camp #25 (bypassing the SE diagonal preset)",
			},
		},
		{
			ver = "v1.5.29",
			ru = {
				"Фикс мигания панели контроля НПЦ (no_blur, без двойной прозрачности, стабильный presence)",
			},
			en = {
				"Fixed Unit Control Panel flicker (no_blur, no double alpha, stable presence)",
			},
		},
		{
			ver = "v1.5.28",
			ru = {
				"1 атака для агра кемпа -> сразу отвод и выключение атак (stkhit* + ORDER_STOP)",
			},
			en = {
				"Single aggro attack -> immediate pull & attack off (stkhit* + ORDER_STOP)",
			},
		},
		{
			ver = "v1.5.27",
			ru = {
				"Фикс prox-агра: d-140, триггер <=185u + 0.14с и проверка GetAttackTarget по всем нейтралам кемпа",
			},
			en = {
				"Fixed prox aggro: d-140, <=185u + 0.14s hold, and all-neutral GetAttackTarget check",
			},
		},
		{
			ver = "v1.5.26",
			ru = {
				"Калибровка wide_box w_table[2]/[3] = 0.60 для #25 (с :54.81 на :55.08)",
			},
			en = {
				"Calibrated wide_box w_table[2]/[3] = 0.60 for #25 (:54.81 -> :55.08)",
			},
		},
		{
			ver = "v1.5.25",
			ru = {
				"Возвращён рабочий ЮВ-маршрут #25 и ускорен разворот prox-агра без захода в центр пачки",
			},
			en = {
				"Restored proven SE route for camp #25 and faster edge-touch prox-aggro turnaround",
			},
		},
		{
			ver = "v1.5.24",
			ru = {
				"Прямой южный выход для кемпа #25 (525u вместо 701u по диагонали) и фикс условия reset в learn()",
			},
			en = {
				"Straight-South exit for camp #25 (525u vs 701u diagonal) and smarter learn() reset guard",
			},
		},
		{
			ver = "v1.5.23",
			ru = {
				"Удлинённый выход j.ext_out для широких кемпов (#25) и защита /low от позднего дрейфа в learn()",
			},
			en = {
				"Extended j.ext_out on wide camps (#25) and capped/reset /low late drift in learn()",
			},
		},
		{
			ver = "v1.5.22",
			ru = {
				"Плавный обход спавн-боксов без лишних разворотов и остановок (pad 35u, кэш 0.35с, убран force_now и detour в exitCamp)",
			},
			en = {
				"Smooth spawn-box detouring without extra turns/stops (35u pad, 0.35s cache, removed force_now & exitCamp detour)",
			},
		},
		{
			ver = "v1.5.21",
			ru = {
				"Обход спавн-боксов при движении к стаку и выходе (avoidCampDetour)",
			},
			en = {
				"Spawn-box detour routing on stack transit and exit moves (avoidCampDetour)",
			},
		},
		{
			ver = "v1.5.20",
			ru = {
				"Живой STK.camp_stacks на активной метке стака, проверка видимости FogOfWar и c.has_count в reconcileCampCounts",
			},
			en = {
				"Live STK.camp_stacks on active stack badge, FogOfWar visibility check, and c.has_count in reconcileCampCounts",
			},
		},
		{
			ver = "v1.5.19",
			ru = {
				"Полный запрет атак в режиме «Стак»: body-aggro вместо удара, ORDER_STOP в ожидании и блок ATTACK_* в H.order_one",
			},
			en = {
				"Zero-attack Stack mode: proximity body-aggro pull, ORDER_STOP while waiting, and ATTACK_* guard in H.order_one",
			},
		},
		{
			ver = "v1.5.18",
			ru = {
				"Общий счётчик ошибок кемпа (STK.camp_fails), кулдаун 180с/300с, защита fallback/sticky и защита STK.skip от перезаписи",
			},
			en = {
				"Camp-wide fail counter (STK.camp_fails), 180s/300s cooldown, fallback/sticky guard, and STK.skip overwrite fix",
			},
		},
		{
			ver = "v1.5.17",
			ru = {
				"Единая 1-базовая конверсия Camp.GetKnownStackCount (+1 пачка), формат метки xN/M (+K) и расширенный матч on_stack_success",
			},
			en = {
				"Unified 1-based Camp.GetKnownStackCount (+1 pack) conversion, xN/M (+K) badge format, and wider on_stack_success matching",
			},
		},
		{
			ver = "v1.5.16",
			ru = {
				"Блок кемпа только юнитами в режиме «Строй» (1 на кемп) и память занятого кемпа против бега туда-обратно",
			},
			en = {
				"Camp block restricted to Follow-mode units (1 per camp) and occupied-camp memory to stop ping-ponging",
			},
		},
		{
			ver = "v1.5.15",
			ru = {
				"Режим «Блок»: до :45 юнит в режиме «Строй», с :45 до :02 идёт блочить; ждёт очистки кемпа, если там есть крипы",
			},
			en = {
				"Block mode: Follow until :45, then block box during :45-:02; waits while creeps remain in the camp",
			},
		},
		{
			ver = "v1.5.14",
			ru = {
				"Кликабельные кнопки «Стакать / Не стакать / Блок» на каждом кемпе и автоблок спавн-бокса подконтрольным крипом",
			},
			en = {
				"Clickable Stack / Skip / Block buttons on every camp and automatic spawn-box blocking by a controlled creep",
			},
		},
		{
			ver = "v1.5.13",
			ru = {
				"Точные радиусы AoE-спеллов крипов, предсказание движения для point/line/Hurricane и защита анимации каста от сбития атакой/движением",
			},
			en = {
				"Accurate creep AoE radii, movement prediction for point/line/Hurricane casts, and cast-windup anti-cancel lock",
			},
		},
		{
			ver = "v1.5.12",
			ru = {
				"Перенос бинда «Отправить всех стакать» в «Основные → Ядро и комбо» (после клавиши харасса)",
			},
			en = {
				"Moved \"Send all to stack\" bind to \"Main -> Core & Combo\" (after harass key)",
			},
		},
		{
			ver = "v1.5.11",
			ru = {
				"Автостакер: добавлен бинд «Отправить всех стакать» с синхронизацией панели управления юнитами",
				"Автостакер: переход юнита к следующему кемпу после 2 неудач стака на одном кемпе",
			},
			en = {
				"Auto-stacker: added \"Send all to stack\" bind synced with the Unit Control Panel",
				"Auto-stacker: switch unit to the next camp after 2 failed stack attempts on a camp",
			},
		},
		{
			ver = "v1.5.10",
			ru = {
				"Удержание выхода до j.impact при раннем агре (strikeLock) и точный лог блокеров [STK] miss при промахе",
			},
			en = {
				"Hold exit until j.impact on early aggro (strikeLock) and exact [STK] miss blocker diagnostic logging",
			},
		},
		{
			ver = "v1.5.9",
			ru = {
				"Реальный c.count в window() вместо завышенного pack_n/3 + безопасный зазор над earliest (x4 :54.54, x5 :54.10 на #01)",
			},
			en = {
				"Real c.count in window() instead of inflated pack_n/3 + safe floor above earliest (x4 :54.54, x5 :54.10 on #01)",
			},
		},
		{
			ver = "v1.5.8",
			ru = {
				"Исправлен вывод крипов из бокса на x3+/x4/x5+: без отмены удара, мягкая дуга 115u, удлинение выхода +220/+320u и калибровка таймингов/learn()",
			},
			en = {
				"Fixed x3+/x4/x5+ spawn-box pull-outs: no early swing cancel, tighter 115u arc, +220/+320u exit extension, and recalibrated timing/learn()",
			},
		},
		{
			ver = "v1.5.7",
			ru = {
				"Стабильное обновление счётчика после стака (anti-rollback lock + live_now) и задержка возврата крипа (по умолчанию 4.5с)",
			},
			en = {
				"Reliable post-stack counter update (anti-rollback lock + live_now) and configurable return delay (default 4.5s)",
			},
		},
		{
			ver = "v1.5.6",
			ru = {
				"Сброс/пересчёт счётчика стаков при убийстве крипов на кемпе и отображение бейджа на всех кемпах (включая 0/5 и x1/5)",
			},
			en = {
				"Live stack count decrement/reset when creeps die and camp badges shown on all camps (including 0/5 and x1/5)",
			},
		},
		{
			ver = "v1.5.5",
			ru = {
				"Переключатели визуала времени стака (:XX.X) и количества стаков (xN/5) во вкладке «Панели» + бейджи на застаканных кемпах",
			},
			en = {
				"Show pull time (:XX.X) and stack count (xN/5) visual toggles under Panels + badges on stacked camps",
			},
		},
		{
			ver = "v1.5.4",
			ru = {
				"Разделение timingKey по тирам стаков (x2–x3/x4/x5+), демпфирование learn() (±0.25с / ±0.85с) и потолок x5+ :53.85 для всех кемпов",
			},
			en = {
				"Tier-scoped timingKey (x2-x3/x4/x5+), damped learn() (±0.25s / ±0.85s), and x5+ :53.85 ceiling across all camps",
			},
		},
		{
			ver = "v1.5.3",
			ru = {
				"Тайминг x5 (:53.92 -> ~:52.7–:53.2), удержание снаружи до X:00.55 и переключатель «Отвод по дуге на x4+»",
			},
			en = {
				"Tuned x5 pull timing (:53.92 -> ~:52.7-:53.2), post-spawn hold until X:00.55, and Arc exit on x4+ toggle",
			},
		},
		{
			ver = "v1.5.2",
			ru = {
				"Фикс GetCampPullType, улучшенный вывод x3–x5 (без двойного stack_shift + дуга arc_pt на x4+) и лимит до 5 стаков на каждом кемпе",
			},
			en = {
				"Fixed GetCampPullType, improved x3-x5 pull-outs (no double stack_shift + x4+ arc_pt), and added 5-stack per-camp cap",
			},
		},
		{
			ver = "v1.5.1",
			ru = {
				"Фикс NPC.GetTrueAttackRange в XGridNav-солвере, исправление раннего тайминга стака (:52.05 -> ~:54.8 для x2) и добавление группы «Автостакер» во вкладку «Панели»",
			},
			en = {
				"Fixed NPC.GetTrueAttackRange in XGridNav solver, fixed early stack pull timing (:52.05 -> ~:54.8 for x2), and added Auto-Stacker group under Panels tab",
			},
		},
		{
			ver = "v1.5.0",
			ru = {
				"Новый маршрутный движок автостакера STK: 28 маршрутов, 10 пар двойных стаков, XGridNav/GridNav-солвер, augmenting-path распределение, самообучение и события OnEntityHurt/OnUnitAnimation/OnJungleCampStackSuccess",
			},
			en = {
				"New route-based auto-stacker engine STK: 28 preset routes, 10 double-stack pairs, XGridNav/GridNav solver, augmenting-path scheduling, self-learning, and OnEntityHurt/OnUnitAnimation/OnJungleCampStackSuccess hooks",
			},
		},
		{
			ver = "v1.4.4",
			ru = {
				"Таблица мультистаков (:55/:54/:53/:52/:51.5, пол :51.0), поправка на дальников/замедление, выход к ближайшей границе бокса и дуга на x5+",
			},
			en = {
				"Multi-stack timing table (:55/:54/:53/:52/:51.5, :51.0 floor), ranged/slow offsets, nearest-border exit, and x5+ arc pull",
			},
		},
		{
			ver = "v1.4.3",
			ru = {
				"Дальний отвод за границу спавн-бокса (640–740u+), обход соседних боксов и чуть более ранний тайминг пулла",
			},
			en = {
				"Longer outside-box pull clearance (640-740u+), neighbor-box avoidance, and slightly earlier pull timing",
			},
		},
		{
			ver = "v1.4.2",
			ru = {
				"Ожидание строго снаружи бокса, отвод в сторону своей базы (>= 360u) и точный тайминг пулла X:51.5..X:53.8 с расчётом захода leave_at и swing_t",
			},
			en = {
				"Outside-box staging, base-ward pull direction (>= 360u), exact X:51.5..X:53.8 pull timing with leave_at walk-in and swing_t tracking",
			},
		},
		{
			ver = "v1.4.1",
			ru = {
				"Фиксы авто-стакера STK по debug.log: убран спам stkflee, блокировка спавна внутри бокса, дёргание stage и ложный drag на пустом кемпе",
			},
			en = {
				"STK auto-stacker fixes from debug.log: stopped stkflee spam, camp box blocking, stage thrashing, and fake empty-camp drag",
			},
		},
		{
			ver = "v1.4.0",
			ru = {
				"Новый движок авто-стака кемпов для подконтрольных юнитов Чена (STK: stage/aggro/drag/observe)",
			},
			en = {
				"New auto-stack engine for Chen's controlled units (STK: stage/aggro/drag/observe)",
			},
		},
		{
			ver = "v1.3.6",
			ru = {
				"Исправлен Стак: убраны блокировка до 0:56, ложный стоп camp_box_clear, ранний тайминг 48с и потеря команды удара агра из-за задержки 0.42с",
			},
			en = {
				"Fixed Stack: removed dt < 56 lock, false camp_box_clear freeze, early 48s timing, and swallowed aggro attack orders",
			},
		},
		{
			ver = "v1.3.5",
			ru = {
				"Пуш и Макс теперь ведут крипов с пачкой своей стороны (Radiant/Dire) с точным определением стороны и линии",
			},
			en = {
				"Push and Max now escort your team's lane wave with automatic Radiant/Dire side and lane detection",
			},
		},
		{
			ver = "v1.3.3",
			ru = {
				"Исправлен конфликт общих и отдельных приказов юнитам, убран спам forced-приказами (голодание бюджета Humanizer) и добавлен надёжный S.force_one",
			},
			en = {
				"Fixed global vs per-unit mode conflicts, eliminated forced-order budget starvation, and added guaranteed per-unit S.force_one",
			},
		},
		{
			ver = "v1.3.2",
			ru = {
				"Улучшено управление юнитами: точные стаки, безопасный пуш/фарм, память врагов, гистерезис отхода, анти-оверкилл и приоритет спец-целей",
			},
			en = {
				"Upgraded unit control: accurate stacking, tower-safe push/farm, fog enemy memory, retreat hysteresis, anti-overkill, and special target priority",
			},
		},
		{
			ver = "v1.3.1",
			ru = {
				"Убраны «Расставить панели», «Панель клавиш», «Уведомления» и «Профили и Логи»",
			},
			en = {
				"Removed Arrange panels, Hotkey Panel, Event toasts, and Profiles & Logs",
			},
		},
		{
			ver = "v1.3.0",
			ru = {
				"Крупный апгрейд HUD: контрастная палитра, анимации, панель клавиш, хоткеи Dota 2, работа при открытом меню, 13 стилей колец, анти-перекрытие меток, профили CHP1 и дамп логов",
			},
			en = {
				"Major HUD upgrade: contrast palette, smooth animations, hotkey panel, Dota 2 spell keys, open-menu drag, 13 ring styles, anti-overlap labels, CHP1 profiles, and log buffer dump",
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
				"Компактная панель «Предметы» (свёрнутые списки), перенос Сбива/Киллстила, Holy Persuasion и Контроллера крипов",
			},
			en = {
				"5-tab menu layout: Main, Saves, Units, Panels, Additional",
				"Compact Items panel (collapsed lists), relocated Interrupt/KS, Holy Persuasion, and Creep Controller",
			},
		},
		{
			ver = "v1.0.3",
			ru = {
				"Исправлено стакание кемпов (точки вне бокса + wait/aggro/pull) и мгновенное переключение всех юнитов на Пуш",
				"Полноценная вкладка «Дополнительно»; удалён ручной призыв под курсором",
			},
			en = {
				"Fixed camp stacking (outside-box wait/aggro/pull) and instant switching to Push for all units",
				"Full Additional Settings tab; removed manual cursor persuade bind",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Фикс краша load_camps (userdata), фикс панели юнитов и HUD",
				"Удалены профили, карта леса и лишние режимы; чистый раздел «Дополнительно»",
			},
			en = {
				"Fixed load_camps userdata crash, Unit Panel UTF-8 truncation, and Status HUD",
				"Removed profiles, jungle map, and extra modes; clean Additional Settings",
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
	HOG_FIRST_ITEMS = { "greaves", "mekansm" },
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
	LANE_PTS = {
		top = {
			Vector(-6400, -4000, 384), Vector(-6400, -1000, 256), Vector(-6250, 1800, 128), Vector(-6100, 5600, 128),
			Vector(-4700, 6000, 128), Vector(-1000, 6000, 256), Vector(3500, 5800, 384), Vector(5600, 5600, 384),
		},
		mid = {
			Vector(-5000, -4500, 384), Vector(-3500, -2950, 256), Vector(-1650, -1500, 128), Vector(0, 0, 128),
			Vector(832, 848, 128), Vector(2500, 2200, 256), Vector(4200, 3800, 384), Vector(5400, 5000, 384),
		},
		bot = {
			Vector(-4000, -6400, 384), Vector(0, -6200, 256), Vector(4900, -6100, 128), Vector(6200, -5600, 128),
			Vector(6200, -1800, 128), Vector(6200, 1000, 256), Vector(6300, 3400, 384), Vector(5800, 5200, 384),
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
	SPECIAL_TARGETS = {
		npc_dota_phoenix_sun = 5,
		npc_dota_juggernaut_healing_ward = 4,
		npc_dota_unit_tombstone = 4,
		npc_dota_pugna_nether_ward = 3,
		npc_dota_gyrocopter_homing_missile = 3,
		npc_dota_techies_land_mine = 3,
		npc_dota_ignis_fatuus = 3,
		npc_dota_shadow_shaman_ward = 2,
		npc_dota_lich_ice_spire = 2,
		npc_dota_unit_roshans_banner = 2,
		npc_dota_venomancer_plague_ward = 1,
		npc_dota_zeus_cloud = 1,
		npc_dota_templar_assassin_psionic_trap = 1,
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
	CREEP_SPELL_SPEC = {
		centaur_khan_war_stomp = { kind = "self_aoe", radius = 250, radius_keys = { "radius" }, cp = 0.50 },
		polar_furbolg_ursa_warrior_thunder_clap = { kind = "self_aoe", radius = 300, radius_keys = { "radius" }, cp = 0.50 },
		spawnlord_master_stomp = { kind = "self_aoe", radius = 300, radius_keys = { "radius" }, cp = 0.50 },
		big_thunder_lizard_slam = { kind = "self_aoe", radius = 250, radius_keys = { "radius" }, cp = 0.30 },
		eimermole_miners_slam = { kind = "self_aoe", radius = 300, radius_keys = { "radius" }, cp = 1.00 },
		radigull_eggstremism = { kind = "point_aoe", radius = 250, radius_keys = { "egg_distance", "radius" }, cp = 0.40 },
		giant_wolf_intimidate = { kind = "self_aoe", radius = 400, radius_keys = { "radius" }, cp = 0.30 },
		ogre_seal_flop = { kind = "forward_leap", radius = 275, radius_keys = { "radius" }, dist = 400, dist_keys = { "leap_distance" }, cp = 0.30, delay = 0.35 },
		satyr_hellcaller_shockwave = { kind = "line", radius = 200, radius_keys = { "radius_end", "radius_start", "radius" }, speed = 900, speed_keys = { "speed" }, range_keys = { "distance" }, cp = 0.50 },
		frogmen_arm_of_the_deep = { kind = "line", radius = 175, radius_keys = { "radius", "width" }, speed = 900, speed_keys = { "speed", "projectile_speed" }, range_keys = { "distance", "range" }, cp = 0.35 },
		frogmen_tendrils_of_the_deep = { kind = "line", radius = 175, radius_keys = { "radius", "width" }, speed = 900, speed_keys = { "speed", "projectile_speed" }, range_keys = { "distance", "range" }, cp = 0.35 },
		frogmen_congregation_of_the_deep = { kind = "point_aoe", radius = 250, radius_keys = { "radius" }, cp = 0.35 },
		enraged_wildkin_tornado = { kind = "point_aoe", radius = 350, radius_keys = { "radius" }, cp = 0.40 },
		black_dragon_fireball = { kind = "point_aoe", radius = 300, radius_keys = { "radius" }, cp = 0.30 },
		ice_shaman_incendiary_bomb = { kind = "point_proj", radius = 250, radius_keys = { "radius" }, speed = 750, speed_keys = { "projectile_speed", "speed" }, cp = 0.30 },
		ancient_golem_rockslide = { kind = "point_proj", radius = 250, radius_keys = { "radius" }, speed = 1000, speed_keys = { "speed", "projectile_speed" }, cp = 0.35 },
		ogre_bruiser_ogre_smash = { kind = "point_delay", radius = 250, radius_keys = { "radius" }, cp = 0.90, delay = 0.08 },
		warpine_raider_seed_shot = { kind = "point_proj", radius = 160, radius_keys = { "bounce_range", "radius" }, speed = 900, speed_keys = { "speed", "projectile_speed" }, cp = 0.35 },
		dark_troll_warlord_raise_dead = { kind = "summon", radius = 550, cp = 0.50 },
	},
	INT_CREEP_LIST = {
		{ name = "centaur_khan_war_stomp", icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c" },
		{ name = "mud_golem_hurl_boulder", icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c" },
		{ name = "ogre_bruiser_ogre_smash", icon = "panorama/images/spellicons/ogre_bruiser_ogre_smash_png.vtex_c" },
		{ name = "enraged_wildkin_hurricane", icon = "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c" },
		{ name = "enraged_wildkin_tornado", icon = "panorama/images/spellicons/enraged_wildkin_tornado_png.vtex_c" },
		{ name = "spawnlord_master_stomp", icon = "panorama/images/spellicons/spawnlord_master_stomp_png.vtex_c" },
		{ name = "ogre_seal_flop", icon = "panorama/images/spellicons/ogre_seal_flop_png.vtex_c" },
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
		{ unit = "npc_dota_neutral_eimermole_foreman", menu = "eimermole_foreman", lvl = 5, anc = false, icon = "panorama/images/spellicons/eimermole_miners_slam_png.vtex_c" },
		{ unit = "npc_dota_neutral_eimermole", menu = "eimermole", lvl = 4, anc = false, icon = "panorama/images/spellicons/eimermole_miners_aura_png.vtex_c" },
		{ unit = "npc_dota_neutral_radigull", menu = "radigull", lvl = 4, anc = false, icon = "panorama/images/spellicons/radigull_eggstremism_png.vtex_c" },
		{ unit = "npc_dota_neutral_odobenus_frostmage", menu = "odobenus_frostmage", lvl = 5, anc = false, icon = "panorama/images/spellicons/odobenus_frostmage_snowball_shot_png.vtex_c" },
		{ unit = "npc_dota_neutral_odobenus_footman", menu = "odobenus_footman", lvl = 3, anc = false, icon = "panorama/images/spellicons/odobenus_footman_odobenus_blight_png.vtex_c" },
		{ unit = "npc_dota_neutral_black_dragon", menu = "black_dragon", lvl = 6, anc = true, icon = "panorama/images/spellicons/black_dragon_fireball_png.vtex_c" },
		{ unit = "npc_dota_neutral_big_thunder_lizard", menu = "thunder_lizard", lvl = 6, anc = true, icon = "panorama/images/spellicons/big_thunder_lizard_frenzy_png.vtex_c" },
		{ unit = "npc_dota_neutral_granite_golem", menu = "granite_golem", lvl = 6, anc = true, icon = "panorama/images/spellicons/granite_golem_hp_aura_png.vtex_c" },
		{ unit = "npc_dota_neutral_prowler_shaman", menu = "prowler_shaman", lvl = 6, anc = true, icon = "panorama/images/spellicons/spawnlord_master_freeze_png.vtex_c" },
		{ unit = "npc_dota_neutral_ice_shaman", menu = "ice_shaman", lvl = 5, anc = true, icon = "panorama/images/spellicons/ice_shaman_incendiary_bomb_png.vtex_c" },
		{ unit = "npc_dota_neutral_ogre_seal", menu = "ogre_seal", lvl = 6, anc = true, icon = "panorama/images/spellicons/ogre_seal_flop_png.vtex_c" },
		{ unit = "npc_dota_neutral_ogre_seal_pup", menu = "ogre_seal_pup", lvl = 5, anc = true, icon = "panorama/images/spellicons/ogre_seal_pup_disapproval_aura_png.vtex_c" },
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
	is_chen_in_game = false,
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
	last_unit_order_at = 0,
	combo_unit_sent = {},
	combo_last_tid = nil,
	pers_cd = {},
	hog_alert = nil,
	active_target = nil,
	hero_target = nil,
	hero_proj_target = nil,
	hero_proj_at = 0,
	hero_stop_until = 0,
	fight_active_units = {},
	cc_claim = {},
	unit_target = {},
	def_block_sent = {},
	chen_prev_pos = nil,
	chen_vel_x = 0,
	chen_vel_y = 0,
	chen_vel_t = 0,
	builtin_widget = nil,
	builtin_conflict = false,
	illu_ctrl_t = -1,
	illu_ctrl_on = false,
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
	cast_lock = {},
	active_casts = {},
	vel = {},
	unit_mode = {}, -- per-unit override: "follow"|"push"|"push_max"|"stack"|"farm"
	unit_camp = {},
	unit_lane = {},
	stack_st = {},  -- per-unit 3-phase stack FSM: { camp_id, min, phase, aggro_at, hit, target, deadline, exit, stage }
	stack_hits = {}, -- per-unit OnProjectile/attack confirmation: { target_idx, at }
	flee_st = {},   -- per-unit retreat hysteresis: { active, until_t }
	enemy_mem = {}, -- fog sightings memory: [idx] = { pos, at, speed, unit }
	tp_arrivals = {}, -- tracked enemy TP landings: [idx] = { pos, until_t }
	unit_claims = {}, -- anti-overkill reserved HP per target idx within current tick
	int_chase = {}, -- per-unit sprint-to-cancel-TP lock: { target, until_t }
	force_one = {}, -- per-unit pending immediate order flag (cleared only when dispatched)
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
	wave_cache = {},
	wave_cache_t = 0,
	wave_team = nil,
	-- Jungle Camps (for Auto-Stack / Auto-Farm)
	camps = {},
	camps_loaded = false,
	camp_cleared = {},
	farm_skip = {},
	farm_skip_min = nil,
	last_min = -1,
	enemies = {},
	allies = {},
	projs = {},
	threat_state = "SAFE",
	vis_alive = 0,
	combo_held = false,
	bb_track = nil,
	bb_sent = {},
	-- Zealot / Martyrdom Chain (7.42a)
	z = {
		creeps = {},
		chain = nil,
		preview = nil,
		armed = nil,
		automatic = nil,
		held = false,
		burst_was = false,
		scan_at = 0,
		markers = {},
		marker_t = 0,
		in_flight = {},
	},
	-- HUD / Drag
	hud = {
		pnl_pos = { x = 22, y = 260 },
		pnl_w = 560,
		pnl_row_h = 40,
		pnl_rect = nil,
		pnl_grip = nil,
		pnl_btns = {},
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
		menu_lmb = nil,
		menu_press = nil,
		prefs_loaded = false,
	},
	-- GitHub Auto-Updater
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
	tsz_cache = {},
	tsz_count = 0,
	last_cut = nil,
	hud_ratios = {},
	clone_colors = nil,
	pnl_motion = nil,
	hint_motion = nil,
	hover_id = nil,
	hover_at = 0,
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
	inv_rects = {},
	inv_panels = {},
	inv_rects_at = -1,
	lower_hud_panel = nil,
	inv_was_hero_hud = false,
	inv_hits = {},
	inv_swallow_up = false,
	inv_last_at = 0,
	inv_last_w = nil,
	camp_btns = {},
	camp_swallow_up = false,
}

local H = {}
local Z = {}
local STK = {
	tasks = {},
	camp_stacks = {},
	camp_lock_until = {},
	camp_fails = {},
	camp_mode = {},
	block_assign = {},
	block_unit = {},
	block_state = {},
	block_seen_creeps = {},
	states = {},
	camps = {},
	history = {},
	results = {},
	booked = {},
	skip = {},
	attempts = {},
	foes = {},
	towers = {},
	neutrals = {},
	cache = { camps = {}, tuning = {}, ids = {}, nextId = 28 },
	refresh = -100,
	brainTick = 0,
	last_scan = -100,
	last_tick = -100,
	t = nil,
	hero = nil,
	player = nil,
	pid = nil,
	home = nil,
	team = nil,
}
local ui = {}

-- ============================================================================
-- Menu Construction
-- ============================================================================
do
	local tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	if tab and tab.Image then
		tab:Image(K.HERO_ICON)
	elseif tab and tab.Icon then
		tab:Icon("\u{f521}")
	end

	local p_main = tab:Create(L("chn_tab_main"))
	local p_stk = tab:Create(L("chn_tab_stk"))
	local p_panels = tab:Create(L("chn_tab_panels"))
	local p_extra = tab:Create(L("chn_tab_extra"))

	-- Tab 1: Main
	local g_core = p_main:Create(K.FINGERPRINT_KEY, Enum.GroupSide.Left)
	local g_zealot = p_main:Create("chn_group_zealot", Enum.GroupSide.Left)
	local g_pers = p_main:Create("chn_group_pers", Enum.GroupSide.Left)
	local g_items = p_main:Create("chn_group_items", Enum.GroupSide.Right)
	local g_auto = p_main:Create("chn_group_auto", Enum.GroupSide.Right)
	local g_hog = p_main:Create("chn_group_hog", Enum.GroupSide.Right)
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
	ui.z_burst_key = g_core:Bind("chn_z_burst_key", Enum.ButtonCode.KEY_NONE, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_burst_key:ToolTip("chn_z_burst_key_tip")
	local g_z_burst = ui.z_burst_key:Gear(L("chn_gear_z_burst"))
	ui.z_burst_creeps = g_z_burst:Slider("chn_z_burst_creeps", 1, 5, 4, "%d")
	ui.z_burst_creeps:Icon("\u{f0c0}")
	ui.z_burst_creeps:ToolTip("chn_z_burst_creeps_tip")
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
	local g_z_ak = ui.z_autokill:Gear(L("chn_gear_z_ak"))
	ui.z_max_creeps = g_z_ak:Slider("chn_z_max_creeps", 1, 5, 4, "%d")
	ui.z_max_creeps:Icon("\u{f0c0}")
	ui.z_max_creeps:ToolTip("chn_z_max_creeps_tip")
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
	-- 4 compact item rows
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

	-- Hand of God & Saves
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

	-- Tab 2: Auto-Stacker & Tab 3: Panel Settings
	local g_stk = p_stk:Create("chn_group_stk", Enum.GroupSide.Left)
	local g_hud = p_panels:Create("chn_group_hud", Enum.GroupSide.Left)
	local g_hud_ind = p_panels:Create("chn_group_hud_ind", Enum.GroupSide.Right)
	local g_ind = p_panels:Create("chn_group_ind", Enum.GroupSide.Right)

	ui.ui_style = g_hud:Combo("chn_ui_style", { "chn_st_min", "chn_st_glow", "chn_st_cyb" }, 0)
	ui.hide_menu = g_hud:Switch("chn_hide_menu", false, "\u{f070}")
	ui.ctrl_drag = g_hud:Switch("chn_ctrl_drag", false, "\u{f047}")
	ui.hud_hints = g_hud:Switch("chn_hud_hints", true, "\u{f059}")
	ui.hud_hints:ToolTip("chn_hud_hints_tip")
	ui.pnl_on = g_hud:Switch("chn_pnl_on", true, "\u{f0c0}")
	local g_pnl_cfg = ui.pnl_on:Gear(L("chn_gear_pnl"))
	ui.pnl_compact = g_pnl_cfg:Switch("chn_pnl_compact", false, "\u{f066}")
	ui.pnl_compact:ToolTip("chn_pnl_compact_tip")
	ui.pnl_show_spells = g_pnl_cfg:Switch("chn_pnl_show_spells", true, "\u{f0e7}")
	ui.pnl_show_spells:ToolTip("chn_pnl_show_spells_tip")
	ui.pnl_auto_compact = g_hud:Switch("chn_pnl_auto_compact", true, "\u{f422}")
	ui.pnl_auto_compact:ToolTip("chn_pnl_auto_compact_tip")

	ui.stk_all_key = g_stk:Bind("chn_stk_all_key", Enum.ButtonCode.KEY_NONE, "\u{f5fd}")
	ui.stk_all_key:ToolTip("chn_stk_all_key_tip")
	ui.stk_mode = g_stk:Combo("chn_stk_mode", { "chn_stk_m_auto", "chn_stk_m_cls" }, 0)
	ui.stk_mode:Icon("\u{f017}")
	ui.stk_mode:ToolTip("chn_stk_mode_tip")
	ui.stk_own_side = g_stk:Switch("chn_stk_own_side", true, "\u{f13d}")
	ui.stk_own_side:ToolTip("chn_stk_own_side_tip")
	ui.stk_max_stacks = g_stk:Slider("chn_stk_max4", 2, 5, 4, "%d")
	ui.stk_max_stacks:Icon("\u{f5fd}")
	ui.stk_max_stacks:ToolTip("chn_stk_max4_tip")
	ui.stk_sticky = g_stk:Switch("chn_stk_sticky", true, "\u{f08d}")
	ui.stk_sticky:ToolTip("chn_stk_sticky_tip")
	ui.stk_arc = g_stk:Switch("chn_stk_arc", true, "\u{f0e2}")
	ui.stk_arc:ToolTip("chn_stk_arc_tip")
	ui.stk_offset = g_stk:Slider("chn_stk_offset", -2.0, 2.0, 0.0, "%+.2f s")
	ui.stk_offset:Icon("\u{f2f2}")
	ui.stk_offset:ToolTip("chn_stk_offset_tip")
	ui.stk_return_delay = g_stk:Slider("chn_stk_ret_delay", 0.0, 12.0, 4.5, "%.1f s")
	ui.stk_return_delay:Icon("\u{f252}")
	ui.stk_return_delay:ToolTip("chn_stk_ret_delay_tip")
	ui.stk_double = g_stk:Switch("chn_stk_double", true, "\u{f24d}")
	ui.stk_double:ToolTip("chn_stk_double_tip")
	ui.stk_auto_learn = g_stk:Switch("chn_stk_learn", true, "\u{f5dc}")
	ui.stk_auto_learn:ToolTip("chn_stk_learn_tip")
	ui.stk_avoid_enemies = g_stk:Switch("chn_stk_avoid", true, "\u{f3ed}")
	ui.stk_avoid_enemies:ToolTip("chn_stk_avoid_tip")
	ui.stk_show_box = g_stk:Switch("chn_stk_box", true, "\u{f247}")
	ui.stk_show_route = g_stk:Switch("chn_stk_route", true, "\u{f4d7}")
	ui.stk_show_time = g_stk:Switch("chn_stk_time", true, "\u{f017}")
	ui.stk_show_time:ToolTip("chn_stk_time_tip")
	ui.stk_show_count = g_stk:Switch("chn_stk_count", true, "\u{f5fd}")
	ui.stk_show_count:ToolTip("chn_stk_count_tip")
	ui.stk_camp_btns = g_stk:Switch("chn_stk_camp_btns", true, "\u{f245}")
	ui.stk_camp_btns:ToolTip("chn_stk_camp_btns_tip")
	ui.stk_reset_learn = g_stk:Button("chn_stk_reset", function()
		if STK and STK.reset_learning then STK.reset_learning() end
	end)
	ui.stk_reset_learn:Icon("\u{f0e2}")
	ui.stk_reset_learn:ToolTip("chn_stk_reset_tip")

	ui.inv_badges = g_hud_ind:Switch("chn_inv_badges", true, "\u{f06e}")
	ui.inv_badges:ToolTip("chn_inv_badges_tip")
	ui.inv_hotkey_toggle = g_hud_ind:Switch("chn_inv_hotkey_toggle", false, "\u{f11c}")
	ui.inv_hotkey_toggle:ToolTip("chn_inv_hotkey_toggle_tip")
	ui.inv_ctrl_toggle = g_hud_ind:Switch("chn_inv_ctrl_toggle", true, "\u{f023}")
	ui.inv_ctrl_toggle:ToolTip("chn_inv_ctrl_toggle_tip")
	ui.vis_on = g_ind:Switch("chn_vis_on", true, "\u{f06e}")
	ui.vis_camps = g_ind:Switch("chn_vis_camps", true, "\u{f5fd}")
	ui.vis_ranges = g_ind:Switch("chn_vis_ranges", false, "\u{f1ce}")
	ui.vis_hog = g_ind:Switch("chn_vis_hog", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	ui.vis_ring_fx = g_ind:Combo("chn_vis_ring_fx", {
		"chn_rfx_thin", "chn_rfx_glow", "chn_rfx_dash", "chn_rfx_dbl", "chn_rfx_part",
		"chn_rfx_n0", "chn_rfx_n1", "chn_rfx_n2", "chn_rfx_n3", "chn_rfx_n4", "chn_rfx_n5", "chn_rfx_n6", "chn_rfx_n7",
	}, 1)
	ui.vis_ring_fx:Icon("\u{f1ce}")

	-- Tab 4: Additional Settings
	local g_tgt = p_extra:Create("chn_group_target", Enum.GroupSide.Left)
	local g_uc = p_extra:Create("chn_group_uc", Enum.GroupSide.Left)
	local g_hr = p_extra:Create("chn_group_hitrun", Enum.GroupSide.Right)
	local g_unt = p_extra:Create("chn_group_units_combo", Enum.GroupSide.Right)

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

	ui.target_alt = g_tgt:Switch("chn_target_alt", true, "\u{f0ec}")
	ui.target_alt:ToolTip("chn_target_alt_tip")
	ui.target_style = g_tgt:Combo("chn_target_style", { "chn_ts_locked", "chn_ts_free" }, 0)
	ui.target_style:Icon("\u{f05b}")
	ui.target_style:ToolTip("chn_target_style_tip")
	ui.target_rad = g_tgt:Slider("chn_target_rad2", 400, 1800, 800, "%d")
	ui.target_rad:Icon("\u{f1ce}")
	ui.target_rad:ToolTip("chn_target_rad2_tip")
	ui.vis_target = g_tgt:Switch("chn_vis_target", true, "\u{f06e}")
	local g_t_ind = ui.vis_target:Gear(L("chn_gear_tgt_ind"))
	ui.tgt_ind_size = g_t_ind:Slider("chn_tgt_ind_size", 12, 44, 22, "%d")
	ui.tgt_ind_alpha = g_t_ind:Slider("chn_tgt_ind_alpha", 25, 100, 95, "%d%%")
	ui.tgt_ind_color = g_t_ind:ColorPicker("chn_tgt_ind_color", Color(235, 92, 86, 225), "\u{f53f}")
	ui.target_tracer = g_t_ind:Switch("chn_target_tracer", true, "\u{f124}")
	ui.target_tracer:ToolTip("chn_target_tracer_tip")
	ui.target_move_cursor = g_tgt:Switch("chn_target_move_cursor", true, "\u{f245}")
	ui.target_move_cursor:ToolTip("chn_target_move_cursor_tip")
	ui.target_works_on = g_tgt:MultiSelect("chn_target_works_on2", {
		{ "Spirit Bear", "panorama/images/spellicons/lone_druid_spirit_bear_png.vtex_c", true },
		{ "Clones", "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c", true },
		{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", true },
	}, true)
	ui.target_works_on:Icon("\u{f0c0}")
	ui.target_works_on:ToolTip("chn_target_works_on2_tip")
	ui.target_unsafe = g_tgt:Switch("chn_target_unsafe", false, "\u{f071}")
	ui.target_unsafe:ToolTip("chn_target_unsafe_tip")

	ui.uc_guard = g_uc:Switch("chn_uc_guard", true, "\u{f245}")
	ui.uc_guard:ToolTip("chn_uc_guard_tip")
	local g_uc_cfg = ui.uc_guard:Gear(L("chn_gear_uc"))
	ui.uc_rate = g_uc_cfg:Slider("chn_uc_rate", 2, 30, 12, "%d/s")
	ui.uc_rate:ToolTip("chn_uc_rate_tip")
	ui.uc_block_clicks = g_uc:Switch("chn_uc_block_clicks", false, "\u{f05e}")
	ui.uc_block_clicks:ToolTip("chn_uc_block_clicks_tip")
	ui.uc_fight = g_uc:Switch("chn_uc_fight", true, "\u{f71c}")
	ui.uc_fight:ToolTip("chn_uc_fight_tip")
	local g_fight = ui.uc_fight:Gear(L("chn_gear_fight"))
	ui.uc_focus = g_fight:Combo("chn_uc_focus", { "chn_uc_foc_hero", "chn_uc_foc_low", "chn_uc_foc_near" }, 0)
	ui.uc_focus:ToolTip("chn_uc_focus_tip")
	ui.uc_fight_rad = g_fight:Slider("chn_uc_fight_rad", 600, 2000, 1100, "%d")
	ui.uc_fight_rad:ToolTip("chn_uc_fight_rad_tip")
	ui.uc_stance = g_uc:Combo("chn_uc_stance", { "chn_st_def", "chn_st_agg", "chn_st_auto", "chn_st_norm" }, 0)
	ui.uc_stance:Icon("\u{f3ed}")
	ui.uc_stance:ToolTip("chn_uc_stance_tip")
	local g_stance = ui.uc_stance:Gear(L("chn_gear_stance"))
	ui.uc_protect_rad = g_stance:Slider("chn_uc_protect_rad", 400, 1200, 750, "%d")
	ui.uc_protect_rad:ToolTip("chn_uc_protect_rad_tip")
	ui.uc_retreat_cover = g_stance:Switch("chn_uc_retreat_cover", true, "\u{f3ed}")
	ui.uc_retreat_cover:ToolTip("chn_uc_retreat_cover_tip")
	ui.uc_smart_cc = g_stance:Switch("chn_uc_smart_cc", true, "\u{f0e7}")
	ui.uc_smart_cc:ToolTip("chn_uc_smart_cc_tip")
	ui.uc_protect_block = g_stance:Switch("chn_uc_protect_block", true, "\u{f554}")
	ui.uc_protect_block:ToolTip("chn_uc_protect_block_tip")
	ui.uc_mytarget = g_uc:Switch("chn_uc_mytarget", true, "\u{f140}")
	ui.uc_mytarget:ToolTip("chn_uc_mytarget_tip")
	ui.uc_follow = g_uc:Switch("chn_uc_follow", true, "\u{f4d7}")
	local g_follow = ui.uc_follow:Gear(L("chn_gear_follow"))
	ui.uc_spread = g_follow:Slider("chn_uc_spread", 120, 700, 260, "%d")
	ui.uc_bodyblock = g_uc:Switch("chn_uc_bodyblock", true, "\u{f554}")
	ui.uc_bodyblock:ToolTip("chn_uc_bodyblock_tip")
	local g_bb = ui.uc_bodyblock:Gear(L("chn_gear_bb"))
	ui.uc_bodyblock_surround = g_bb:Switch("chn_uc_bodyblock_surround", false, "\u{f0c0}")
	ui.uc_bodyblock_surround:ToolTip("chn_uc_bodyblock_surround_tip")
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

	ui.unit_control = g_unt:Switch("chn_unit_control", true, "\u{f0c0}")
	ui.unit_control:ToolTip("chn_unit_control_tip")
	ui.unit_types = g_unt:MultiSelect("chn_unit_types", {
		{ "Illusions", "panorama/images/items/manta_png.vtex_c", true },
		{ "Summons", "panorama/images/items/demonicon_png.vtex_c", true },
	}, true)
	ui.unit_types:Icon("\u{f0c0}")
	ui.unit_attack = g_unt:Switch("chn_unit_attack", true, "\u{f0e7}")
end

local function refresh_disabled()
	local on = ui.enable and ui.enable:Get()
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	local me = in_game and Heroes and Heroes.GetLocal and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me) or (NPC.GetUnitName(me) == K.HERO_NAME)
	local binds_on = on and hero_ok

	for _, wk in ipairs({ "combo_key", "harass_key", "z_burst_key", "stk_all_key" }) do
		if ui[wk] then ui[wk]:Disabled(not binds_on) end
	end
	if ui.z_burst_creeps then ui.z_burst_creeps:Disabled(not binds_on) end
	if ui.uc_spells_ally_hp then ui.uc_spells_ally_hp:Disabled(not on or not ui.uc_spells:Get() or not ui.uc_spells_ally:Get()) end
	if ui.uc_focus then ui.uc_focus:Disabled(not on or not ui.uc_fight:Get()) end
	if ui.uc_fight_rad then ui.uc_fight_rad:Disabled(not on or not ui.uc_fight:Get()) end
	local st_on = on and ui.uc_stance and (ui.uc_stance:Get() ~= 3)
	if ui.uc_stance then ui.uc_stance:Disabled(not on) end
	if ui.uc_protect_rad then ui.uc_protect_rad:Disabled(not st_on) end
	if ui.uc_retreat_cover then ui.uc_retreat_cover:Disabled(not st_on) end
	if ui.uc_smart_cc then ui.uc_smart_cc:Disabled(not st_on) end
	if ui.uc_protect_block then ui.uc_protect_block:Disabled(not st_on) end
	if ui.uc_spread then ui.uc_spread:Disabled(not on or not ui.uc_follow:Get()) end
	if ui.uc_bodyblock then ui.uc_bodyblock:Disabled(not on) end
	if ui.uc_bodyblock_surround then ui.uc_bodyblock_surround:Disabled(not on or not (ui.uc_bodyblock and ui.uc_bodyblock:Get())) end
	if ui.df_hp then ui.df_hp:Disabled(not on or not ui.df_auto:Get()) end
	if ui.z_ox then ui.z_ox:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_oy then ui.z_oy:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_scale then ui.z_scale:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_max_creeps then ui.z_max_creeps:Disabled(not on or (not ui.z_autokill:Get() and not ui.z_show:Get())) end
	if ui.target_alt then ui.target_alt:Disabled(not on) end
	if ui.target_style then ui.target_style:Disabled(not on) end
	if ui.target_rad then ui.target_rad:Disabled(not on) end
	if ui.target_move_cursor then ui.target_move_cursor:Disabled(not on) end
	if ui.target_works_on then ui.target_works_on:Disabled(not on) end
	if ui.target_unsafe then ui.target_unsafe:Disabled(not on) end
	if ui.keep_dist then ui.keep_dist:Disabled(not on or not ui.hitrun:Get()) end
	local unt_on = on and ui.unit_control and ui.unit_control:Get()
	if ui.unit_control then ui.unit_control:Disabled(not on) end
	if ui.unit_types then ui.unit_types:Disabled(not unt_on) end
	if ui.unit_attack then ui.unit_attack:Disabled(not unt_on) end
	if ui.hud_hints then ui.hud_hints:Disabled(not (on and ui.pnl_on and ui.pnl_on:Get())) end
	if ui.pnl_auto_compact then ui.pnl_auto_compact:Disabled(not (on and ui.pnl_on and ui.pnl_on:Get())) end
	if ui.pnl_show_spells then ui.pnl_show_spells:Disabled(not (on and ui.pnl_on and ui.pnl_on:Get())) end
	local inv_on = on and ui.inv_badges and ui.inv_badges:Get()
	if ui.inv_badges then ui.inv_badges:Disabled(not on) end
	if ui.inv_hotkey_toggle then ui.inv_hotkey_toggle:Disabled(not inv_on) end
	if ui.inv_ctrl_toggle then ui.inv_ctrl_toggle:Disabled(not inv_on) end
	if ui.vis_ring_fx then ui.vis_ring_fx:Disabled(not (on and ui.vis_on and ui.vis_on:Get())) end
	if ui.stk_mode then ui.stk_mode:Disabled(not on) end
	if ui.stk_own_side then ui.stk_own_side:Disabled(not on) end
	if ui.stk_max_stacks then ui.stk_max_stacks:Disabled(not on) end
	if ui.stk_sticky then ui.stk_sticky:Disabled(not on) end
	if ui.stk_arc then ui.stk_arc:Disabled(not on) end
	if ui.stk_offset then ui.stk_offset:Disabled(not on) end
	if ui.stk_return_delay then ui.stk_return_delay:Disabled(not on) end
	if ui.stk_double then ui.stk_double:Disabled(not on) end
	if ui.stk_auto_learn then ui.stk_auto_learn:Disabled(not on) end
	if ui.stk_avoid_enemies then ui.stk_avoid_enemies:Disabled(not on) end
	if ui.stk_show_box then ui.stk_show_box:Disabled(not (on and ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get())) end
	if ui.stk_show_route then ui.stk_show_route:Disabled(not (on and ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get())) end
	if ui.stk_show_time then ui.stk_show_time:Disabled(not (on and ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get())) end
	if ui.stk_show_count then ui.stk_show_count:Disabled(not (on and ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get())) end
	if ui.stk_camp_btns then ui.stk_camp_btns:Disabled(not (on and ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get())) end
	if ui.stk_reset_learn then ui.stk_reset_learn:Disabled(not on) end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.uc_spells:SetCallback(refresh_disabled)
ui.uc_spells_ally:SetCallback(refresh_disabled)
ui.uc_fight:SetCallback(refresh_disabled)
ui.uc_stance:SetCallback(refresh_disabled)
ui.uc_follow:SetCallback(refresh_disabled)
ui.uc_bodyblock:SetCallback(refresh_disabled)
ui.df_auto:SetCallback(refresh_disabled)
ui.z_show:SetCallback(refresh_disabled)
ui.z_autokill:SetCallback(refresh_disabled)
ui.hitrun:SetCallback(refresh_disabled)
ui.hide_menu:SetCallback(refresh_disabled)
ui.pnl_on:SetCallback(refresh_disabled)
ui.vis_camps:SetCallback(refresh_disabled)
ui.vis_on:SetCallback(refresh_disabled)
ui.inv_badges:SetCallback(refresh_disabled)
ui.unit_control:SetCallback(refresh_disabled)
ui.stk_own_side:SetCallback(function()
	if STK and STK.apply_side_defaults then STK.apply_side_defaults(true) end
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

function H.can_target_spell(t, ab, check_magic_immune)
	if not H.attackable(t) then return false end
	if check_magic_immune then
		local pierce = false
		if ab and Ability and type(Ability.GetAbilityImmunityType) == "function" then
			local ok, imm = pcall(Ability.GetAbilityImmunityType, ab)
			local yes_val = Enum.ImmunityTypes and Enum.ImmunityTypes.SPELL_IMMUNITY_ENEMIES_YES
			if ok and yes_val and imm == yes_val then pierce = true end
		end
		if not pierce then
			local mi = Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE
			local di = Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE
			if (mi and NPC.HasState(t, mi)) or (di and NPC.HasState(t, di)) then return false end
		end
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
	if idx < 0 or not S.units_map[idx] then return false end
	local u_mode = S.unit_mode[idx] or S.mode
	if u_mode == "stack" and (kind == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE)
		and (not tag or tag:sub(1, 6) ~= "stkhit") then
		return false
	end
	S.busy[idx] = true
	local now = H.now()
	if (not force) and H.unit_casting(u, idx, now) then return false end
	local is_panel_force = (S.force_one[idx] == true)
	local f_now = (force == true) or is_panel_force
	local s = S.sent[idx]
	if s and s.key == tag and (not is_panel_force) and (now - s.t) < (hold or 0.8) then
		return false
	end
	if not f_now then
		if s and s.key == tag and NPC.IsAttacking(u) then return false end
		if s and (now - s.t) < 0.42 then return false end
	end
	if not H.can_order() then return false end
	S.force_one[idx] = nil
	S.sent[idx] = { key = tag, t = now }
	local urgent = (force == true) and tag ~= nil and (tag:sub(1, 5) == "intmv" or tag:sub(1, 6) == "stkhit")
	H.issue_unit(kind, target, pos, u, nil, urgent)
	return true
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

function H.special_any(ab, keys, fallback)
	if ab and Entity.IsAbility(ab) and keys then
		for _, k in ipairs(keys) do
			local v = H.special(ab, k, nil)
			if v and v > 0 then return v end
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
-- Theme, Panel Frame, Motion & Toasts Engine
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
	local s = (type(txt) == "string") and txt or tostring(txt or "")
	local cache = R.tsz_cache
	if not cache then
		cache = {}
		R.tsz_cache = cache
		R.tsz_count = 0
	end
	local by_sz = cache[font]
	if by_sz then
		local by_s = by_sz[sz]
		if by_s then
			local v = by_s[s]
			if v then return v end
		end
	end
	if (R.tsz_count or 0) > 1024 then
		cache = {}
		R.tsz_cache = cache
		R.tsz_count = 0
	end
	local v = Render.TextSize(font, sz, s)
	by_sz = cache[font]
	if not by_sz then by_sz = {}; cache[font] = by_sz end
	local by_s = by_sz[sz]
	if not by_s then by_s = {}; by_sz[sz] = by_s end
	by_s[s] = v
	R.tsz_count = (R.tsz_count or 0) + 1
	return v
end

function H.fit_text(font, sz, txt, width)
	txt = (type(txt) == "string") and txt or tostring(txt or "")
	if width <= 8 then return txt end
	local fc = R.fit_cache
	if fc then
		local f1 = fc[font]
		local f2 = f1 and f1[sz]
		local f3 = f2 and f2[width]
		local hit = f3 and f3[txt]
		if hit ~= nil then return hit end
	end
	if H.text_size(font, sz, txt).x <= width then
		if not fc then fc = {}; R.fit_cache = fc; R.fit_count = 0 end
		if (R.fit_count or 0) > 256 then fc = {}; R.fit_cache = fc; R.fit_count = 0 end
		local f1 = fc[font]; if not f1 then f1 = {}; fc[font] = f1 end
		local f2 = f1[sz]; if not f2 then f2 = {}; f1[sz] = f2 end
		local f3 = f2[width]; if not f3 then f3 = {}; f2[width] = f3 end
		f3[txt] = txt
		R.fit_count = (R.fit_count or 0) + 1
		return txt
	end
	local suffix = "…"
	if H.text_size(font, sz, suffix).x > width then return "" end
	local i = #txt
	local out = suffix
	while i > 0 do
		while i > 1 and txt:byte(i) >= 128 and txt:byte(i) < 192 do i = i - 1 end
		i = i - 1
		local cut = txt:sub(1, i) .. suffix
		if H.text_size(font, sz, cut).x <= width then
			out = cut
			break
		end
	end
	if not fc then fc = {}; R.fit_cache = fc; R.fit_count = 0 end
	if (R.fit_count or 0) > 256 then fc = {}; R.fit_cache = fc; R.fit_count = 0 end
	local f1 = fc[font]; if not f1 then f1 = {}; fc[font] = f1 end
	local f2 = f1[sz]; if not f2 then f2 = {}; f1[sz] = f2 end
	local f3 = f2[width]; if not f3 then f3 = {}; f2[width] = f3 end
	f3[txt] = out
	R.fit_count = (R.fit_count or 0) + 1
	return out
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

function H.panel_style()
	local v = (ui.ui_style and ui.ui_style:Get()) or 0
	if v == 1 then return 2 elseif v == 2 then return 3 end
	return 0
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
		R.panel_theme_at = clk + ((Menu and Menu.Opened and Menu.Opened()) and 0.50 or 1.50)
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
		npc_dota_neutral_radigull = "Radigull",
		npc_dota_neutral_odobenus_frostmage = "Odobenus Frostmage",
		npc_dota_neutral_odobenus_footman = "Odobenus Footman",
		npc_dota_neutral_eimermole_foreman = "Eimermole Foreman",
		npc_dota_neutral_eimermole = "Eimermole",
		npc_dota_neutral_ogre_seal = "Ancient Ogre Seal",
		npc_dota_neutral_ogre_seal_pup = "Ogre Seal Pup",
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
	local is_ru = (localization and localization.GetLanguage and localization.GetLanguage() == "ru")
	if is_ru then
		local map_ru = {
			npc_dota_neutral_centaur_khan = "Кентавр-завоеватель",
			npc_dota_neutral_dark_troll_warlord = "Тёмный тролль",
			npc_dota_neutral_satyr_hellcaller = "Сатир-мучитель",
			npc_dota_neutral_polar_furbolg_ursa_warrior = "Адский медведь",
			npc_dota_neutral_enraged_wildkin = "Дикокрыл-потрошитель",
			npc_dota_neutral_alpha_wolf = "Альфа-волк",
			npc_dota_neutral_mud_golem = "Грязевой голем",
			npc_dota_neutral_ogre_mauler = "Огр-громила",
			npc_dota_neutral_ogre_magi = "Огр-чародей",
			npc_dota_neutral_harpy_storm = "Гарпия-буревестница",
			npc_dota_neutral_harpy_scout = "Гарпия-разведчица",
			npc_dota_neutral_forest_troll_high_priest = "Тролль-жрец",
			npc_dota_neutral_satyr_trickster = "Сатир-изгнатель",
			npc_dota_neutral_ghost = "Призрак",
			npc_dota_neutral_ancient_frog = "Древняя лягушка",
			npc_dota_neutral_warpine_raider = "Налётчик-иглоспин",
			npc_dota_neutral_radigull = "Радигалл",
			npc_dota_neutral_odobenus_frostmage = "Одобенус-криомаг",
			npc_dota_neutral_odobenus_footman = "Пехотинец Одобенус",
			npc_dota_neutral_eimermole_foreman = "Бригадир Эймермол",
			npc_dota_neutral_eimermole = "Эймермол",
			npc_dota_neutral_ogre_seal = "Древний огр-тюлень",
			npc_dota_neutral_ogre_seal_pup = "Детёныш огра-тюленя",
			npc_dota_neutral_black_dragon = "Чёрный дракон",
			npc_dota_neutral_big_thunder_lizard = "Громозавр",
			npc_dota_neutral_granite_golem = "Гранитный голем",
			npc_dota_neutral_prowler_shaman = "Шаман-хищник",
			npc_dota_neutral_ice_shaman = "Ледяной шаман",
			npc_dota_neutral_forest_troll_berserker = "Горный тролль",
			npc_dota_neutral_dark_troll = "Горный тролль",
			npc_dota_neutral_kobold_taskmaster = "Кобольд-бригадир",
			npc_dota_neutral_kobold = "Кобольд",
			npc_dota_neutral_gnoll_assassin = "Гнолл-убийца",
			npc_dota_neutral_fel_beast = "Тёмный призрак",
			npc_dota_neutral_giant_wolf = "Гигантский волк",
			npc_dota_neutral_centaur_outrunner = "Кентавр-бегун",
			npc_dota_neutral_polar_furbolg_champion = "Медведь",
			npc_dota_neutral_wildkin = "Дикокрыл",
			npc_dota_neutral_satyr_soulstealer = "Сатир-душекрад",
			npc_dota_chen_zealot = "Фанатик Чена",
		}
		if map_ru[un] then return map_ru[un] end
	end
	if map[un] then return map[un] end
	local s = un:gsub("^npc_dota_neutral_", ""):gsub("^npc_dota_hero_", ""):gsub("^npc_dota_", ""):gsub("_", " ")
	return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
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
	end
end

function H.save_hud_prefs()
	if not (Config and type(Config.WriteString) == "function") then return end
	local h = S.hud
	Config.WriteString(K.DB_KEY, "pnl_x", tostring(math.floor(h.pnl_pos.x)))
	Config.WriteString(K.DB_KEY, "pnl_y", tostring(math.floor(h.pnl_pos.y)))
	Config.WriteString(K.DB_KEY, "pnl_w", tostring(math.floor(h.pnl_w or 560)))
	Config.WriteString(K.DB_KEY, "pnl_rh", tostring(math.floor(h.pnl_row_h or 40)))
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
			S.slot[id], S.sent[id], S.spells[id], S.unit_mode[id], S.unit_camp[id], S.unit_lane[id] = nil, nil, nil, nil, nil, nil
			S.flee_st[id], S.force_one[id], S.stack_st[id], S.int_chase[id], S.stack_hits[id], S.cast_lock[id], S.active_casts[id] = nil, nil, nil, nil, nil, nil, nil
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

function H.unit_casting(u, idx, now)
	if not H.alive_npc(u) then return false end
	if NPC.IsChannellingAbility(u) then return true end
	if (S.cast_lock[idx] or 0) > now then return true end
	if Ability and type(Ability.IsInAbilityPhase) == "function" then
		local cache = S.spells[idx]
		if cache and cache.list then
			for _, sp in ipairs(cache.list) do
				if sp.ab and Entity.IsAbility(sp.ab) and H.try(Ability.IsInAbilityPhase, sp.ab) then
					return true
				end
			end
		end
	end
	return false
end

function H.lock_cast(u, idx, ab, extra, now)
	local cp = (ab and Ability and type(Ability.GetCastPoint) == "function" and H.try(Ability.GetCastPoint, ab)) or 0.35
	S.cast_lock[idx] = now + H.clamp(cp + H.ping() + (extra or 0.14), 0.12, 1.35)
end

function H.update_unit_vel(u, pos, now)
	if not u or not pos then return end
	local id = H.idx(u)
	if id < 0 then return end
	local v = S.vel[id]
	if v then
		local dt = now - v.at
		if dt >= 0.03 and dt <= 0.35 then
			local ms = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(u)) or 340
			local max_spd = math.max(150, ms * 1.15)
			local dx, dy = pos.x - v.x, pos.y - v.y
			local step_d = math.sqrt(dx * dx + dy * dy)
			if step_d > max_spd * dt * 2.2 then
				v.vx, v.vy = 0, 0
			else
				local nvx, nvy = dx / dt, dy / dt
				local nv = math.sqrt(nvx * nvx + nvy * nvy)
				if nv > max_spd then
					nvx, nvy = nvx * (max_spd / nv), nvy * (max_spd / nv)
				end
				v.vx = v.vx * 0.45 + nvx * 0.55
				v.vy = v.vy * 0.45 + nvy * 0.55
			end
			v.x, v.y, v.at = pos.x, pos.y, now
		elseif dt > 0.35 then
			v.x, v.y, v.vx, v.vy, v.at = pos.x, pos.y, 0, 0, now
		end
	else
		S.vel[id] = { x = pos.x, y = pos.y, vx = 0, vy = 0, at = now }
	end
end

function H.unit_velocity(t, now)
	if not H.alive_npc(t) or Entity.IsDormant(t) or not NPC.IsVisible(t) then return 0, 0 end
	if NPC.IsChannellingAbility(t)
		or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ROOTED) then
		return 0, 0
	end
	if type(NPC.IsRunning) == "function" and not NPC.IsRunning(t) then
		return 0, 0
	end
	local tpos = Entity.GetAbsOrigin(t)
	if tpos then H.update_unit_vel(t, tpos, now) end
	local id = H.idx(t)
	local v = S.vel[id]
	if v and (now - v.at) <= 0.35 then
		local sp = math.sqrt(v.vx * v.vx + v.vy * v.vy)
		if sp > 18 then return v.vx, v.vy end
	end
	if type(NPC.IsRunning) == "function" and NPC.IsRunning(t) then
		local fx, fy = H.forward_of(t)
		local ms = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(t)) or 320
		return fx * ms * 0.90, fy * ms * 0.90
	end
	return 0, 0
end

function H.predict_unit_pos(u, tgt, base_delay, proj_speed, now)
	local upos = Entity.GetAbsOrigin(u)
	local tpos = Entity.GetAbsOrigin(tgt)
	if not (upos and tpos) then return tpos, base_delay or 0, 0, 0, 0 end
	local vx, vy = H.unit_velocity(tgt, now or H.now())
	local t_tot = math.max(0, base_delay or 0)
	if proj_speed and proj_speed > 0 then
		for _ = 1, 2 do
			local lead = math.min(t_tot, 1.05)
			local px, py = tpos.x + vx * lead, tpos.y + vy * lead
			local d = math.sqrt((px - upos.x) ^ 2 + (py - upos.y) ^ 2)
			t_tot = math.max(0, base_delay or 0) + d / proj_speed
		end
	end
	local lead = math.min(t_tot, 1.05)
	local dx, dy = vx * lead, vy * lead
	return Vector(tpos.x + dx, tpos.y + dy, tpos.z), t_tot, vx, vy, math.sqrt(dx * dx + dy * dy)
end

function H.creep_spell_spec(sp)
	local spec = K.CREEP_SPELL_SPEC[sp.name]
	if spec then return spec end
	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		return { kind = "self_aoe", radius = 260, radius_keys = { "radius", "aoe_radius", "area_of_effect", "aftershock_range" }, cp = 0.40 }
	elseif H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		return { kind = "point_aoe", radius = 225, radius_keys = { "radius", "aoe_radius", "area_of_effect", "width" }, speed_keys = { "speed", "projectile_speed" }, cp = 0.35 }
	end
	return { kind = "unit_target", cp = 0.35 }
end

function H.is_target_cc(tgt)
	if not tgt or not H.alive_npc(tgt) then return false end
	if NPC.IsChannellingAbility and NPC.IsChannellingAbility(tgt) then return true end
	if NPC.HasState and (NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_ROOTED)) then
		return true
	end
	if type(NPC.IsRunning) == "function" and not NPC.IsRunning(tgt) then return true end
	return false
end

function H.point_to_seg_dist2d(px, py, ax, ay, bx, by)
	local abx, aby = bx - ax, by - ay
	local ab2 = abx * abx + aby * aby
	if ab2 < 1 then
		local dx, dy = px - ax, py - ay
		return math.sqrt(dx * dx + dy * dy), 0
	end
	local t = ((px - ax) * abx + (py - ay) * aby) / ab2
	local tc = H.clamp(t, 0, 1)
	local cx, cy = ax + abx * tc, ay + aby * tc
	local dx, dy = px - cx, py - cy
	return math.sqrt(dx * dx + dy * dy), t
end

function H.creep_spell_margin(r, rem, is_cc)
	if is_cc then return math.min(r * 0.15, 16) end
	return math.max(28, math.min(r * 0.36, 20 + rem * 42))
end

function H.creep_spell_will_hit(u, sp, tgt, cast_pos, origin, rem_delay, now, farm_only, is_cancel)
	if not (u and sp and sp.ab and tgt) then return false, "invalid" end
	if not H.alive_npc(u) or not H.alive_npc(tgt) then return false, "dead" end
	if not Entity.IsAbility(sp.ab) then return false, "no_ab" end
	local valid_tgt = farm_only and H.alive_npc(tgt) or H.can_target_spell(tgt, sp.ab, true)
	if not valid_tgt then return false, "immune" end
	local upos = origin or Entity.GetAbsOrigin(u)
	local tp = Entity.GetAbsOrigin(tgt)
	if not (upos and tp) then return false, "no_pos" end
	local spec = H.creep_spell_spec(sp)
	local cr = (sp.cr and sp.cr > 0) and sp.cr or 0
	if cr > 0 and NPC.GetCastRangeBonus then
		cr = cr + (H.try(NPC.GetCastRangeBonus, u) or 0)
	end
	if spec.kind == "summon" then
		return H.dist2d(upos, tp) <= (spec.radius or 550) + (is_cancel and 120 or 0), "range"
	end
	local is_cc = H.is_target_cc(tgt)
	local rem = math.max(0.03, rem_delay or 0.1)

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
		if cr <= 0 then cr = 420 end
		local d = H.dist2d(upos, tp)
		if is_cancel then
			return d <= cr + 95, "ut_range"
		end
		local vx, vy = H.unit_velocity(tgt, now)
		local rx, ry, rl = H.norm2d(tp.x - upos.x, tp.y - upos.y)
		local radial_away = (rl > 1) and (vx * rx + vy * ry) or 0
		local margin = (radial_away > 40) and math.min(60, radial_away * math.min(0.25, rem)) or 0
		return d <= (cr - margin), "ut_range"
	end

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		if cr <= 0 then cr = ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420 end
		local r = H.special_any(sp.ab, spec.radius_keys, spec.radius or 225)
		local spd = H.special_any(sp.ab, spec.speed_keys, spec.speed or 0)
		local pred, t_imp, _, _, move_d = H.predict_unit_pos(u, tgt, rem, spd, now)
		local eff_r = math.max(24, r - H.creep_spell_margin(r, math.max(rem, t_imp), is_cc))
		if spec.kind == "line" then
			local max_r = math.max(cr, H.special_any(sp.ab, spec.range_keys, cr))
			if is_cancel and cast_pos then
				local end_p = H.extend2d(upos, cast_pos, max_r)
				local perp, proj_t = H.point_to_seg_dist2d(pred.x, pred.y, upos.x, upos.y, end_p.x, end_p.y)
				if proj_t < -0.05 or proj_t > 1.02 or perp > eff_r then
					return false, "line_miss"
				end
				return true, "ok"
			end
			local d_pred = H.dist2d(upos, pred)
			if d_pred > max_r - 16 then return false, "line_range" end
			return true, "ok"
		else
			if is_cancel and cast_pos then
				if H.dist2d(cast_pos, pred) > eff_r then
					return false, "pt_miss"
				end
				return true, "ok"
			end
			if (spec.kind == "point_delay" or rem >= 0.70) and (not farm_only) and (not is_cc) and move_d > (r * 0.65) then
				return false, "pt_dodge"
			end
			local d_pred = H.dist2d(upos, pred)
			if d_pred > (cr - 8) then return false, "pt_range" end
			return true, "ok"
		end
	end

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		local r = H.special_any(sp.ab, spec.radius_keys, spec.radius or math.min(280, ui.uc_spells_rad and ui.uc_spells_rad:Get() or 280))
		if spec.kind == "forward_leap" then
			local hop = H.special_any(sp.ab, spec.dist_keys, spec.dist or 400)
			local pred = H.predict_unit_pos(u, tgt, rem + (spec.delay or 0.35), 0, now)
			local fx, fy = H.forward_of(u)
			local dx, dy, l = H.norm2d(pred.x - upos.x, pred.y - upos.y)
			if l <= 20 or (dx * fx + dy * fy) < (is_cancel and 0.80 or 0.86) then
				return false, "leap_dir"
			end
			local land = Vector(upos.x + fx * hop, upos.y + fy * hop, upos.z)
			local eff_r = math.max(30, r - (is_cc and 15 or 45))
			if H.dist2d(land, pred) > eff_r then return false, "leap_miss" end
			return true, "ok"
		end
		local pred = H.predict_unit_pos(u, tgt, rem, 0, now)
		local eff_r = math.max(24, r - H.creep_spell_margin(r, rem, is_cc))
		if H.dist2d(upos, pred) > eff_r then return false, "aoe_miss" end
		if (not is_cancel) and (not is_cc) and H.dist2d(upos, tp) > (r + 12) then
			return false, "aoe_far"
		end
		return true, "ok"
	end

	return false, "unknown"
end

function H.tick_active_casts(now)
	if not next(S.active_casts) then return end
	local stop_ord = ORDER.DOTA_UNIT_ORDER_STOP or ORDER.DOTA_UNIT_ORDER_HOLD_POSITION
	for idx, ac in pairs(S.active_casts) do
		if (not ac) or (not H.alive_npc(ac.u)) or (not Entity.IsAbility(ac.ab)) or now >= (ac.cast_end + 0.08) then
			S.active_casts[idx] = nil
		elseif (now - ac.start_at) >= 0.05 and now < (ac.cast_end - 0.03) then
			local in_phase = (Ability.IsInAbilityPhase and H.try(Ability.IsInAbilityPhase, ac.ab)) == true
			if in_phase or (now - ac.start_at) < 0.16 then
				local rem = math.max(0.03, ac.cast_end - now) + H.ping()
				local spec = H.creep_spell_spec(ac.sp)
				local cur_u = (spec.kind == "self_aoe" or spec.kind == "forward_leap") and Entity.GetAbsOrigin(ac.u) or ac.origin
				local ok, reason = H.creep_spell_will_hit(ac.u, ac.sp, ac.tgt, ac.pos, cur_u, rem, now, ac.farm_only, true)
				if not ok then
					S.active_casts[idx] = nil
					S.cast_lock[idx] = 0
					S.cast_cd[ac.sp.key] = now + 0.25
					S.spell_t = 0
					H.issue_unit(stop_ord, nil, Vector(0, 0, 0), ac.u, nil, true)
					H.log("spell_cancel: " .. tostring(ac.sp.name) .. " (" .. tostring(reason) .. ")")
				end
			else
				S.active_casts[idx] = nil
			end
		end
	end
end

function H.eval_creep_spell(u, sp, tgt, now, farm_only, ignore_wasteful)
	if not tgt or not sp or not sp.ab then return nil end
	local valid_tgt = farm_only and H.alive_npc(tgt) or H.can_target_spell(tgt, sp.ab, true)
	if not valid_tgt then return nil end
	local is_hero = Entity.IsHero(tgt)
	if (not ignore_wasteful) and H.wasteful_spell(sp, tgt, is_hero, (ui.uc_spells_save and ui.uc_spells_save:Get()) and not farm_only) then
		return nil
	end
	local upos, tp = Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(tgt)
	if not (upos and tp) then return nil end
	local spec = H.creep_spell_spec(sp)
	local cp = (Ability.GetCastPoint and H.try(Ability.GetCastPoint, sp.ab)) or spec.cp or 0.35
	local ping = H.ping()
	local cr = (sp.cr and sp.cr > 0) and sp.cr or 0
	if cr > 0 and NPC.GetCastRangeBonus then
		cr = cr + (H.try(NPC.GetCastRangeBonus, u) or 0)
	end

	if spec.kind == "summon" then
		if H.dist2d(upos, tp) <= (spec.radius or 550) then
			return ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, upos, 0.14
		end
		return nil
	end

	local face_t = H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT)
		and H.clamp((NPC.GetTimeToFacePosition and H.try(NPC.GetTimeToFacePosition, u, tp)) or 0.08, 0, 0.35)
		or 0
	local ok = H.creep_spell_will_hit(u, sp, tgt, nil, upos, face_t + cp + ping, now, farm_only, false)
	if not ok then return nil end

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
		return ORDER.DOTA_UNIT_ORDER_CAST_TARGET, tgt, tp, 0.14
	end

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		local spd = H.special_any(sp.ab, spec.speed_keys, spec.speed or 0)
		local pred = H.predict_unit_pos(u, tgt, face_t + cp + ping + (spec.delay or 0), spd, now)
		if cr <= 0 then cr = ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420 end
		local d_pred = H.dist2d(upos, pred)
		if d_pred > cr - 8 then pred = H.extend2d(upos, pred, math.max(60, cr - 10)) end
		return ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, face_t + 0.16
	end

	if H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		local ex = (spec.kind == "forward_leap") and ((spec.delay or 0.35) + 0.15) or 0.14
		return ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, upos, ex
	end

	return nil
end

-- 2-step vector targeting for Wildwing Hurricane
function H.tick_pending_vec(now)
	local pv = S.pending_vec
	if not pv then return end
	if not H.alive_npc(pv.u) or not H.can_target_spell(pv.t, pv.ab, true) or not Entity.IsAbility(pv.ab) then
		S.pending_vec = nil
		return
	end
	if now >= pv.due_at then
		S.pending_vec = nil
		local idx = H.idx(pv.u)
		local p = H.predict_unit_pos(pv.u, pv.t, H.ping() + 0.08, 0, now) or Entity.GetAbsOrigin(pv.t)
		H.lock_cast(pv.u, idx, pv.ab, 0.20, now)
		if H.has_bit(Ability.GetBehavior(pv.ab), AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
			H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, pv.t, p, pv.u, pv.ab, false)
		else
			H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, p, pv.u, pv.ab, false)
		end
	end
end

function H.try_hurricane_vector(me, u, t, now)
	if not (ui.uc_hurricane and ui.uc_hurricane:Get()) or S.pending_vec then return false end
	local idx = H.idx(u)
	if H.unit_casting(u, idx, now) then return false end
	local ab = NPC.GetAbility(u, "enraged_wildkin_hurricane")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	if not H.can_target_spell(t, ab, true) or not NPC.IsHero(t) then return false end
	local up, tp, mp = Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(t), Entity.GetAbsOrigin(me)
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 500 end
	if NPC.GetCastRangeBonus then cr = cr + (H.try(NPC.GetCastRangeBonus, u) or 0) end
	local face_t = H.clamp((NPC.GetTimeToFacePosition and H.try(NPC.GetTimeToFacePosition, u, tp)) or 0.06, 0, 0.30)
	local pred = H.predict_unit_pos(u, t, 0.08 + H.ping() + face_t, 0, now)
	if H.dist2d(up, tp) > cr or H.dist2d(up, pred) > (cr - 10) then return false end
	if (S.cast_cd[idx .. ":hurr"] or 0) > now then return false end
	-- Pull enemy toward Chen / fountain direction
	local dest = H.extend2d(pred, (H.dist2d(pred, mp) > 150) and mp or H.fountain(S.team), 420)
	if not H.can_order() then return false end
	S.cast_cd[idx .. ":hurr"] = now + 2.5
	S.busy[idx] = true
	H.lock_cast(u, idx, ab, 0.28 + face_t, now)
	H.issue_unit(ORDER.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION, nil, dest, u, ab, false)
	S.pending_vec = { u = u, t = t, ab = ab, start_pos = pred, due_at = now + 0.075 }
	H.log("Wildwing Hurricane vector pull -> " .. (NPC.GetUnitName(t) or ""))
	return true
end

function H.try_satyr_purge(u, t, now)
	if not (ui.uc_purge and ui.uc_purge:Get()) then return false end
	local idx = H.idx(u)
	if H.unit_casting(u, idx, now) then return false end
	local ab = NPC.GetAbility(u, "satyr_trickster_purge")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	if (S.cast_cd[idx .. ":prg"] or 0) > now then return false end
	local up = Entity.GetAbsOrigin(u)
	if not up then return false end
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 350 end
	-- Priority 1: dispel dangerous buff on enemy hero (only while actively engaging a target)
	if t then
		for _, h in ipairs(Heroes.InRadius(up, cr + 100, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
			if H.can_target_spell(h, ab, true) and H.dist2d(up, Entity.GetAbsOrigin(h)) <= cr then
				for mod_name in pairs(K.DISPEL_ENEMY_MODS) do
					if NPC.HasModifier(h, mod_name) and H.can_order() then
						S.cast_cd[idx .. ":prg"] = now + 1.5
						S.busy[idx] = true
						H.lock_cast(u, idx, ab, 0.14, now)
						H.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, h, Entity.GetAbsOrigin(h), u, ab, false)
						return true
					end
				end
			end
		end
	end
	-- Priority 2: dispel debuff on allied hero
	for _, h in ipairs(Heroes.InRadius(up, cr + 100, S.team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if H.alive_npc(h) and H.dist2d(up, Entity.GetAbsOrigin(h)) <= cr then
			for mod_name in pairs(K.DISPEL_ALLY_MODS) do
				if NPC.HasModifier(h, mod_name) and H.can_order() then
					S.cast_cd[idx .. ":prg"] = now + 1.5
					S.busy[idx] = true
					H.lock_cast(u, idx, ab, 0.14, now)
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

function H.stance_mode()
	if not ui.uc_stance then return 0 end
	local v = ui.uc_stance:Get()
	if type(v) ~= "number" then return 0 end
	return v
end

function H.update_chen_motion(me, now)
	local mp = me and Entity.GetAbsOrigin(me) or nil
	if not mp then return end
	if not S.chen_prev_pos or now < (S.chen_vel_t or 0) or (now - (S.chen_vel_t or 0)) > 0.6 then
		S.chen_prev_pos = Vector(mp.x, mp.y, mp.z)
		S.chen_vel_x, S.chen_vel_y = 0, 0
		S.chen_vel_t = now
		return
	end
	local dt = now - (S.chen_vel_t or 0)
	if dt >= 0.05 then
		local rvx = (mp.x - S.chen_prev_pos.x) / dt
		local rvy = (mp.y - S.chen_prev_pos.y) / dt
		local spd = math.sqrt(rvx * rvx + rvy * rvy)
		if spd < 1000 then
			S.chen_vel_x = (S.chen_vel_x or 0) * 0.4 + rvx * 0.6
			S.chen_vel_y = (S.chen_vel_y or 0) * 0.4 + rvy * 0.6
		end
		S.chen_prev_pos = Vector(mp.x, mp.y, mp.z)
		S.chen_vel_t = now
	end
end

function H.prune_cc_claims(now)
	if not S.cc_claim then S.cc_claim = {}; return end
	for tid, rec in pairs(S.cc_claim) do
		if (not rec) or now >= (rec.until_t or 0) then
			S.cc_claim[tid] = nil
		end
	end
end

function H.cc_is_claimed(tid, by_uid, now)
	local rec = S.cc_claim and S.cc_claim[tid] or nil
	if not rec then return false end
	if now >= (rec.until_t or 0) then S.cc_claim[tid] = nil; return false end
	return rec.by ~= by_uid
end

function H.claim_cc(tid, by_uid, kind, dur, now)
	if not S.cc_claim then S.cc_claim = {} end
	if tid >= 0 then
		S.cc_claim[tid] = { until_t = now + math.max(0.45, dur or 0.9), by = by_uid, kind = kind }
	end
end

function H.unit_has_ready_cc(u, idx, now)
	if not H.alive_npc(u) or H.muted(u) then return false end
	local spells = H.unit_spells(u, idx, now)
	local mana = NPC.GetMana(u)
	for _, sp in ipairs(spells) do
		local d = K.DISABLE_KIND[sp.name]
		if (d == "stun" or d == "root") and (S.cast_cd[sp.key] or 0) <= now and Ability.IsCastable(sp.ab, mana) then
			return true
		end
	end
	return false
end

function H.short_target_name(t)
	if not t or not H.alive_npc(t) then return nil end
	local un = (NPC.GetUnitName and NPC.GetUnitName(t)) or ""
	if un == "" then return nil end
	if un:find("^npc_dota_hero_") then
		local s = un:gsub("^npc_dota_hero_", ""):gsub("_", " ")
		if s == "zuus" then s = "zeus"
		elseif s == "nevermore" then s = "sf"
		elseif s == "furion" then s = "np"
		elseif s == "rattletrap" then s = "clock"
		elseif s == "obsidian destroyer" then s = "od"
		elseif s == "skeleton king" then s = "wk"
		elseif s == "wisp" then s = "io"
		elseif s == "windrunner" then s = "wr"
		elseif s == "magnataur" then s = "magnus"
		elseif s == "shredder" then s = "timber"
		elseif s == "life stealer" then s = "ls"
		elseif s == "treant" then s = "treant"
		elseif s == "abyssal underlord" then s = "underlord"
		elseif s == "doom bringer" then s = "doom"
		end
		return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
	end
	if un:find("^npc_dota_neutral_") then return H.pretty_unit_name(un) end
	if un:find("tower") then return "Tower" end
	if un:find("fort") then return "Ancient" end
	if un:find("rax") or un:find("barracks") then return "Rax" end
	if un:find("roshan") then return "Roshan" end
	if un:find("creep") then return "Creep" end
	local s = un:gsub("^npc_dota_", ""):gsub("_", " ")
	return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

function H.find_diver_threat(me, now)
	H.update_chen_motion(me, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp or not Heroes or not Heroes.InRadius then return {}, nil, false, nil end
	local protect_rad = (ui.uc_protect_rad and ui.uc_protect_rad:Get()) or 750
	local fight_rad = (ui.uc_fight_rad and ui.uc_fight_rad:Get()) or 1100
	local scan_r = math.max(protect_rad + 200, fight_rad)
	local enemies = Heroes.InRadius(mp, scan_r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}
	local cvx, cvy = S.chen_vel_x or 0, S.chen_vel_y or 0
	local cspd = math.sqrt(cvx * cvx + cvy * cvy)
	local chen_hp = H.hp_pct(me)
	local cover_on = (not ui.uc_retreat_cover) or ui.uc_retreat_cover:Get()
	local is_retreat = false
	local pursuer, pursuer_d = nil, math.huge
	local threats = {}
	for _, h in ipairs(enemies) do
		if H.attackable(h) and not (NPC.IsIllusion and NPC.IsIllusion(h)) then
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local d = H.dist2d(mp, hp)
				local atk_t = NPC.GetAttackTarget and NPC.GetAttackTarget(h) or nil
				local atk_me = (atk_t ~= nil and H.same(atk_t, me))
				local chan = (NPC.IsChannellingAbility and NPC.IsChannellingAbility(h) == true) or false
				local stunned = (NPC.HasState and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_STUNNED) == true) or false
				local rooted = (NPC.HasState and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ROOTED) == true) or false
				local eh_pct = H.hp_pct(h)
				local ax, ay = H.norm2d(hp.x - mp.x, hp.y - mp.y)
				local away_dot = (cspd >= 90) and ((cvx / cspd) * ax + (cvy / cspd) * ay) or 0
				if cover_on and d <= (protect_rad + 180) and (chen_hp <= 55 or away_dot < -0.25 or (atk_me and cspd >= 70)) then
					is_retreat = true
					if d < pursuer_d then pursuer_d = d; pursuer = h end
				end
				local evx, evy = H.unit_velocity(h, now)
				local espd = math.sqrt(evx * evx + evy * evy)
				local toward_me = (espd >= 70) and ((evx / espd) * (-ax) + (evy / espd) * (-ay) > 0.35) or false
				local is_diver = (d <= protect_rad) and (atk_me or chan or d <= math.min(460, protect_rad) or (toward_me and d <= math.min(620, protect_rad)))
				local sc = math.max(0, 120 - d * 0.08)
				if atk_me then sc = sc + 70 end
				if chan then sc = sc + 55 end
				if is_diver then sc = sc + 55 end
				if toward_me then sc = sc + 25 end
				if eh_pct <= 35 then sc = sc + 25 end
				if stunned or rooted then sc = sc - 12 end
				threats[#threats + 1] = {
					unit = h,
					id = H.idx(h),
					pos = hp,
					dist = d,
					score = sc,
					is_diver = is_diver,
					atk_me = atk_me,
					chan = chan,
					stunned = stunned,
					rooted = rooted,
					hp_pct = eh_pct,
				}
			end
		end
	end
	table.sort(threats, function(a, b) return a.score > b.score end)
	local top_diver = nil
	for _, tr in ipairs(threats) do
		if tr.is_diver then top_diver = tr.unit; break end
	end
	return threats, top_diver, is_retreat, pursuer
end

function H.def_bodyblock_units(me, list, threat_u, max_n, now)
	if not (ui.uc_protect_block and ui.uc_protect_block:Get()) or not H.attackable(threat_u) then
		return {}, list
	end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(threat_u)
	if not mp or not tp then return {}, list end
	local d_mt = H.dist2d(mp, tp)
	if d_mt < 60 or d_mt > 950 then return {}, list end
	local nx, ny = H.norm2d(mp.x - tp.x, mp.y - tp.y)
	local cands = {}
	for _, u in ipairs(list) do
		local uid = H.idx(u)
		if uid >= 0 and H.alive_npc(u) and not H.unit_casting(u, uid, now)
			and not (NPC.IsStunned and NPC.IsStunned(u))
			and not (NPC.IsRooted and NPC.IsRooted(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up and H.dist2d(up, tp) <= 680 then
				local has_cc = H.unit_has_ready_cc(u, uid, now)
				local ar = (NPC.GetAttackRange and NPC.GetAttackRange(u)) or 150
				local sc = H.dist2d(up, tp) + (has_cc and 180 or 0) + ((ar <= 220) and -60 or 40)
				cands[#cands + 1] = { u = u, id = uid, sc = sc }
			end
		end
	end
	table.sort(cands, function(a, b) return a.sc < b.sc end)
	local used, attackers = {}, {}
	local tid = H.idx(threat_u)
	local take = math.min(max_n or 2, #cands)
	for i = 1, take do
		local c = cands[i]
		used[c.id] = true
		S.unit_target[c.id] = threat_u
		local off = (i == 1) and 0 or ((i % 2 == 0) and 0.55 or -0.55)
		local bx = math.cos(off) * nx - math.sin(off) * ny
		local by = math.sin(off) * nx + math.cos(off) * ny
		local dist_blk = H.clamp(d_mt * 0.40, 72, 130)
		local dst = Vector(tp.x + bx * dist_blk, tp.y + by * dist_blk, tp.z)
		if H.is_walkable(dst) then
			local rec = S.def_block_sent and S.def_block_sent[c.id] or nil
			if (not rec) or (now - (rec.t or 0)) >= 0.35 or (rec.pos and H.dist2d(rec.pos, dst) > 45) then
				if not S.def_block_sent then S.def_block_sent = {} end
				S.def_block_sent[c.id] = { t = now, pos = dst }
				H.order_one(c.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, dst, "defblk" .. tid .. "_" .. H.cell(dst), 0.38)
			end
		end
	end
	for _, u in ipairs(list) do
		if not used[H.idx(u)] then attackers[#attackers + 1] = u end
	end
	return used, attackers
end

function H.cast_creep_spells(me, list, t, now, farm_only, stance_ctx)
	if not (ui.uc_spells and ui.uc_spells:Get()) or now < S.spell_t then return end
	S.spell_t = now + 0.08
	if (now - S.last_cast_t) < (ui.uc_spells_gap and ui.uc_spells_gap:Get() or 0.35) then return end
	if not farm_only then H.prune_cc_claims(now) end
	local smart_cc = (not farm_only) and (H.stance_mode() ~= 3) and (not ui.uc_smart_cc or ui.uc_smart_cc:Get())
	local is_retreat = stance_ctx and stance_ctx.is_retreat == true
	local threats = stance_ctx and stance_ctx.threats or nil
	local threat_map = nil
	if threats and #threats > 0 then
		threat_map = {}
		for _, tr in ipairs(threats) do threat_map[tr.id] = tr end
	end
	local has_threat = (t ~= nil) or (threats ~= nil and #threats > 0)
	local is_hero = t ~= nil and H.alive_npc(t) and Entity.IsHero(t)
	local enemy_on = ui.uc_spells_enemy and ui.uc_spells_enemy:Get()
	local ally_on = ui.uc_spells_ally and ui.uc_spells_ally:Get()
	local best = nil
	local function try_enemy(u, idx, sp, is_cc_sp, eh)
		if not eh or not H.attackable(eh) then return nil end
		local eid = H.idx(eh)
		local tr_info = threat_map and threat_map[eid] or nil
		local is_chan = (tr_info and tr_info.chan) or (NPC.IsChannellingAbility and NPC.IsChannellingAbility(eh) == true) or false
		if smart_cc and is_cc_sp and (not is_chan) and H.cc_is_claimed(eid, idx, now) then
			return nil
		end
		local k2, ct2, cp2, ex2 = H.eval_creep_spell(u, sp, eh, now, farm_only, false)
		if not k2 then return nil end
		local sc = sp.score
		if smart_cc and Entity.IsHero(eh) then
			local stunned = (tr_info and tr_info.stunned) or (NPC.HasState and NPC.HasState(eh, Enum.ModifierState.MODIFIER_STATE_STUNNED) == true)
			local rooted = (tr_info and tr_info.rooted) or (NPC.HasState and NPC.HasState(eh, Enum.ModifierState.MODIFIER_STATE_ROOTED) == true)
			if is_cc_sp then
				if is_chan then sc = sc + 55 end
				if tr_info and tr_info.is_diver then sc = sc + 45 end
				if tr_info and tr_info.atk_me then sc = sc + 20 end
				if is_retreat then sc = sc + 35 end
				if not stunned and not rooted then sc = sc + 25 end
			else
				if stunned or rooted then sc = sc + 28 end
				if H.hp_pct(eh) <= 45 then sc = sc + 22 end
			end
			if t and H.same(eh, t) and (not is_cc_sp) then sc = sc + 12 end
		end
		if (not best) or sc > best.score then
			return { k = k2, ct = ct2, cp = cp2, ex = ex2, tgt = eh, sc = sc }
		end
		return nil
	end
	for _, u in ipairs(list) do
		local idx = H.idx(u)
		if H.alive_npc(u) and not H.muted(u) and not H.unit_casting(u, idx, now) then
			if (not farm_only) and is_hero then
				if H.try_hurricane_vector(me, u, t, now) then return end
			end
			if (not farm_only) and H.try_satyr_purge(u, t, now) then return end
			H.try_harpy_vision(u, is_hero, now)
			local spells = H.unit_spells(u, idx, now)
			local upos, mana = Entity.GetAbsOrigin(u), NPC.GetMana(u)
			local ally, nearby_heroes = nil, nil
			for _, sp in ipairs(spells) do
				if farm_only and not K.FARM_SPELLS[sp.name] then goto cont_sp end
				if sp.name == "dark_troll_warlord_raise_dead" and (not (ui.uc_skeletons and ui.uc_skeletons:Get()) or (not t and not farm_only)) then goto cont_sp end
				if (S.cast_cd[sp.key] or 0) <= now and Ability.IsCastable(sp.ab, mana) then
					local cr = (sp.cr and sp.cr > 0) and sp.cr or (ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420)
					local dk = K.DISABLE_KIND[sp.name]
					local is_cc_sp = (dk == "stun" or dk == "root")
					local kind, ct, cpos, lock_ex, eval_tgt, eff_score
					if sp.team == TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
						if ally_on and H.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
							if ally == nil then ally = H.wounded_ally(u, upos, cr) or false end
							if ally and H.dist2d(upos, Entity.GetAbsOrigin(ally)) <= cr then
								kind, ct, cpos, lock_ex, eval_tgt = ORDER.DOTA_UNIT_ORDER_CAST_TARGET, ally, Entity.GetAbsOrigin(ally), 0.14, ally
								eff_score = sp.score + ((is_retreat and H.same(ally, me)) and 35 or 0)
							end
						end
					elseif enemy_on and has_threat then
						local picked = nil
						if t then
							picked = try_enemy(u, idx, sp, is_cc_sp, t)
						end
						if (not picked) and (not farm_only) and threats and #threats > 0 then
							for _, tr in ipairs(threats) do
								if (not t) or (not H.same(tr.unit, t)) then
									local res = try_enemy(u, idx, sp, is_cc_sp, tr.unit)
									if res and ((not picked) or res.sc > picked.sc) then picked = res end
								end
							end
						elseif (not picked) and (not farm_only) and Heroes and Heroes.InRadius then
							if nearby_heroes == nil then
								local scan_r = math.max(cr, 500) + 160
								nearby_heroes = Heroes.InRadius(upos, scan_r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}
								table.sort(nearby_heroes, function(a, b)
									return (Entity.GetHealth(a) / math.max(1, Entity.GetMaxHealth(a)))
										< (Entity.GetHealth(b) / math.max(1, Entity.GetMaxHealth(b)))
								end)
							end
							for _, eh in ipairs(nearby_heroes) do
								if (not t) or (not H.same(eh, t)) then
									local res = try_enemy(u, idx, sp, is_cc_sp, eh)
									if res then picked = res; break end
								end
							end
						end
						if picked then
							kind, ct, cpos, lock_ex, eval_tgt, eff_score = picked.k, picked.ct, picked.cp, picked.ex, picked.tgt, picked.sc
						end
					end
					if kind and ((not best) or (eff_score or sp.score) > best.score) then
						best = { u = u, idx = idx, sp = sp, kind = kind, t = ct, eval_tgt = eval_tgt, pos = cpos, score = eff_score or sp.score, lock_ex = lock_ex, farm_only = farm_only, dk = dk }
					end
				end
				::cont_sp::
			end
		end
	end
	if best and H.can_order() then
		local spec = H.creep_spell_spec(best.sp)
		local cp = (Ability.GetCastPoint and H.try(Ability.GetCastPoint, best.sp.ab)) or spec.cp or 0.35
		local face_ex = (best.lock_ex and best.lock_ex > 0.14) and (best.lock_ex - 0.14) or 0
		S.cast_cd[best.sp.key] = now + 1.0
		S.last_cast_t = now
		S.busy[best.idx] = true
		if best.eval_tgt and best.sp.team ~= TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY and spec.kind ~= "summon" then
			if smart_cc and (best.dk == "stun" or best.dk == "root") then
				H.claim_cc(H.idx(best.eval_tgt), best.idx, best.dk, cp + face_ex + 0.90, now)
			end
			S.active_casts[best.idx] = {
				u = best.u,
				ab = best.sp.ab,
				sp = best.sp,
				tgt = best.eval_tgt,
				pos = best.pos,
				origin = Entity.GetAbsOrigin(best.u),
				start_at = now,
				cast_end = now + cp + face_ex,
				farm_only = best.farm_only,
			}
		end
		H.lock_cast(best.u, best.idx, best.sp.ab, best.lock_ex or 0.14, now)
		H.issue_unit(best.kind, best.t, best.pos, best.u, best.sp.ab, false)
	end
end

function H.enemy_team(team)
	local t = team or S.team
	return (t == Enum.TeamNum.TEAM_RADIANT) and Enum.TeamNum.TEAM_DIRE or Enum.TeamNum.TEAM_RADIANT
end

function H.ensure_team(me)
	local t = (me and Entity.GetTeamNum and Entity.GetTeamNum(me)) or S.team
	if t == Enum.TeamNum.TEAM_RADIANT or t == Enum.TeamNum.TEAM_DIRE then
		if S.wave_team ~= t then
			S.team = t
			S.wave_team = t
			S.goal_cache = {}
			S.wave_cache = {}
			S.wave_cache_t = 0
		end
	end
	return S.team
end

function H.lane_key_of(pos)
	if not pos then return "mid" end
	-- Symmetric for both Radiant and Dire on Dota 2 diagonal map
	local diff = pos.y - pos.x
	if diff >= 2600 then return "top" end
	if diff <= -2600 then return "bot" end
	return "mid"
end

function H.lane_next_wp(team, lk, from_pos, to_pos)
	local pts = K.LANE_PTS and K.LANE_PTS[lk]
	if (not pts) or (#pts < 2) or (not from_pos) or (not to_pos) then return to_pos, 0 end
	if H.dist2d(from_pos, to_pos) <= 1350 then return to_pos, 0 end
	local best_s, best_t, best_d = 1, 0, math.huge
	local to_s, to_t, to_d = 1, 0, math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local abx, aby = b.x - a.x, b.y - a.y
		local ab2 = abx * abx + aby * aby
		if ab2 > 1 then
			local tf = H.clamp(((from_pos.x - a.x) * abx + (from_pos.y - a.y) * aby) / ab2, 0, 1)
			local pfx, pfy = a.x + abx * tf, a.y + aby * tf
			local df = (from_pos.x - pfx) * (from_pos.x - pfx) + (from_pos.y - pfy) * (from_pos.y - pfy)
			if df < best_d then best_d = df; best_s = i; best_t = tf end
			local tt = H.clamp(((to_pos.x - a.x) * abx + (to_pos.y - a.y) * aby) / ab2, 0, 1)
			local ptx, pty = a.x + abx * tt, a.y + aby * tt
			local dt = (to_pos.x - ptx) * (to_pos.x - ptx) + (to_pos.y - pty) * (to_pos.y - pty)
			if dt < to_d then to_d = dt; to_s = i; to_t = tt end
		end
	end
	-- Off the lane road (> 850u): walk straight onto the nearest point on the lane road first
	if best_d > 722500 then
		local a, b = pts[best_s], pts[best_s + 1]
		return Vector(a.x + (b.x - a.x) * best_t, a.y + (b.y - a.y) * best_t, a.z + (b.z - a.z) * best_t), best_s
	end
	local pf = best_s + best_t
	local pt = to_s + to_t
	if math.abs(pt - pf) < 0.05 or to_s == best_s then
		return to_pos, 0
	end
	if pt > pf then
		local nxt = (best_t > 0.85 and (best_s + 2) <= #pts) and (best_s + 2) or (best_s + 1)
		return pts[nxt], nxt
	else
		local prv = (best_t < 0.15 and (best_s - 1) >= 1) and (best_s - 1) or best_s
		return pts[prv], prv
	end
end

function H.refresh_wave_cache(me, now)
	local team = H.ensure_team(me)
	if S.wave_cache_t > 0 and now < S.wave_cache_t then return S.wave_cache end
	S.wave_cache_t = now + 0.35
	local own_f = H.fountain(team)
	local by_lane = { top = {}, mid = {}, bot = {} }
	local furthest = { top = nil, mid = nil, bot = nil }
	local furthest_d = { top = -1, mid = -1, bot = -1 }
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and Entity.IsSameTeam(u, me) and NPC.IsLaneCreep and NPC.IsLaneCreep(u)
			and not (NPC.IsNeutral and NPC.IsNeutral(u))
			and not (NPC.IsSummoned and NPC.IsSummoned(u))
			and not (NPC.IsIllusion and NPC.IsIllusion(u)) then
			local p = Entity.GetAbsOrigin(u)
			if p then
				local lk = H.lane_key_of(p)
				local d_f = H.dist2d(p, own_f)
				local bucket = by_lane[lk]
				bucket[#bucket + 1] = { u = u, p = p, d_f = d_f }
				if d_f > furthest_d[lk] then
					furthest_d[lk] = d_f
					furthest[lk] = p
				end
			end
		end
	end
	local out = {}
	for _, lk in ipairs({ "top", "mid", "bot" }) do
		local fp = furthest[lk]
		if fp then
			local sx, sy, sz, cnt = 0, 0, 0, 0
			for _, it in ipairs(by_lane[lk]) do
				if H.dist2d(it.p, fp) <= 750 then
					sx, sy, sz, cnt = sx + it.p.x, sy + it.p.y, sz + (it.p.z or 128), cnt + 1
				end
			end
			local center = (cnt > 0) and Vector(sx / cnt, sy / cnt, sz / cnt) or fp
			-- Position controlled creeps slightly behind the front allied wave toward own fountain
			local escort = H.extend2d(fp, own_f, 260)
			if not H.is_walkable(escort) then
				escort = H.clamp_traversable(fp, escort)
			end
			out[lk] = { front = fp, center = center, escort = escort, count = cnt, d_from_own = furthest_d[lk] }
		end
	end
	S.wave_cache = out
	return out
end

function H.lane_goal_for(me, lane_key)
	local now = H.now()
	local team = H.ensure_team(me)
	local c = S.goal_cache[lane_key]
	if c and c.team == team and now < c.t and ((not c.unit) or H.alive_npc(c.unit)) then return c.unit, c.pos end
	local gr = R.goal_ranks
	if not gr then gr = {}; R.goal_ranks = gr end
	local rk_key = tostring(team) .. ":" .. tostring(lane_key)
	local rank = gr[rk_key]
	if not rank then
		local names = K.GOALS[team] and K.GOALS[team][lane_key]
		if not names then return nil, nil end
		rank = {}
		for i, nm in ipairs(names) do rank[nm] = i end
		gr[rk_key] = rank
	end
	local best, br = nil, nil
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and NPC.IsStructure(u) and not Entity.IsSameTeam(u, me) then
			local r = rank[NPC.GetUnitName(u) or ""]
			if r and (not br or r < br) then best, br = u, r end
		end
	end
	local pos = best and Entity.GetAbsOrigin(best) or nil
	S.goal_cache[lane_key] = { team = team, t = now + 2.0, unit = best, pos = pos }
	return best, pos
end

function H.pick_lane(me, pos, mode_idx)
	if mode_idx == 2 then return "top"
	elseif mode_idx == 3 then return "mid"
	elseif mode_idx == 4 then return "bot" end
	local team = H.ensure_team(me)
	local waves = H.refresh_wave_cache(me, H.now())
	if mode_idx == 1 then -- most pushed / weakest vulnerable tower (prefer open fort/T4, avoid locked/backdoored)
		local best_k, best_sc = "mid", -1e9
		for _, lk in ipairs({ "top", "mid", "bot" }) do
			local tw = H.lane_goal_for(me, lk)
			if tw and H.alive_npc(tw) then
				local tnm = NPC.GetUnitName(tw) or ""
				local inv = NPC.HasState and (NPC.HasState(tw, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) == true) or false
				local bd = NPC.HasModifier(tw, "modifier_backdoor_protection_active") or NPC.HasModifier(tw, "modifier_backdoor_protection_in_base")
				local hp_r = Entity.GetHealth(tw) / math.max(1, Entity.GetMaxHealth(tw))
				local w = waves and waves[lk]
				local w_bonus = w and math.min(450, (w.d_from_own or 0) * 0.04) or 0
				local base_bonus = 0
				if not inv then
					if tnm:find("fort", 1, true) then base_bonus = 1200
					elseif tnm:find("tower4", 1, true) then base_bonus = 800
					elseif tnm:find("tower3", 1, true) then base_bonus = 350 end
				end
				local sc = (inv and -900 or 0) + (bd and -500 or 0) + base_bonus + (1.0 - hp_r) * 1000 + w_bonus
				if sc > best_sc then best_sc = sc; best_k = lk end
			end
		end
		return best_k
	end
	-- mode_idx == 0 (nearest lane): classify by map side/diagonal so creeps on your half stay on their own lane!
	local own_f = H.fountain(team)
	if pos and H.dist2d(pos, own_f) >= 2400 then
		return H.lane_key_of(pos)
	end
	local best_k, bd = "mid", math.huge
	for _, lk in ipairs({ "top", "mid", "bot" }) do
		local w = waves and waves[lk]
		local ref = (w and w.front) or select(2, H.lane_goal_for(me, lk))
		if ref then
			local d = H.dist2d(pos, ref)
			if d < bd then bd = d; best_k = lk end
		end
	end
	return best_k
end

function H.special_target_prio(u)
	if not u then return 0 end
	local nm = NPC.GetUnitName(u) or ""
	if nm == "" then return 0 end
	local p = K.SPECIAL_TARGETS[nm]
	if p then return p end
	if nm:find("%d$") then
		local base = nm:match("^(.-)_?%d+$")
		if base and K.SPECIAL_TARGETS[base] then return K.SPECIAL_TARGETS[base] end
	end
	return 0
end

function H.is_walkable(pt)
	if not pt then return false end
	if not GridNav or type(GridNav.IsTraversable) ~= "function" then return true end
	local ok, v = pcall(GridNav.IsTraversable, pt)
	return (not ok) or (v == true)
end

function H.danger_score(pos, now)
	if not pos then return 0 end
	local score = 0
	for id, tr in pairs(S.enemies or {}) do
		if tr.alive and tr.vis and tr.pos and not tr.invuln and not tr.out then
			local d = H.dist2d(pos, tr.pos)
			if d < 1450 then
				score = score + (1 - d / 1450) * 1.6
			end
		elseif tr.alive then
			local mem = S.enemy_mem[id]
			if mem and mem.pos then
				local age = now - (mem.at or now)
				if age >= 0 and age < 18 then
					local reach = 900 + age * math.min(mem.speed or 320, 360) * 0.7
					local d = H.dist2d(pos, mem.pos)
					if d < reach then
						local wt = math.max(0.22, 1 - age / 24)
						score = score + (1 - d / reach) * wt
					end
				end
			end
		end
	end
	for _, tp in pairs(S.tp_arrivals or {}) do
		if tp and tp.pos and now <= (tp.until_t or 0) then
			local d = H.dist2d(pos, tp.pos)
			if d < 1500 then score = score + (1 - d / 1500) * 1.2 end
		end
	end
	-- Enemy-side risk grows when enemies are missing from the map
	if S.threat_state == "DARK" or S.threat_state == "RISK" then
		local own_f = H.fountain(S.team)
		local en_f = H.fountain((S.team == Enum.TeamNum.TEAM_RADIANT) and Enum.TeamNum.TEAM_DIRE or Enum.TeamNum.TEAM_RADIANT)
		local d_own = H.dist2d(pos, own_f)
		local d_en = H.dist2d(pos, en_f)
		local depth = d_own / math.max(1, d_own + d_en)
		if depth > 0.52 then
			score = score + (depth - 0.52) * ((S.threat_state == "DARK") and 1.35 or 0.7)
		end
	end
	return score
end

function H.should_flee(u, now, enter_hp, exit_hp, threat_rad)
	local idx = H.idx(u)
	local hp = H.hp_pct(u)
	local up = Entity.GetAbsOrigin(u)
	local st = S.flee_st[idx]
	local en_cnt = threat_rad and H.count_enemies(up, threat_rad) or 0
	if st and st.active then
		if hp >= exit_hp and en_cnt == 0 and now >= (st.until_t or 0) then
			S.flee_st[idx] = nil
			return false
		end
		return true
	end
	if hp <= enter_hp or (threat_rad and en_cnt > 0) then
		S.flee_st[idx] = { active = true, until_t = now + 1.8 }
		return true
	end
	return false
end

function H.tower_tanked(me, tw, min_creeps, rad_opt)
	if not tw or not H.alive_npc(tw) then return true end
	local hp_r = Entity.GetHealth(tw) / math.max(1, Entity.GetMaxHealth(tw))
	if hp_r < 0.18 then return true end
	local team = H.ensure_team(me)
	local tp = Entity.GetAbsOrigin(tw)
	if not tp then return true end
	local need = min_creeps or 2
	local rad = rad_opt or 710
	local lane_creeps = 0
	for _, n in ipairs(NPCs.InRadius(tp, rad, team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if H.alive_npc(n) and NPC.IsLaneCreep and NPC.IsLaneCreep(n)
			and not (NPC.IsSummoned and NPC.IsSummoned(n))
			and not (NPC.IsIllusion and NPC.IsIllusion(n)) then
			lane_creeps = lane_creeps + 1
			if lane_creeps >= need then return true end
		end
	end
	return false
end

function H.push_units(me, list, now, lane_override, force_cmd)
	local r = 980
	local pack_t = nil
	local team = H.ensure_team(me)
	local own_f = H.fountain(team)
	local en_f = H.fountain(H.enemy_team(team))
	local waves = H.refresh_wave_cache(me, now)
	local mp = Entity.GetAbsOrigin(me)
	local chen_r = (NPC.GetAttackRange and NPC.GetAttackRange(me)) or 650
	local chen_dmg = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(me)) or 55
	local forced_lk = (lane_override and lane_override ~= "max") and lane_override or nil
	local claims = S.unit_claims
	local tank_cache = {}
	for _, u in ipairs(list) do
		local up = Entity.GetAbsOrigin(u)
		if up and H.should_flee(u, now, 18, 42, nil) then
			if H.dist2d(up, own_f) > 350 then
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "pflee", 1.2, nil, true)
			end
		elseif up then
			local uid_p = H.idx(u)
			local is_max = (lane_override == "max")
			local lk = forced_lk
			if not lk then
				if not is_max then
					if not S.unit_lane then S.unit_lane = {} end
					lk = S.unit_lane[uid_p]
					if not lk then
						lk = H.pick_lane(me, up, 0)
						if uid_p >= 0 then S.unit_lane[uid_p] = lk end
					end
				else
					lk = H.pick_lane(me, up, 1)
				end
			end
			local g_unit, g_pos = H.lane_goal_for(me, lk)
			-- Inside enemy base, always prioritize any vulnerable nearby Ancient (fort) or T4 as lane goal,
			-- and pick the highest-priority vulnerable building along the path (fort > T1-T3 > rax > T4 > other, skip fountain)
			local near_fort, near_fort_d = nil, 2201
			local near_t4, near_t4_d = nil, 1601
			local best_st, best_st_pos, best_st_sc, best_st_tag = nil, nil, -1e9, nil
			for _, st in ipairs(NPCs.InRadius(up, 2200, team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
				if H.alive_npc(st) and NPC.IsStructure(st) and not NPC.HasState(st, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
					local snm = NPC.GetUnitName(st) or ""
					if not snm:find("fountain", 1, true) then
						local sp = Entity.GetAbsOrigin(st)
						if sp then
							local sd = H.dist2d(up, sp)
							local st_sc, st_tag = nil, nil
							if snm:find("fort", 1, true) then
								if sd < near_fort_d then near_fort, near_fort_d = st, sd end
								if sd <= 1750 then st_sc, st_tag = 4200 - sd * 0.3, "pfort" end
							elseif snm:find("tower4", 1, true) then
								if sd < near_t4_d then near_t4, near_t4_d = st, sd end
								if sd <= 1650 then st_sc, st_tag = 3650 - sd * 0.35, "pt4" end
							elseif snm:find("tower", 1, true) then
								if sd <= 1150 then st_sc, st_tag = 4000 - sd * 0.4, "ptw" end
							elseif snm:find("rax", 1, true) or snm:find("barracks", 1, true) then
								if sd <= 1200 then
									st_sc = (snm:find("melee", 1, true) and 3850 or 3800) - sd * 0.4
									st_tag = "prax" .. H.idx(st)
								end
							elseif sd <= 950 then
								st_sc, st_tag = 1200 - sd * 0.5, "pbld" .. H.idx(st)
							end
							if st_sc and st_sc > best_st_sc then
								best_st, best_st_pos, best_st_sc, best_st_tag = st, sp, st_sc, st_tag
							end
						end
					end
				end
			end
			if near_fort then
				g_unit, g_pos = near_fort, Entity.GetAbsOrigin(near_fort)
			elseif near_t4 then
				g_unit, g_pos = near_t4, Entity.GetAbsOrigin(near_t4)
			end
			if not g_pos then g_pos = en_f end
			local tw_alive = (g_unit and H.alive_npc(g_unit))
			local g_name = tw_alive and (NPC.GetUnitName(g_unit) or "") or ""
			local is_fort_or_t4 = (g_name:find("fort", 1, true) ~= nil) or (g_name:find("tower4", 1, true) ~= nil)
			local is_base_push = (not tw_alive)
				or (g_name:find("tower3", 1, true) ~= nil)
				or is_fort_or_t4
			local tw_safe = (not tw_alive) or is_base_push or is_max
			if not tw_safe then
				local gid = H.idx(g_unit)
				local cached_tk = tank_cache[gid]
				if cached_tk == nil then
					cached_tk = H.tower_tanked(me, g_unit, 2, 710)
					if gid >= 0 then tank_cache[gid] = cached_tk end
				end
				tw_safe = cached_tk
			end
			local d_tw = H.dist2d(up, g_pos)
			local g_invuln = tw_alive and NPC.HasState(g_unit, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			local fort_focus = tw_alive and is_fort_or_t4 and (not g_invuln) and d_tw <= 1750
			local wave = waves and waves[lk]
			local near_wave = wave and (H.dist2d(up, wave.front) <= 920)
			local low_hp_solo = (not is_max) and (not is_base_push) and tw_alive and (not tw_safe) and (not near_wave) and (H.hp_pct(u) < 60)
			-- In Push (not Max), only step back from an untanked T1/T2 if actually low HP and without an allied wave
			if low_hp_solo and d_tw <= 780 then
				local wait_pt = H.extend2d(g_pos, own_f, 940)
				H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "pback" .. H.cell(wait_pt), 0.9, nil, true)
			else
				local u_dmg = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(u)) or 40
				local best, best_sc = nil, -1e9
				for _, n in ipairs(NPCs.InRadius(up, r, team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
					if H.attackable(n) and not NPC.IsStructure(n) and not NPC.IsCourier(n) and not (NPC.IsNeutral and NPC.IsNeutral(n)) then
						local sp = H.special_target_prio(n)
						local is_ward = NPC.IsWard and NPC.IsWard(n)
						if sp > 0 or not is_ward then
							local np = Entity.GetAbsOrigin(n)
							local d = H.dist2d(up, np)
							local in_danger_tw = low_hp_solo and (H.dist2d(np, g_pos) <= 780)
							-- Push toward enemy tower/T3/T4/Ancient continuously; only protect low-HP solo creeps under T1/T2
							if (not in_danger_tw) and (is_base_push or is_max or near_wave or sp > 0 or d <= 720) then
								local nid = H.idx(n)
								local hp = Entity.GetHealth(n)
								local rem = hp - (claims[nid] or 0)
								if sp > 0 or rem > 0 or #list == 1 then
									local sc = 0
									if sp > 0 then
										sc = 4000 + sp * 400 - d * 0.5
									elseif NPC.IsHero(n) then
										sc = 900 - d * 0.6 - hp * 0.25
									else
										local protect_cs = (H.dist2d(mp, np) <= chen_r + 140) and (hp <= chen_dmg * 1.15)
										if protect_cs and rem <= chen_dmg then
											sc = -500
										else
											sc = 600 - math.max(0, rem) * 0.45 - d * 0.35
										end
									end
									if sc > best_sc then best_sc = sc; best = n end
								end
							end
						end
					end
				end
				-- Only escort a wave if it is ahead of us AND has not already passed an alive target tower
				local wave_between = wave and wave.escort and (H.dist2d(wave.escort, own_f) < H.dist2d(g_pos, own_f) - 80)
				local wave_ahead = wave_between and (H.dist2d(wave.escort, g_pos) + 180 < d_tw)
				if best_st and (not low_hp_solo) and (not best or (not NPC.IsHero(best) and H.special_target_prio(best) == 0)) then
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, best_st_pos, best_st_tag, 1.4, best_st, force_cmd)
				elseif fort_focus and (not best or (not NPC.IsHero(best) and H.special_target_prio(best) == 0)) then
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, g_name:find("fort", 1, true) and "pfort" or "pt4", 1.4, g_unit, force_cmd)
				elseif best and best_sc > 0 then
					pack_t = pack_t or best
					local bid = H.idx(best)
					claims[bid] = (claims[bid] or 0) + u_dmg
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(best), "p" .. bid, 1.0, best, force_cmd)
				elseif is_base_push and ((not wave_ahead) or (tw_alive and d_tw <= (is_fort_or_t4 and 1800 or (r + 140))) or ((not tw_alive) and H.dist2d(up, en_f) <= 2600)) then
					-- At T3/T4/Ancient (or wave is behind us): follow the lane straight forward, never turn back to fountain!
					if tw_alive and (not g_invuln) and d_tw <= (is_fort_or_t4 and 1650 or r) then
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, g_name:find("fort", 1, true) and "pfort" or "ptw", 1.5, g_unit, force_cmd)
					else
						local push_goal = tw_alive and g_pos or en_f
						if H.dist2d(up, push_goal) > 250 then
							local wp, wpi = H.lane_next_wp(team, lk, up, push_goal)
							H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, force_cmd)
						end
					end
				elseif tw_alive and d_tw <= r + 140 then
					if not low_hp_solo then
						if (not g_invuln) and d_tw <= r then
							H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, "ptw", 1.8, g_unit, force_cmd)
						else
							H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, g_pos, "pm" .. lk, 1.4, nil, force_cmd)
						end
					else
						local wait_pt = H.extend2d(g_pos, own_f, 940)
						if H.dist2d(up, wait_pt) > 130 then
							H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "pwait" .. H.cell(wait_pt), 1.2, nil, force_cmd)
						else
							H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, wait_pt, "phold" .. lk, 3.5, nil, false)
						end
					end
				elseif wave_between then
					local d_w = H.dist2d(up, wave.escort)
					if d_w > 340 then
						local wp, wpi = H.lane_next_wp(team, lk, up, wave.escort)
						local kind = (d_w <= 950 and near_wave and not low_hp_solo) and ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE or ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION
						H.order_one(u, kind, wp, "pwv" .. lk .. wpi, 1.1, nil, force_cmd)
					elseif d_w > 140 then
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wave.escort, "pwv" .. lk, 1.1, nil, force_cmd)
					else
						local wp, wpi = H.lane_next_wp(team, lk, up, g_pos or en_f)
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, false)
					end
				else
					-- No wave behind this tower (or Max mode): follow lane waypoints toward the wave/tower/Ancient!
					local wp, wpi = H.lane_next_wp(team, lk, up, g_pos or en_f)
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, force_cmd)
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
		local base_ang = math.pi + ((slot - 0.5) / K.SLOTS - 0.5) * math.pi * 1.4
		local p = H.turned(pos, dx, dy, base_ang, r)
		if not H.is_walkable(p) then
			for _, off in ipairs({ 0.35, -0.35, 0.7, -0.7, 1.05, -1.05 }) do
				local cand = H.turned(pos, dx, dy, base_ang + off, r)
				if H.is_walkable(cand) then p = cand; break end
			end
		end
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
	for _, n in ipairs(NPCs.InRadius(camp.pos, 600, S.team, Enum.TeamType.TEAM_ENEMY, false, false) or {}) do
		if H.alive_npc(n) and (NPC.IsNeutral and NPC.IsNeutral(n)) and not (NPC.IsRoshan and NPC.IsRoshan(n)) then
			local np = Entity.GetAbsOrigin(n)
			if (not camp.box) or H.in_camp_box(np, camp.box, 140) or H.dist2d(np, camp.pos) <= 440 then
				res[#res + 1] = n
			end
		end
	end
	return res
end

function H.camp_own_side(c)
	if not c or not c.pos then return false end
	local is_dire = ((c.pos.x + c.pos.y) >= 0)
	if S.team == Enum.TeamNum.TEAM_DIRE then return is_dire end
	if S.team == Enum.TeamNum.TEAM_RADIANT then return not is_dire end
	return true
end

function H.is_small_farm_camp(c)
	if not c or (c.tier ~= 0) then return false end
	if not H.camp_own_side(c) then return false end
	return true
end

function H.pick_camp(pos, used, for_farm, cur_min, now)
	H.load_camps()
	local t_now = now or H.now()
	local best, bsc = nil, math.huge
	for _, c in ipairs(S.camps) do
		if not used[c.id] then
			if for_farm then
				if S.camp_cleared[c.id] == cur_min then goto next_c end
				if not H.is_small_farm_camp(c) then goto next_c end
			end
			local d = H.dist2d(pos, c.pos)
			local dng = H.danger_score(c.pos, t_now)
			if dng > 0.35 then d = d + dng * 3200 end
			if d < bsc then bsc = d; best = c end
		end
		::next_c::
	end
	return best
end

-- ============================================================================
-- Auto-Stacker Route Engine
-- ============================================================================
do
	local E, N = Entity, NPC
	local pos_fn, id_fn = E.GetAbsOrigin, E.GetIndex
	local min, max, abs = math.min, math.max, math.abs
	local unpack_fn = table.unpack or unpack

	-- Spawn XY, staging XY, exit XY, alternate staging XY (28 camps)
	local routes = {
		{ 1921.59, -3974.81, 1426.32, -4167.83, 473.13, -3960.54, 1234.8, -3861.02 },
		{ 4352.0, 48.0, 3926.01, -376.35, 4438.34, -1666.22, 4557.28, -649.22 },
		{ 3978.44, -5026.53, 4489.93, -5147.33, 5358.75, -4991.29, 4723.07, -4612.91 },
		{ -3910.78, 4829.34, -4343.84, 4925.75, -5229.85, 4904.53, -4976.09, 4815.36 },
		{ -4012.75, 991.66, -3736.77, 635.46, -2753.05, -302.65, -3766.93, 171.61 },
		{ 2016.0, 7896.0, 1590.02, 7725.67, 1146.1, 7198.84, 1787.72, 7380.78 },
		{ 8429.66, 1262.81, 8128.24, 1173.09, 6941.65, 438.87, 8025.37, 1736.64 },
		{ 3392.0, -1408.0, 3781.39, -874.15, 4838.34, -1888.44, 4199.49, -767.48 },
		{ -720.0, -7696.0, -533.09, -8012.67, 95.75, -8597.17, -520.72, -8572.51 },
		{ 1224.0, 4176.0, 751.47, 4113.04, -92.12, 3991.9, 451.88, 4467.42 },
		{ -2880.0, 7376.0, -3406.45, 7704.48, -4006.18, 7028.19, -3277.74, 8216.75 },
		{ -8313.31, -552.91, -7841.39, -703.17, -6471.52, -2185.89, -8142.88, -1164.14 },
		{ -4208.0, 8336.0, -4079.94, 7809.08, -4011.14, 7059.32, -4748.38, 7948.44 },
		{ -2415.0, -8402.0, -1916.97, -8399.64, -735.05, -8492.93, -2154.7, -7881.36 },
		{ 7928.0, -120.0, 8393.43, -126.8, 8719.88, -1410.81, 8589.03, -960.36 },
		{ 2768.0, -8336.0, 2894.54, -7906.96, 3365.49, -7220.2, 2304.95, -7710.16 },
		{ -1983.0, -4815.0, -1570.82, -4773.3, -739.87, -4790.86, -1723.87, -5294.94 },
		{ 336.0, 7696.0, 657.47, 7325.84, 1268.18, 7003.09, 908.32, 7693.81 },
		{ -5014.62, -96.0, -4498.68, 72.77, -2742.21, -38.57, -4038.36, -14.17 },
		{ 1064.0, 2580.0, 1263.06, 2959.86, 1789.92, 3854.78, 1784.04, 3119.6 },
		{ -4823.88, 3914.78, -5242.08, 4282.27, -6041.13, 5112.79, -5153.08, 4624.02 },
		{ -852.0, 4940.0, -838.75, 4506.84, -865.79, 3278.52, -279.21, 4089.07 },
		{ -8023.0, -1838.0, -7615.07, -1541.57, -6527.31, -669.67, -8264.24, -1187.86 },
		{ 186.0, -5197.16, 297.39, -4658.47, 288.11, -3413.49, -303.8, -5045.9 },
		{ -1453.75, -3356.22, -1164.52, -3740.0, 252.0, -3457.59, -1443.97, -4236.46 },
		{ 4416.0, -8432.0, 4155.08, -7883.85, 3657.93, -7127.89, 4931.08, -8035.1 },
		{ 4649.25, -3698.84, 4380.87, -4261.12, 2486.53, -5408.68, 4499.13, -4531.69 },
		{ -2595.53, 3850.06, -2539.14, 4206.5, -2631.73, 5303.1, -2348.41, 4546.47 },
	}
	for n, r in ipairs(routes) do
		r.index = n
	end

	-- Radiant (14) vs Dire (14) side map for the 28 camps
	local CAMP_SIDE = {
		[1] = "rad", [3] = "rad", [5] = "rad", [9] = "rad", [12] = "rad", [14] = "rad", [16] = "rad",
		[17] = "rad", [19] = "rad", [23] = "rad", [24] = "rad", [25] = "rad", [26] = "rad", [27] = "rad",
		[2] = "dire", [4] = "dire", [6] = "dire", [7] = "dire", [8] = "dire", [10] = "dire", [11] = "dire",
		[13] = "dire", [15] = "dire", [18] = "dire", [20] = "dire", [21] = "dire", [22] = "dire", [28] = "dire",
	}

	local function camp_side(c)
		if c and c.slot and CAMP_SIDE[c.slot] then return CAMP_SIDE[c.slot] end
		if c and c.mid then return ((c.mid.x + c.mid.y) >= 0) and "dire" or "rad" end
		return nil
	end

	-- Ordered camp slots, shared waiting point, pull point, optional hide point (10 double-stack pairs)
	local pairsOfCamps = {
		{ 19, 5, -4403.469, 237.132, -2756.203, -301.943, -4097.347, -98.537 },
		{ 2, 8, 3914.106, -376.987, 4841.638, -1882.631, 4200.971, -764.32 },
		{ 20, 10, 1352.944, 3019.541, 2387.403, 3208.588, 1774.424, 3118.138 },
		{ 25, 17, -1542.084, -3942.563, -574.249, -4795.243 },
		{ 11, 13, -3409.462, 7699.142, -4027.702, 6671.548, -3392.113, 8117.595 },
		{ 22, 28, -1412.061, 4559.597, -2667.371, 5248.141, -1522.495, 4059.963 },
		{ 24, 1, 822.369, -4793.953, 1903.716, -5169.03, 743.956, -4115.359 },
		{ 7, 15, 8066.772, 639.686, 8752.472, -136.538, 7691.012, 1198.092 },
		{ 12, 23, -7724.414, -859.326, -6668.527, -768.329, -8252.435, -1240.797 },
		{ 21, 4, -4697.332, 4856.483, -5436.599, 4947.293, -4824.864, 5256.221 },
	}

	local function read(fn, ...)
		if not fn then return nil end
		local ok, v = pcall(fn, ...)
		if ok then return v end
		return nil
	end

	local function finite(n)
		return type(n) == "number" and n > -math.huge and n < math.huge
	end

	local function report(e)
		H.log("[STK] " .. tostring(e))
	end

	local function ground(x, y, z)
		local gz = z or 0
		if World and type(World.GetGroundZ) == "function" then
			local ok, v = pcall(World.GetGroundZ, x, y)
			if ok and type(v) == "number" then gz = v end
		end
		return Vector(x, y, gz)
	end

	local function clock()
		local now = (GameRules and GameRules.GetDOTATime) and (GameRules.GetDOTATime(false, true) or 0) or H.now()
		if GameRules and GameRules.GetGameStartTime and GameRules.GetGameTime then
			local start = GameRules.GetGameStartTime()
			if start and start > 0 then
				local elapsed = GameRules.GetGameTime() - start
				if abs(now - elapsed) < 1.1 then return elapsed end
			end
		end
		return now
	end

	local function dist(a, b)
		if not a or not b then return math.huge end
		local dx, dy = a.x - b.x, a.y - b.y
		return math.sqrt(dx * dx + dy * dy)
	end

	local function same(a, b)
		if not a or not b then return false end
		if a == b then return true end
		local ok1, i = pcall(id_fn, a)
		local ok2, k = pcall(id_fn, b)
		return ok1 and ok2 and i ~= nil and i == k
	end

	local function inside(c, p, pad)
		if not c or not p then return false end
		local m = pad or 0
		return p.x >= c.lo.x - m and p.x <= c.hi.x + m and p.y >= c.lo.y - m and p.y <= c.hi.y + m
	end

	-- Clip the segment against an expanded spawn rectangle (including corners).
	local function crosses(a, b, c, pad)
		local low, high = 0, 1
		local m = pad or 0
		local function axis(x, d, lo, hi)
			if abs(d) < 0.001 then return x >= lo and x <= hi end
			local l, r = (lo - x) / d, (hi - x) / d
			low, high = max(low, min(l, r)), min(high, max(l, r))
			return low <= high
		end
		return axis(a.x, b.x - a.x, c.lo.x - m, c.hi.x + m)
			and axis(a.y, b.y - a.y, c.lo.y - m, c.hi.y + m)
	end

	local function clearCamps(a, b, own, pad)
		local p = pad or 125
		for _, c in ipairs(STK.camps) do
			if c.key ~= own and crosses(a, b, c, p) then return false end
		end
		return true
	end

	local function routeFor(c)
		local best, d = nil, 230
		for _, r in ipairs(routes) do
			local p = { x = r[1], y = r[2] }
			local delta = min(dist(p, c.spawn), dist(p, c.mid))
			if delta < d and inside(c, p, 100) then best, d = r, delta end
		end
		return best
	end

	local function step(a, b, len, angle)
		local d = max(1, dist(a, b))
		local x, y = (b.x - a.x) / d, (b.y - a.y) / d
		if d == 1 then x, y = 1, 0 end
		local cs, sn = math.cos(angle or 0), math.sin(angle or 0)
		return ground(a.x + len * (x * cs - y * sn), a.y + len * (y * cs + x * sn), a.z)
	end

	local function near(p, list, r)
		local best
		for _, v in ipairs(list) do
			local d = dist(p, v.p)
			if d < r then best, r = v, d end
		end
		return best, r
	end

	local function range(u)
		return (read(N.GetAttackRange, u) or 0) + (read(N.GetAttackRangeBonus, u) or 0)
	end

	local function atk_reach(u)
		local tr = (N.GetTrueAttackRange and read(N.GetTrueAttackRange, u)) or 0
		if tr and tr > 0 then return tr end
		return range(u)
	end

	local function safe(a, b, avoid)
		if not a or not b then return false end
		local dx, dy = b.x - a.x, b.y - a.y
		local len2 = max(1, dx * dx + dy * dy)
		local function clear(v, r)
			local k = min(1, max(0, ((v.p.x - a.x) * dx + (v.p.y - a.y) * dy) / len2))
			local d = dist(a, v.p)
			if d <= r then return dist(b, v.p) > d and k == 0 end
			local ex, ey = a.x + k * dx - v.p.x, a.y + k * dy - v.p.y
			return (ex * ex + ey * ey) > (r * r)
		end
		for _, v in ipairs(STK.towers) do
			if not clear(v, v.r) then return false end
		end
		if avoid and ((not ui.stk_avoid_enemies) or ui.stk_avoid_enemies:Get() == true) then
			for _, v in ipairs(STK.foes) do
				if not clear(v, 850) then return false end
			end
		end
		return true
	end

	local function isTrav(a, b)
		if not (GridNav and type(GridNav.IsTraversableFromTo) == "function") then return true end
		local ok, v = pcall(GridNav.IsTraversableFromTo, a, b, false)
		return (ok and v == true)
	end

	local function corridor(a, b, own, pad)
		return clearCamps(a, b, own, pad) and safe(a, b, true) and isTrav(a, b)
	end

	local function pathPoints(a, b)
		if not (GridNav and type(GridNav.BuildPath) == "function") then return nil end
		local ok, pts = pcall(GridNav.BuildPath, a, b, false)
		if not ok or type(pts) ~= "table" then return nil end
		if type(pts[1]) == "table" and not pts[1].x then return pts[1] end
		return pts
	end

	local function pathLen(a, b)
		if not safe(a, b, true) then return nil end
		if isTrav(a, b) then return dist(a, b) end
		if not (GridNav and type(GridNav.BuildPath) == "function") then return nil end
		local points = pathPoints(a, b)
		if not points or #points == 0 then return nil end
		local len, prev = 0, a
		for _, q in ipairs(points) do
			if not safe(prev, q, true) then return nil end
			len, prev = len + dist(prev, q), q
		end
		if dist(prev, b) < 155 and safe(prev, b, true) then return len + dist(prev, b) end
		return nil
	end

	local function walk(a, b, key, pad)
		if corridor(a, b, key, pad) then return dist(a, b) end
		if not (GridNav and type(GridNav.BuildPath) == "function") then return nil end
		local points = pathPoints(a, b)
		if not points or #points == 0 then return nil end
		local prev, len = a, 0
		for _, p in ipairs(points) do
			if not clearCamps(prev, p, key, pad) or not safe(prev, p, true) then return nil end
			len, prev = len + dist(prev, p), p
		end
		if dist(prev, b) < 120 and corridor(prev, b, key, pad) and len < dist(a, b) * 1.5 + 100 then
			return len + dist(prev, b)
		end
		return nil
	end

	-- Estimate travel to the spawn-box boundary along the neutral's walkable polyline.
	local function travel(c, a, b, pad)
		local pts
		if not isTrav(a, b) then
			if not (GridNav and type(GridNav.BuildPath) == "function") then return nil, nil end
			pts = pathPoints(a, b)
			if not pts or #pts == 0 or dist(pts[#pts], b) > 160 then return nil, nil end
		end
		local length, edge, prev = 0, nil, a
		local npts = pts and #pts or 0
		for i = 1, npts + 1 do
			local p = (pts and pts[i]) or b
			if not clearCamps(prev, p, c.key, 90) then return nil, nil end
			local len = dist(prev, p)
			if not edge and not inside(c, p, pad) then
				local function cut(x, dx, lo, hi)
					if abs(dx) < 0.001 then return math.huge end
					return ((dx > 0 and hi + pad or lo - pad) - x) / dx
				end
				local f = min(cut(prev.x, p.x - prev.x, c.lo.x, c.hi.x), cut(prev.y, p.y - prev.y, c.lo.y, c.hi.y))
				edge = length + len * max(0, min(1, f))
			end
			length, prev = length + len, p
		end
		return edge, length
	end

	local function maxStacks()
		return math.min(5, (ui.stk_max_stacks and ui.stk_max_stacks:Get()) or 4)
	end

	-- Camp.GetKnownStackCount is 0-based (extra stacks made: 0=1 pack, 1=2 packs, 3=4 packs)
	local function campPacks(c)
		if not c or c.clear then return 0 end
		return (c.count and c.count > 0) and (c.count + 1) or 0
	end

	local function campStacks(c)
		if not c then return 0 end
		local tracked = STK.camp_stacks[c.number]
		if tracked ~= nil then return tracked end
		return campPacks(c)
	end

	local function campFull(c)
		if not c then return false end
		return campStacks(c) >= maxStacks()
	end

	local function arcPoint(c, start_pt, dest_pt, speed, rem_t)
		if not c or not start_pt or not dest_pt then return nil end
		local d = max(1, dist(start_pt, dest_pt))
		if d < 320 then return nil end
		local dx, dy = (dest_pt.x - start_pt.x) / d, (dest_pt.y - start_pt.y) / d
		local nx, ny = -dy, dx
		local mx = start_pt.x + (dest_pt.x - start_pt.x) * 0.36
		local my = start_pt.y + (dest_pt.y - start_pt.y) * 0.36
		for _, sign in ipairs({ 1, -1 }) do
			local pt = ground(mx + nx * 115 * sign, my + ny * 115 * sign, start_pt.z)
			local total_len = dist(start_pt, pt) + dist(pt, dest_pt)
			local time_ok = (not speed or not rem_t) or (total_len / max(150, speed) <= rem_t - 1.25)
			if time_ok and total_len <= d + 120 and not inside(c, pt, 20)
				and clearCamps(start_pt, pt, c.key, 95) and clearCamps(pt, dest_pt, c.key, 95)
				and corridor(start_pt, pt, c.key, 95) and corridor(pt, dest_pt, c.key, 95) then
				return pt
			end
		end
		return nil
	end

	local function mirrorUnit(s)
		if not s then return end
		local j = s.job
		if not j then
			S.unit_camp[s.k] = nil
			S.stack_st[s.k] = nil
			STK.tasks[s.k] = nil
			return
		end
		local c = j.c
		local ph = (j.flee or j.strike) and "drag" or (j.shot and "aggro") or "stage"
		local cur_st = campStacks(c)
		local cap = maxStacks()
		local base_txt = s.text or ("СТАК " .. (j.tag or ""))
		S.unit_camp[s.k] = {
			id = c.number,
			pos = c.mid,
			tier = 1,
			box = { min_x = c.lo.x, min_y = c.lo.y, max_x = c.hi.x, max_y = c.hi.y },
			stand_pos = j.wait,
			pull_pos = j.out,
			via_pos = ((not j.arc_done) and j.arc_pt) or j.via,
			second_pos = j.second and j.second.c and j.second.c.mid or nil,
			corners = c.corners,
			tag = j.tag,
		}
		S.stack_st[s.k] = {
			camp_id = c.number,
			min = math.floor((j.minute or STK.t or 0) / 60),
			phase = ph,
			text = base_txt,
			cur_st = cur_st,
			cap = cap,
			solver = j.solver,
			impact = j.impact,
			earliest = j.earliest,
			latest = j.latest,
			trig_sec = j.impact and (j.impact % 60) or nil,
			next_st = j.next_st or min(cap, cur_st + 1),
		}
		STK.tasks[s.k] = j
	end

	local function discard(s)
		if not s then return end
		local booked = STK.booked
		if s.job then
			local other = (s.job.second and s.job.second.c and s.job.second.c.key) or s.job.previous
			if other and booked[other] == s.k then booked[other] = nil end
			if s.job.c and booked[s.job.c.key] == s.k then booked[s.job.c.key] = nil end
		end
		s.job, s.pending, s.text, s.order = nil, nil, nil, nil
		s.detour_key, s.detour_wp, s.detour_until, s.detour_check_at = nil, nil, nil, nil
		s.detour_skip, s.detour_target = nil, nil
		s.lock, s.ready, s.sent, s.search = -1, -1, -5, nil
		S.unit_camp[s.k] = nil
		S.stack_st[s.k] = nil
		STK.tasks[s.k] = nil
	end

	local function release(s, delay)
		if not s then return end
		local j = s.job
		if not j then return end
		if delay and j.c then
			STK.skip[j.c.key] = max(STK.skip[j.c.key] or 0, STK.t + delay)
		end
		discard(s)
		STK.brainTick = STK.t
	end

	local function ping()
		if NetChannel and NetChannel.GetLatency and Enum.Flow and Enum.Flow.FLOW_OUTGOING then
			local v = read(NetChannel.GetLatency, Enum.Flow.FLOW_OUTGOING)
			if type(v) == "number" then return min(0.3, max(0, v)) end
		end
		return H.ping()
	end

	local function anim(u)
		local point = N.GetAttackAnimationTime and read(N.GetAttackAnimationTime, u)
		if not point or point <= 0 then point = read(N.GetAttackAnimPoint, u) end
		if not point or point <= 0 then point = read(N.GetAttackAnimationPoint, u) end
		return max(0.04, point or 0.35)
	end

	local function wind(s, v)
		local face = (N.GetTimeToFacePosition and read(N.GetTimeToFacePosition, s.u, v.p)) or 0.1
		return anim(s.u) + min(0.45, max(0, face)) + ping() + 0.025
	end

	local function flight(s, d)
		if s.melee then return 0 end
		local speed = read(N.GetAttackProjectileSpeed, s.u) or 0
		return d / (speed > 0 and speed or 900)
	end

	local function label(s, l)
		s.text = l
	end

	local function validHandle(u, k)
		if not u or read(id_fn, u) ~= k or not read(E.IsAlive, u) then return false end
		local current = E.Get and read(E.Get, k) or nil
		return not current or (same(current, u) and read(N.GetUnitName, current) == read(N.GetUnitName, u))
	end

	local function unavailable(u)
		if read(N.IsStunned, u) or (N.IsChannellingAbility and read(N.IsChannellingAbility, u)) then return true end
		if N.HasState and STK.cache.blockers then
			for _, st in ipairs(STK.cache.blockers) do
				if read(N.HasState, u, st) then return true end
			end
		end
		return (N.IsRooted and read(N.IsRooted, u)) or (N.IsDisarmed and read(N.IsDisarmed, u)) or false
	end

	local function sendOrder(s, kind, target, q, tag, hold_sec, force)
		if not s or not validHandle(s.u, s.k) then return false end
		local byMap = (kind == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE)
		local sendTarget = byMap and nil or target
		local sendPos = q or Vector(0, 0, 0)
		local ok = H.order_one(s.u, kind, sendPos, tag, hold_sec or 0.45, sendTarget, force == true)
		if ok then
			s.sent = STK.t
			if q then s.progress = STK.t end
			if s.job and not s.job.sentAt then
				s.job.sentAt = STK.t
				s.job.depart = STK.t
			end
		end
		return ok
	end

	local function hold(s, l, force)
		label(s, l)
		local t = STK.t
		local auto_atk = (read(N.IsAttacking, s.u) == true) or (N.GetAttackTarget and read(N.GetAttackTarget, s.u) ~= nil)
		local cancel_atk = auto_atk and (t - (s.sent or -5) >= 0.18)
		if (s.order ~= "hold" or cancel_atk) and (force or cancel_atk or (t >= s.lock and t - s.sent >= 0.15)) then
			local ord = ORDER.DOTA_UNIT_ORDER_STOP or ORDER.DOTA_UNIT_ORDER_HOLD_POSITION
			if sendOrder(s, ord, nil, Vector(0, 0, 0), "stkstop" .. (s.job and s.job.c.number or 0), cancel_atk and 0.18 or 0.75, force or cancel_atk or (s.order ~= "hold")) then
				s.order = "hold"
			end
		end
	end

	-- Route smoothly around neutral camp spawn boxes (zero jitter / no false edge stops)
	local function avoidCampDetour(s, target, own_key, avoid_enemies)
		if not s or not s.p or not target or not STK.camps or #STK.camps == 0 then
			return target
		end
		local t = STK.t or clock()
		-- Reset detour loop memory when moving to a significantly different target
		if (not s.detour_target) or dist(s.detour_target, target) > 220 then
			s.detour_target = target
			s.detour_skip = nil
			s.detour_wp, s.detour_key, s.detour_until = nil, nil, nil
		end
		-- Hold active corner waypoint smoothly until reached or expired
		if s.detour_wp then
			if dist(s.p, s.detour_wp) <= 95 then
				if s.detour_key then
					s.detour_skip = s.detour_skip or {}
					local rec = s.detour_skip[s.detour_key]
					if (not rec) or t >= (rec.until_t or 0) then
						rec = { cnt = 0, until_t = t + 8.0 }
						s.detour_skip[s.detour_key] = rec
					end
					rec.cnt = rec.cnt + 1
					rec.until_t = t + 8.0
				end
				s.detour_wp, s.detour_key, s.detour_until = nil, nil, nil
				s.detour_check_at = nil
			elseif t < (s.detour_until or 0) and safe(s.p, s.detour_wp, avoid_enemies) then
				return s.detour_wp
			else
				s.detour_wp, s.detour_key, s.detour_until = nil, nil, nil
			end
		end
		-- Throttle GridNav path scans to avoid thrashing every tick
		if s.detour_check_at and t < s.detour_check_at then
			return s.detour_wp or target
		end
		s.detour_check_at = t + 0.35

		local function firstCross(a, b)
			local pts = (dist(a, b) > 160) and pathPoints(a, b) or nil
			local legs = {}
			if pts and #pts > 0 then
				local prev = a
				for _, p in ipairs(pts) do
					legs[#legs + 1] = { prev, p }
					prev = p
				end
				if dist(prev, b) > 25 then legs[#legs + 1] = { prev, b } end
			else
				legs[1] = { a, b }
			end
			for _, leg in ipairs(legs) do
				local p1, p2 = leg[1], leg[2]
				local best_c, best_d = nil, math.huge
				for _, c in ipairs(STK.camps) do
					local sk = s.detour_skip and s.detour_skip[c.key]
					local bypassed = sk and t < (sk.until_t or 0) and (sk.cnt or 0) >= 2
					if (not bypassed) and (not c.clear) and (not own_key or c.key ~= own_key) and (not inside(c, target, 40)) then
						if crosses(p1, p2, c, 35) then
							local cd = dist(p1, c.mid)
							if cd < best_d then best_c, best_d = c, cd end
						end
					end
				end
				if best_c then return best_c end
			end
			return nil
		end

		local blk = firstCross(s.p, target)
		if not blk then
			s.detour_key, s.detour_wp, s.detour_until = nil, nil, nil
			return target
		end

		-- Strictly inside the box: exit straight past the nearest edge
		if inside(blk, s.p, 0) then
			local m = 145
			local exits = {
				ground(blk.lo.x - m, s.p.y, s.p.z),
				ground(blk.hi.x + m, s.p.y, s.p.z),
				ground(s.p.x, blk.lo.y - m, s.p.z),
				ground(s.p.x, blk.hi.y + m, s.p.z),
			}
			local best, score = nil, math.huge
			for _, ex in ipairs(exits) do
				if safe(s.p, ex, avoid_enemies) and isTrav(s.p, ex) then
					local sc = dist(s.p, ex) * 1.5 + dist(ex, target) * 0.5
					if sc < score then best, score = ex, sc end
				end
			end
			if best then
				s.detour_key, s.detour_wp, s.detour_until = blk.key, best, t + 1.5
				return best
			end
			return target
		end

		local pm = 145
		local cur_d = dist(s.p, target)
		local corners = {
			ground(blk.lo.x - pm, blk.lo.y - pm, s.p.z),
			ground(blk.lo.x - pm, blk.hi.y + pm, s.p.z),
			ground(blk.hi.x + pm, blk.lo.y - pm, s.p.z),
			ground(blk.hi.x + pm, blk.hi.y + pm, s.p.z),
		}
		local best, score = nil, math.huge
		for pass = 1, 2 do
			for _, wp in ipairs(corners) do
				local d_wp_t = dist(wp, target)
				if dist(s.p, wp) > 100 and d_wp_t <= (cur_d + 600) and safe(s.p, wp, avoid_enemies) and (not crosses(s.p, wp, blk, 25)) then
					local ok_path = (pass == 1) and isTrav(s.p, wp) or (pathLen(s.p, wp) ~= nil)
					if ok_path then
						local sc = dist(s.p, wp) + d_wp_t
						if not clearCamps(s.p, wp, own_key, 35) then sc = sc + 500 end
						if not crosses(wp, target, blk, 35) then sc = sc - 300 end
						if sc < score then best, score = wp, sc end
					end
				end
			end
			if best then break end
		end
		if best then
			s.detour_key, s.detour_wp, s.detour_until = blk.key, best, t + 3.5
			return best
		end
		s.detour_key, s.detour_wp, s.detour_until = nil, nil, nil
		return target
	end

	local function move(s, q, l, avoid, force, avoid_camps, own_key)
		if not q then
			return hold(s, "ПАУЗА", false)
		end
		if avoid_camps then
			q = avoidCampDetour(s, q, own_key, avoid)
		end
		if not safe(s.p, q, avoid) then
			return hold(s, "ПАУЗА", false)
		end
		label(s, l)
		local t = STK.t
		local force_now = (force == true)
		if (not force_now) and (t < s.lock or t - s.sent < (s.job and 0.14 or 0.25)) then return end
		if (not force_now) and s.order == "move" and s.dest then
			local pre_pull = s.job and (not s.job.flee) and (not s.job.shot) and (t < (s.job.minute or 0) - 9.5)
			if pre_pull and t - s.sent < 0.90 and dist(q, s.dest) < 120 then return end
			if t - s.sent < 0.42 and dist(q, s.dest) < (s.job and 65 or 240) then return end
			if dist(q, s.dest) < (s.job and 32 or 95) then
				local elapsed = t - s.sent
				if elapsed < 0.55 then return end
				local left = dist(s.p, s.dest)
				if left < (s.moveLeft or math.huge) - 35 then
					s.moveLeft, s.progress = left, t
				end
				if t - (s.progress or t) < 0.55 and dist(q, s.dest) < 35 then return end
			end
		end
		local tag = (s.job and s.job.flee and "stkdrag" or "stkmov") .. (s.job and s.job.c.number or 0)
		local ok = sendOrder(s, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, q, tag, 0.45, force_now or s.order ~= "move")
		if ok then
			s.moveLeft, s.progress = dist(s.p, q), t
			s.order, s.dest = "move", q
		end
	end

	local function hit(s, v, l)
		local t = STK.t
		if t < s.ready or t < s.lock or not safe(s.p, v.p, false) then return false end
		label(s, l)
		local lib = XHelpers and XHelpers.XNPC
		local useMap = false
		if lib and ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE and
			((s.job and (s.job.tries or 0) > 0) or (Humanizer and read(Humanizer.IsSafeTarget, v.u) == false)) then
			local radius = read(lib.GetAttackAcquisitionRange, lib, s.u)
			local predicted = radius and read(lib.RGetAutoAttackTarget, lib, s.p, STK.team, radius, read(N.GetHullRadius, s.u) or 24, nil)
			useMap = same(predicted, v.u) and s.job and inside(s.job.c, v.p, 55)
		end
		local ok
		if useMap then
			ok = sendOrder(s, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, v.u, v.p, "stkhit" .. s.job.c.number, 0.35, true)
		else
			ok = sendOrder(s, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, v.u, v.p, "stkhit" .. s.job.c.number, 0.35, true)
		end
		if not ok then return false end
		s.order = "hit"
		s.lock = t + wind(s, v)
		s.ready = t + max(0.35, (N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, s.u, false)) or 1.4)
		if not s.melee then
			local grace = 0.55
			s.pending = { target = v.k, at = t, period = s.ready - t, point = anim(s.u), timeout = s.lock + grace }
			s.lock = s.pending.timeout
		else
			s.pending = nil
		end
		return true
	end

	local function scanCamps()
		local t = STK.t
		if t < STK.refresh then return end
		STK.refresh = t + 3
		local cache = STK.cache
		local previous = cache.camps or {}
		local camps = {}
		local new_map = {}

		local function addCamp(u, managed)
			local b = managed and u.box or (not managed and Camp and Camp.GetCampBox and read(Camp.GetCampBox, u))
			local origin = managed and ((u.position and read(u.position, u)) or u.position_) or (not managed and read(pos_fn, u))
			if origin and b and b.min and b.max then
				local a, z = b.min, b.max
				local x1, x2 = min(a.x, z.x), max(a.x, z.x)
				local y1, y2 = min(a.y, z.y), max(a.y, z.y)
				if x1 <= 0 and x2 >= 0 and y1 <= 0 and y2 >= 0 and
					(abs(origin.x) > x2 - x1 + 500 or abs(origin.y) > y2 - y1 + 500) then
					x1, x2, y1, y2 = x1 + origin.x, x2 + origin.x, y1 + origin.y, y2 + origin.y
				end
				local mid = ground((x1 + x2) * 0.5, (y1 + y2) * 0.5, origin.z)
				local c = {
					lo = ground(x1, y1, origin.z),
					hi = ground(x2, y2, origin.z),
					mid = mid,
					spawn = ground(origin.x, origin.y, origin.z),
					key = string.format("%.0f %.0f", mid.x, mid.y),
					clear = false,
					count = 0,
				}
				if managed then
					c.clear = (u.is_farmed and read(u.is_farmed, u)) or (u.is_farmed_ == true) or false
				elseif Camp then
					c.clear = (Camp.IsKnownClear and read(Camp.IsKnownClear, u)) or false
					local raw_cnt = Camp.GetKnownStackCount and read(Camp.GetKnownStackCount, u)
					if type(raw_cnt) == "number" then
						c.count = raw_cnt
						c.has_count = true
					else
						c.count = 0
						c.has_count = false
					end
				end
				c.epoch = math.floor(t / 60)
				c.p = inside(c, c.spawn, 0) and c.spawn or mid
				c.route = routeFor(c)
				c.corners = { Vector(x1, y1, mid.z), Vector(x1, y2, mid.z), Vector(x2, y2, mid.z), Vector(x2, y1, mid.z) }
				if x2 > x1 and y2 > y1 and not new_map[c.key] then
					camps[#camps + 1] = c
					new_map[c.key] = c
				end
			end
		end

		local function collect(list, managed)
			for _, u in pairs(list or {}) do
				local ok, e = pcall(addCamp, u, managed)
				if not ok then report(e) end
			end
		end

		collect(Camps and read(Camps.GetAll), false)
		local jcm = (_G and _G.JungleCampsManager) or JungleCampsManager
		if #camps < #routes and type(jcm) == "table" then
			collect(jcm.camps, true)
		end

		-- Geometry is static for this match. A partial enumeration is not a despawn.
		for key, c in pairs(previous) do
			if not new_map[key] then
				if c.epoch ~= math.floor(t / 60) then c.clear, c.count = false, 0 end
				new_map[key] = c
				camps[#camps + 1] = c
				STK.refresh = min(STK.refresh, t + 0.6)
			end
		end

		if #camps == 0 then STK.refresh = t + 0.5 end
		table.sort(camps, function(a, b) return a.key < b.key end)
		local used = {}
		cache.ids = cache.ids or {}
		for _, c in ipairs(camps) do
			c.slot = nil
			if c.route and not used[c.route.index] then
				c.slot = c.route.index
				used[c.slot] = true
			end
			if not c.slot then
				if not cache.ids[c.key] then
					cache.nextId = (cache.nextId or #routes) + 1
					cache.ids[c.key] = cache.nextId
				end
			end
			c.number = c.slot or cache.ids[c.key]
			c.tag = string.format("#%02d", c.number)
			local locked = t < ((STK.camp_lock_until and STK.camp_lock_until[c.number]) or 0)
			local c_packs = campPacks(c)
			if c.clear then
				STK.camp_stacks[c.number] = 0
				if STK.camp_lock_until then STK.camp_lock_until[c.number] = nil end
				if STK.camp_fails then STK.camp_fails[c.key] = nil end
			elseif c_packs > 0 then
				if locked then
					STK.camp_stacks[c.number] = max(STK.camp_stacks[c.number] or 0, c_packs)
				else
					STK.camp_stacks[c.number] = c_packs
				end
			elseif STK.camp_stacks[c.number] == nil then
				STK.camp_stacks[c.number] = 0
			end
		end
		table.sort(camps, function(a, b) return a.number < b.number end)
		STK.camps = camps
		cache.camps = new_map
		if STK.apply_side_defaults then STK.apply_side_defaults(false) end
	end

	local function getMob(c, p)
		local best, d = nil, math.huge
		for _, v in ipairs(STK.neutrals) do
			if inside(c, v.p, 85) then
				local delta = dist(p, v.p)
				if delta < d then best, d = v, delta end
			end
		end
		return best, d
	end

	local function scanEnv(stack_list, force_ids)
		local t = STK.t
		local cache = STK.cache
		local team = STK.team
		local foes, towers, neutrals = {}, {}, {}
		local new_hist = {}
		local live = {}

		if not cache.blockers then
			cache.blockers = {}
			for _, key in ipairs({ "ROOTED", "STUNNED", "DISARMED", "COMMAND_RESTRICTED", "IGNORING_MOVE_AND_ATTACK_ORDERS", "IGNORING_MOVE_ORDERS", "OUT_OF_GAME" }) do
				local ok, st = pcall(function() return Enum.ModifierState and Enum.ModifierState["MODIFIER_STATE_" .. key] end)
				if ok and st then cache.blockers[#cache.blockers + 1] = st end
			end
		end

		-- Build controlled-unit state list strictly from Chen Pro's stack_list
		local units = {}
		for _, u in ipairs(stack_list or {}) do
			if H.alive_npc(u) then
				local k = id_fn(u)
				local name = (read(N.GetUnitName, u) or ""):lower()
				local s = STK.states[k]
				if not s or s.name ~= name then
					s = { k = k, name = name, sent = -5, ready = -1, lock = -1, flee_sent = false, camp_fails = {}, skip_camps = {} }
				else
					s.camp_fails = s.camp_fails or {}
					s.skip_camps = s.skip_camps or {}
				end
				s.u = u
				s.p = pos_fn(u)
				s.melee = not (read(N.IsRanged, u) == true)
				local speed = read(N.GetMoveSpeed, u) or 0
				s.speed = speed > 0 and speed or 300
				local reach = atk_reach(u)
				s.r = reach > 0 and reach or (s.melee and 130 or 450)
				s.life = E.GetHealth(u) / max(1, E.GetMaxHealth(u) or 1)
				s.ttl = math.huge
				if force_ids and force_ids[k] then s.force_move = true end
				local hp_lim = (s.job and (s.job.shot or s.job.flee)) and 0.08 or (s.melee and 0.22 or 0.16)
				s.reason = (s.life < hp_lim and "МАЛО HP") or (unavailable(u) and "КОНТРОЛЬ") or nil
				s.free = not s.reason
				live[k] = s
				units[#units + 1] = s
			end
		end

		-- Clean up booked camps for units no longer in stack mode
		for k, old in pairs(STK.states) do
			if not live[k] then discard(old) end
		end
		STK.states = live
		table.sort(units, function(a, b) return a.k < b.k end)

		-- Refresh enemies / towers / neutrals (faster near spawn minute)
		local sec = t % 60
		local fresh = not cache.entities or t >= (cache.scanAt or -100) or not E.Get
		if fresh then
			cache.scanAt = t + (sec >= 44 and 0.18 or 0.40)
			cache.entities = {}
			local function add(u)
				if not u then return end
				local k = read(id_fn, u)
				if not k or cache.entities[k] or not read(E.IsAlive, u) then return end
				local side = read(E.GetTeamNum, u)
				if side == team or read(E.IsDormant, u) then return end
				if not (read(N.IsTower, u) or read(E.IsHero, u) or side == 4 or read(N.IsNeutral, u)) then return end
				cache.entities[k] = u
			end
			for _, u in pairs(read(NPCs.GetAll) or {}) do
				pcall(add, u)
			end
			if E.Get then
				for k in pairs(STK.history) do
					local u = read(E.Get, k)
					if u and not cache.entities[k] and read(E.IsAlive, u) and not read(E.IsDormant, u)
						and read(N.IsVisible, u) and read(E.GetTeamNum, u) ~= team then
						cache.entities[k] = u
					end
				end
			end
			local jcm = (_G and _G.JungleCampsManager) or JungleCampsManager
			if type(jcm) == "table" and type(jcm.camps) == "table" then
				for _, managed in pairs(jcm.camps) do
					for _, entry in pairs(managed.creeps_alive or {}) do
						local u = entry.ref
						local k = u and read(id_fn, u)
						if k and not cache.entities[k] and read(E.IsAlive, u) and not read(E.IsDormant, u)
							and read(N.IsVisible, u) then
							cache.entities[k] = u
						end
					end
				end
			end
		end

		local function inspect(k, handle)
			local u = handle
			if E.Get then
				local cur = read(E.Get, k)
				if cur then u = cur end
			end
			if not u or not read(E.IsAlive, u) or read(E.IsDormant, u) then return end
			local side = read(E.GetTeamNum, u)
			if side == team then return end
			if read(N.IsTower, u) then
				towers[#towers + 1] = { p = pos_fn(u), r = max(810, range(u) + 115) }
			elseif read(N.IsVisible, u) and not read(N.IsWaitingToSpawn, u) then
				local v = { u = u, k = k, p = pos_fn(u), hp = read(E.GetHealth, u) or 0 }
				if read(E.IsHero, u) then
					foes[#foes + 1] = v
				elseif (side == 4 or read(N.IsNeutral, u)) and not read(N.IsBoss, u)
					and (read(N.IsCreep, u) or (read(N.GetUnitName, u) or ""):find("npc_dota_neutral_", 1, true)) then
					neutrals[#neutrals + 1] = v
					new_hist[k] = v
				end
			end
		end

		for k, u in pairs(cache.entities or {}) do
			pcall(inspect, k, u)
		end

		-- Local radius recovery around assigned units for fog-edge neutrals
		if fresh and E.GetUnitsInRadius and Enum.TeamType and Enum.TeamType.TEAM_ENEMY then
			for _, s in ipairs(units) do
				if s.job and dist(s.p, s.job.c.p) < 1450 then
					local nearby = read(E.GetUnitsInRadius, s.u, 1550, Enum.TeamType.TEAM_ENEMY, false, true)
					for _, v in pairs(nearby or {}) do
						local k = read(id_fn, v)
						if k and not cache.entities[k] and read(E.GetTeamNum, v) ~= team then
							cache.entities[k] = v
							pcall(inspect, k, v)
						end
					end
				end
			end
		end

		STK.foes, STK.towers, STK.neutrals, STK.history = foes, towers, neutrals, new_hist
		return units
	end

	-- Per-pack envelope: latest exit and earliest return (XHelpers solver + standalone GridNav fallback)
	local function timingKey(s, c, next_st)
		local tier = (next_st and next_st >= 5) and "high" or (next_st == 4 and "mid" or "low")
		return c.key .. (s.melee and "/melee/" or "/ranged/") .. tier
	end

	local function attackSlows(unit, target)
		local lib = XHelpers and XHelpers.XAbility
		local effects = {}
		if not lib or not target or not XHelpers.xkv or not XHelpers.XItem then return effects end
		local data = { target = target }
		local function consider(ab)
			local slow = lib:GetOnAttackSlow(ab, data)
			if not slow or slow == 0 then return end
			local seconds = lib:GetOnAttackSlowDuration(ab, data)
			if seconds and seconds > 0 then effects[#effects + 1] = { -slow, seconds, 0 } end
		end
		for i in pairs(XHelpers.xkv:GetUnitAbilities(N.GetUnitName(unit)) or {}) do
			local ab = N.GetAbilityByIndex(unit, i)
			if ab and Ability.GetLevel(ab) > 0 then consider(ab) end
		end
		for _, i in ipairs(XHelpers.XItem.InventorySearch.INVENTORY or {}) do
			local ab = N.GetItemByIndex(unit, i)
			if ab and Ability.IsReady(ab) then consider(ab) end
		end
		return effects
	end

	local function slowAt(effects, elapsed)
		if not effects then return nil end
		local adjusted = {}
		for i, e in ipairs(effects) do adjusted[i] = { e[1], e[2], (e[3] or 0) - elapsed } end
		return adjusted
	end

	local function calculateCamp(c, wait, goals, speed, turn, reach, sight, pack, data, slows, map)
		local grid, guards = XHelpers.XGridNav, XHelpers.XNeutralCamps
		local kind = guards:GetCampPullType(c.spawn)
		if kind == nil then return nil end
		local leash = guards.GetPullTypeMaxDistance(kind)
		if not leash or leash <= 0 then return nil end
		local origin = data[pack[1].ref].origin
		local direction = wait:DirectionTo(origin)
		local gap = max(min(reach, sight, origin:Distance2D(wait)), guards.AggroDistance + 32)
		local pathOut = GridNav.BuildPath(origin:Extrapolate(direction, -gap), wait, false, map)
		local tracks = {}
		local minDelay, maxDelay = math.huge, 0
		for i, entry in ipairs(pack) do
			local u = data[entry.ref]
			local delay = 0
			local period = u.attack_time + u.attack_backswing_time
			if gap <= u.attack_range and period > 0 then
				local span = grid:GetTravelTime(grid:CutPath(pathOut, u.attack_range), direction * speed, turn)
				delay = math.ceil(span / period) * period
			end
			minDelay, maxDelay = min(minDelay, delay), max(maxDelay, delay)
			tracks[i] = { time = 0, p = u.origin, dir = u.forward_direction, path = {}, effects = (i == 1) and slows or nil }
		end
		for _, goal in ipairs(goals) do
			local requests = {}
			for i, entry in ipairs(pack) do
				local u, tr = data[entry.ref], tracks[i]
				local route = grid:BuildPathForNPC(entry.ref, goal, map, tr.p)
				local length = max(0, leash - u.origin:Distance2D(tr.p))
				requests[i] = { grid:CutPath(route, length), tr.dir * u.movespeed, u.turn_rate,
					u.collision_size, max(0, guards.GuardLossAggroDelay - tr.time), slowAt(tr.effects, tr.time) }
			end
			local solved = grid:GetTravelTimes(unpack_fn(requests))
			if #solved ~= #pack then return { can_stack = false } end
			for i, leg in ipairs(solved) do
				local tr = tracks[i]
				tr.time, tr.p, tr.dir = tr.time + leg.travel_time, leg.reached_point, leg.reached_direction
				if #requests[i][1] > 0 then
					local segment = grid:CutPath(requests[i][1], leg.traveled_distance)
					for _, p in ipairs(segment) do tr.path[#tr.path + 1] = p end
					tr.path[#tr.path + 1] = tr.p
				end
			end
		end
		local exits = {}
		local chaseMin, chaseMax, returnMin, clearance = math.huge, 0, math.huge, math.huge
		for i, entry in ipairs(pack) do
			local tr, u = tracks[i], data[entry.ref]
			local p = XHelpers.xmath.polyline_box_intersection(c.lo, c.hi, tr.path)
			if not p then return { can_stack = false } end
			p = World.GetGroundPosition(p)
			local d = u.origin:Distance2D(p)
			local outside = u.origin:Extend2D(p, d + 2 * u.hull_size)
			local back = u.origin:Extend2D(p, d + u.hull_size)
			exits[i] = { grid:BuildPathForNPC(entry.ref, outside, map), u.forward_direction * u.movespeed,
				u.turn_rate, u.collision_size, -1, tr.effects }
			local route = GridNav.BuildPath(tr.p, back, false, map)
			local length = GridNav.GetPathLength(route)
			local duration = grid:GetTravelTime(route, tr.dir * u.movespeed, u.turn_rate, slowAt(tr.effects, tr.time))
			if length <= 0 or duration <= 0 then return { can_stack = false } end
			clearance, returnMin = min(clearance, length), min(returnMin, duration)
			chaseMin, chaseMax = min(chaseMin, tr.time), max(chaseMax, tr.time)
		end
		local times = grid:GetTravelTimes(unpack_fn(exits))
		if #times ~= #pack then return { can_stack = false } end
		local exitMax = 0
		for _, entry in ipairs(times) do exitMax = max(exitMax, entry.travel_time) end
		local room = 1.5 * XHelpers.XNPC.HullSize.DOTA_HULL_SIZE_HERO * #pack
		local ok = finite(exitMax) and finite(chaseMin) and finite(chaseMax) and finite(returnMin)
			and exitMax < chaseMax + returnMin and clearance > room
		return {
			can_stack = ok,
			stack_min = 60 - chaseMin - returnMin,
			stack_max = 60 - exitMax,
			neutrals_attack_before_move_time_min = minDelay,
			neutrals_attack_before_move_time_max = maxDelay,
		}
	end

	local function runCalculation(s, j, pack, map)
		local lib, guards = XHelpers.XNPC, XHelpers.XNeutralCamps
		local statsByHandle = {}
		local speed = guards:GetNeutralsMovespeed(pack) or {}
		for _, entry in ipairs(pack) do
			local u = entry.ref
			local hull = (lib.HullSize and lib.HullSize.DOTA_HULL_SIZE_HERO) or 24
			local ms = speed[u] or read(N.GetMoveSpeed, u) or 300
			if ms <= 0 then ms = 300 end
			local ar = atk_reach(u)
			local backswing = (lib.GetAttackBackswingTime and read(lib.GetAttackBackswingTime, lib, u))
				or read(N.GetAttackBackswingTime, u) or 0.3
			local rot = read(E.GetRotation, u)
			local fwd = (rot and rot.GetForward and read(rot.GetForward, rot)) or Vector(1, 0, 0)
			statsByHandle[u] = {
				origin = pos_fn(u),
				movespeed = ms,
				turn_rate = read(N.GetTurnRate, u) or 0.6,
				attack_range = ar,
				forward_direction = fwd,
				hull_size = hull,
				collision_size = (lib.GetHullCollisionSize and read(lib.GetHullCollisionSize, lib, hull)) or hull,
				attack_time = anim(u),
				attack_backswing_time = backswing,
			}
		end
		table.sort(pack, function(a, b)
			return dist(statsByHandle[a.ref].origin, j.wait) < dist(statsByHandle[b.ref].origin, j.wait)
		end)
		local points = j.via and { j.via, j.out } or { j.out }
		local sight = (lib.GetCurrentVisionRange and read(lib.GetCurrentVisionRange, lib, s.u))
			or read(N.GetCurrentVisionRange, s.u) or 800
		return calculateCamp(j.c, j.wait, points, s.speed, read(N.GetTurnRate, s.u) or 0.6, s.r,
			sight, pack, statsByHandle, attackSlows(s.u, pack[1].ref), map)
	end

	local function referenceWindow(s, j)
		local t = STK.t
		if not XHelpers or not XHelpers.XNPC or not XHelpers.XGridNav or not XHelpers.XNeutralCamps
			or not XHelpers.xmath or not GridNav or not GridNav.CreateNpcMap or not GridNav.ReleaseNpcMap
			or (STK.cache.retrySolver or 0) > t then return nil end
		local guards = XHelpers.XNeutralCamps
		if not guards.GetCampPullType or not guards.GetPullTypeMaxDistance then
			STK.cache.retrySolver = math.huge
			return nil
		end
		local pack, ignore = {}, { s.u, STK.hero }
		for _, v in ipairs(STK.neutrals) do
			if inside(j.c, v.p, 35) then
				pack[#pack + 1] = { ref = v.u }
				ignore[#ignore + 1] = v.u
			end
		end
		if #pack == 0 then return nil end
		local map = read(GridNav.CreateNpcMap, ignore, true)
		if not map then return nil end
		local ok, res = pcall(runCalculation, s, j, pack, map)
		local freed, why = pcall(GridNav.ReleaseNpcMap, map)
		if not freed then report(why) end
		if not ok then
			STK.cache.retrySolver = t + 15
			report("fallback to GridNav: " .. tostring(res))
			return nil
		end
		if res and res.can_stack == false then return false end
		if res and finite(res.stack_min) and finite(res.stack_max) and res.stack_min < res.stack_max
			and res.stack_min > 35 and res.stack_max < 60 then
			return j.minute - 60 + res.stack_min - res.neutrals_attack_before_move_time_min,
				j.minute - 60 + res.stack_max - res.neutrals_attack_before_move_time_max
		end
		return nil
	end

	local function window(s, j, force)
		local t = STK.t
		if not force and j.calcAt and t < j.calcAt then return j.impact end
		local c = j.c
		local back, exit, n = math.huge, 0, 0
		local pack_n, has_ranged_mob, has_slow_mob = 0, false, false
		for _, v in ipairs(STK.neutrals) do
			if inside(c, v.p, 35) then
				pack_n = pack_n + 1
				if read(N.IsRanged, v.u) or atk_reach(v.u) > 220 then has_ranged_mob = true end
				local nm = (read(N.GetUnitName, v.u) or ""):lower()
				if nm:find("ghost", 1, true) or nm:find("frost", 1, true) or nm:find("ice_shaman", 1, true) or nm:find("chill", 1, true) then
					has_slow_mob = true
				end
			end
		end
		local vis_stacks_pre = (pack_n > 0) and max(1, math.ceil(pack_n / 3)) or 0
		local c_packs_pre = campPacks(c)
		local pre_cur = (c_packs_pre > 0) and max(c_packs_pre, (t < ((STK.camp_lock_until and STK.camp_lock_until[c.number]) or 0)) and campStacks(c) or 0)
			or max(1, campStacks(c), vis_stacks_pre)
		local pre_next = min(6, pre_cur + 1)
		j.profile = timingKey(s, c, pre_next)
		local lower, upper = referenceWindow(s, j)
		if lower == false then return nil end
		if lower then
			back, exit, n = j.minute - lower, j.minute - upper, max(1, pack_n)
		else
			for _, v in ipairs(STK.neutrals) do
				if inside(c, v.p, 35) then
					local hull = (N.GetHullRadius and read(N.GetHullRadius, v.u)) or 24
					local edge, len = travel(c, v.p, j.via or j.out, 2 * hull)
					if j.via then
						local tail = walk(j.via, j.out, c.key, 75)
						if not tail or not edge then return nil end
						len = len + tail
					end
					if not edge and j.pin_out then
						-- Geometric fallback so strict travel()/clearCamps() never drops pinned #25 East exit (252.0, -3457.59)
						local dst = j.via or j.out
						local dx, dy = dst.x - v.p.x, dst.y - v.p.y
						local pad = 2 * hull
						local function cut(x, d, lo, hi)
							if abs(d) < 0.001 then return math.huge end
							return ((d > 0 and hi + pad or lo - pad) - x) / d
						end
						local f = min(1, max(0, min(cut(v.p.x, dx, c.lo.x, c.hi.x), cut(v.p.y, dy, c.lo.y, c.hi.y))))
						local tot_d = max(1, dist(v.p, dst))
						edge, len = max(1, tot_d * f), tot_d
					end
					if not edge then return nil end
					n = n + 1
					local speed = read(N.GetMoveSpeed, v.u) or 0
					if speed <= 0 then speed = 300 end
					local r = atk_reach(v.u)
					local attackDelay = 0
					local gap = min(s.r, dist(j.wait, v.p))
					if r >= max(280, gap) and read(N.IsRanged, v.u) then
						local cycle = (N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, v.u, false)) or 1.3
						local swing = anim(v.u)
						local lib = XHelpers and XHelpers.XNPC
						local tail = read(N.GetAttackBackswingTime, v.u) or (lib and read(lib.GetAttackBackswingTime, lib, v.u))
						attackDelay = min(1.7, max(swing, (tail and (swing + tail)) or cycle or 1.3))
					end
					local turn = min(0.4, (N.GetTimeToFacePosition and read(N.GetTimeToFacePosition, v.u, j.out)) or 0.12)
					local guard = XHelpers and XHelpers.XNeutralCamps
					local loss = guard and guard.GuardLossAggroDelay
					if type(loss) ~= "number" or loss <= 0 then loss = 5 end
					local furthest = min(len - max(0, r - 50), loss * speed)
					if furthest < edge + 1.5 * hull then return nil end
					local chase = min(loss, furthest / speed)
					local returnTime = max(loss, chase + attackDelay) + (furthest - edge) / speed + turn
					back = min(back, returnTime)
					exit = max(exit, edge / speed + turn + attackDelay)
				end
			end
		end
		if n == 0 then
			-- Unknown in fog: reserve and approach, never blindly attack this estimate
			j.impact, j.latest, j.calcAt = j.minute - 5.2, j.minute - 3.3, t + 0.21
			j.earliest = j.minute - 7.0
			j.known = false
			return j.impact
		end
		local vis_stacks = (pack_n > 0) and max(1, math.ceil(pack_n / 3)) or 0
		local locked_c = t < ((STK.camp_lock_until and STK.camp_lock_until[c.number]) or 0)
		local c_packs = campPacks(c)
		if c_packs > 0 then
			STK.camp_stacks[c.number] = locked_c and max(STK.camp_stacks[c.number] or 0, c_packs) or c_packs
		elseif vis_stacks > 0 and not locked_c then
			STK.camp_stacks[c.number] = vis_stacks
		end
		-- Trust real camp stack count (+1 pack offset) so 3-stack packs with 4-mob spawns (Ogres/Wildwings) don't inflate into x5 timing
		local est_cur = (c_packs > 0) and (locked_c and max(c_packs, campStacks(c)) or c_packs)
			or max(1, campStacks(c), vis_stacks)
		local next_st = min(6, est_cur + 1)
		j.next_st = next_st
		local wide_box = (max(c.hi.x - c.lo.x, c.hi.y - c.lo.y) >= 900)
		local use_classic = (ui.stk_mode and ui.stk_mode:Get() == 1)
		j.solver = (lower and "XGridNav" or "GridNav") .. " x" .. next_st .. (use_classic and " [cls]" or " [auto]")
		local earliest = j.minute - back
		local latest = j.minute - exit - 0.18 - max(0, n - 3) * 0.08 - min(0.28, ping() + 0.04)
		local reaction = s.melee and 0.18 or 0
		local lo, hi = earliest - reaction, latest - reaction
		if hi <= lo + 0.12 then return nil end
		local user_offset = (ui.stk_offset and ui.stk_offset:Get()) or 0
		local aim
		if use_classic then
			-- Pure classic multi-stack table (:55/:54/:53/:52/:51.5) matching menu tooltip
			local sec = (next_st == 2) and 55.00
				or (next_st == 3 and 54.00)
				or (next_st == 4 and 53.00)
				or (next_st == 5 and 52.00)
				or 51.50
			if has_ranged_mob then sec = sec - 0.35 end
			if has_slow_mob then sec = sec - 0.20 end
			sec = max(51.2, min(55.4, sec))
			aim = (j.minute - 60) + sec
		else
			-- Calibrated pull timing weights for wide/multi-stack camps
			local w_table = {
				[2] = (wide_box and 0.62 or 0.64),
				[3] = (wide_box and 0.64 or 0.58),
				[4] = (wide_box and 0.58 or 0.52),
				[5] = (wide_box and 0.44 or 0.42),
				[6] = 0.36,
			}
			local weight = w_table[next_st] or 0.55
			if not s.melee then weight = min(0.70, weight + 0.05) end
			local mob_shift = (has_ranged_mob and 0.15 or 0) + (has_slow_mob and 0.12 or 0)
			aim = lo + (hi - lo) * weight - mob_shift
			-- Safety floor for Auto mode only so Classic stays a fixed table
			local min_lead = (next_st == 4 and 1.25) or (next_st == 5 and 1.05) or (next_st >= 6 and 0.90) or 1.45
			local floor_sec = (next_st >= 6 and 52.80)
				or (next_st == 5 and (wide_box and 53.60 or 53.10))
				or (next_st == 4 and (wide_box and 54.30 or 53.80))
				or (next_st == 3 and (wide_box and 54.70 or 54.30))
				or 54.30
			local min_aim = max(lo + min_lead, (j.minute - 60) + floor_sec)
			if aim < min_aim then aim = min_aim end
		end
		local bias = ((not ui.stk_auto_learn or ui.stk_auto_learn:Get()) and STK.cache.tuning and STK.cache.tuning[j.profile]) or 0
		local tuned = aim + bias
		if not use_classic then
			if next_st >= 5 then
				local max_x5 = (j.minute - 60) + ((c.slot == 25) and 54.05 or 54.65)
				if tuned > max_x5 then tuned = max_x5 end
			elseif next_st == 4 then
				local max_x4 = (j.minute - 60) + ((c.slot == 25) and 54.96 or 55.05)
				if tuned > max_x4 then tuned = max_x4 end
			elseif next_st == 3 and c.slot == 25 then
				local max_x3 = (j.minute - 60) + 54.75
				if tuned > max_x3 then tuned = max_x3 end
			end
		end
		j.earliest, j.latest = lo, hi
		local camp_offset = (c.slot == 25) and -0.02 or ((c.slot == 19) and -0.35 or 0)
		j.impact = max(lo + 0.12, min(hi - 0.12, j.fixed or (tuned + user_offset + camp_offset)))
		j.calcAt, j.known = t + 0.48, true
		return j.impact
	end

	local function reference(s, c, minute, first)
		local r = c.route
		if not r then return nil end
		local out = ground(r[5], r[6], c.mid.z)
		if r.index == 25 then
			-- Pinned East exit route for camp #25 (252.0, -3457.59)
			if inside(c, out, 150) then
				report("#25 preset rejected: exit inside box")
				return nil
			end
			for i = first, 7, 4 do
				local wait = ground(r[i], r[i + 1], c.mid.z)
				local len = pathLen(s.p, wait) or dist(s.p, wait)
				local reach = dist(wait, c.p)
				local eta = STK.t + len / s.speed + max(0, reach - s.r) / s.speed + flight(s, min(reach, s.r)) + 0.35
				if eta <= minute - 3.2 and safe(wait, out, true) then
					report(string.format("#25 preset=%d wait=%.0f,%.0f out=%.0f,%.0f", i, wait.x, wait.y, out.x, out.y))
					return { c = c, wait = wait, out = out, minute = minute, preset = i, length = len, pin_out = true }
				end
			end
			report(string.format("#25 preset rejected: t=%.1f min=%.1f (late/unsafe)", STK.t % 60, minute % 60))
			return nil
		end
		if inside(c, out, 150) or not clearCamps(c.p, out, c.key, 115) then return nil end
		for i = first, 7, 4 do
			local wait = ground(r[i], r[i + 1], c.mid.z)
			local len = pathLen(s.p, wait)
			if len and clearCamps(wait, wait, c.key, 95) and walk(wait, out, c.key, 115)
				and walk(c.p, out, c.key, 95) then
				local reach = dist(wait, c.p)
				if STK.t + len / s.speed + max(0, reach - s.r) / s.speed + flight(s, min(reach, s.r)) + 0.35 <= minute - 3.2 then
					return { c = c, wait = wait, out = out, minute = minute, preset = i, length = len }
				end
			end
		end
		return nil
	end

	local function evaluateRoute(s, c, best)
		local t = STK.t
		local len = best.length
		local pull = window(s, best, true)
		if not pull then return nil, best.preset end
		local creep = getMob(c, best.wait)
		local reach = dist(best.wait, creep and creep.p or c.p)
		local point = anim(s.u) + ping() + 0.15
		best.impact = pull
		best.start = pull - max(0, reach - s.r) / s.speed - point - 0.12 - flight(s, min(s.r, reach))
		best.lastProgress = t
		best.left = len
		best.tag = c.tag
		local eta = t + len / s.speed + max(0, reach - s.r + 25) / s.speed + point + flight(s, min(s.r, reach))
		if eta > best.latest - 0.09 then return nil, best.preset end
		best.slack = best.latest - eta
		return best
	end

	local function candidate(s, c, minute, first)
		local best = reference(s, c, minute, first)
		if best then return evaluateRoute(s, c, best) end
		local options = {}
		local home = STK.home or H.fountain(STK.team)
		for i = 0, 11 do
			local a = i * math.pi / 6
			local x, y = math.cos(a), math.sin(a)
			local edge = min((c.hi.x - c.lo.x) / max(0.001, 2 * abs(x)), (c.hi.y - c.lo.y) / max(0.001, 2 * abs(y)))
			local function at(rad) return ground(c.mid.x + x * rad, c.mid.y + y * rad, c.mid.z) end
			local wait = at(edge + 140)
			if corridor(c.p, wait, c.key, 145) then
				for _, extra in ipairs({ 940, 760, 610, 485 }) do
					local out = at(edge + extra)
					if corridor(wait, out, c.key, 145) and clearCamps(c.p, out, c.key, 145) then
						local value = dist(s.p, wait) + edge * 1.6 + dist(home, out) * 0.1 + (940 - extra) * 1.8
						for _, v in ipairs(STK.neutrals) do
							if inside(c, v.p, 60) and not clearCamps(v.p, out, c.key, 145) then
								value = math.huge
								break
							end
						end
						if value < math.huge then
							options[#options + 1] = { c = c, wait = wait, out = out, minute = minute, cost = value, ray = i }
						end
						break
					end
				end
			end
		end
		table.sort(options, function(a, b)
			if a.cost == b.cost then return a.ray < b.ray end
			return a.cost < b.cost
		end)
		for i = 1, min(#options, 6) do
			local option = options[i]
			option.length = pathLen(s.p, option.wait)
			if option.length then
				local job = evaluateRoute(s, c, option)
				if job then return job end
			end
		end
		return nil
	end

	local function plan(s, c, minute)
		local first = 3
		repeat
			local job, rejected = candidate(s, c, minute, first)
			if job or not rejected then return job end
			first = rejected + 4
		until first > 11
		return nil
	end

	local function inReach(p, c, speed, rangeHint, seconds)
		local d = dist(p, c.p)
		return d <= 9000 and max(0, d - rangeHint - 240) / max(1, speed) < seconds
	end

	local function tryPair(s, one, two, r, index)
		local c = one.c
		local wait = ground(r[index], r[index + 1], c.p.z)
		local out = ground(r[5], r[6], c.p.z)
		local a, da = getMob(c, wait)
		local b, db = getMob(two, wait)
		if not a or not b or da > s.r - 15 or inside(c, out, 150) or inside(two, out, 150) then return nil end
		local q = step(wait, b.p, max(0, db - s.r + 35))
		if not clearCamps(wait, q, c.key, 80) or inside(c, q, 80) or not walk(q, out, two.key, 85)
			or not clearCamps(q, out, two.key, 85) or not safe(wait, out, true) then return nil end
		local between = walk(wait, q, c.key, 75)
		local length = pathLen(s.p, wait)
		if not between or not length then return nil end
		local j = { c = c, minute = one.minute, wait = wait, out = out, length = length, via = q }
		local k = { c = two, minute = one.minute, wait = q, out = out, length = between }
		if not evaluateRoute(s, c, j) or not evaluateRoute(s, two, k) or not j.known or not k.known
			or j.latest - j.earliest < 0.5 or k.latest - k.earliest < 0.5 then return nil end
		local firstLead = wind(s, a) + flight(s, da)
		local nextLead = wind(s, b) + flight(s, dist(q, b.p))
		local interval = max((N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, s.u, false)) or 1.4,
			wind(s, a) + between / s.speed + 0.15) + 0.15
		local endAt = k.latest - nextLead - 0.16
		local startAt = max(j.earliest - firstLead + 0.12, STK.t + length / s.speed + 0.15)
		local lastAt = min(j.latest - firstLead - 0.15, endAt - interval)
		if lastAt < startAt then return nil end
		local hitAt = max(startAt, min(j.impact - firstLead, lastAt))
		j.impact = hitAt + firstLead
		k.impact = min(k.latest - 0.14, max(k.impact, hitAt + interval + nextLead))
		j.fixed, k.fixed = j.impact, k.impact
		j.start, k.start = hitAt - 0.16, k.impact - nextLead - 0.16
		j.initial, k.initial = c.count, two.count
		j.depart, j.second, j.tag = STK.t, k, c.tag .. " + " .. two.tag
		return j
	end

	local function upgradePairs(minute)
		if ui.stk_double and not ui.stk_double:Get() then return end
		local slots = {}
		for _, c in ipairs(STK.camps) do
			if c.slot then slots[c.slot] = c end
		end
		for _, r in ipairs(pairsOfCamps) do
			local c, two = slots[r[1]], slots[r[2]]
			local s = c and STK.states[STK.booked[c.key]]
			local j = s and s.job
			if j and j.minute == minute and j.c == c and not j.pin_out and not j.second and not j.previous
				and not j.sentAt and not s.melee and two and not campFull(two) and not STK.booked[two.key]
				and (STK.skip[two.key] or 0) <= STK.t and (not s.skip_camps or (s.skip_camps[two.key] or 0) <= STK.t)
				and not near(two.p, STK.foes, 850) and dist(s.p, two.p) <= 3000 then
				local pair = tryPair(s, j, two, r, 3)
				if not pair and r[7] then pair = tryPair(s, j, two, r, 7) end
				if pair then
					s.job = pair
					STK.booked[two.key] = s.k
				end
			end
		end
	end

	local function schedule(units)
		local t = STK.t
		local booked = {}
		STK.booked = booked
		local sec = t % 60
		local minute = math.max(120, (math.floor(t / 60) + 1) * 60)
		local cache = STK.cache

		for _, s in ipairs(units) do
			local j = s.job
			if j then
				local c = cache.camps[j.c.key]
				if c then j.c = c end
				local ret_delay = j.strike and ((ui.stk_return_delay and ui.stk_return_delay:Get()) or 4.5) or 0.5
				if t >= j.minute + ret_delay or not s.free then
					release(s)
				elseif not c then
					release(s)
					if j.sentAt then hold(s, "ОТМЕНА", false) end
				elseif not j.shot and not j.flee and STK.camp_mode and (STK.camp_mode[c.key] == "skip" or STK.camp_mode[c.key] == "block") then
					release(s)
					if j.sentAt then hold(s, "ОТМЕНА", false) end
				elseif not j.shot and not j.flee and (near(c.p, STK.foes, 780) or not safe(s.p, j.wait, true)) then
					release(s, 1)
					if j.sentAt then hold(s, "ПАУЗА", false) end
				else
					booked[c.key] = s.k
					if j.previous then booked[j.previous] = s.k end
					if j.second then
						local other = cache.camps[j.second.c.key]
						local other_m = other and (STK.camp_mode and STK.camp_mode[other.key]) or "stack"
						if other and other_m == "stack" and not near(other.p, STK.foes, 850) and (not other.clear or getMob(other, other.p)) then
							j.second.c, booked[other.key] = other, s.k
						else
							j.second, j.fixed, j.via, j.tag, j.calcAt = nil, nil, nil, c.tag, nil
						end
					end
				end
			end
		end

		-- Move to wait spot at any second <= 55.5 once assigned to Stack mode
		if sec > 55.5 or t < STK.brainTick then return end
		STK.brainTick = t + (sec < 43 and 0.45 or 0.18)

		local sticky_on = (not ui.stk_sticky) or ui.stk_sticky:Get()
		local cap = maxStacks()
		local pool, visible = {}, {}
		for _, s in ipairs(units) do
			if s.free and not s.job then
				local row = { s = s, choices = {} }
				local fallback = {}
				s.search = "НЕТ В РАДИУСЕ"
				local full_seen = false
				for _, c in ipairs(STK.camps) do
					local d = dist(s.p, c.p)
					local cmode = (STK.camp_mode and STK.camp_mode[c.key]) or "stack"
					if cmode == "skip" or cmode == "block" then
						if s.sticky_camp == c.key then s.sticky_camp = nil end
					elseif campFull(c) then
						if s.sticky_camp == c.key then s.sticky_camp = nil end
						if d <= 9000 then full_seen = true end
					else
						local skip_unit = s.skip_camps and (s.skip_camps[c.key] or 0) > t
						local skip_camp = (STK.skip[c.key] or 0) > t
						if (skip_unit or skip_camp) and s.sticky_camp == c.key then s.sticky_camp = nil end
						if not booked[c.key] and d <= 9000 and #row.choices == 0 then
							s.search = near(c.p, STK.foes, 850) and "ВРАГ У КЕМПА" or c.clear and "КЕМП ПУСТ" or skip_camp and "ПРОПУСК (2 ОШ.)" or "НЕТ ПУТИ / ВРЕМЕНИ"
						end
						if not booked[c.key] and not skip_camp
							and inReach(s.p, c, s.speed, s.r, max(4.5, 57 - sec))
							and not near(c.p, STK.foes, 850) and safe(s.p, c.p, true) then
							if visible[c.key] == nil then visible[c.key] = getMob(c, c.p) or false end
							if not c.clear or visible[c.key] then
								local cost = d / s.speed + (visible[c.key] and -1 or 0)
								if sticky_on and s.sticky_camp == c.key then cost = cost - 100 end
								if c.route then
									local wait = { x = c.route[3], y = c.route[4] }
									cost = cost + 0.6 * (dist(s.p, wait) - d) / s.speed + max(0, dist(wait, c.p) - s.r) / s.speed
								end
								if skip_unit then
									if c.key ~= s.last_failed_camp then
										fallback[#fallback + 1] = { c = c, cost = cost + 500 }
									end
								else
									row.choices[#row.choices + 1] = { c = c, cost = cost }
								end
							end
						end
					end
				end
				if #row.choices == 0 and #fallback > 0 then
					row.choices = fallback
				end
				if #row.choices == 0 and full_seen then
					s.search = string.format("КЕМПЫ %d/%d", cap, cap)
				end
				if #row.choices > 0 then
					s.search = "НЕТ ПУТИ / ВРЕМЕНИ"
					table.sort(row.choices, function(a, b)
						if a.cost == b.cost then return a.c.key < b.c.key end
						return a.cost < b.cost
					end)
					pool[#pool + 1] = row
				end
			end
		end

		table.sort(pool, function(a, b)
			if #a.choices ~= #b.choices then return #a.choices < #b.choices end
			if a.choices[1].cost ~= b.choices[1].cost then return a.choices[1].cost < b.choices[1].cost end
			return a.s.k < b.s.k
		end)

		-- Augmenting paths let a flexible unit yield a camp to one with no other route
		local owner = {}
		local budget = 4
		local function match(row, seen)
			if seen[row] then return false end
			seen[row] = true
			for pass = 1, 2 do
				for _, choice in ipairs(row.choices) do
					local k = choice.c.key
					local prior = owner[k]
					if (pass == 1 and not prior) or (pass == 2 and prior and not seen[prior]) then
						local edge = row.s.k .. "/" .. k
						if choice.job == nil and budget > 0 and (STK.attempts[edge] or 0) <= t then
							budget = budget - 1
							choice.job = plan(row.s, choice.c, minute) or false
							if not choice.job then
								STK.attempts[edge] = t + (sec < 46 and 1.25 or 0.38)
							end
						end
						if choice.job and (not prior or match(prior, seen)) then
							row.job = choice.job
							owner[k] = row
							return true
						end
					end
				end
			end
			return false
		end

		for _, row in ipairs(pool) do
			if budget == 0 then break end
			match(row, {})
		end
		for key, row in pairs(owner) do
			row.s.job = row.job
			local skipped_u = row.s.skip_camps and (row.s.skip_camps[key] or 0) > t
			if not skipped_u then
				row.s.sticky_camp = key
			elseif row.s.sticky_camp == key then
				row.s.sticky_camp = nil
			end
			local j = row.job
			j.depart, j.initial = t, j.c.count
			row.s.search, row.s.text = nil, nil
			row.s.sent, row.s.order = t - 1, nil
			booked[key] = row.s.k
		end
		if next(owner) then upgradePairs(minute) end
	end

	local function strikeLock(s, j)
		local now = clock()
		local lock_t = now + 0.03
		if j and j.impact and now < j.impact - 0.10 then
			local hp = (s and s.u and read(E.GetHealth, s.u)) or 1
			local mhp = (s and s.u and read(E.GetMaxHealth, s.u)) or 1
			if (hp / max(1, mhp)) >= 0.25 then
				lock_t = min(j.impact - 0.06, (j.latest or j.minute) - 0.10)
			end
		end
		return max(now + 0.03, lock_t)
	end

	local function exitCamp(s, j)
		local t = STK.t
		local c = j.c
		local f = (j.force_exit == true)
		j.force_exit = false
		if j.strike and not j.exit_t then
			j.exit_t = t
			if STK.results[c.key] then STK.results[c.key].exit_t = t end
		end
		-- Extend exit waypoint further past the box on x4+ stacks and wide boxes (>=900u, e.g. #25) so packs don't re-enter at :59.5-:59.9
		local goal_out = j.ext_out or j.out
		local is_wide = (max(c.hi.x - c.lo.x, c.hi.y - c.lo.y) >= 900)
		if j.strike and ((j.next_st or 0) >= 4 or (is_wide and (j.next_st or 0) >= 2)) and not j.ext_tried and not j.via then
			j.ext_tried = true
			local base_ext = ((j.next_st or 0) >= 5) and 360 or (is_wide and 300 or 240)
			local dir_d = max(1, dist(c.mid, j.out))
			local dx, dy = (j.out.x - c.mid.x) / dir_d, (j.out.y - c.mid.y) / dir_d
			for _, extra in ipairs({ base_ext, 240, 160 }) do
				local cand = ground(j.out.x + dx * extra, j.out.y + dy * extra, j.out.z)
				if not inside(c, cand, 240) and clearCamps(j.out, cand, c.key, 95)
					and walk(j.out, cand, c.key, 95) and safe(j.out, cand, true) then
					j.ext_out = cand
					goal_out = cand
					break
				end
			end
		end
		if j.strike and t >= j.minute then
			local ret_delay = (ui.stk_return_delay and ui.stk_return_delay:Get()) or 4.5
			local rem = (j.minute + ret_delay) - t
			if rem > 0 and (not inside(c, s.p, 160) or dist(s.p, goal_out) < 120) then
				return hold(s, string.format("ЖДУ ВОЗВРАТ %s · %d С", j.tag, math.ceil(rem)), false)
			end
		end
		-- On x4+ stacks, gently curve sideways only when clear and fast enough, then sprint straight past the border
		if ((not ui.stk_arc) or ui.stk_arc:Get()) and (j.next_st or 0) >= 4 and (not j.arc_done) and (not j.via) and j.strike then
			if not j.arc_pt and not j.arc_tried then
				j.arc_tried = true
				j.arc_pt = arcPoint(c, s.p, goal_out, s.speed, j.minute - t)
			end
			if j.arc_pt then
				local arc_fin = (dist(s.p, j.arc_pt) <= 135 or not inside(c, s.p, 35) or t >= j.minute - 4.2)
				if arc_fin then
					j.arc_done = true
					f = true
				else
					return move(s, j.arc_pt, "ДУГА " .. j.tag, true, f)
				end
			end
		end
		if not inside(c, s.p, 190) and dist(s.p, goal_out) < 75 and clearCamps(s.p, s.p, c.key, 110) then
			return hold(s, (j.strike and "ВНЕ КЕМПА " or "БЕЗ АГРА ") .. j.tag, false)
		end
		if (not f) and j.recheck and t < j.recheck and safe(s.p, goal_out, true) then
			return move(s, goal_out, (j.strike and "ВЫХОД " or "БЕЗ АГРА ") .. j.tag, true, false)
		end
		j.recheck = t + 0.45
		if (not j.pin_out) and (not walk(s.p, goal_out, c.key, 115)) then
			if j.blockedUntil and t < j.blockedUntil then
				j.recheck = nil
				return hold(s, "НЕТ ВЫХОДА " .. j.tag, false)
			end
			local best, score = nil, math.huge
			for i = 0, 15 do
				local angle = i * math.pi / 8
				for _, r in ipairs({ 1040, 850, 680, 550 }) do
					local q = ground(c.mid.x + r * math.cos(angle), c.mid.y + r * math.sin(angle), c.mid.z)
					local value = dist(q, j.out) + dist(s.p, q) * 0.34
					if value < score and not inside(c, q, 200) and clearCamps(c.p, q, c.key, 115)
						and corridor(s.p, q, c.key, 115) then
						best, score = q, value
					end
				end
			end
			if not best then
				j.recheck, j.blockedUntil = nil, t + 0.25
				return hold(s, "НЕТ ВЫХОДА " .. j.tag, false)
			end
			j.out, j.ext_out, goal_out = best, nil, best
		end
		return move(s, goal_out, (j.strike and "ВЫХОД " or "БЕЗ АГРА ") .. j.tag, true, f)
	end

	local function stackStep(s)
		local t = STK.t
		local j = s.job
		local tag = " " .. (j.tag or "")
		local shot = j.shot
		local fm = (s.force_move == true)
		s.force_move = false

		if shot and not j.strike then
			local target = STK.history[shot.k]
			if target and ((s.melee and shot.swing and t >= shot.point)
				or (target.hp < shot.hp and t >= shot.point)
				or (t >= shot.point and N.GetAttackTarget and same(read(N.GetAttackTarget, target.u), s.u))) then
				j.strike = true
				j.atk_done = true
			elseif t < shot.timeout and t < (j.latest or j.minute) then
				return label(s, "ЖДУ УДАР" .. tag)
			elseif (not j.atk_done) and (j.tries or 0) < 2 and target and t + wind(s, target) + flight(s, dist(s.p, target.p)) < (j.latest or j.minute) then
				j.shot, s.pending, s.ready = nil, nil, t
			else
				j.atk_done = true
				j.flee = true
				j.force_exit = true
			end
		end

		if j.strike and j.second and j.shot then
			local k = j.second
			local b = getMob(k.c, s.p)
			local length = b and walk(s.p, k.wait, j.c.key, 70)
			local eta = length and max(s.ready, t + length / s.speed) + wind(s, b) + flight(s, dist(k.wait, b.p))
			if eta and eta <= k.latest - 0.06 and safe(k.wait, k.out, true) and not near(k.c.p, STK.foes, 850) then
				k.previous, k.depart, k.sentAt = j.c.key, j.depart, j.sentAt
				k.lastProgress, k.left, k.calcAt = t, length, nil
				s.job, s.order, s.pending, s.sent = k, nil, nil, t - 1
				if length > 45 then return move(s, k.wait, "ВТОРОЙ " .. k.tag, true, true, true, j.c.key) end
				return label(s, "ВТОРОЙ " .. k.tag)
			end
			STK.booked[k.c.key], j.second, j.tag = nil, nil, j.c.tag
		end

		if j.second and (j.flee or (j.strike and not j.shot) or t > (j.latest or j.minute)) then
			STK.booked[j.second.c.key], j.second, j.tag = nil, nil, j.c.tag
		end

		if j.strike or j.flee or t > min(j.latest or j.minute, j.minute - 1.6) then
			if not j.flee then j.force_exit = true end
			j.flee = true
			return exitCamp(s, j)
		end

		if not safe(j.wait, j.out, true) then
			release(s, 2)
			return hold(s, "СМЕНА КЕМПА", false)
		end

		local left = dist(s.p, j.wait)
		local v, d = getMob(j.c, s.p)
		if j.focus then
			local prev = STK.history[j.focus]
			if prev and inside(j.c, prev.p, 55) and dist(s.p, prev.p) <= d + 65 then
				v, d = prev, dist(s.p, prev.p)
			end
		end
		if v and j.focus ~= v.k then
			j.focus, j.calcAt, j.approach = v.k, nil, false
		end
		if v and not j.shot and (not j.approach or not j.known) then
			local reach = dist(j.wait, v.p)
			if not window(s, j, not j.known) then
				if j.previous then
					j.flee, j.force_exit = true, true
					return exitCamp(s, j)
				end
				local alternate = plan(s, j.c, j.minute)
				if alternate then
					if j.second then STK.booked[j.second.c.key] = nil end
					alternate.depart, alternate.initial, alternate.sentAt = j.depart, j.initial, j.sentAt
					s.job, s.order, s.sent = alternate, nil, t - 1
					return move(s, alternate.wait, "ДРУГОЙ ВЫХОД " .. j.tag, true, true, true, nil)
				end
				STK.attempts[s.k .. "/" .. j.c.key] = t + 0.65
				release(s)
				return hold(s, "НЕТ ОКНА" .. tag, false)
			end
			j.start = j.impact - max(0, reach - s.r + 30) / s.speed - wind(s, v) - flight(s, min(s.r, reach)) - 0.14
		end
		if v and not j.approach and left > 55 and t < (j.start or j.minute) and t >= (j.routeCheck or 0) then
			j.routeCheck = t + 0.35
			local remaining = pathLen(s.p, j.wait)
			if not remaining or t + remaining / s.speed > j.start + 0.12 then
				local direct = max(0, d - s.r + 30) / s.speed + wind(s, v) + flight(s, min(s.r, d))
				if t + direct >= j.impact - 0.25 then j.approach = true end
			end
		end
		if not v and not j.known and not j.scouted and not j.c.clear and left < 65 and t < (j.start or j.minute) then
			local lib = XHelpers and XHelpers.XNPC
			local sight = (lib and read(lib.GetCurrentVisionRange, lib, s.u)) or read(N.GetCurrentVisionRange, s.u) or 600
			local gap = dist(s.p, j.c.p)
			local goal = max(330, min(480, sight - 100))
			if gap > goal + 65 then
				local scout = step(s.p, j.c.p, gap - goal)
				if walk(s.p, scout, j.c.key, 75) then
					j.wait, j.scouted, j.left, j.lastProgress = scout, true, gap - goal, t
					return move(s, scout, "РАЗВЕДКА" .. tag, true, true, true, j.c.key)
				end
			end
		end
		if t < (j.start or j.minute) and not j.approach then
			if left > 55 then
				local detouring = (s.detour_wp ~= nil and t < (s.detour_until or 0))
				local moved_far = (j.anchor and dist(s.p, j.anchor) > (detouring and 50 or 90))
				if left < (j.left or math.huge) - 45 or moved_far then
					j.left, j.lastProgress, j.anchor = left, t, s.p
				elseif not j.anchor then
					j.anchor = s.p
				end
				if t - (j.lastProgress or t) > (detouring and 4.5 or 2.5) then
					STK.attempts[s.k .. "/" .. j.c.key] = t + 4
					release(s)
					return hold(s, "ПЕРЕСТРОЕНИЕ", false)
				end
				return move(s, j.wait, "К ЛАГЕРЮ" .. tag, true, fm, true, nil)
			end
			j.lastProgress = t
			if not v and t < j.start - 2 then
				j.emptySince = j.emptySince or t
				if t - j.emptySince > 0.8 and dist(s.p, j.c.p) < 600 and j.c.clear then
					release(s, max(4, j.minute - t))
					return hold(s, "ПУСТО" .. tag, false)
				end
			else
				j.emptySince = nil
			end
			return hold(s, "СТАК" .. tag .. " · " .. math.ceil(j.start - t) .. " С", false)
		end
		if not v then
			j.noSight = j.noSight or t
			if dist(s.p, j.c.p) > 250 then
				return move(s, step(s.p, j.c.p, dist(s.p, j.c.p) - 210), "РАЗВЕДКА" .. tag, true, fm, true, j.c.key)
			end
			if t - j.noSight < 0.35 and t + 0.6 < (j.latest or j.minute) then return hold(s, "ОБЗОР" .. tag, false) end
			j.flee, j.force_exit = true, true
			return exitCamp(s, j)
		end
		j.noSight = nil
		j.approach = true
		-- Single aggro attack -> immediately turn attacking OFF (ORDER_STOP + H.order_one guard) and pull out
		if j.atk_done then
			j.flee, j.force_exit = true, true
			return exitCamp(s, j)
		end
		if d > s.r + 5 then
			if t + max(0, d - s.r) / s.speed + wind(s, v) + flight(s, s.r) > (j.latest or j.minute) then
				j.flee, j.force_exit = true, true
				return exitCamp(s, j)
			end
			local q = step(s.p, v.p, max(0, d - s.r + 30))
			if not walk(s.p, q, j.c.key, 70) then
				release(s, 1)
				return hold(s, "ПУТЬ ЗАКРЫТ" .. tag, false)
			end
			return move(s, q, "ПОДХОД" .. tag, true, fm)
		end
		local lead = wind(s, v) + flight(s, d)
		if t + lead > (j.latest or j.minute) or t + lead > j.minute - 1.45 then
			j.flee, j.force_exit = true, true
			return exitCamp(s, j)
		end
		local due = j.impact - lead - 0.025
		if t < max(s.ready, due) then
			if not s.melee and s.order == "move" and s.dest and max(s.ready, due) - t < 0.24
				and dist(s.dest, v.p) < s.r + 10 and dist(s.dest, v.p) > s.r - 85 then
				return label(s, "СТАК • ЖДУ" .. tag)
			end
			return hold(s, "СТАК • ЖДУ" .. tag, false)
		end
		if hit(s, v, "АГР" .. tag) then
			report(string.format("%s id=%d %s %.2f..%.2f hit %.2f flight %.2f",
				j.tag, s.k, j.solver or "?", (j.earliest or t) % 60, (j.latest or t) % 60, j.impact % 60, flight(s, d)))
			j.pack = {}
			for _, mob in ipairs(STK.neutrals) do
				if inside(j.c, mob.p, 55) then j.pack[mob.k] = { origin = mob.p, name = read(N.GetUnitName, mob.u) } end
			end
			j.tries = (j.tries or 0) + 1
			j.shot = { k = v.k, hp = v.hp, point = t + wind(s, v), timeout = t + wind(s, v) + 0.55 }
		else
			label(s, "ЖДУ ЦЕЛЬ" .. tag)
		end
	end

	local function runUnit(s)
		local t = STK.t
		if not s then return end
		-- Single-force safe flee if critically low HP (no order spam!)
		if s.reason == "МАЛО HP" then
			if s.job then release(s) end
			local own_f = H.fountain(STK.team)
			if H.dist2d(s.p or Entity.GetAbsOrigin(s.u), own_f) > 350 then
				local first_flee = not s.flee_sent
				s.flee_sent = true
				H.order_one(s.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "stkflee", 1.2, nil, first_flee)
			end
			return
		end
		s.flee_sent = false
		local j = s.job
		if not j or not s.free then
			-- Cancel Dota auto-attack even while idle in Stack mode
			if s.free and ((read(N.IsAttacking, s.u) == true) or (N.GetAttackTarget and read(N.GetAttackTarget, s.u) ~= nil)) then
				if t - (s.sent or -5) >= 0.18 then
					local ord = ORDER.DOTA_UNIT_ORDER_STOP or ORDER.DOTA_UNIT_ORDER_HOLD_POSITION
					sendOrder(s, ord, nil, Vector(0, 0, 0), "stkstop0", 0.18, true)
					s.order = "hold"
				end
			end
			return
		end
		if j.shot and not j.strike and s.melee and read(N.IsAttacking, s.u) then
			local v = N.GetAttackTarget and read(N.GetAttackTarget, s.u)
			if not v or read(id_fn, v) == j.shot.k then j.shot.swing = true end
		end
		if not j.shot and not j.flee and t >= j.minute - 9 and N.GetAttackTarget and dist(s.p, j.c.p) < 1100 then
			for _, mob in ipairs(STK.neutrals) do
				if inside(j.c, mob.p, 75) and same(read(N.GetAttackTarget, mob.u), s.u) then
					j.strike, j.pack = true, {}
					for _, v in ipairs(STK.neutrals) do
						if inside(j.c, v.p, 75) then j.pack[v.k] = { origin = v.p, name = read(N.GetUnitName, v.u) } end
					end
					break
				end
			end
		end
		if j.shot and not j.strike and j.pack and N.GetAttackTarget and t >= (j.shot.point or 0) then
			for k in pairs(j.pack) do
				local mob = STK.history[k]
				if mob and same(read(N.GetAttackTarget, mob.u), s.u) then
					j.strike, s.pending, s.lock = true, nil, strikeLock(s, j)
					break
				end
			end
		end
		if t >= s.lock then
			stackStep(s)
		end
		if s.job and s.job.strike and not s.job.recorded then
			local rj = s.job
			rj.recorded = true
			local bl = 0
			for _, mv in ipairs(STK.neutrals or {}) do
				if inside(rj.c, mv.p, 120) then bl = bl + 1 end
			end
			STK.results[rj.c.key] = {
				minute = rj.minute,
				before = rj.initial,
				before_st = campStacks(rj.c),
				before_live = bl,
				profile = rj.profile,
				pack = rj.pack or {},
				c = rj.c,
				impact = rj.impact,
				exit_t = rj.exit_t,
				unit = s.k,
			}
		end
		mirrorUnit(s)
	end

	-- Self-learning strictly from the original visible pack
	local function observe()
		local t = STK.t
		for _, r in pairs(STK.results) do
			if t >= r.minute - 8 and t < r.minute and not r.checked then
				local c = r.c
				if near(c.p, STK.foes, 850) then r.cancelled = true end
				for k, p in pairs(r.pack) do
					local v = STK.history[k]
					if v and read(N.GetUnitName, v.u) == p.name then
						local d = dist(v.p, p.origin)
						local pad = max(12, read(N.GetHullRadius, v.u) or 24)
						local within = inside(c, v.p, pad)
						local clearly_out = not inside(c, v.p, max(60, pad + 35))
						if clearly_out and not p.outside then p.outside = t end
						if p.outside and within and not p.reentry and (p.peak or 0) > d + 90 and (t - p.outside) >= 0.35 then
							p.reentry = t
						end
						if p.last and t > p.last and t - p.last < 0.40 then
							p.speed = (d - p.d) / (t - p.last)
						else
							p.speed = nil
						end
						p.last, p.d, p.within, p.peak = t, d, within, max(d, p.peak or 0)
					end
				end
			end
		end
	end

	local function learn(r)
		if ui.stk_auto_learn and not ui.stk_auto_learn:Get() then return end
		if r.cancelled or not r.profile or r.confirmed then return end
		STK.cache.tuning_fails = STK.cache.tuning_fails or {}
		local fails = (STK.cache.tuning_fails[r.profile] or 0) + 1
		STK.cache.tuning_fails[r.profile] = fails
		local cur_bias = STK.cache.tuning[r.profile] or 0
		local is_high = r.profile:find("/high", 1, true) ~= nil
		local is_mid = r.profile:find("/mid", 1, true) ~= nil
		local early, late = 0, 0
		for _, p in pairs(r.pack) do
			if p.last and r.minute - p.last < 0.35 and p.within then
				if p.reentry then
					early = max(early, r.minute - p.reentry + 0.28)
				elseif not p.outside and p.d > 65 and p.speed and p.speed > 45 then
					local c = r.c
					local v = p.origin
					local edge = min(v.x - c.lo.x, c.hi.x - v.x, v.y - c.lo.y, c.hi.y - v.y)
					late = max(late, 0.32 + max(0, edge - p.d) / max(100, p.speed))
				end
			end
		end
		-- Gentle step-back only when creeps are predominantly stuck inside (avoid wiping out positive bias on mixed early/late fails)
		if fails >= 2 and cur_bias > 0 and late > early then
			local reset_bias = max(-0.65, cur_bias - 0.18)
			STK.cache.tuning[r.profile] = reset_bias
			STK.cache.tuning_fails[r.profile] = 0
			report(string.format("learn %s reset %.2f -> %+.2f s", r.profile, (r.impact or 0) % 60, reset_bias))
			return
		end
		if (early > 0) == (late > 0) then return end
		local correction = early > 0 and min(0.25, early * 0.35) or -min(0.28, late * 0.38)
		local max_pos = (is_high or is_mid) and 0.40 or 0.55
		local bias = max(-0.75, min(max_pos, cur_bias + correction))
		STK.cache.tuning[r.profile] = bias
		report(string.format("learn %s %.2f -> %+.2f s", r.profile, (r.impact or 0) % 60, bias))
	end

	local function verify()
		local t = STK.t
		local total, confirmed, changed = 0, 0, false
		for k, r in pairs(STK.results) do
			if t >= r.minute + 0.30 and not r.checked then
				local c = STK.cache.camps[k]
				local live_now = 0
				if c then
					for _, nv in ipairs(STK.neutrals or {}) do
						if inside(c, nv.p, 120) then live_now = live_now + 1 end
					end
				end
				local grew_live = (r.before_live and r.before_live > 0 and live_now >= r.before_live + 2)
				if r.event or (c and r.before and c.count > r.before) or grew_live then
					r.checked, r.confirmed, changed = true, true, true
					if r.profile and STK.cache.tuning_fails then STK.cache.tuning_fails[r.profile] = 0 end
					if STK.camp_fails then STK.camp_fails[k] = nil end
					local su = r.unit and STK.states[r.unit]
					if su then
						if su.camp_fails then su.camp_fails[k] = nil end
						if su.skip_camps then su.skip_camps[k] = nil end
						if su.last_failed_camp == k then su.last_failed_camp = nil end
					end
					if c then
						local vis_st = (live_now > 0) and max(1, math.ceil(live_now / 3)) or 0
						local next_val = max(campPacks(c), vis_st, (r.before_st or STK.camp_stacks[c.number] or 0) + 1)
						STK.camp_stacks[c.number] = next_val
						STK.camp_lock_until = STK.camp_lock_until or {}
						STK.camp_lock_until[c.number] = t + 5.0
					end
				elseif t >= r.minute + 3.4 then
					local blk = {}
					for pk, pv in pairs(r.pack or {}) do
						if pv.last and r.minute - pv.last < 0.5 and pv.within then
							local nm = (pv.name or "?"):gsub("npc_dota_neutral_", "")
							local out_s = pv.outside and string.format("%.1f", pv.outside % 60) or "no"
							local re_s = pv.reentry and string.format("%.1f", pv.reentry % 60) or "-"
							blk[#blk + 1] = string.format("%s(o=%s,r=%s,pk=%.0f,d=%.0f)", nm, out_s, re_s, pv.peak or 0, pv.d or 0)
						end
					end
					report(string.format("miss %s st=%s cnt=%s->%s live=%s->%d ev=%s imp=%.2f exit=%.2f blk=%d[%s]",
						(r.c and r.c.tag) or "?", tostring(r.before_st), tostring(r.before),
						tostring(c and c.count or "?"), tostring(r.before_live), live_now,
						tostring(r.event == true), (r.impact or 0) % 60, (r.exit_t or 0) % 60,
						#blk, table.concat(blk, ", ")))
					learn(r)
					STK.camp_fails = STK.camp_fails or {}
					local gcf = (STK.camp_fails[k] or 0) + 1
					STK.camp_fails[k] = gcf
					local su = r.unit and STK.states[r.unit]
					local cf = 0
					if su then
						su.camp_fails = su.camp_fails or {}
						su.skip_camps = su.skip_camps or {}
						cf = (su.camp_fails[k] or 0) + 1
						su.camp_fails[k] = cf
					end
					if cf >= 2 or gcf >= 2 then
						STK.camp_fails[k] = 0
						STK.skip[k] = max(STK.skip[k] or 0, t + 180)
						if su then
							su.camp_fails[k] = 0
							su.skip_camps[k] = t + 300
							su.last_failed_camp = k
						end
						for _, st in pairs(STK.states) do
							if st.sticky_camp == k then st.sticky_camp = nil end
							if st.job and st.job.c and st.job.c.key == k and not st.job.shot then
								release(st)
							elseif st.job and st.job.second and st.job.second.c and st.job.second.c.key == k and not st.job.shot then
								st.job.second, st.job.fixed, st.job.via, st.job.tag, st.job.calcAt = nil, nil, nil, (st.job.c and st.job.c.tag) or nil, nil
							end
						end
						report(string.format("failed 2x on %s (unit=%s, u=%d, camp=%d) -> switching camp (skip unit 300s / camp 180s)", (r.c and r.c.tag) or k, tostring(r.unit), cf, gcf))
					end
					r.checked, changed = true, true
				end
			end
			if t > r.minute + 8 then
				STK.results[k] = nil
			else
				total = total + 1
				if r.confirmed then confirmed = confirmed + 1 end
			end
		end
		if changed then
			report(string.format("verified %d/%d", confirmed, total))
		end
	end

	function STK.reset(keep_tuning)
		local old_tuning = (keep_tuning and STK.cache and STK.cache.tuning) or {}
		local old_ids = (keep_tuning and STK.cache and STK.cache.ids) or {}
		local old_next = (keep_tuning and STK.cache and STK.cache.nextId) or #routes
		STK.states, STK.history, STK.results = {}, {}, {}
		STK.booked, STK.skip, STK.attempts = {}, {}, {}
		STK.camp_fails = {}
		STK.foes, STK.towers, STK.neutrals = {}, {}, {}
		STK.tasks = {}
		STK.brainTick = 0
		STK.last_tick = -100
		if not keep_tuning then
			STK.camps = {}
			STK.camp_stacks = {}
			STK.camp_lock_until = {}
			STK.camp_mode = {}
			STK.camp_mode_inited = {}
			STK.block_assign = {}
			STK.block_unit = {}
			STK.block_state = {}
			STK.block_seen_creeps = {}
			STK.refresh = -100
			STK.t, STK.hero, STK.player, STK.pid, STK.home, STK.team = nil, nil, nil, nil, nil, nil
		end
		STK.cache = {
			camps = (keep_tuning and STK.cache and STK.cache.camps) or {},
			tuning = old_tuning,
			ids = old_ids,
			nextId = old_next,
		}
	end

	function STK.reset_learning()
		if STK.cache then
			STK.cache.tuning = {}
			STK.cache.tuning_fails = {}
		end
		for _, s in pairs(STK.states or {}) do
			if s.job then s.job.calcAt = nil end
		end
		report("tuning reset")
	end

	function STK.on_game_end()
		STK.reset(false)
	end

	function STK.clear_unit(u_idx)
		local s = STK.states[u_idx]
		if s then
			discard(s)
			STK.states[u_idx] = nil
		end
		STK.tasks[u_idx] = nil
		S.unit_camp[u_idx] = nil
		S.stack_st[u_idx] = nil
	end

	function STK.get_camp_mode(key)
		return (key and STK.camp_mode and STK.camp_mode[key]) or "stack"
	end

	function STK.apply_side_defaults(force)
		local my_team = STK.team or S.team
		if not my_team and Heroes and Heroes.GetLocal then
			local me = Heroes.GetLocal()
			if me and Entity and Entity.GetTeamNum then my_team = Entity.GetTeamNum(me) end
		end
		if my_team ~= Enum.TeamNum.TEAM_RADIANT and my_team ~= Enum.TeamNum.TEAM_DIRE then return end
		local my_side = (my_team == Enum.TeamNum.TEAM_DIRE) and "dire" or "rad"
		local own_only = (not ui.stk_own_side) or ui.stk_own_side:Get()
		STK.camp_mode = STK.camp_mode or {}
		STK.camp_mode_inited = STK.camp_mode_inited or {}
		local changed = false
		for _, c in ipairs(STK.camps or {}) do
			local cs = camp_side(c)
			c.side = cs
			if c.key and cs and (force or STK.camp_mode_inited[c.key] ~= my_side) then
				STK.camp_mode_inited[c.key] = my_side
				local want = (own_only and cs ~= my_side) and "skip" or nil
				if STK.camp_mode[c.key] ~= want then
					if STK.camp_mode[c.key] == "block" and want ~= "block" then
						STK.release_blocker(c.key)
					end
					STK.camp_mode[c.key] = want
					changed = true
					if want == "skip" then
						for uid, s in pairs(STK.states or {}) do
							if s.sticky_camp == c.key then s.sticky_camp = nil end
							if s.job and s.job.c and s.job.c.key == c.key and not s.job.shot then
								release(s)
							end
						end
					end
				end
			end
		end
		if changed then STK.brainTick = 0 end
	end

	function STK.release_blocker(key)
		if not key or not STK.block_assign then return end
		local uid = STK.block_assign[key]
		STK.block_assign[key] = nil
		if uid then
			if STK.block_unit and STK.block_unit[uid] == key then STK.block_unit[uid] = nil end
			S.unit_camp[uid] = nil
			S.sent[uid] = nil
			S.force_one[uid] = true
			S.tick_t = 0
			S.force_mode_tick = true
		end
	end

	function STK.release_blocker_unit(uid)
		if not uid or not STK.block_unit then return end
		local key = STK.block_unit[uid]
		STK.block_unit[uid] = nil
		if key and STK.block_assign and STK.block_assign[key] == uid then
			STK.block_assign[key] = nil
		end
	end

	function STK.set_camp_mode(key, mode)
		if not key then return end
		if mode ~= "stack" and mode ~= "skip" and mode ~= "block" then mode = "stack" end
		STK.camp_mode = STK.camp_mode or {}
		local prev = STK.camp_mode[key] or "stack"
		if prev == mode then return end
		STK.camp_mode[key] = (mode == "stack") and nil or mode
		if prev == "block" and mode ~= "block" then
			STK.release_blocker(key)
		end
		if mode == "skip" or mode == "block" then
			for uid, s in pairs(STK.states or {}) do
				if s.sticky_camp == key then s.sticky_camp = nil end
				if s.job and s.job.c and s.job.c.key == key and not s.job.shot then
					release(s)
				end
			end
		end
		STK.brainTick = 0
		S.tick_t = 0
		S.force_mode_tick = true
		local c = STK.cache and STK.cache.camps and STK.cache.camps[key]
		local tag = (c and c.tag) or key
		local mlbl = (mode == "block") and L("chn_cm_block") or ((mode == "skip") and L("chn_cm_skip") or L("chn_cm_stack"))
		report(string.format("camp %s -> %s", tag, mode))
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format("%s: %s", tag, mlbl), 1.8)
		end
	end

	function STK.on_projectile(p)
		if not STK.t or not next(STK.booked) or not p or not p.source or not p.target or not p.isAttack then return end
		local tid = read(id_fn, p.target)
		local sid = read(id_fn, p.source)
		local recipient = tid and STK.states[tid]
		local j = recipient and recipient.job
		if j and j.shot and j.shot.k == sid then
			j.strike = true
			recipient.pending = nil
			recipient.lock = strikeLock(recipient, j)
		end
		local s = sid and STK.states[sid]
		if not s or not s.pending or s.pending.target ~= tid then return end
		local now = clock()
		if now < s.pending.at or now > s.pending.timeout + 0.15 then return end
		if s.job and s.job.shot and s.job.shot.k == s.pending.target then s.job.strike = true end
		s.lock = now + 0.035
		s.ready = max(s.ready, now + max(0.12, s.pending.period - s.pending.point))
		s.pending = nil
	end

	function STK.on_entity_hurt(e)
		if not STK.t or not next(STK.booked) or not e or not e.source or not e.target then return end
		local function confirm(u, v, own)
			local uid = read(id_fn, u)
			local vid = read(id_fn, v)
			local s = uid and STK.states[uid]
			local j = s and s.job
			if j and j.shot and j.shot.k == vid and (not own or s.melee) then
				j.strike, s.lock, s.pending = true, strikeLock(s, j), nil
			end
		end
		confirm(e.source, e.target, true)
		confirm(e.target, e.source, false)
	end

	function STK.on_unit_animation(e)
		if not STK.t or not next(STK.booked) or not e or not e.unit or not (e.sequenceName or ""):find("attack", 1, true) then return end
		local uid = read(id_fn, e.unit)
		local s = uid and STK.states[uid]
		if s and s.job and s.job.shot and s.melee then
			local shot = s.job.shot
			shot.swing = true
			shot.point = max(shot.point, clock() + max(0.035, min(1.5, e.castpoint or anim(s.u))))
			shot.timeout = shot.point + 0.45
			s.lock = shot.point
		elseif N.GetAttackTarget and uid and STK.history[uid] then
			local v = read(N.GetAttackTarget, e.unit)
			local vid = v and read(id_fn, v)
			local victim = vid and STK.states[vid]
			local j = victim and victim.job
			if j and j.shot and j.shot.k == uid then
				j.strike, victim.lock, victim.pending = true, strikeLock(victim, j), nil
			end
		end
	end

	function STK.on_stack_success(camp)
		if not camp or not STK.t or not next(STK.results) then return end
		local function location()
			if camp.position then return camp:position() end
			if camp.position_ then return camp.position_ end
			if camp.position_string then
				local x, y = camp:position_string():match("Vector%( *([%d%.%-]+), *([%d%.%-]+)")
				if x and y then return Vector(tonumber(x), tonumber(y), 0) end
			end
		end
		local p = read(location) or read(pos_fn, camp)
		if not p then return end
		local now_c = clock()
		for _, r in pairs(STK.results) do
			if not r.checked and abs(now_c - r.minute) < 5.0 and (min(dist(p, r.c.spawn), dist(p, r.c.mid)) < 260 or inside(r.c, p, 120)) then
				r.event = true
				report("event " .. (r.c.tag or "?"))
			end
		end
	end

	-- Reconcile live camp stack counts downward & reset to 0 when creeps are killed/cleared
	local function reconcileCampCounts(me)
		local t = STK.t or clock()
		local sec = t % 60
		local observers = {}
		if me and read(E.IsAlive, me) then
			local mp = read(pos_fn, me)
			if mp then observers[#observers + 1] = mp end
		end
		for _, u in ipairs(S.units or {}) do
			if H.alive_npc(u) then
				local up = read(pos_fn, u)
				if up then observers[#observers + 1] = up end
			end
		end
		for _, c in ipairs(STK.camps or {}) do
			local live_n = 0
			for _, v in ipairs(STK.neutrals or {}) do
				if inside(c, v.p, 110) then live_n = live_n + 1 end
			end
			local is_pulling = (STK.booked[c.key] ~= nil) and (sec >= 49.5 or sec <= 5.0)
			local locked = t < ((STK.camp_lock_until and STK.camp_lock_until[c.number]) or 0)
			if c.clear and live_n == 0 then
				STK.camp_stacks[c.number] = 0
				if STK.camp_lock_until then STK.camp_lock_until[c.number] = nil end
			elseif live_n > 0 then
				local vis_st = max(1, math.ceil(live_n / 3))
				local eng_packs = c.has_count and ((c.count or 0) + 1) or 0
				if is_pulling or locked then
					STK.camp_stacks[c.number] = max(STK.camp_stacks[c.number] or 0, (eng_packs > 0) and eng_packs or vis_st)
				elseif eng_packs > 0 then
					STK.camp_stacks[c.number] = eng_packs
				else
					STK.camp_stacks[c.number] = vis_st
				end
			elseif not is_pulling and not locked then
				local fog_vis = (FogOfWar and FogOfWar.IsPointVisible) and read(FogOfWar.IsPointVisible, c.mid)
				local near_obs = (fog_vis == true)
				if fog_vis == nil then
					for _, op in ipairs(observers) do
						if dist(op, c.mid) <= 320 then
							near_obs = true
							break
						end
					end
				end
				if near_obs then
					STK.camp_stacks[c.number] = 0
				else
					local c_packs = campPacks(c)
					if c_packs > 0 then
						STK.camp_stacks[c.number] = c_packs
					end
				end
			end
		end
	end

	function STK.on_entity_killed(e)
		local target = e and e.target
		local k = target and read(id_fn, target)
		if not k then return end
		local s = STK.states[k]
		if s and same(target, s.u) then
			discard(s)
			STK.states[k] = nil
			STK.brainTick = 0
		end
		-- Trigger instant camp stack recount whenever a neutral creep dies near a camp
		local nm = (read(N.GetUnitName, target) or ""):lower()
		local is_neut = (read(N.IsNeutral, target) == true) or nm:find("npc_dota_neutral_", 1, true)
		if is_neut or STK.history[k] then
			local kp = (STK.history[k] and STK.history[k].p) or read(pos_fn, target)
			STK.refresh = -1
			if STK.cache then STK.cache.scanAt = -1 end
			STK.vis_refresh_at = 0
			if kp then
				for _, c in ipairs(STK.camps or {}) do
					if inside(c, kp, 150) then
						if STK.camp_lock_until then STK.camp_lock_until[c.number] = nil end
						local cur = STK.camp_stacks[c.number] or 0
						if cur > 0 then
							-- Check if any other living neutral remains inside this camp right now
							local rem = 0
							for hk, hv in pairs(STK.history or {}) do
								if hk ~= k and hv.p and inside(c, hv.p, 120) then rem = rem + 1 end
							end
							if rem == 0 then
								STK.camp_stacks[c.number] = 0
								if STK.block_seen_creeps then STK.block_seen_creeps[c.key] = nil end
							else
								local est = max(1, math.ceil(rem / 3))
								STK.camp_stacks[c.number] = min(cur, est)
							end
						end
					end
				end
			end
		end
		STK.history[k] = nil
		if STK.cache.entities then STK.cache.entities[k] = nil end
	end

	function STK.refresh_visuals(me)
		if not me then return end
		local t = clock()
		if t < (STK.vis_refresh_at or 0) then return end
		STK.vis_refresh_at = t + 0.35
		STK.hero = me
		STK.team = S.team or read(E.GetTeamNum, me)
		STK.t = t
		pcall(scanCamps)
		local list = {}
		local hist = {}
		local team = STK.team
		for _, u in pairs(read(NPCs.GetAll) or {}) do
			if u and read(E.IsAlive, u) and not read(E.IsDormant, u) and read(N.IsVisible, u)
				and not read(N.IsWaitingToSpawn, u) then
				local side = read(E.GetTeamNum, u)
				if side ~= team and (side == 4 or read(N.IsNeutral, u)) and not read(N.IsBoss, u) then
					local nm = read(N.GetUnitName, u) or ""
					if read(N.IsCreep, u) or nm:find("npc_dota_neutral_", 1, true) then
						local k = read(id_fn, u)
						local v = { u = u, k = k, p = pos_fn(u), hp = read(E.GetHealth, u) or 0 }
						list[#list + 1] = v
						if k then hist[k] = v end
					end
				end
			end
		end
		STK.neutrals = list
		STK.history = hist
		pcall(reconcileCampCounts, me)
	end

	function STK.on_entity_destroy(u)
		if not u or not STK.t then return end
		local k = read(id_fn, u)
		if k and (STK.states[k] or STK.history[k]) then
			STK.on_entity_killed({ target = u })
		end
	end

	function STK.tick(me, stack_list, now, cur_min, force_ids)
		if not me then return end
		local t = clock()
		if (STK.hero and not same(STK.hero, me)) or (STK.t and t < STK.t - 0.25) then
			STK.reset(false)
		end
		STK.hero = me
		STK.player = Players and Players.GetLocal and Players.GetLocal() or nil
		STK.team = S.team or read(E.GetTeamNum, me)
		STK.pid = S.pid or (Hero.GetPlayerID and read(Hero.GetPlayerID, me)) or 0
		STK.home = H.fountain(STK.team)
		STK.t = t

		local sec = t % 60
		local minute = math.max(120, (math.floor(t / 60) + 1) * 60)
		local first = (STK.cache.cycle ~= minute)
		if first then
			for _, s in pairs(STK.states) do s.search = nil end
			STK.cache.cycle, STK.cache.scanAt, STK.refresh = minute, -1, -1
			STK.skip, STK.attempts = {}, {}
			STK.cache.verifyAt = minute + 0.32
			STK.brainTick = 0
		end
		if STK.cache.verifyAt and t >= STK.cache.verifyAt then
			STK.refresh, STK.cache.verifyAt = -1, nil
			if next(STK.results) and sec < 3 then STK.cache.verifyAt = t + 0.65 end
		end

		local ok_c, err_c = pcall(scanCamps)
		if not ok_c then report(err_c) end
		verify()

		if (not stack_list) or #stack_list == 0 then
			for k, old in pairs(STK.states) do discard(old); STK.states[k] = nil end
			return
		end

		local units = scanEnv(stack_list, force_ids)
		pcall(reconcileCampCounts, me)
		observe()
		schedule(units)
		for _, s in ipairs(units) do
			local ok_u, err_u = pcall(runUnit, s)
			if not ok_u then
				report(err_u)
				release(s, 1)
			end
		end
		STK.last_tick = t
	end
end

function H.run_farm_group(me, farm_list, now, cur_min)
	if not farm_list or #farm_list == 0 then return end
	H.load_camps()
	if S.farm_skip_min ~= cur_min then
		S.farm_skip = {}
		S.farm_skip_min = cur_min
	end
	local active = {}
	local camp_units = {}
	local camp_neut_cache = {}
	local camp_hp_cache = {}
	local camp_anc_cache = {}
	local function get_neut(c)
		local n = camp_neut_cache[c.id]
		if n == nil then
			n = H.camp_neutrals(c)
			camp_neut_cache[c.id] = n
			local hp, has_anc = 0, false
			for _, m in ipairs(n) do
				if H.alive_npc(m) then
					hp = hp + (Entity.GetHealth(m) or 0)
					if NPC.IsAncient and NPC.IsAncient(m) then has_anc = true end
				end
			end
			camp_hp_cache[c.id] = hp
			camp_anc_cache[c.id] = has_anc
		end
		return n, camp_hp_cache[c.id] or 0, camp_anc_cache[c.id] == true
	end
	local function farm_camp_ok(c)
		if not H.is_small_farm_camp(c) then return false end
		if S.camp_cleared[c.id] == cur_min or S.farm_skip[c.id] == cur_min then return false end
		if H.danger_score(c.pos, now) > 0.75 then return false end
		local n, hp, has_anc = get_neut(c)
		if has_anc or #n >= 7 or hp >= 2200 then
			S.farm_skip[c.id] = cur_min
			H.log(string.format("[FRM] skip camp#%d (%.0f,%.0f) n=%d hp=%d anc=%s",
				c.id, c.pos.x, c.pos.y, #n, math.floor(hp), tostring(has_anc)))
			return false
		end
		return true
	end
	local function count_list(list_c)
		local cnt = 0
		for _, o in ipairs(list_c or {}) do if o then cnt = cnt + 1 end end
		return cnt
	end
	-- Pass 1: flee low-HP units and validate existing camp assignments
	for _, u in ipairs(farm_list) do
		local idx = H.idx(u)
		local up = Entity.GetAbsOrigin(u)
		if up then
			if H.should_flee(u, now, 22, 48, 850) then
				S.unit_camp[idx] = nil
				local own_f = H.fountain(S.team)
				if H.dist2d(up, own_f) > 350 then
					H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "frmflee", 1.2, nil, true)
				end
			else
				local c = S.unit_camp[idx]
				if c and not farm_camp_ok(c) then
					c = nil
					S.unit_camp[idx] = nil
				end
				local entry = { u = u, idx = idx, p = up, camp = c }
				active[#active + 1] = entry
				if c then
					camp_units[c.id] = camp_units[c.id] or {}
					camp_units[c.id][#camp_units[c.id] + 1] = entry
				end
			end
		end
	end
	if #active == 0 then return end
	-- Determine available own-side small camps & split policy (e.g. 5 creeps -> 3 + 2)
	local n_ok = 0
	for _, cc in ipairs(S.camps or {}) do
		if farm_camp_ok(cc) then n_ok = n_ok + 1 end
	end
	local n_u = #active
	local max_groups, max_cap
	if n_ok <= 1 then
		max_groups, max_cap = 1, n_u
	elseif n_u == 5 then
		max_groups, max_cap = 2, 3
	elseif n_u <= 4 then
		max_groups, max_cap = 2, 2
	else
		max_groups = math.min(n_ok, 3)
		max_cap = math.ceil(n_u / max_groups)
	end
	-- Trim any camp beyond max_cap (and allow at most one camp of 3 when n_u == 5)
	local big_group_used = false
	local function cap_for_camp(cid)
		if n_u == 5 and n_ok >= 2 then
			return (big_group_used and 2) or 3
		end
		return max_cap
	end
	for cid, list_c in pairs(camp_units) do
		local n_here = count_list(list_c)
		if n_here > 0 and list_c[1] and list_c[1].camp then
			local cap = cap_for_camp(cid)
			if n_here > cap then
				table.sort(list_c, function(a, b)
					return H.dist2d(a.p, a.camp.pos) < H.dist2d(b.p, b.camp.pos)
				end)
				for i = cap + 1, #list_c do
					list_c[i].camp = nil
					S.unit_camp[list_c[i].idx] = nil
					list_c[i] = nil
				end
				n_here = cap
			end
			if n_u == 5 and n_ok >= 2 and n_here == 3 then
				big_group_used = true
			end
		end
	end
	local function add_to_camp(entry, c)
		if entry.camp and entry.camp.id == c.id then return end
		if entry.camp and camp_units[entry.camp.id] then
			local old = camp_units[entry.camp.id]
			for i = #old, 1, -1 do
				if old[i] and old[i].idx == entry.idx then table.remove(old, i); break end
			end
		end
		entry.camp = c
		S.unit_camp[entry.idx] = c
		camp_units[c.id] = camp_units[c.id] or {}
		camp_units[c.id][#camp_units[c.id] + 1] = entry
		H.log(string.format("[FRM] assign u=%d -> camp#%d (%.0f,%.0f) pair=%d",
			entry.idx, c.id, c.pos.x, c.pos.y, count_list(camp_units[c.id])))
	end
	-- Pass 2: if a traveling/free unit passes close to another active camp that needs help, join it
	for _, entry in ipairs(active) do
		local own_d = entry.camp and H.dist2d(entry.p, entry.camp.pos) or math.huge
		local own_n = entry.camp and count_list(camp_units[entry.camp.id]) or 0
		if (not entry.camp) or (own_d > 420 and own_n <= 1) then
			local best_c, best_d = nil, 700
			for cid, list_c in pairs(camp_units) do
				local n_here = count_list(list_c)
				local ref_c = nil
				for _, o in ipairs(list_c) do
					if o then ref_c = ref_c or o.camp end
				end
				local target_cap = (n_u == 5 and n_ok >= 2) and (big_group_used and 2 or 3) or max_cap
				if ref_c and (not entry.camp or ref_c.id ~= entry.camp.id) and n_here > 0 and n_here < target_cap and farm_camp_ok(ref_c) then
					local neut = get_neut(ref_c)
					if #neut > 0 then
						local d_other = H.dist2d(entry.p, ref_c.pos)
						if d_other < best_d and ((not entry.camp) or d_other <= own_d * 0.70) then
							best_d = d_other
							best_c = ref_c
						end
					end
				end
			end
			if best_c then
				add_to_camp(entry, best_c)
				if n_u == 5 and n_ok >= 2 and count_list(camp_units[best_c.id]) == 3 then
					big_group_used = true
				end
			end
		end
	end
	-- Pass 3: pair into groups (2+2 for 4, 3+2 for 5, all on 1 camp if only 1 available)
	local occupied = {}
	local n_groups = 0
	for cid, list_c in pairs(camp_units) do
		if count_list(list_c) > 0 then
			occupied[cid] = true
			n_groups = n_groups + 1
		end
	end
	for _, entry in ipairs(active) do
		if not entry.camp then
			-- 3a: fill any existing active camp that has < 2 creeps first
			local chosen, chosen_d = nil, math.huge
			for cid, list_c in pairs(camp_units) do
				local n_here, ref_c = count_list(list_c), nil
				for _, o in ipairs(list_c) do if o then ref_c = ref_c or o.camp end end
				if ref_c and n_here == 1 and farm_camp_ok(ref_c) then
					local dc = H.dist2d(entry.p, ref_c.pos)
					if dc < chosen_d then chosen_d, chosen = dc, ref_c end
				end
			end
			-- 3b: claim a new free own-side small camp while under max_groups
			if (not chosen) and n_groups < max_groups then
				local skip_map = {}
				for k, v in pairs(occupied) do skip_map[k] = v end
				for _, cc in ipairs(S.camps or {}) do
					if (not skip_map[cc.id]) and (not farm_camp_ok(cc)) then skip_map[cc.id] = true end
				end
				chosen = H.pick_camp(entry.p, skip_map, true, cur_min, now)
			end
			-- 3c: all groups filled (e.g. 5th creep for 3+2, or only 1 camp available) -> join closest group under cap
			if not chosen then
				local best_d = math.huge
				for cid, list_c in pairs(camp_units) do
					local n_here, ref_c = count_list(list_c), nil
					for _, o in ipairs(list_c) do if o then ref_c = ref_c or o.camp end end
					local allowed_cap = (n_u == 5 and n_ok >= 2) and (big_group_used and 2 or 3) or max_cap
					if ref_c and n_here > 0 and n_here < allowed_cap and farm_camp_ok(ref_c) then
						local dc = H.dist2d(entry.p, ref_c.pos)
						if dc < best_d then best_d, chosen = dc, ref_c end
					end
				end
			end
			if chosen then
				local was_new = not occupied[chosen.id]
				add_to_camp(entry, chosen)
				if was_new then
					occupied[chosen.id] = true
					n_groups = n_groups + 1
				end
				if n_u == 5 and n_ok >= 2 and count_list(camp_units[chosen.id]) == 3 then
					big_group_used = true
				end
			else
				-- All own-side small camps cleared/skipped this minute: wait safely outside the closest own-side small camp box
				local wait_c, wait_d = nil, math.huge
				for _, cc in ipairs(S.camps or {}) do
					if H.is_small_farm_camp(cc) and H.danger_score(cc.pos, now) <= 0.75 then
						local dc = H.dist2d(entry.p, cc.pos)
						if dc < wait_d then wait_d = dc; wait_c = cc end
					end
				end
				if wait_c then
					local wp = wait_c.stand_pos or wait_c.pos
					if H.dist2d(entry.p, wp) > 280 then
						H.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wp, "frmwait" .. wait_c.id, 2.0, nil, false)
					end
				end
			end
		end
	end
	-- Pass 4: issue attack/spell/move orders (spread damage claims cleanly across groups)
	local cleared_now = {}
	for _, entry in ipairs(active) do
		local camp = entry.camp
		if camp and not cleared_now[camp.id] then
			local neut = get_neut(camp)
			local d = H.dist2d(entry.p, camp.pos)
			if #neut > 0 then
				local claims = S.unit_claims
				local u_dmg = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(entry.u)) or 40
				local sorted = {}
				for i = 1, #neut do sorted[i] = neut[i] end
				table.sort(sorted, function(a, b)
					local ra = Entity.GetHealth(a) - (claims[H.idx(a)] or 0)
					local rb = Entity.GetHealth(b) - (claims[H.idx(b)] or 0)
					return ra < rb
				end)
				local tgt = sorted[1]
				for _, cand in ipairs(sorted) do
					if (Entity.GetHealth(cand) - (claims[H.idx(cand)] or 0)) > 0 then tgt = cand; break end
				end
				local tid = H.idx(tgt)
				claims[tid] = (claims[tid] or 0) + u_dmg
				H.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(tgt), "frmhit" .. tid, 1.0, tgt)
				if #neut >= 2 or Entity.GetHealth(tgt) >= 220 then
					H.cast_creep_spells(me, { entry.u }, tgt, now, true)
				end
			elseif d < 220 then
				S.camp_cleared[camp.id] = cur_min
				cleared_now[camp.id] = true
				H.log(string.format("[FRM] cleared camp#%d (%.0f,%.0f)", camp.id, camp.pos.x, camp.pos.y))
				for _, o in ipairs(camp_units[camp.id] or {}) do
					if o then S.unit_camp[o.idx] = nil end
				end
			else
				H.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, camp.pos, "frmmv" .. camp.id, 1.5, nil, false)
			end
		end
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
		if u ~= hero and H.alive_npc(u) and not (NPC.IsIllusion and NPC.IsIllusion(u))
			and Entity.GetTeamNum(u) == team and NPC.IsControllableByPlayer(u, pid) then
			local m = Z.spell(u, "chen_martyrdom")
			if m or Z.spell(u, "chen_anoint") then
				out[#out + 1] = { unit = u, martyr = m }
			end
		end
	end
	S.z.creeps = out
end

function Z.barrier_total(target, dtype)
	local shields = (NPC.GetBarriers and NPC.GetBarriers(target)) or {}
	local function sh(kind) return (shields[kind] and shields[kind].current) or 0 end
	local typed = 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then typed = sh("magic")
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then typed = sh("physical")
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then typed = math.max(sh("physical"), sh("magic")) end
	return sh("all") + typed
end

function Z.prune_in_flight(now)
	local list = S.z.in_flight
	if not list or #list == 0 then return end
	local keep = {}
	for i = 1, #list do
		local e = list[i]
		if e and now < (e.impact_at or 0) and H.attackable(e.target) then
			keep[#keep + 1] = e
		end
	end
	S.z.in_flight = keep
end

function Z.pending_dmg(target, now)
	Z.prune_in_flight(now)
	local list = S.z.in_flight
	if not list or #list == 0 then return 0 end
	local tid = H.idx(target)
	local sum = 0
	for i = 1, #list do
		local e = list[i]
		if e and e.tid == tid then
			sum = sum + (e.dmg or 0)
		end
	end
	return sum
end

function Z.push_in_flight(target, dmg, flight_sec, now)
	if not dmg or dmg <= 0 or not H.attackable(target) then return end
	if not S.z.in_flight then S.z.in_flight = {} end
	S.z.in_flight[#S.z.in_flight + 1] = {
		target = target,
		tid = H.idx(target),
		dmg = dmg,
		impact_at = now + math.max(0.25, flight_sec or 0.45) + 0.12,
	}
end

function Z.plan(hero, target, ignore_dist, cap_override, include_zealot)
	local innate = NPC.GetAbility(hero, "chen_zealot")
	local talent = NPC.GetAbility(hero, "special_bonus_unique_chen_zealot")
	local hp_bonus = (talent and Ability.GetLevel(talent) > 0) and H.special(innate, "bonus_hp", 25) or 0
	local amp = H.special(innate, "damage_bonus", 0)
	local tpos = Entity.GetAbsOrigin(target)
	local ref_martyr = nil
	local candidates = {}
	for _, row in ipairs(S.z.creeps) do
		local u = row.unit
		if H.alive_npc(u) then
			if row.martyr and not ref_martyr then ref_martyr = row.martyr end
			if row.martyr and Z.ready(u, row.martyr) then
				local r = Ability.GetCastRange(row.martyr); if r <= 0 then r = 500 end
				if ignore_dist or H.dist2d(Entity.GetAbsOrigin(u), tpos) <= r then
					candidates[#candidates + 1] = {
						unit = u,
						is_martyr = true,
						hp = Entity.GetHealth(u),
						raw = Z.sacrifice_dmg(u, row.martyr, hp_bonus, amp),
					}
				end
			elseif not row.martyr and Z.ready(u, Z.spell(u, "chen_anoint")) then
				if ignore_dist or H.dist2d(Entity.GetAbsOrigin(u), tpos) <= 500 then
					candidates[#candidates + 1] = {
						unit = u,
						is_martyr = false,
						hp = Entity.GetHealth(u),
						raw = Z.sacrifice_dmg(u, nil, hp_bonus, amp),
					}
				end
			end
		end
	end
	if include_zealot and innate and Entity.IsAbility(innate) and not Ability.IsPassive(innate)
		and Ability.GetLevel(innate) > 0 and Ability.IsCastable(innate, NPC.GetMana(hero)) then
		local hpos = Entity.GetAbsOrigin(hero)
		if ignore_dist or (hpos and H.dist2d(hpos, tpos) <= 500) then
			local z_hp = H.special(innate, "health_min", 0)
			if z_hp <= 0 then
				local lvl = (NPC.GetCurrentLevel and NPC.GetCurrentLevel(hero)) or 1
				z_hp = 400 + math.max(0, lvl - 1) * 50
				local t4 = NPC.GetAbility(hero, "special_bonus_unique_chen_4")
				if t4 and Ability.GetLevel(t4) > 0 then z_hp = z_hp + 1300 end
			end
			if hp_bonus > 0 then z_hp = z_hp * (1 + hp_bonus / 100) end
			candidates[#candidates + 1] = {
				unit = nil,
				is_virtual = true,
				is_martyr = true,
				hp = z_hp,
				raw = (25 + z_hp * 0.20) * (1 + amp / 100),
			}
		end
	end
	table.sort(candidates, function(a, b)
		if a.is_martyr ~= b.is_martyr then return a.is_martyr end
		return a.hp > b.hp
	end)
	local max_creeps = math.min(5, math.max(1, cap_override or (ui.z_max_creeps and ui.z_max_creeps:Get()) or 4))
	local count = math.min(#candidates, max_creeps)
	local steps, step_raw, step_is_martyr = {}, {}, {}
	local raw = 0
	local needs_zealot, zealot_raw = false, 0
	for i = 1, count do
		local item = candidates[i]
		if item.is_virtual then
			needs_zealot = true
			zealot_raw = item.raw
		elseif item.unit then
			local k = #steps + 1
			steps[k] = item.unit
			step_raw[k] = item.raw
			step_is_martyr[k] = item.is_martyr
		end
		raw = raw + item.raw
	end
	local mult = 1.0
	local dtype = ref_martyr and Ability.GetDamageType(ref_martyr) or 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then
		mult = NPC.GetMagicalArmorDamageMultiplier(target)
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then
		mult = NPC.GetArmorDamageMultiplier(target)
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then
		mult = math.max(0, math.min(1, NPC.GetArmorDamageMultiplier(target), NPC.GetMagicalArmorDamageMultiplier(target)))
	end
	local barrier = Z.barrier_total(target, dtype)
	local amount = math.max(0, math.floor(raw * mult - barrier))
	return {
		target = target,
		steps = steps,
		step_raw = step_raw,
		step_is_martyr = step_is_martyr,
		needs_zealot = needs_zealot,
		zealot_raw = zealot_raw,
		mult = mult,
		dtype = dtype,
		amount = amount,
		raw = math.floor(raw + 0.5),
		index = 1,
	}
end

function Z.find_replacement_zealot(target, used, hero_opt)
	local tpos = Entity.GetAbsOrigin(target)
	if not tpos then return nil, nil end
	local pid = S.pid or 0
	local function pick_from(list, max_t_dist)
		for _, cand in ipairs(list or {}) do
			if cand and cand ~= hero_opt and H.alive_npc(cand) and not (NPC.IsIllusion and NPC.IsIllusion(cand))
				and Entity.GetTeamNum(cand) == S.team and NPC.IsControllableByPlayer(cand, pid) then
				local cid = H.idx(cand)
				if not used[cid] then
					local cpos = max_t_dist and Entity.GetAbsOrigin(cand) or nil
					if (not max_t_dist) or (cpos and tpos and H.dist2d(cpos, tpos) <= max_t_dist) then
						local m = Z.spell(cand, "chen_martyrdom")
						if m and Z.ready(cand, m) then return cand, cid end
					end
				end
			end
		end
		return nil, nil
	end
	local cand, cid = pick_from(NPCs.InRadius(tpos, 650, S.team, Enum.TeamType.TEAM_FRIEND, true, true), nil)
	if cand then return cand, cid end
	if hero_opt then
		local hpos = Entity.GetAbsOrigin(hero_opt)
		if hpos then
			cand, cid = pick_from(NPCs.InRadius(hpos, 700, S.team, Enum.TeamType.TEAM_FRIEND, true, true), 900)
			if cand then return cand, cid end
		end
	end
	return nil, nil
end

function Z.advance(now)
	local z = S.z
	local c = z.chain
	if not c then return end
	if not H.attackable(c.target) then
		H.log("[Z] done (target gone)")
		z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.10
		return
	end
	if now > (c.deadline or 0) then
		H.log("[Z] abort (deadline)")
		z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.10
		return
	end
	local invuln = NPC.HasState(c.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
	local tpos = Entity.GetAbsOrigin(c.target)
	local mult = c.mult or 1.0
	local states = c.states
	local sent = c.sent
	local first_sent = c.first_sent
	if not first_sent then first_sent = {}; c.first_sent = first_sent end
	local retries = c.retries
	local flight = c.flight
	local used = c.used
	local anointed = c.anointed

	-- If chain counted on a ready Zealot summon, cast chen_zealot and wait for the spawned unit
	if c.needs_zealot and not c.zealot_done then
		if not c.zealot_cast then
			local me_z = H.local_chen()
			if me_z and H.cast_hero(me_z, "zealot") then
				c.zealot_cast = true
				c.zealot_at = now
				c.zealot_seen_cd = false
				c.deadline = math.max(c.deadline or 0, now + 3.5)
				H.log(string.format("[Z] zealot_summon tgt=%d raw=%.0f", H.idx(c.target), c.zealot_raw or 0))
			else
				c.zealot_done = true
				H.log("[Z] zealot_summon_fail (not castable)")
			end
		else
			local me_z = H.local_chen()
			local innate = me_z and NPC.GetAbility and NPC.GetAbility(me_z, "chen_zealot") or nil
			local z_phase = innate and Ability.IsInAbilityPhase and (H.try(Ability.IsInAbilityPhase, innate) == true) or false
			local z_cd = innate and Entity.IsAbility(innate) and not Ability.IsCastable(innate, NPC.GetMana(me_z)) or false
			if z_phase or z_cd then c.zealot_seen_cd = true end
			local cand, cid = Z.find_replacement_zealot(c.target, used, me_z)
			if cand then
				local k = #c.steps + 1
				c.steps[k] = cand
				c.step_raw[k] = c.zealot_raw or 0
				c.step_is_martyr[k] = true
				states[k] = "ready"
				retries[k] = 0
				used[cid] = true
				c.zealot_done = true
				c.deadline = math.max(c.deadline or 0, now + 2.5)
				H.log(string.format("[Z] zealot_ready #%d u=%d", k, cid))
			elseif (not z_phase) and (now - (c.zealot_at or now)) >= 2.00 then
				c.zealot_done = true
				local hp = me_z and Entity.GetAbsOrigin(me_z) or nil
				local td = (hp and tpos) and H.dist2d(hp, tpos) or -1
				H.log(string.format("[Z] zealot_timeout dt=%.2f cd=%s tgt_d=%.0f", now - (c.zealot_at or now), tostring(c.zealot_seen_cd == true), td))
			end
		end
	end

	-- Pass 1: advance in-progress anoint & sacrifice steps
	for i = 1, #c.steps do
		local st = states[i]
		local u = c.steps[i]
		if st == "sacrifice" then
			local dt = now - (sent[i] or now)
			local dt_first = now - (first_sent[i] or sent[i] or now)
			if not H.alive_npc(u) then
				if dt_first >= 0.20 then
					Z.push_in_flight(c.target, (c.step_raw[i] or 0) * mult, flight[i] or 0.45, now)
					states[i] = "done"
					H.log(string.format("[Z] martyr_done #%d (sacrificed dt=%.2f)", i, dt_first))
				else
					states[i] = "skip"
					H.log(string.format("[Z] martyr_skip #%d (killed_early dt=%.2f)", i, dt_first))
				end
			else
				local m = Z.spell(u, "chen_martyrdom")
				local in_phase = m and Ability.IsInAbilityPhase and (H.try(Ability.IsInAbilityPhase, m) == true) or false
				if (not m or not Z.ready(u, m)) and (not in_phase) and dt >= 0.25 then
					Z.push_in_flight(c.target, (c.step_raw[i] or 0) * mult, flight[i] or 0.45, now)
					states[i] = "done"
					H.log(string.format("[Z] martyr_done #%d (cd_started dt=%.2f)", i, dt_first))
				elseif (not in_phase) and dt >= (c.manual and 1.80 or 0.70) then
					if (retries[i] or 0) < 2 and not invuln then
						local cr = m and Ability.GetCastRange(m) or 500; if cr <= 0 then cr = 500 end
						local dist = H.dist2d(Entity.GetAbsOrigin(u), tpos)
						if c.manual or dist <= cr then
							if m then Ability.CastTarget(m, c.target) end
							sent[i] = now
							flight[i] = dist / 1000
							retries[i] = (retries[i] or 0) + 1
							c.deadline = math.max(c.deadline or 0, now + 2.5)
							H.log(string.format("[Z] martyr_retry #%d attempt=%d", i, retries[i]))
						else
							states[i] = "skip"
							H.log(string.format("[Z] martyr_skip #%d (oor %.0f>%.0f)", i, dist, cr))
						end
					else
						states[i] = "skip"
						H.log(string.format("[Z] martyr_skip #%d (retry_exhausted)", i))
					end
				end
			end
		elseif st == "anoint" then
			local dt = now - (sent[i] or now)
			if not H.alive_npc(u) then
				local cand, cid = Z.find_replacement_zealot(c.target, used)
				if cand then
					c.steps[i] = cand
					used[cid] = true
					states[i] = "ready"
					c.step_is_martyr[i] = true
					anointed[i] = true
					H.log(string.format("[Z] anoint_swap #%d -> %d", i, cid))
				elseif dt >= 0.45 then
					states[i] = "skip"
					H.log(string.format("[Z] anoint_skip #%d (no_replacement dt=%.2f)", i, dt))
				end
			elseif Z.spell(u, "chen_martyrdom") then
				states[i] = "ready"
				c.step_is_martyr[i] = true
				anointed[i] = true
			elseif dt >= 0.95 then
				states[i] = "skip"
				H.log(string.format("[Z] anoint_skip #%d (timeout dt=%.2f)", i, dt))
			end
		elseif st == "approach" then
			local dt = now - (sent[i] or now)
			if not H.alive_npc(u) then
				states[i] = "skip"
			elseif dt >= 2.20 then
				states[i] = "skip"
				H.log(string.format("[Z] approach_skip #%d (timeout dt=%.2f)", i, dt))
			else
				local dist = H.dist2d(Entity.GetAbsOrigin(u), tpos)
				if dist <= 520 or Z.spell(u, "chen_martyrdom") then
					states[i] = "ready"
				elseif (now - (c.move_at or 0)) >= 0.35 then
					c.move_at = now
					local pl = Players and Players.GetLocal and Players.GetLocal() or nil
					if pl then
						Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, tpos, nil,
							ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, nil, false)
					end
					c.deadline = math.max(c.deadline or 0, now + 2.5)
				end
			end
		end
	end

	-- Pass 2: sequential dispatch for manual hotkey, simultaneous burst for auto-killsteal
	local pending = Z.pending_dmg(c.target, now)
	local eff_hp = Entity.GetHealth(c.target) + Z.barrier_total(c.target, c.dtype) - pending
	local queued_dmg = 0
	for i = 1, #c.steps do
		if states[i] == "sacrifice" or states[i] == "anoint" or states[i] == "approach" or (states[i] == "ready" and anointed[i]) then
			queued_dmg = queued_dmg + (c.step_raw[i] or 0) * mult
		end
	end

	if c.manual then
		-- Strictly one creep at a time: Anoint -> Martyrdom -> next creep
		local busy_now = false
		for i = 1, #c.steps do
			local st = states[i]
			if st == "anoint" or st == "sacrifice" or st == "approach" then
				busy_now = true; break
			end
		end
		if (not busy_now) and (not invuln) then
			local me_ks = H.local_chen()
			if me_ks and ui.ks_on and ui.ks_on:Get() and H.run_killsteal(me_ks, now, c.target) then
				H.log(string.format("[Z] seq_stop tgt=%d (ks_fired)", H.idx(c.target)))
				z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.12
				return
			end
			for i = 1, #c.steps do
				if states[i] == "ready" then
					local u = c.steps[i]
					local step_dmg = (c.step_raw[i] or 0) * mult
					if not H.alive_npc(u) then
						states[i] = "skip"
					else
						local dist = H.dist2d(Entity.GetAbsOrigin(u), tpos)
						local m = Z.spell(u, "chen_martyrdom")
						if m then
							if Z.ready(u, m) and dist <= 1200 then
								Ability.CastTarget(m, c.target)
								states[i] = "sacrifice"
								sent[i] = now
								first_sent[i] = now
								flight[i] = dist / 1000
								c.deadline = math.max(c.deadline or 0, now + 3.0)
								H.log(string.format("[Z] seq_martyr #%d u=%d dist=%.0f d=%.0f", i, H.idx(u), dist, step_dmg))
								break
							else
								states[i] = "skip"
							end
						else
							local an = Z.spell(u, "chen_anoint")
							if Z.ready(u, an) and dist <= 520 then
								Ability.CastNoTarget(an)
								states[i] = "anoint"
								anointed[i] = true
								sent[i] = now
								c.deadline = math.max(c.deadline or 0, now + 2.8)
								H.log(string.format("[Z] seq_anoint #%d u=%d dist=%.0f d=%.0f", i, H.idx(u), dist, step_dmg))
								break
							elseif Z.ready(u, an) and dist <= 1200 then
								states[i] = "approach"
								sent[i] = now
								c.move_at = now
								local pl = Players and Players.GetLocal and Players.GetLocal() or nil
								if pl then
									Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, tpos, nil,
										ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, nil, false)
								end
								c.deadline = math.max(c.deadline or 0, now + 3.2)
								H.log(string.format("[Z] seq_approach #%d u=%d dist=%.0f", i, H.idx(u), dist))
								break
							else
								states[i] = "skip"
							end
						end
					end
				end
			end
		end
	elseif not invuln then
		local order = {}
		for i = 1, #c.steps do
			if states[i] == "ready" and anointed[i] then order[#order + 1] = i end
		end
		for i = 1, #c.steps do
			if states[i] == "ready" and not anointed[i] then order[#order + 1] = i end
		end
		for _, i in ipairs(order) do
			local u = c.steps[i]
			local is_an = anointed[i]
			local step_dmg = (c.step_raw[i] or 0) * mult
			if not H.alive_npc(u) then
				states[i] = "skip"
			elseif is_an or eff_hp > queued_dmg then
				local dist = H.dist2d(Entity.GetAbsOrigin(u), tpos)
				local m = Z.spell(u, "chen_martyrdom")
				if m then
					local cr = Ability.GetCastRange(m); if cr <= 0 then cr = 500 end
					if Z.ready(u, m) and dist <= cr then
						Ability.CastTarget(m, c.target)
						states[i] = "sacrifice"
						sent[i] = now
						first_sent[i] = now
						flight[i] = dist / 1000
						c.deadline = math.max(c.deadline or 0, now + 2.2)
						if not is_an then queued_dmg = queued_dmg + step_dmg end
						H.log(string.format("[Z] martyr #%d u=%d dist=%.0f d=%.0f", i, H.idx(u), dist, step_dmg))
					elseif (not Z.ready(u, m)) or (dist > cr and (now - (c.started_at or now)) >= 0.35) then
						states[i] = "skip"
					end
				else
					local an = Z.spell(u, "chen_anoint")
					if Z.ready(u, an) and dist <= 500 then
						Ability.CastNoTarget(an)
						states[i] = "anoint"
						anointed[i] = true
						sent[i] = now
						c.deadline = math.max(c.deadline or 0, now + 2.2)
						queued_dmg = queued_dmg + step_dmg
						H.log(string.format("[Z] anoint #%d u=%d dist=%.0f d=%.0f", i, H.idx(u), dist, step_dmg))
					elseif (not Z.ready(u, an)) or (dist > 500 and (now - (c.started_at or now)) >= 0.35) then
						states[i] = "skip"
					end
				end
			end
		end
	end

	-- Only finish when no step is actively casting, waiting to convert, or queued (manual)
	local active = (c.needs_zealot and not c.zealot_done) and 1 or 0
	for i = 1, #c.steps do
		local st = states[i]
		if st == "anoint" or st == "sacrifice" or st == "approach" or (st == "ready" and (anointed[i] or c.manual)) then
			active = active + 1
		end
	end
	if active == 0 then
		local done_n, skip_n = 0, 0
		for i = 1, #c.steps do
			if states[i] == "done" then done_n = done_n + 1
			elseif states[i] == "skip" then skip_n = skip_n + 1 end
		end
		H.log(string.format("[Z] done steps=%d done=%d skip=%d pending=%.0f hp=%d",
			#c.steps, done_n, skip_n, Z.pending_dmg(c.target, now), Entity.GetHealth(c.target)))
		z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.12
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
	Z.prune_in_flight(now)

	-- Optional active Zealot resurrect when no zealot is alive
	if ui.z_resurrect and ui.z_resurrect:Get() and (now - S.last_zealot_t) > 2.0 then
		local ok, zab = H.can_cast(me, "zealot", false)
		if ok and zab and not Ability.IsPassive(zab) then
			local has_z = false
			for _, u in ipairs(S.units) do
				if Z.spell(u, "chen_martyrdom") then has_z = true; break end
			end
			if not has_z then
				if H.cast_hero(me, "zealot") then
					H.log("[Z] zealot_cast (auto resurrect)")
				end
			end
		end
	end

	-- Manual Anoint + Martyrdom hotkey (edge-triggered, Combo target selection, sequential casts)
	if not Input.IsInputCaptured() then
		local b_dn = (ui.z_burst_key and ui.z_burst_key.IsDown and ui.z_burst_key:IsDown()) or false
		if b_dn and not z.burst_was then
			z.burst_was = true
			if not z.chain then
				local prev_lock = S.combo_locked
				local btgt = H.combo_target(me)
				if not S.combo_held then S.combo_locked = prev_lock end
				if btgt and H.attackable(btgt) then
					if ui.ks_on and ui.ks_on:Get() and H.run_killsteal(me, now, btgt) then
						H.log(string.format("[Z] manual_ks tgt=%d (saved creeps)", H.idx(btgt)))
						return
					end
					local pid = Z.player_id(me)
					local cap = (ui.z_burst_creeps and ui.z_burst_creeps:Get()) or 4
					Z.scan(me, S.team, pid, btgt)
					local full = Z.plan(me, btgt, true, 5)
					local btpos = Entity.GetAbsOrigin(btgt)
					local steps, step_raw, step_is_martyr = {}, {}, {}
					for i = 1, #full.steps do
						if #steps >= cap then break end
						local su = full.steps[i]
						if H.alive_npc(su) and H.dist2d(Entity.GetAbsOrigin(su), btpos) <= 1200 then
							local k = #steps + 1
							steps[k] = su
							step_raw[k] = full.step_raw[i]
							step_is_martyr[k] = full.step_is_martyr[i]
						end
					end
					if #steps > 0 then
						local ch = {
							target = btgt,
							steps = steps,
							step_raw = step_raw,
							step_is_martyr = step_is_martyr,
							mult = full.mult,
							dtype = full.dtype,
							amount = full.amount,
							raw = full.raw,
							index = 1,
							states = {},
							sent = {},
							first_sent = {},
							retries = {},
							flight = {},
							used = {},
							anointed = {},
							started_at = now,
							deadline = now + 3.0,
							manual = true,
						}
						for i = 1, #ch.steps do
							ch.states[i] = "ready"
							ch.retries[i] = 0
							ch.used[H.idx(ch.steps[i])] = true
						end
						z.chain, z.preview, z.armed, z.automatic = ch, nil, nil, nil
						H.log(string.format("[Z] manual_start tgt=%d hp=%d dmg=%d steps=%d cap=%d (seq)",
							H.idx(btgt), Entity.GetHealth(btgt), ch.amount, #ch.steps, cap))
						Z.advance(now)
						return
					else
						H.log(string.format("[Z] manual_skip tgt=%d (no ready creeps within 1200u, cap=%d)", H.idx(btgt), cap))
					end
				else
					H.log("[Z] manual_skip (no combo target)")
				end
			end
		elseif not b_dn then
			z.burst_was = false
		end
	else
		z.burst_was = false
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
		local diag_h, diag_p, diag_hp = nil, nil, 0
		local mp_z = Entity.GetAbsOrigin(me)
		for _, h in ipairs(Heroes.GetAll() or {}) do
			if H.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
				local hp = Entity.GetHealth(h)
				local eff_hp = hp - Z.pending_dmg(h, now)
				if eff_hp > 0 then
					local p = Z.plan(me, h, false, nil, true)
					if (not diag_h) and mp_z and H.dist2d(mp_z, Entity.GetAbsOrigin(h)) <= 700 then
						diag_h, diag_p, diag_hp = h, p, eff_hp
					end
					if (not lowest or eff_hp < lowest) and p.amount >= eff_hp and (#p.steps > 0 or p.needs_zealot) then
						lowest, tgt = eff_hp, h
					end
				end
			end
		end
		if lowest then
			z.armed, z.automatic = tgt, true
		elseif diag_h and diag_p and now >= (z.diag_at or 0) then
			z.diag_at = now + 3.0
			local z_rdy = H.can_cast(me, "zealot", false)
			H.log(string.format("[Z] ak_diag tgt=%d eff=%.0f dmg=%d steps=%d need_z=%s z_rdy=%s scanned=%d",
				H.idx(diag_h), diag_hp, diag_p.amount, #diag_p.steps, tostring(diag_p.needs_zealot), tostring(z_rdy), #(S.z.creeps or {})))
		end
	end
	z.preview = nil
	if not tgt or not H.attackable(tgt) then z.armed, z.automatic = nil, nil; return end
	local eff_hp = Entity.GetHealth(tgt) - Z.pending_dmg(tgt, now)
	if eff_hp <= 0 then z.armed, z.automatic = nil, nil; return end
	Z.scan(me, S.team, pid, tgt)
	z.preview = Z.plan(me, tgt, false, nil, true)
	if z.automatic and z.preview.amount < eff_hp then z.armed, z.automatic = nil, nil; return end
	if z.armed and z.preview.amount >= eff_hp and (#z.preview.steps > 0 or z.preview.needs_zealot) then
		local ch = z.preview
		ch.states, ch.sent, ch.first_sent, ch.retries, ch.flight, ch.used, ch.anointed = {}, {}, {}, {}, {}, {}, {}
		for i = 1, #ch.steps do
			ch.states[i] = "ready"
			ch.retries[i] = 0
			ch.used[H.idx(ch.steps[i])] = true
		end
		ch.started_at = now
		ch.deadline = now + 3.0
		z.chain, z.preview, z.armed = ch, nil, nil
		H.log(string.format("[Z] start tgt=%d hp=%d eff_hp=%.0f dmg=%d steps=%d need_z=%s pending=%.0f",
			H.idx(tgt), Entity.GetHealth(tgt), eff_hp, ch.amount, #ch.steps, tostring(ch.needs_zealot), Z.pending_dmg(tgt, now)))
		Z.advance(now)
	end
end

-- ============================================================================
-- Trackers, Global Hand of God Predictor, Saves, Interrupt, KS & Persuasion
-- ============================================================================
function H.update_trackers(me, now)
	if S.trackers_t and now >= S.trackers_t and now < (S.trackers_t + 0.05) and S.allies and next(S.allies) then
		return
	end
	S.trackers_t = now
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
						local spd = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(h)) or 320
						S.enemy_mem[id] = { pos = pos, at = now, speed = spd, unit = h }
						H.update_unit_vel(h, pos, now)
					end
					if (not dorm) and pos and NPC.HasModifier(h, "modifier_teleporting") then
						S.tp_arrivals[id] = { pos = pos, until_t = now + 3.5 }
					end
				else
					S.enemy_mem[id] = nil
					S.tp_arrivals[id] = nil
					S.vel[id] = nil
				end
			end
		end
	end
	S.allies, S.enemies = allies, enemies
	S.vis_alive = vis_a
	local miss = tot_a - vis_a
	if tot_a > 0 and miss >= 3 then S.threat_state = "DARK"
	elseif tot_a > 0 and miss >= 2 then S.threat_state = "RISK"
	else S.threat_state = "SAFE" end

	for k, p in pairs(S.projs) do
		if now > (p.impact_at or 0) + 0.3 then S.projs[k] = nil end
	end
	for id, tp in pairs(S.tp_arrivals) do
		if now > (tp.until_t or 0) then S.tp_arrivals[id] = nil end
	end
	for id, sh in pairs(S.stack_hits) do
		if now > (sh.at or 0) + 4.0 then S.stack_hits[id] = nil end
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
					for _, mid in ipairs(K.HOG_FIRST_ITEMS) do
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
					if H.alive_npc(u) and not H.muted(u) and not H.unit_casting(u, H.idx(u), now) then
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
									local kind, ct, cpos, lock_ex = H.eval_creep_spell(u, sp, etr.u, now, false, true)
									if kind and sp.name ~= "enraged_wildkin_hurricane" and H.can_order() then
										S.last_int_t = now
										S.int_chase[uid] = nil
										S.busy[uid] = true
										H.lock_cast(u, uid, sp.ab, lock_ex or 0.14, now)
										H.issue_unit(kind, ct, cpos, u, sp.ab, true)
										return true
									else
										local spec = H.creep_spell_spec(sp)
										local cr = (sp.cr and sp.cr > 0) and sp.cr
											or H.special_any(sp.ab, spec.radius_keys, spec.radius or 250)
										local d = H.dist2d(up, etr.pos)
										if d > cr and d <= 1100 and d < best_d then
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

function H.run_killsteal(me, now, only_tgt)
	if not ui.ks_on:Get() or (now - S.last_ks_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(S.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln and not etr.out and ((not only_tgt) or H.same(etr.u, only_tgt)) then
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
		if H.alive_npc(u) and NPC.HasModifier(u, "modifier_chen_holy_persuasion") then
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
						local pname = H.pretty_unit_name(un)
						H.log("recall -> " .. pname .. string.format(" (%.0f%% HP)", H.hp_pct(u)))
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
function H.hero_is_attacking(me)
	if S.combo_held and H.attackable(S.combo_locked) and not Entity.IsSameTeam(S.combo_locked, me) then
		return S.combo_locked
	end
	if S.hero_target then
		if H.attackable(S.hero_target) and not Entity.IsSameTeam(S.hero_target, me) then
			return S.hero_target
		end
		S.hero_target = nil
	end
	local now = H.now()
	if now >= (S.hero_stop_until or 0) then
		if NPC.GetAttackTarget then
			local at = NPC.GetAttackTarget(me)
			if H.attackable(at) and not Entity.IsSameTeam(at, me)
				and ((NPC.IsAttacking and NPC.IsAttacking(me)) or not (NPC.IsMoving and NPC.IsMoving(me))) then
				return at
			end
		end
		if S.hero_proj_target and H.attackable(S.hero_proj_target) and not Entity.IsSameTeam(S.hero_proj_target, me) then
			local spa = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me)) or 1.4
			if spa <= 0 then spa = 1.4 end
			if (now - (S.hero_proj_at or 0)) <= math.max(1.2, spa + 0.55) then
				return S.hero_proj_target
			end
			S.hero_proj_target = nil
		end
	end
	return nil
end

function H.pick_fight_target(me)
	local hero_atk = H.hero_is_attacking(me)
	if not hero_atk then return nil end
	local pos, r = Entity.GetAbsOrigin(me), ui.uc_fight_rad:Get()
	local focus = ui.uc_focus:Get()
	if focus == 0 then
		if H.dist2d(pos, Entity.GetAbsOrigin(hero_atk)) <= r then
			return hero_atk
		end
	end
	local list = {}
	for _, h in ipairs(Heroes.InRadius(pos, r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.attackable(h) and not NPC.IsIllusion(h) then list[#list + 1] = h end
	end
	if #list == 0 then return nil end
	local best, bv = nil, nil
	for _, h in ipairs(list) do
		local v = (focus == 2) and H.dist2d(pos, Entity.GetAbsOrigin(h)) or (Entity.GetHealth(h) / math.max(1, Entity.GetMaxHealth(h)))
		if not bv or v < bv then best, bv = h, v end
	end
	return best
end

function H.target_unit_allowed(h, allow_ill, allow_clone, allow_bear)
	if not H.attackable(h) then return false end
	local un = (NPC.GetUnitName and (NPC.GetUnitName(h) or "")) or ""
	local is_bear = (un:find("spirit_bear", 1, true) ~= nil)
	local is_clone = (NPC.IsTempestDouble and NPC.IsTempestDouble(h))
		or (NPC.HasModifier and (NPC.HasModifier(h, "modifier_arc_warden_tempest_double") or NPC.HasModifier(h, "modifier_meepo_divided_we_stand")))
	local is_ill = (not is_clone) and (NPC.IsIllusion and NPC.IsIllusion(h))
	if is_bear and not allow_bear then return false end
	if is_clone and not allow_clone then return false end
	if is_ill and not allow_ill then return false end
	return true
end

function H.combo_target(me)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then S.combo_locked = nil; return nil end
	local r = (ui.target_rad and ui.target_rad:Get()) or 800
	local allow_ill = (not ui.target_works_on) or ui.target_works_on:Get("Illusions")
	local allow_clone = (not ui.target_works_on) or ui.target_works_on:Get("Clones")
	local allow_bear = (not ui.target_works_on) or ui.target_works_on:Get("Spirit Bear")
	local alt_mode = (not ui.target_alt) or ui.target_alt:Get()
	local unsafe = (ui.target_unsafe and ui.target_unsafe:Get() == true)
	local locked = (not ui.target_style) or (ui.target_style:Get() == 0)

	if locked and H.target_unit_allowed(S.combo_locked, allow_ill, allow_clone, allow_bear) then
		if H.dist2d(mp, Entity.GetAbsOrigin(S.combo_locked)) <= r then
			return S.combo_locked
		end
	end

	local cands, seen = {}, {}
	local search_r = alt_mode and (r + 500) or r
	if unsafe and alt_mode then search_r = math.max(search_r, r + 400) end
	for _, h in ipairs(Heroes.InRadius(mp, search_r, S.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		local hid = H.idx(h)
		if hid >= 0 and not seen[hid] and H.target_unit_allowed(h, allow_ill, allow_clone, allow_bear) then
			seen[hid] = true
			cands[#cands + 1] = h
		end
	end
	if allow_bear and NPCs and NPCs.InRadius then
		for _, u in ipairs(NPCs.InRadius(mp, search_r, S.team, Enum.TeamType.TEAM_ENEMY) or {}) do
			local uid = H.idx(u)
			if uid >= 0 and not seen[uid] then
				local un = (NPC.GetUnitName and (NPC.GetUnitName(u) or "")) or ""
				if un:find("spirit_bear", 1, true) and H.target_unit_allowed(u, allow_ill, allow_clone, allow_bear) then
					seen[uid] = true
					cands[#cands + 1] = u
				end
			end
		end
	end

	local cur = Input.GetWorldCursorPos()
	local best, bsc = nil, math.huge
	if alt_mode and cur then
		-- Alternative mode: cursor-first inside search radius
		for _, h in ipairs(cands) do
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local dc = H.dist2d(cur, hp)
				local dm = H.dist2d(mp, hp)
				if dc <= r and dm <= (r + 500) and dc < bsc then
					bsc = dc; best = h
				end
			end
		end
		-- Unsafe select: fallback to closest enemy to hero even outside cursor radius
		if (not best) and unsafe then
			for _, h in ipairs(cands) do
				local hp = Entity.GetAbsOrigin(h)
				if hp then
					local dm = H.dist2d(mp, hp)
					if dm <= math.max(r, 1200) and dm < bsc then
						bsc = dm; best = h
					end
				end
			end
		end
	else
		-- Hero-first mode: closest enemy to Chen within search radius
		for _, h in ipairs(cands) do
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local dm = H.dist2d(mp, hp)
				if dm <= r and dm < bsc then
					bsc = dm; best = h
				end
			end
		end
	end
	S.combo_locked = best
	return best
end

function H.move_chen_to_cursor(me, now)
	if not (ui.target_move_cursor and ui.target_move_cursor:Get()) then return end
	if (now - (S.last_move_at or 0)) < 0.15 then return end
	local mp = Entity.GetAbsOrigin(me)
	local cp = Input.GetWorldCursorPos()
	local pl = Players.GetLocal()
	if not mp or not cp or not pl then return end
	local dst = H.clamp_traversable(mp, cp)
	if H.dist2d(mp, dst) < 32 then return end
	if S.last_move_pos and H.dist2d(dst, S.last_move_pos) < 35 and (now - (S.last_move_at or 0)) < 0.35 then return end
	Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, nil,
		ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
	S.last_move_at = now
	S.last_move_pos = Vector(dst.x, dst.y, dst.z)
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
		-- 1. Hit & Run kiting (bounded by eff_keep)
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
			-- Hold position within deadzone [back_max, chase_min]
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

		-- 3. Move to target (Keep Distance % with 45u hysteresis)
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

	-- OnProjectile-synced Attack / Move FSM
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

function H.illu_ctrl_active()
	local clk = os.clock()
	if clk - (S.illu_ctrl_t or -1) < 0.35 then return S.illu_ctrl_on == true end
	S.illu_ctrl_t = clk
	local on = false
	if Menu and Menu.Find then
		if not S.illu_en_w then
			S.illu_en_w = Menu.Find("Creeps", "Main", "Illusion Controller", "Main", "General", "Enable")
		end
		if not S.illu_auto_w then
			S.illu_auto_w = Menu.Find("Creeps", "Main", "Illusion Controller", "Main", "General", "Auto Control")
		end
		local ok1, v1 = false, false
		local ok2, v2 = false, false
		if S.illu_en_w and S.illu_en_w.Get then ok1, v1 = pcall(S.illu_en_w.Get, S.illu_en_w) end
		if S.illu_auto_w and S.illu_auto_w.Get then ok2, v2 = pcall(S.illu_auto_w.Get, S.illu_auto_w) end
		if ok1 and v1 == true and ok2 and v2 == true then
			on = true
		end
	end
	if S.illu_ctrl_on ~= on then
		S.illu_ctrl_on = on
		if on then
			H.log("unit_control: yielding illusions to Illusion Controller (Auto Control)")
		else
			H.log("unit_control: Illusion Controller Auto Control inactive, illusions allowed in combo")
		end
	end
	return on
end

function H.control_combo_units(me, target, now)
	if not (ui.unit_control and ui.unit_control:Get()) or not (ui.unit_attack and ui.unit_attack:Get()) then return end
	if not H.attackable(target) or Entity.IsSameTeam(target, me) then return end
	local target_id = H.idx(target)
	local same_global = (S.combo_last_tid ~= nil and S.combo_last_tid == target_id)
	local min_global = same_global and 0.45 or 0.20
	if (now - (S.last_unit_order_at or 0)) < min_global then return end
	H.refill_budget(now)
	H.update_gate()
	if not H.can_order() then return end
	local pl = Players.GetLocal()
	local tp = Entity.GetAbsOrigin(target)
	if not pl or not tp then return end
	local allow_illus = (not ui.unit_types) or ui.unit_types:Get("Illusions")
	if allow_illus and H.illu_ctrl_active() then allow_illus = false end
	local allow_summons = (not ui.unit_types) or ui.unit_types:Get("Summons")
	if not allow_illus and not allow_summons then return end
	if not S.combo_unit_sent then S.combo_unit_sent = {} end
	if S.combo_last_tid ~= target_id then
		S.combo_unit_sent = {}
		S.combo_last_tid = target_id
	end
	local my_team = Entity.GetTeamNum(me)
	local sent_n = 0
	local max_per_tick = 3
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if sent_n >= max_per_tick or not H.can_order() then break end
		if u and not H.same(u, me) and H.alive_npc(u) and not Entity.IsDormant(u)
			and Entity.GetTeamNum(u) == my_team
			and not (NPC.IsStructure and NPC.IsStructure(u))
			and not (NPC.IsCourier and NPC.IsCourier(u)) then
			local owner = Entity.GetOwner and Entity.GetOwner(u) or nil
			if (not owner) and Entity.RecursiveGetOwner then owner = Entity.RecursiveGetOwner(u) end
			if owner and (H.same(owner, me) or H.same(owner, pl)) then
				local uid = H.idx(u)
				-- Persuaded Chen creeps belong strictly to Creep Controller (g_uc); Unit Control owns illusions & other summons only
				local skip_role = (uid >= 0 and S.units_map and S.units_map[uid])
					or (S.busy and S.busy[uid])
					or (uid >= 0 and H.unit_casting(u, uid, now))
					or (S.bb_sent and S.bb_sent[uid] and (now - (S.bb_sent[uid].t or 0)) < 0.5)
				if not skip_role then
					local is_illu = (NPC.IsIllusion and NPC.IsIllusion(u)) == true
					local is_summon = (not is_illu) and not (Entity.IsHero and Entity.IsHero(u))
					if (is_illu and allow_illus) or (is_summon and allow_summons) then
						local cur_atk = NPC.GetAttackTarget and NPC.GetAttackTarget(u) or nil
						if cur_atk and H.same(cur_atk, target) then
							if uid >= 0 then S.combo_unit_sent[uid] = { tid = target_id, t = now } end
						else
							local prev = (uid >= 0) and S.combo_unit_sent[uid] or nil
							if not (prev and prev.tid == target_id and (now - (prev.t or 0)) < 1.2) then
								S.budget = math.max(0, (S.budget or 0) - 1)
								Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, target, tp, nil,
									ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, nil, false)
								if uid >= 0 then S.combo_unit_sent[uid] = { tid = target_id, t = now } end
								sent_n = sent_n + 1
							end
						end
					end
				end
			end
		end
	end
	S.last_unit_order_at = now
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
	local combo_units = {}
	local z_locked = (S.z and S.z.chain and S.z.chain.manual and S.z.chain.used) or nil
	for _, u in ipairs(S.units or {}) do
		local uid = H.idx(u)
		local um = S.unit_mode[uid]
		if (um == "follow" or (um == nil and S.mode == nil)) and not (z_locked and z_locked[uid]) then
			combo_units[#combo_units + 1] = u
		end
	end
	if #combo_units > 0 then
		H.attack_all(combo_units, t)
		H.cast_creep_spells(me, combo_units, t, now, false)
	end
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
	S.unit_lane = {}
	S.stack_st = {}
	STK.reset(true)
	S.flee_st = {}
	S.int_chase = {}
	S.fight_active_units = {}
	S.sent = {}
	S.force_one = {}
	for _, u in ipairs(S.units or {}) do
		S.force_one[H.idx(u)] = true
	end
	S.tick_t = 0
	S.force_mode_tick = true
	S.budget = math.max(S.budget or 0, #S.units + 6)
end

function H.send_all_to_stack()
	local changed = (S.mode ~= "stack") or (next(S.unit_mode or {}) ~= nil)
	if S.mode ~= "stack" then
		H.set_all_mode("stack")
	else
		for _, u in ipairs(S.units or {}) do
			local uid = H.idx(u)
			if uid then
				local pm = S.unit_mode[uid]
				if pm ~= nil and pm ~= "stack" then
					STK.clear_unit(uid)
					S.flee_st[uid] = nil
					S.int_chase[uid] = nil
					S.sent[uid] = nil
					S.force_one[uid] = true
				end
			end
		end
		S.unit_mode = {}
		S.tick_t = 0
		S.force_mode_tick = true
		S.budget = math.max(S.budget or 0, #(S.units or {}) + 6)
	end
	if changed and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(L("chn_stk_all_toast"), 2.2)
	end
	return changed
end

function H.set_one_mode(u_idx, mode)
	-- Store "follow" explicitly so per-unit Follow overrides global Push/Max/Stack/Farm!
	if STK and STK.release_blocker_unit then STK.release_blocker_unit(u_idx) end
	S.unit_mode[u_idx] = mode
	S.unit_camp[u_idx] = nil
	if S.unit_lane then S.unit_lane[u_idx] = nil end
	S.stack_st[u_idx] = nil
	STK.clear_unit(u_idx)
	S.flee_st[u_idx] = nil
	S.int_chase[u_idx] = nil
	S.fight_active_units[u_idx] = nil
	S.sent[u_idx] = nil
	S.force_one[u_idx] = true
	S.tick_t = 0
	S.force_mode_tick = true
	S.budget = math.max(S.budget or 0, 6)
end

function H.camp_block_pos(c)
	if not c or not c.mid then return nil end
	if c.block_pos then return c.block_pos end
	local x1 = (c.lo and c.lo.x or (c.mid.x - 200)) + 40
	local x2 = (c.hi and c.hi.x or (c.mid.x + 200)) - 40
	local y1 = (c.lo and c.lo.y or (c.mid.y - 200)) + 40
	local y2 = (c.hi and c.hi.y or (c.mid.y + 200)) - 40
	local function clamp_in(x, y)
		return Vector(H.clamp(x, math.min(x1, x2), math.max(x1, x2)), H.clamp(y, math.min(y1, y2), math.max(y1, y2)), c.mid.z or 128)
	end
	if H.is_walkable(c.mid) then
		c.block_pos = c.mid
		return c.mid
	end
	for _, r in ipairs({ 65, 130, 195, 260 }) do
		for i = 0, 7 do
			local a = i * (math.pi / 4)
			local cand = clamp_in(c.mid.x + math.cos(a) * r, c.mid.y + math.sin(a) * r)
			if H.is_walkable(cand) then
				c.block_pos = cand
				return cand
			end
		end
	end
	c.block_pos = c.mid
	return c.mid
end

function H.camp_has_creeps(c, cur_min)
	if not c or not c.mid then return false end
	local cm = cur_min or math.floor(H.dota_time() / 60)
	STK.block_seen_creeps = STK.block_seen_creeps or {}
	local saw_live = false
	if c.lo and c.hi then
		for _, v in ipairs(STK.neutrals or {}) do
			if v and v.p and v.p.x >= c.lo.x - 90 and v.p.x <= c.hi.x + 90
				and v.p.y >= c.lo.y - 90 and v.p.y <= c.hi.y + 90 then
				saw_live = true
				break
			end
		end
	end
	if (not saw_live) and NPCs and NPCs.InRadius then
		for _, n in ipairs(NPCs.InRadius(c.mid, 560, S.team, Enum.TeamType.TEAM_ENEMY, false, false) or {}) do
			if H.alive_npc(n) and (NPC.IsNeutral and NPC.IsNeutral(n)) and not (NPC.IsRoshan and NPC.IsRoshan(n)) then
				local np = Entity.GetAbsOrigin(n)
				if np and ((not c.lo or not c.hi) or (np.x >= c.lo.x - 90 and np.x <= c.hi.x + 90 and np.y >= c.lo.y - 90 and np.y <= c.hi.y + 90)) then
					saw_live = true
					break
				end
			end
		end
	end
	if saw_live then
		-- Remember occupied camp for this minute so unit doesn't ping-pong when losing vision walking back
		STK.block_seen_creeps[c.key] = cm
		return true
	end
	if c.clear then
		STK.block_seen_creeps[c.key] = nil
		return false
	end
	if STK.block_seen_creeps[c.key] == cm then
		return true
	end
	local tracked = STK.camp_stacks and STK.camp_stacks[c.number]
	if (tracked and tracked > 0) or (c.count and c.count > 0) then
		return true
	end
	return false
end

function H.run_block_camps(me, list, now, cur_min)
	local blocked_units = {}
	local follow_blockers = {}
	STK.camp_mode = STK.camp_mode or {}
	STK.block_assign = STK.block_assign or {}
	STK.block_unit = STK.block_unit or {}
	local prev_state = STK.block_state or {}
	STK.block_state = {}
	local cm = cur_min or math.floor(H.dota_time() / 60)
	-- 1. Collect active block camps
	local block_keys = {}
	local cache_camps = (STK.cache and STK.cache.camps) or {}
	for key, mode in pairs(STK.camp_mode) do
		if mode == "block" and cache_camps[key] then
			block_keys[#block_keys + 1] = key
		elseif STK.block_assign[key] then
			STK.release_blocker(key)
		end
	end
	if #block_keys == 0 then
		for uid in pairs(STK.block_unit) do STK.block_unit[uid] = nil end
		return blocked_units, follow_blockers
	end
	table.sort(block_keys)
	-- 2. Prune dead, invalid, or non-Follow blocker assignments (strictly Follow mode only!)
	local map = {}
	for _, u in ipairs(list) do map[H.idx(u)] = u end
	local function is_follow_unit(uid)
		return (S.unit_mode[uid] or S.mode or "follow") == "follow"
	end
	for uid, key in pairs(STK.block_unit) do
		if (not map[uid]) or STK.camp_mode[key] ~= "block" or (not is_follow_unit(uid)) then
			STK.block_unit[uid] = nil
			if STK.block_assign[key] == uid then STK.block_assign[key] = nil end
			if map[uid] then
				S.sent[uid] = nil
				S.force_one[uid] = true
			end
		end
	end
	for key, uid in pairs(STK.block_assign) do
		if (not map[uid]) or STK.camp_mode[key] ~= "block" or (not is_follow_unit(uid)) then
			STK.block_assign[key] = nil
		end
	end
	-- 3. Assign strictly 1 closest Follow-mode unit per unassigned block camp
	for _, key in ipairs(block_keys) do
		local c = cache_camps[key]
		if c and not STK.block_assign[key] then
			local best_u, best_d = nil, math.huge
			for _, u in ipairs(list) do
				local uid = H.idx(u)
				if H.alive_npc(u) and not STK.block_unit[uid] and is_follow_unit(uid) and H.hp_pct(u) > 20 then
					local d = H.dist2d(Entity.GetAbsOrigin(u), c.mid)
					if d < best_d then
						best_u, best_d = u, d
					end
				end
			end
			if best_u then
				local buid = H.idx(best_u)
				STK.block_assign[key] = buid
				STK.block_unit[buid] = key
				STK.clear_unit(buid)
				S.sent[buid] = nil
				S.force_one[buid] = true
			end
		end
	end
	-- 4. Before :45 (or after :02) behave like Follow; during :45..:02 only run in if camp has NO creeps!
	local sec = H.dota_time() % 60
	local in_win = (sec >= 45.0 or sec < 2.0)
	local own_f = H.fountain(S.team)
	for _, key in ipairs(block_keys) do
		local uid = STK.block_assign[key]
		local u = uid and map[uid]
		local c = cache_camps[key]
		local old_st = prev_state[key]
		if u and c and H.alive_npc(u) then
			if not in_win then
				STK.block_state[key] = "wait_time"
				follow_blockers[uid] = true
				if old_st == "active" then
					S.sent[uid] = nil
					S.force_one[uid] = true
				end
			elseif H.camp_has_creeps(c, cm) then
				STK.block_state[key] = "wait_clear"
				follow_blockers[uid] = true
				if old_st == "active" then
					S.sent[uid] = nil
					S.force_one[uid] = true
				end
			else
				STK.block_state[key] = "active"
				blocked_units[uid] = true
				S.busy[uid] = true
				local bpos = H.camp_block_pos(c)
				local up = Entity.GetAbsOrigin(u)
				if H.should_flee(u, now, 18, 42, nil) then
					if (not up) or H.dist2d(up, own_f) > 350 then
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "blkflee", 1.2, nil, true)
					end
				elseif bpos and up then
					local in_box = c.lo and c.hi
						and up.x >= c.lo.x + 10 and up.x <= c.hi.x - 10
						and up.y >= c.lo.y + 10 and up.y <= c.hi.y - 10
					local d = H.dist2d(up, bpos)
					if (not in_box) or d > 55 then
						local fc = (S.force_one[uid] == true) or (old_st ~= "active")
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, bpos, "blkmov" .. c.number, 0.75, nil, fc)
					else
						H.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, bpos, "blkhold" .. c.number, 1.8, nil, false)
					end
				end
			end
		else
			STK.block_state[key] = "no_unit"
		end
	end
	return blocked_units, follow_blockers
end

function H.bodyblock_tick(me, follow_list, target, now)
	if not (ui.uc_bodyblock and ui.uc_bodyblock:Get()) then return nil, follow_list end
	if not S.combo_held or #follow_list == 0 then
		S.bb_track = nil
		if next(S.bb_sent) then S.bb_sent = {} end
		return nil, follow_list
	end
	if not H.attackable(target) or Entity.IsSameTeam(target, me) or not (Entity.IsHero and Entity.IsHero(target)) then
		return nil, follow_list
	end
	local mp = Entity.GetAbsOrigin(me)
	local tp = Entity.GetAbsOrigin(target)
	if not mp or not tp or H.dist2d(mp, tp) > 1250 then
		return nil, follow_list
	end
	local tid = H.idx(target)
	local tr = S.bb_track
	if (not tr) or tr.id ~= tid or (now - tr.t) > 0.6 or now < tr.t then
		local fx, fy = H.forward_of(target)
		tr = { id = tid, pos = Vector(tp.x, tp.y, tp.z), t = now, vx = 0, vy = 0, hx = fx, hy = fy, spd = 0 }
		S.bb_track = tr
	else
		local dt = now - tr.t
		if dt >= 0.04 then
			local rvx = (tp.x - tr.pos.x) / dt
			local rvy = (tp.y - tr.pos.y) / dt
			local rspd = math.sqrt(rvx * rvx + rvy * rvy)
			if rspd < 1100 then
				tr.vx = tr.vx * 0.35 + rvx * 0.65
				tr.vy = tr.vy * 0.35 + rvy * 0.65
				tr.spd = math.sqrt(tr.vx * tr.vx + tr.vy * tr.vy)
				if tr.spd >= 45 then
					tr.hx, tr.hy = tr.vx / tr.spd, tr.vy / tr.spd
				else
					local fx, fy = H.forward_of(target)
					tr.hx, tr.hy = fx, fy
				end
			end
			tr.pos = Vector(tp.x, tp.y, tp.z)
			tr.t = now
		end
	end
	local surround = (ui.uc_bodyblock_surround and ui.uc_bodyblock_surround:Get() == true)
	local is_running = (tr.spd >= 55) or (NPC.IsRunning and NPC.IsRunning(target) == true)
	local ax, ay = H.norm2d(tp.x - mp.x, tp.y - mp.y)
	local away_dot = tr.hx * ax + tr.hy * ay
	-- Normal mode blocks fleeing or strafing enemies; Surround mode also encloses stationary targets
	if (not surround) and ((not is_running) or away_dot < -0.25) then
		return nil, follow_list
	end
	local hx, hy = tr.hx, tr.hy
	local spd = math.max(tr.spd, (is_running and (NPC.GetMoveSpeed and NPC.GetMoveSpeed(target) or 300) * 0.85) or 0)
	local t_rad = H.clamp((NPC.GetPaddedCollisionRadius and NPC.GetPaddedCollisionRadius(target)) or 24, 20, 48)
	local elig = {}
	for _, u in ipairs(follow_list) do
		local id = H.idx(u)
		if id >= 0 and H.alive_npc(u) and not H.unit_casting(u, id, now)
			and not (NPC.IsStunned and NPC.IsStunned(u))
			and not (NPC.IsRooted and NPC.IsRooted(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local d = H.dist2d(up, tp)
				if d <= 750 then
					local ar = (NPC.GetAttackRange and NPC.GetAttackRange(u)) or 150
					local uspd = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(u)) or 300
					local u_rad = H.clamp((NPC.GetPaddedCollisionRadius and NPC.GetPaddedCollisionRadius(u)) or 24, 16, 42)
					local melee_bonus = (ar <= 220) and -65 or 40
					local spd_bonus = math.max(-60, math.min(60, (320 - uspd) * 0.45))
					elig[#elig + 1] = { u = u, id = id, p = up, d = d, r = u_rad, score = d + melee_bonus + spd_bonus }
				end
			end
		end
	end
	if #elig == 0 then return nil, follow_list end

	local function send_block_move(c, dst)
		if not dst then return end
		dst = H.clamp_traversable(c.p, dst)
		local last = S.bb_sent[c.id]
		if last then
			local dt_s = now - last.t
			if dt_s < 0.18 then return end
			if last.pos and H.dist2d(dst, last.pos) < 22 and dt_s < 0.38 then return end
		end
		if not H.can_order() then return end
		S.busy[c.id] = true
		S.bb_sent[c.id] = { t = now, pos = Vector(dst.x, dst.y, dst.z) }
		S.sent[c.id] = { key = "bb" .. tid, t = now }
		H.issue_unit(ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, c.u, nil, false)
	end

	local function lead_front_pos(c)
		local block_r = H.clamp(t_rad + c.r + 14, 58, 92)
		local rx, ry = c.p.x - tp.x, c.p.y - tp.y
		local fwd = rx * hx + ry * hy
		local lat = -rx * hy + ry * hx
		if fwd > 12 and math.abs(lat) <= 68 and c.d <= (block_r + 85) then
			local lead = H.clamp(block_r + spd * 0.14, 68, 112)
			return Vector(tp.x + hx * lead, tp.y + hy * lead, tp.z)
		end
		local side = (lat >= 0) and 1 or -1
		local lead = H.clamp(block_r + spd * 0.24 + 55, 125, 205)
		local flank = (fwd < -10) and (block_r + 20) or (block_r * 0.55)
		return Vector(tp.x + hx * lead - hy * side * flank, tp.y + hy * lead + hx * side * flank, tp.z)
	end

	local blocked = {}
	if not surround then
		table.sort(elig, function(a, b) return a.score < b.score end)
		local c = elig[1]
		blocked[c.id] = true
		S.busy[c.id] = true
		send_block_move(c, lead_front_pos(c))
	else
		local slots = { 0, 1.18, -1.18, math.pi }
		local taken = {}
		local max_n = math.min(4, #elig)
		for si = 1, max_n do
			local ang = slots[si]
			local best_i, best_sc = nil, 1e9
			for ei, c in ipairs(elig) do
				if not taken[ei] then
					local block_r = H.clamp(t_rad + c.r + 10, 56, 86)
					local sp = H.turned(tp, hx, hy, ang, block_r)
					local sc = H.dist2d(c.p, sp) + ((si == 1) and (c.score - c.d) or 0)
					if sc < best_sc then best_sc = sc; best_i = ei end
				end
			end
			if best_i then
				taken[best_i] = true
				local c = elig[best_i]
				blocked[c.id] = true
				S.busy[c.id] = true
				if si == 1 and is_running then
					send_block_move(c, lead_front_pos(c))
				else
					local block_r = H.clamp(t_rad + c.r + 10, 56, 86)
					local dst = H.turned(tp, hx, hy, ang, block_r)
					if is_running then
						dst = Vector(dst.x + hx * math.min(60, spd * 0.14), dst.y + hy * math.min(60, spd * 0.14), tp.z)
					end
					send_block_move(c, dst)
				end
			end
		end
	end
	local attackers = {}
	for _, u in ipairs(follow_list) do
		if not blocked[H.idx(u)] then attackers[#attackers + 1] = u end
	end
	return blocked, attackers
end

function H.tick_creeps(me, now)
	if (not S.force_mode_tick) and now < S.tick_t then return end
	S.force_mode_tick = false
	S.tick_t = now + 0.1
	H.refill_budget(now)
	H.update_gate()
	local list = H.collect_creeps(me, now)
	S.busy = {}
	if #list == 0 then
		S.active_target = nil
		if ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()
			and ((ui.stk_show_count and ui.stk_show_count:Get()) or (ui.stk_show_time and ui.stk_show_time:Get())
			or (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()) then
			STK.refresh_visuals(me)
		end
		return
	end
	local dt = H.dota_time()
	local cur_min = math.floor(dt / 60)
	if cur_min ~= S.last_min then
		S.last_min = cur_min
		S.camp_cleared = {}
		S.stack_st = {}
		STK.block_seen_creeps = {}
	end
	local used_camps = {}
	S.unit_claims = {}
	local follow_list = {}
	local auto_list = {}
	local stack_list = {}
	local stack_force = {}
	local farm_list = {}
	local blocked_units, follow_blockers = H.run_block_camps(me, list, now, cur_min)
	for _, u in ipairs(list) do
		local id = H.idx(u)
		if blocked_units[id] then
			-- Actively running into / holding inside spawn box
		elseif follow_blockers[id] then
			-- Assigned to Block camp, waiting for :45 or waiting until camp creeps clear -> act like Follow
			follow_list[#follow_list + 1] = u
		else
			local ic = S.int_chase[id]
			if ic and now < (ic.until_t or 0) and H.attackable(ic.target)
				and (NPC.HasModifier(ic.target, "modifier_teleporting") or NPC.IsChannellingAbility(ic.target)) then
				S.busy[id] = true
			else
				if ic then S.int_chase[id] = nil end
				local um = S.unit_mode[id]
				local fc = (S.force_one[id] == true)
				if um == "push" then
					H.push_units(me, { u }, now, nil, fc)
				elseif um == "push_max" then
					H.push_units(me, { u }, now, "max", fc)
				elseif um == "stack" then
					stack_list[#stack_list + 1] = u
					if fc then stack_force[id] = true end
				elseif um == "farm" then
					farm_list[#farm_list + 1] = u
				elseif um == "follow" then
					follow_list[#follow_list + 1] = u
				else
					auto_list[#auto_list + 1] = u
				end
			end
		end
	end
	-- Apply global mode ONLY to units without an explicit per-unit override
	if #auto_list > 0 then
		if S.mode == "push" then
			S.active_target = H.push_units(me, auto_list, now, nil, false)
		elseif S.mode == "push_max" then
			S.active_target = H.push_units(me, auto_list, now, "max", false)
		elseif S.mode == "stack" then
			for _, u in ipairs(auto_list) do
				local aid = H.idx(u)
				stack_list[#stack_list + 1] = u
				if S.force_one[aid] == true then stack_force[aid] = true end
			end
		elseif S.mode == "farm" then
			for _, u in ipairs(auto_list) do farm_list[#farm_list + 1] = u end
		else
			for _, u in ipairs(auto_list) do follow_list[#follow_list + 1] = u end
		end
	end
	-- Run group pair-farming & nearby assist once per tick across ALL farm-mode units
	if #farm_list > 0 then
		H.run_farm_group(me, farm_list, now, cur_min)
	end
	-- Run auto-stacker engine once per tick across all stack-mode units
	if #stack_list > 0 then
		STK.tick(me, stack_list, now, cur_min, stack_force)
		if (dt % 60) >= 49 then S.tick_t = now + 0.04 end
	elseif next(STK.states) then
		STK.tick(me, {}, now, cur_min, nil)
	elseif ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()
		and ((ui.stk_show_count and ui.stk_show_count:Get()) or (ui.stk_show_time and ui.stk_show_time:Get())
		or (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()) then
		STK.refresh_visuals(me)
	end
	-- Run Follow / Combat / Protection / Teamfight / Retreat Cover / Formation
	if #follow_list == 0 then return end
	local mp = Entity.GetAbsOrigin(me)
	local stance = H.stance_mode()
	local threats, top_diver, is_retreat, pursuer = nil, nil, false, nil
	if stance ~= 3 then
		threats, top_diver, is_retreat, pursuer = H.find_diver_threat(me, now)
	end
	local stance_ctx = (stance ~= 3) and { stance = stance, threats = threats, is_retreat = is_retreat } or nil
	local bb_target = (S.combo_held and H.attackable(S.combo_locked) and S.combo_locked)
		or (ui.uc_mytarget:Get() and H.attackable(S.hero_target) and not Entity.IsSameTeam(S.hero_target, me)
			and H.dist2d(mp, Entity.GetAbsOrigin(S.hero_target)) <= K.MY_TARGET_RANGE and S.hero_target)
		or nil
	if bb_target then
		S.active_target = bb_target
		local bb_used, attackers = H.bodyblock_tick(me, follow_list, bb_target, now)
		if bb_used then S.tick_t = math.min(S.tick_t, now + 0.08) end
		if #attackers > 0 then
			for _, au in ipairs(attackers) do
				local aid = H.idx(au)
				S.fight_active_units[aid] = true
				S.unit_target[aid] = bb_target
			end
			H.attack_all(attackers, bb_target)
		end
		return H.cast_creep_spells(me, follow_list, bb_target, now, false, stance_ctx)
	end
	if S.bb_track or next(S.bb_sent) then S.bb_track = nil; S.bb_sent = {} end

	-- Tactical Stance: Defensive (0) / Aggressive (1) / Autonomous (2)
	if stance == 0 and (top_diver or (is_retreat and pursuer)) then
		local threat_u = top_diver or pursuer
		S.active_target = threat_u
		local _, attackers = H.def_bodyblock_units(me, follow_list, threat_u, 2, now)
		if #attackers > 0 then
			for _, au in ipairs(attackers) do
				local aid = H.idx(au)
				S.fight_active_units[aid] = true
				S.unit_target[aid] = threat_u
			end
			H.attack_all(attackers, threat_u)
		end
		return H.cast_creep_spells(me, follow_list, threat_u, now, false, stance_ctx)
	elseif stance == 2 and threats and #threats > 0 then
		if is_retreat and pursuer then
			S.active_target = pursuer
			local _, attackers = H.def_bodyblock_units(me, follow_list, pursuer, 2, now)
			for _, au in ipairs(attackers) do
				local aid = H.idx(au)
				local assign = pursuer
				if H.unit_has_ready_cc(au, aid, now) then
					for _, tr in ipairs(threats) do
						if (not tr.stunned) and (not tr.rooted) and (not H.cc_is_claimed(tr.id, aid, now)) then
							assign = tr.unit; break
						end
					end
				end
				S.fight_active_units[aid] = true
				S.unit_target[aid] = assign
				H.order_one(au, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(assign), "t" .. H.idx(assign), 1.6, assign)
			end
			return H.cast_creep_spells(me, follow_list, pursuer, now, false, stance_ctx)
		end
		local main_t = threats[1].unit
		local low_hp_t = nil
		for _, tr in ipairs(threats) do
			if (not low_hp_t) or tr.hp_pct < low_hp_t.hp_pct then low_hp_t = tr end
		end
		local focus_t = (low_hp_t and low_hp_t.hp_pct <= 45 and low_hp_t.unit) or main_t
		S.active_target = focus_t
		for _, fu in ipairs(follow_list) do
			local fid = H.idx(fu)
			local assign = focus_t
			if H.unit_has_ready_cc(fu, fid, now) then
				for _, tr in ipairs(threats) do
					if (not tr.stunned) and (not tr.rooted) and (not H.cc_is_claimed(tr.id, fid, now)) then
						assign = tr.unit; break
					end
				end
			end
			S.fight_active_units[fid] = true
			S.unit_target[fid] = assign
			H.order_one(fu, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(assign), "t" .. H.idx(assign), 1.6, assign)
		end
		return H.cast_creep_spells(me, follow_list, focus_t, now, false, stance_ctx)
	elseif stance == 1 then
		local t_agg = (top_diver and mp and H.dist2d(mp, Entity.GetAbsOrigin(top_diver)) <= 380 and top_diver)
			or (ui.uc_fight:Get() and H.pick_fight_target(me))
			or (threats and threats[1] and threats[1].dist <= ((ui.uc_fight_rad and ui.uc_fight_rad:Get()) or 1100) and threats[1].unit)
			or nil
		if t_agg then
			S.active_target = t_agg
			for _, fu in ipairs(follow_list) do
				local fid = H.idx(fu)
				S.fight_active_units[fid] = true
				S.unit_target[fid] = t_agg
			end
			H.attack_all(follow_list, t_agg)
			return H.cast_creep_spells(me, follow_list, t_agg, now, false, stance_ctx)
		end
	end

	local t = ui.uc_fight:Get() and H.pick_fight_target(me) or nil
	S.active_target = t
	if t then
		for _, fu in ipairs(follow_list) do
			local fid = H.idx(fu)
			S.fight_active_units[fid] = true
			S.unit_target[fid] = t
		end
		H.attack_all(follow_list, t)
		return H.cast_creep_spells(me, follow_list, t, now, false, stance_ctx)
	end
	local hold_form = false
	if next(S.fight_active_units) then
		local stop_ord = ORDER.DOTA_UNIT_ORDER_STOP or ORDER.DOTA_UNIT_ORDER_HOLD_POSITION
		local stopped_n, more_stop = 0, false
		local in_follow = {}
		for _, fu in ipairs(follow_list) do
			local fid = H.idx(fu)
			in_follow[fid] = true
			if S.fight_active_units[fid] then
				S.unit_target[fid] = nil
				local active_now = (NPC.IsAttacking and NPC.IsAttacking(fu) == true)
					or (NPC.GetAttackTarget and NPC.GetAttackTarget(fu) ~= nil)
					or (NPC.IsRunning and NPC.IsRunning(fu) == true)
				if not active_now then
					S.fight_active_units[fid] = nil
				elseif stopped_n < 2 and H.can_order() then
					S.fight_active_units[fid] = nil
					H.order_one(fu, stop_ord, Vector(0, 0, 0), "ucstop", 0.25, nil, true)
					stopped_n = stopped_n + 1
				else
					more_stop = true
				end
			end
		end
		for fid in pairs(S.fight_active_units) do
			if not in_follow[fid] then
				S.fight_active_units[fid] = nil
				S.unit_target[fid] = nil
			end
		end
		if more_stop then
			S.tick_t = math.min(S.tick_t, now + 0.05)
			hold_form = true
		end
	end
	H.cast_creep_spells(me, follow_list, nil, now, false, stance_ctx)
	if (not hold_form) and ui.uc_follow:Get() then
		H.formation(me, follow_list, ui.uc_spread:Get())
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
		return
	end
	local clk = os.clock()
	local motion = R.pnl_motion or {}
	R.pnl_motion = motion
	local presence = H.hud_tween(motion, "presence", enabled and 1 or 0, clk, enabled and 0.18 or 0.14, enabled and 1 or 0)
	if presence < 1 then
		h.pnl_rect = nil; h.pnl_grip = nil; h.pnl_btns = {}
	end
	if presence <= 0 then
		if not enabled then
			R.pnl_motion = nil
			h.drag_target = nil; h.pending_btn = nil
		end
		return
	end
	H.load_hud_prefs()
	H.hud_update_drag(scr)
	H.ensure_render()
	local allow_hov = (presence >= 1 and h.drag_target == nil and not (Menu and Menu.Opened and Menu.Opened()))
	local th = H.panel_theme()
	local pal = H.clone_palette(th)
	local ac = pal.accent
	local compact = (ui.pnl_compact and ui.pnl_compact:Get() == true)
	local show_spells = (not ui.pnl_show_spells) or (ui.pnl_show_spells:Get() == true)
	local base_rh = H.clamp(math.floor((h.pnl_row_h or 40) + 0.5), 30, 56)
	local row_h = compact and math.max(show_spells and 40 or 30, base_rh - 6 + (show_spells and 10 or 0)) or (base_rh + (show_spells and 10 or 0))
	local row_gap = compact and 4 or 6
	local pad_x = 12
	local hdr_h = 34
	local all_h = H.clamp(row_h - 10, 24, 34)
	local bot_pad = 16
	local fs_btn = H.clamp(math.floor(row_h * 0.29 + 0.5), 10, 13)
	local fs_name = H.clamp(math.floor(row_h * 0.30 + 0.5), 11, 14)
	local fs_hp = H.clamp(math.floor(row_h * 0.26 + 0.5), 9, 12)
	local btn_gap = 5
	local fol_lbl = L("chn_pnl_fol")
	local pm_cache = R.pnl_modes_cache
	if (not pm_cache) or pm_cache.key ~= fol_lbl or pm_cache.fs ~= fs_btn or pm_cache.font ~= R.font_b then
		local list_m = {
			{ k = "follow", lbl = fol_lbl, col = Color(86, 178, 255, 255) },
			{ k = "push", lbl = L("chn_pnl_psh"), col = Color(255, 168, 66, 255) },
			{ k = "push_max", lbl = L("chn_pnl_max"), col = Color(242, 96, 98, 255) },
			{ k = "stack", lbl = L("chn_pnl_stk"), col = Color(178, 132, 255, 255) },
			{ k = "farm", lbl = L("chn_pnl_frm"), col = Color(96, 214, 138, 255) },
		}
		local mx_lw = 38
		for _, m in ipairs(list_m) do
			local lw = H.text_size(R.font_b, fs_btn, m.lbl).x
			if lw > mx_lw then mx_lw = lw end
		end
		pm_cache = { key = fol_lbl, fs = fs_btn, font = R.font_b, modes = list_m, max_lw = mx_lw }
		R.pnl_modes_cache = pm_cache
	end
	local modes = pm_cache.modes
	local max_lw = pm_cache.max_lw
	local min_btn_w = math.max(54, math.ceil(max_lw + 18))
	local min_left = show_spells and 226 or 186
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
	local full_hh = top_h + list_h + bot_pad
	local full_w = w

	-- Auto-compact when cursor is not hovering (0.25s leave grace to prevent flicker)
	local title_txt = L("chn_pnl_title")
	local t_sz = H.text_size(R.font_b, 12, title_txt)
	local cnt_txt = tostring(#S.units)
	local c_sz = H.text_size(R.font_b, 10, cnt_txt)
	local pill_w = math.max(20, math.ceil(c_sz.x + 12))
	local h_ic = H.img(K.HERO_ICON)
	local col_w = math.min(full_w, math.ceil(pad_x * 2 + (h_ic and 25 or 0) + t_sz.x + 8 + pill_w + 30))
	local col_h = hdr_h
	local menu_open_now = (Menu and Menu.Opened and Menu.Opened()) or false
	local auto_cmp = (not ui.pnl_auto_compact) or (ui.pnl_auto_compact:Get() == true)
	local force_exp = (not auto_cmp) or (h.drag_target ~= nil) or menu_open_now
	local px = math.floor(H.clamp(h.pnl_pos.x, 6, math.max(6, scr.x - full_w - 6)))
	local py = math.floor(H.clamp(h.pnl_pos.y, 6, math.max(6, scr.y - full_hh - 6)))
	h.pnl_pos.x, h.pnl_pos.y = px, py
	local prev_exp = (motion.expand and motion.expand.value) or 0
	local hit_w = (prev_exp > 0.08) and full_w or col_w
	local hit_h = (prev_exp > 0.08) and full_hh or col_h
	local hov_pnl = Input.IsCursorInRect(px - 4, py - 4, hit_w + 8, hit_h + 8)
	if hov_pnl or force_exp then
		motion.last_hov_at = clk
	end
	local want_exp = (force_exp or hov_pnl or ((clk - (motion.last_hov_at or -10)) < 0.25)) and 1 or 0
	local exp = H.hud_tween(motion, "expand", want_exp, clk, want_exp == 1 and 0.14 or 0.18, want_exp)
	local cur_w = math.floor(col_w + (full_w - col_w) * exp + 0.5)
	local hh = math.floor(col_h + (full_hh - col_h) * exp + 0.5)
	local vis_h = math.max(1, math.floor(hh * presence + 0.5))
	local expanded_ready = (enabled and presence == 1 and exp >= 0.96)
	if enabled and presence == 1 then
		h.pnl_rect = { x = px, y = py, w = cur_w, h = hh }
		h.pnl_grip = nil
	end
	local pb = h.pnl_btns
	if pb then
		for i = #pb, 1, -1 do pb[i] = nil end
	else
		pb = {}
		h.pnl_btns = pb
	end
	h.rs_rows = n_rows

	-- Panel frame with solid alpha
	local bg_col = H.panel_alpha(pal.bg, 0.90 + 0.06 * exp)
	H.panel_frame(px, py, cur_w, vis_h, th, bg_col, math.min(10, vis_h * 0.5), presence, false, true)
	local need_clip = (presence < 1 or exp < 0.995)
	if need_clip then
		Render.PushClip(Vec2(px, py), Vec2(px + cur_w, py + vis_h), false)
	end

	-- Header bar
	local hx = px + pad_x
	if h_ic then
		H.hud_image(h_ic, Vec2(hx, py + 8), Vec2(18, 18), Color(255, 255, 255, math.floor(245 * presence)), 4)
		hx = hx + 25
	end
	Render.Text(R.font_b, 12, title_txt, Vec2(hx, math.floor(py + (hdr_h - t_sz.y) * 0.5)), H.panel_alpha(pal.text, presence))
	-- Count pill badge
	local pill_x = math.floor(hx + t_sz.x + 8)
	local pill_y = py + math.floor((hdr_h - 17) * 0.5)
	H.panel_fill(pill_x, pill_y, pill_w, 17, H.panel_alpha(pal.wash(ac, 0.25), presence), 9)
	Render.Rect(Vec2(pill_x, pill_y), Vec2(pill_x + pill_w, pill_y + 17), H.panel_alpha(ac, 0.62 * presence), 9, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(R.font_b, 10, cnt_txt, Vec2(math.floor(pill_x + (pill_w - c_sz.x) * 0.5), math.floor(pill_y + (17 - c_sz.y) * 0.5)), H.panel_alpha(ac, presence))

	-- Vector close button with smooth hover tween (only while expanded)
	local cb_sz = 20
	local cx_x, cx_y = px + cur_w - pad_x - cb_sz, py + math.floor((hdr_h - cb_sz) * 0.5)
	if exp > 0.35 then
		local st_idx = H.stance_mode()
		local def_lbl = L("chn_pnl_st_def")
		local st_cache = R.pnl_st_cache
		if (not st_cache) or st_cache.key ~= def_lbl then
			st_cache = {
				key = def_lbl,
				meta = {
					[0] = { lbl = def_lbl, col = Color(86, 178, 255, 255) },
					[1] = { lbl = L("chn_pnl_st_agg"), col = Color(255, 130, 72, 255) },
					[2] = { lbl = L("chn_pnl_st_auto"), col = Color(178, 132, 255, 255) },
					[3] = { lbl = L("chn_pnl_st_norm"), col = Color(150, 158, 172, 255) },
				},
			}
			R.pnl_st_cache = st_cache
		end
		local sm = st_cache.meta[st_idx] or st_cache.meta[0]
		local sm_sz = H.text_size(R.font_b, 10, sm.lbl)
		local sp_w = math.max(40, math.ceil(sm_sz.x + 14))
		local sp_h = 18
		local sp_x = cx_x - sp_w - 8
		local sp_y = py + math.floor((hdr_h - sp_h) * 0.5)
		local sa = presence * H.clamp((exp - 0.35) / 0.65, 0, 1)
		if sp_x > (pill_x + pill_w + 8) then
			local shov = allow_hov and expanded_ready and Input.IsCursorInRect(sp_x, sp_y, sp_w, sp_h)
			local s_t = H.hud_tween(motion, "hov_stance", shov and 1 or 0, clk, 0.10, 0)
			H.panel_fill(sp_x, sp_y, sp_w, sp_h, H.panel_alpha(sm.col, (0.18 + 0.16 * s_t) * sa), 9)
			Render.Rect(Vec2(sp_x, sp_y), Vec2(sp_x + sp_w, sp_y + sp_h), H.panel_alpha(sm.col, (0.68 + 0.25 * s_t) * sa), 9, Enum.DrawFlags.RoundCornersAll, 1)
			Render.Text(R.font_b, 10, sm.lbl, Vec2(math.floor(sp_x + (sp_w - sm_sz.x) * 0.5), math.floor(sp_y + (sp_h - sm_sz.y) * 0.5)), H.panel_alpha(pal.readable(sm.col), sa))
			if expanded_ready then
				h.pnl_btns[#h.pnl_btns + 1] = { id = "cycle_stance", x = sp_x, y = sp_y, w = sp_w, h = sp_h }
			end
		end
		local xhov = allow_hov and expanded_ready and Input.IsCursorInRect(cx_x, cx_y, cb_sz, cb_sz)
		local x_t = H.hud_tween(motion, "hov_close", xhov and 1 or 0, clk, 0.11, 0)
		local xbg = H.panel_lerp_col(pal.btn_idle, Color(242, 96, 98, 72), x_t)
		local xbdr = H.panel_lerp_col(pal.btn_bdr, Color(242, 96, 98, 190), x_t)
		local xa = presence * H.clamp((exp - 0.35) / 0.65, 0, 1)
		H.panel_fill(cx_x, cx_y, cb_sz, cb_sz, H.panel_alpha(xbg, xa), 5)
		Render.Rect(Vec2(cx_x, cx_y), Vec2(cx_x + cb_sz, cx_y + cb_sz), H.panel_alpha(xbdr, xa), 5, Enum.DrawFlags.RoundCornersAll, 1)
		local ccx, ccy = cx_x + cb_sz * 0.5, cx_y + cb_sz * 0.5
		local xcol = H.panel_alpha(H.panel_lerp_col(pal.muted, Color(255, 220, 220, 255), x_t), xa)
		Render.Line(Vec2(ccx - 3.5, ccy - 3.5), Vec2(ccx + 3.5, ccy + 3.5), xcol, 1.5)
		Render.Line(Vec2(ccx + 3.5, ccy - 3.5), Vec2(ccx - 3.5, ccy + 3.5), xcol, 1.5)
		if expanded_ready then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "close_pnl", x = cx_x, y = cx_y, w = cb_sz, h = cb_sz }
		end
	end

	if exp <= 0.03 then
		if need_clip then Render.PopClip() end
		return
	end

	-- Divider below header
	Render.FilledRect(Vec2(px + pad_x, py + hdr_h), Vec2(px + cur_w - pad_x, py + hdr_h + 1), H.panel_alpha(pal.divider, presence * exp))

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
		if expanded_ready then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "all", mode = m.k, x = bx, y = all_y, w = btn_w, h = all_h }
		end
	end

	-- Absolute screen Y start for unit rows (prevents overlapping ALL bar)
	local list_y = py + top_h

	-- Empty state
	if #S.units == 0 then
		H.panel_fill(px + pad_x - 2, list_y, w - pad_x * 2 + 4, row_h, H.panel_alpha(pal.card, presence), 7)
		Render.Rect(Vec2(px + pad_x - 2, list_y), Vec2(px + w - pad_x + 2, list_y + row_h), H.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)
		local esz = H.text_size(R.font_n, 11, L("chn_pnl_empty"))
		Render.Text(R.font_n, 11, L("chn_pnl_empty"), Vec2(math.floor(px + (w - esz.x) * 0.5), math.floor(list_y + (row_h - esz.y) * 0.5)), H.panel_alpha(pal.muted, presence))
		if need_clip then Render.PopClip() end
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
		if not H.alive_npc(u) then goto next_pnl_row end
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
		local tx = ix + ic_sz + 8
		local tx_end = px + btn_x0 - 12
		local sel_w = math.max(1, tx_end - ix)
		local sel_hov = allow_hov and expanded_ready and Input.IsCursorInRect(ix, ry + 2, sel_w, row_h - 4)
		local pi_t = K.PERS_BY_UNIT[un]
		local ic_path = (pi_t and pi_t.rec and pi_t.rec.icon)
			or (un:find("zealot") and "panorama/images/spellicons/chen_zealot_png.vtex_c")
			or "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c"
		local ic_img = H.img(ic_path)
		if ic_img then
			H.hud_image(ic_img, Vec2(ix, iy), Vec2(ic_sz, ic_sz), Color(255, 255, 255, math.floor((sel_hov and 255 or 242) * presence)), 5)
			Render.Rect(Vec2(ix, iy), Vec2(ix + ic_sz, iy + ic_sz), H.panel_alpha(sel_hov and ac or hc, (sel_hov and 0.90 or 0.52) * presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
		else
			H.panel_fill(ix, iy, ic_sz, ic_sz, H.panel_alpha(pal.btn_idle, presence), 5)
			Render.FilledCircle(Vec2(ix + ic_sz * 0.5, iy + ic_sz * 0.5), 3.5, H.panel_alpha(sel_hov and ac or hc, presence))
		end

		-- Name, HP% and damped HP bar (clickable to select unit)
		local info_w = math.max(60, tx_end - tx)
		local hp_txt = string.format("%.0f%%", hp_raw)
		local hsz = H.text_size(R.font_b, fs_hp, hp_txt)
		local nm = H.fit_text(R.font_b, fs_name, H.pretty_unit_name(un), info_w - hsz.x - 6)
		local nsz = H.text_size(R.font_b, fs_name, nm)
		local bar_h = show_spells and 3 or 4
		local sub_h = show_spells and 16 or 0
		local block_h = nsz.y + 3 + bar_h + (show_spells and (3 + sub_h) or 0)
		local line_y = ry + math.floor((row_h - block_h) * 0.5)
		local nm_col = sel_hov and H.panel_lerp_col(pal.text, pal.readable(ac), 0.72) or pal.text
		Render.Text(R.font_b, fs_name, nm, Vec2(tx, line_y), H.panel_alpha(nm_col, presence))
		Render.Text(R.font_b, fs_hp, hp_txt, Vec2(tx_end - hsz.x, line_y + math.max(0, math.floor((nsz.y - hsz.y) * 0.5))), H.panel_alpha(hc, presence))
		if expanded_ready then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "select_unit", uid = uid, x = ix, y = ry + 2, w = sel_w, h = math.max(1, row_h - 4) }
		end

		local bar_y = line_y + nsz.y + 3
		H.panel_fill(tx, bar_y, info_w, bar_h, H.panel_alpha(pal.rail, presence), 2)
		if hp_p > 0.2 then
			local fill_w = math.max(3, math.floor(info_w * (hp_p / 100) + 0.5))
			H.panel_fill(tx, bar_y, fill_w, bar_h, H.panel_alpha(hc_raw, presence), 2)
		end

		if show_spells then
			local sub_y = bar_y + bar_h + 3
			local chip_sz = 14
			local pcols = R.pnl_cols
			if not pcols then
				pcols = {
					cc_rdy = Color(255, 198, 72, 255),
					sp_rdy = Color(96, 214, 138, 255),
					oom = Color(86, 152, 255, 220),
					cd = Color(108, 114, 128, 190),
					cd_txt = Color(255, 240, 210, 255),
					hero_tgt = Color(246, 118, 118, 255),
				}
				R.pnl_cols = pcols
			end
			local rc_all = R.pnl_row_cache
			if not rc_all then rc_all = {}; R.pnl_row_cache = rc_all end
			local rc = rc_all[uid]
			local avail_end = tx_end
			if (not rc) or (not H.same(rc.u, u)) or (now_t >= (rc.exp_t or 0)) or (now_t < (rc.exp_t or 0) - 0.5) or rc.end_x ~= avail_end then
				local sp_list = H.unit_spells(u, uid, now_t)
				local u_mana = NPC.GetMana(u) or 0
				local ipaths = R.sp_icon_paths
				if not ipaths then ipaths = {}; R.sp_icon_paths = ipaths end
				local chips = {}
				local sx_sim = tx
				local max_chips = math.min(3, #sp_list)
				for ci = 1, max_chips do
					local sp = sp_list[ci]
					if sp and sp.ab and Entity.IsAbility(sp.ab) then
						local dk = K.DISABLE_KIND[sp.name]
						local is_cc = (dk == "stun" or dk == "root")
						local cd = (Ability.GetCooldownTimeRemaining and H.try(Ability.GetCooldownTimeRemaining, sp.ab)) or 0
						local ready = (cd <= 0.05) and Ability.IsCastable(sp.ab, u_mana)
						local oom = (cd <= 0.05) and (not ready)
						local ip = ipaths[sp.name]
						if not ip then
							ip = "panorama/images/spellicons/" .. tostring(sp.name) .. "_png.vtex_c"
							ipaths[sp.name] = ip
						end
						chips[#chips + 1] = {
							sic = H.img(ip),
							ready = ready,
							bdr = ready and (is_cc and pcols.cc_rdy or pcols.sp_rdy) or (oom and pcols.oom or pcols.cd),
							cd_txt = (cd > 0.05) and ((cd >= 10) and string.format("%.0f", cd) or string.format("%.0f", math.ceil(cd))) or nil,
						}
						sx_sim = sx_sim + chip_sz + 4
					end
				end
				local atk_t = (NPC.GetAttackTarget and NPC.GetAttackTarget(u)) or nil
				if not (atk_t and H.alive_npc(atk_t)) then
					local ut = S.unit_target and S.unit_target[uid] or nil
					if ut and H.alive_npc(ut) then atk_t = ut end
				end
				local t_txt, t_is_hero, t_sz = nil, false, nil
				local tgt_nm = atk_t and H.short_target_name(atk_t) or nil
				if tgt_nm and (avail_end - sx_sim) >= 34 then
					t_is_hero = (Entity.IsHero and Entity.IsHero(atk_t)) == true
					t_txt = H.fit_text(R.font_n, 10, "→ " .. tgt_nm, avail_end - sx_sim - 2)
					t_sz = H.text_size(R.font_n, 10, t_txt)
				end
				rc = { u = u, exp_t = now_t + 0.10, end_x = avail_end, chips = chips, t_txt = t_txt, t_is_hero = t_is_hero, t_sz = t_sz }
				rc_all[uid] = rc
			end
			local sx = tx
			local chips = rc.chips
			for ci = 1, #chips do
				local ch = chips[ci]
				local ready = ch.ready
				if ch.sic then
					H.hud_image(ch.sic, Vec2(sx, sub_y + 1), Vec2(chip_sz, chip_sz), Color(ready and 255 or 115, ready and 255 or 115, ready and 255 or 125, math.floor((ready and 245 or 165) * presence)), 3)
				else
					H.panel_fill(sx, sub_y + 1, chip_sz, chip_sz, H.panel_alpha(ready and ch.bdr or pal.btn_idle, 0.35 * presence), 3)
				end
				Render.Rect(Vec2(sx, sub_y + 1), Vec2(sx + chip_sz, sub_y + 1 + chip_sz), H.panel_alpha(ch.bdr, (ready and 0.92 or 0.55) * presence), 3, Enum.DrawFlags.RoundCornersAll, 1)
				if ch.cd_txt then
					local cds = H.text_size(R.font_b, 9, ch.cd_txt)
					Render.Text(R.font_b, 9, ch.cd_txt, Vec2(math.floor(sx + (chip_sz - cds.x) * 0.5), math.floor(sub_y + 1 + (chip_sz - cds.y) * 0.5)), H.panel_alpha(pcols.cd_txt, presence))
				end
				sx = sx + chip_sz + 4
			end
			if rc.t_txt and rc.t_sz then
				local t_col = rc.t_is_hero and pal.readable(pcols.hero_tgt) or pal.muted
				Render.Text(R.font_n, 10, rc.t_txt, Vec2(avail_end - rc.t_sz.x, math.floor(sub_y + (sub_h - rc.t_sz.y) * 0.5)), H.panel_alpha(t_col, presence))
			end
		end

		-- Mode buttons aligned strictly under ALL bar
		local cur_m = S.unit_mode[uid] or S.mode or "follow"
		for j, m in ipairs(modes) do
			local bx = px + btn_x0 + (j - 1) * (btn_w + btn_gap)
			local by = ry + math.floor((row_h - bh) * 0.5)
			local act = (cur_m == m.k)
			local hov = allow_hov and Input.IsCursorInRect(bx, by, btn_w, bh)
			draw_mode_btn("u" .. tostring(uid) .. "_" .. m.k, bx, by, btn_w, bh, m.lbl, m.col, act, hov)
			if expanded_ready then
				h.pnl_btns[#h.pnl_btns + 1] = { id = "one", uid = uid, mode = m.k, x = bx, y = by, w = btn_w, h = bh }
			end
		end
		::next_pnl_row::
	end
	if R.pnl_row_cache then
		for cid in pairs(R.pnl_row_cache) do
			if not seen_hp[cid] then R.pnl_row_cache[cid] = nil end
		end
	end
	if need_clip then Render.PopClip() end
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
		-- Holding Ctrl always prioritizes smooth dragging over buttons
		if H.ctrl_held() and in_rect(h.pnl_rect) then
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
				elseif b.id == "cycle_stance" then
					if ui.uc_stance then
						local nxt = (H.stance_mode() + 1) % 4
						ui.uc_stance:Set(nxt)
						refresh_disabled()
						S.force_mode_tick = true
					end
				elseif b.id == "all" then H.set_all_mode(b.mode)
				elseif b.id == "one" then H.set_one_mode(b.uid, b.mode)
				elseif b.id == "select_unit" then
					local pl = Players.GetLocal()
					if pl and b.uid then
						for _, su in ipairs(S.units or {}) do
							if H.alive_npc(su) and H.idx(su) == b.uid then
								Player.ClearSelectedUnits(pl)
								Player.AddSelectedUnit(pl, su)
								break
							end
						end
					end
				end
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
	if h.pending_btn and H.can_drag_hud() then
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
	if h.drag_target then return end
	if H.hud_contains(h.pnl_rect, mx, my) then
		h.drag_target = "pnl"
		h.drag_ox = mx - h.pnl_pos.x
		h.drag_oy = my - h.pnl_pos.y
	end
end

-- ============================================================================
-- Delayed Hover Hints (0.45s delay, smooth fade, edge-aware)
-- ============================================================================
function H.draw_hud_hint(scr, clk)
	local h = S.hud
	if not (ui.hud_hints and ui.hud_hints:Get()) or h.drag_target
		or (Menu and Menu.Opened and Menu.Opened())
		or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then
		R.hover_id, R.hint_motion = nil, nil
		return
	end
	local mx, my = Input.GetCursorPos()
	local id
	if H.hud_contains(h.pnl_rect, mx, my) then
		id = (ui.ctrl_drag and ui.ctrl_drag:Get()) and "chn_hint_ctrl" or "chn_hint_drag"
		for _, b in ipairs(h.pnl_btns or {}) do
			if H.hud_contains(b, mx, my) then
				if b.id == "close_pnl" then id = "chn_hint_close"
				elseif b.id == "cycle_stance" then id = "chn_hint_stance"
				elseif b.id == "select_unit" then id = "chn_hint_select_unit"
				elseif b.id == "all" then
					id = "all:" .. tostring(b.mode or "")
				elseif b.id == "one" then
					id = "one:" .. tostring(b.mode or "")
				end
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
		local txt
		if id:sub(1, 4) == "all:" then
			local mk = id:sub(5)
			txt = L("chn_hint_all_pfx") .. (L("chn_hint_m_" .. mk) or L("chn_hint_all"))
		elseif id:sub(1, 4) == "one:" then
			local mk = id:sub(5)
			txt = L("chn_hint_m_" .. mk) or L("chn_hint_unit")
		else
			txt = L(id)
		end
		a.text, a.mx, a.my = txt, mx, my
	elseif fade <= 0 then
		R.hint_motion = nil
		return
	end
	local line = a.text
	mx, my = a.mx, a.my
	local th = H.panel_theme()
	local pal = H.clone_palette(th)
	line = H.fit_text(R.font_b, 11, line, scr.x - 36)
	local w = math.ceil(H.text_size(R.font_b, 11, line).x) + 20
	local hh = 25
	local x = math.floor(H.clamp(mx + 14, 6, math.max(6, scr.x - w - 6)))
	local y = (my + hh + 22 < scr.y) and (my + 16) or math.max(6, my - hh - 10)
	y = math.floor(H.clamp(y + (1 - fade) * 3, 5, math.max(5, scr.y - hh - 5)))
	H.panel_fill(x, y, w, hh, H.panel_alpha(pal.bg, 0.98 * fade), 5)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + hh), H.panel_alpha(pal.card_bdr, fade), 5, Enum.DrawFlags.RoundCornersAll, 1)
	H.panel_fill(x + 2, y + 5, 2, hh - 10, H.panel_alpha(pal.accent, fade), 1)
	Render.Text(R.font_b, 11, line, Vec2(x + 10, y + 5), H.panel_alpha(pal.text, fade))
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
	local cb = R.camp_btns
	if cb then
		for i = #cb, 1, -1 do cb[i] = nil end
	else
		R.camp_btns = {}
	end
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
					local hp = Entity.GetAbsOrigin(h)
					local _, vis = hp and Render.WorldToScreen(hp)
					if vis then
						local row = Z.plan(me, h, true, nil, true)
						local h_hp = Entity.GetHealth(h)
						row.in_range = (row.amount >= h_hp) and Z.plan(me, h, false, nil, true).amount or 0
						z.markers[#z.markers + 1] = row
					end
				end
			end
		end
		local sc = (ui.z_scale:Get() or 100) / 100
		local fsz = math.max(10, math.floor(14 * sc + 0.5))
		local dx, dy = ui.z_ox:Get() or 0, ui.z_oy:Get() or 92
		local icon = H.img(K.HERO_ICON)
		local hb_cache = R.z_hb_off
		if not hb_cache then hb_cache = {}; R.z_hb_off = hb_cache end
		for _, row in ipairs(z.markers) do
			if H.attackable(row.target) then
				local tid = H.idx(row.target)
				local off_v = hb_cache[tid]
				if not off_v then
					off_v = Vector(0, 0, NPC.GetHealthBarOffset and NPC.GetHealthBarOffset(row.target) or 180)
					if tid >= 0 then hb_cache[tid] = off_v end
				end
				local rtp = Entity.GetAbsOrigin(row.target)
				local pos, vis = rtp and Render.WorldToScreen(rtp + off_v)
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
		local show_time = (not ui.stk_show_time) or ui.stk_show_time:Get()
		local show_count = (not ui.stk_show_count) or ui.stk_show_count:Get()
		local cap = math.min(5, (ui.stk_max_stacks and ui.stk_max_stacks:Get()) or 4)
		local drawn_camps = {}
		for _, u in ipairs(S.units) do
			local uid = H.idx(u)
			local cmp = S.unit_camp[uid]
			if H.alive_npc(u) and cmp and cmp.pos then
				local um = S.unit_mode[uid] or S.mode
				local upos = Entity.GetAbsOrigin(u)
				local p1, v1 = upos and Render.WorldToScreen(upos)
				if um == "stack" and cmp.stand_pos and cmp.pull_pos then
					if cmp.id then drawn_camps[cmp.id] = true end
					local show_box = (not ui.stk_show_box) or ui.stk_show_box:Get()
					local show_route = (not ui.stk_show_route) or ui.stk_show_route:Get()
					if show_box and cmp.corners and #cmp.corners == 4 then
						for i = 1, 4 do
							local c1, v_c1 = Render.WorldToScreen(cmp.corners[i])
							local c2, v_c2 = Render.WorldToScreen(cmp.corners[i % 4 + 1])
							if v_c1 and v_c2 then Render.Line(c1, c2, Color(135, 228, 255, 110), 1.1) end
						end
					end
					local ps, vs = Render.WorldToScreen(cmp.stand_pos)
					local pp, vp = Render.WorldToScreen(cmp.pull_pos)
					local pc, vc = Render.WorldToScreen(cmp.pos)
					if show_route then
						if cmp.via_pos then
							local pv, vv = Render.WorldToScreen(cmp.via_pos)
							if vs and vv then Render.Line(ps, pv, Color(255, 205, 75, 220), 2.0) end
							if vv and vp then Render.Line(pv, pp, Color(255, 205, 75, 220), 2.0) end
							if vv then Render.Circle(pv, 7, Color(255, 165, 85, 230), 1.6) end
						elseif vs and vp then
							Render.Line(ps, pp, Color(255, 205, 75, 220), 2.0)
						end
						if v1 and vs then Render.Line(p1, ps, Color(90, 215, 255, 200), 1.6) end
						if vs then Render.Circle(ps, 12, Color(90, 215, 255, 230), 1.8) end
						if vp then Render.FilledCircle(pp, 5, Color(255, 205, 75, 240)) end
					end
					if vc then
						local st = S.stack_st[uid]
						local parts = { (st and st.text) or (L("chn_lbl_stack") .. " • " .. (st and st.phase:upper() or "WAIT")) }
						if show_time and st and st.trig_sec then
							parts[#parts + 1] = string.format(":%.1f", st.trig_sec)
						end
						local live_tr = cmp.id and STK.camp_stacks and STK.camp_stacks[cmp.id]
						local cur_st = (live_tr ~= nil) and live_tr or (st and st.cur_st) or 0
						local st_cap = (st and st.cap) or cap
						if show_count then
							parts[#parts + 1] = (cur_st >= 2)
								and string.format("x%d/%d (+%d)", cur_st, st_cap, cur_st - 1)
								or (cur_st == 1) and string.format("x1/%d", st_cap)
								or string.format("0/%d", st_cap)
						end
						local txt = table.concat(parts, "  ")
						local tcol = (cur_st >= st_cap) and Color(112, 248, 152, 245)
							or ((st and (st.phase == "aggro" or st.phase == "drag")) and Color(255, 212, 110, 245))
							or Color(135, 228, 255, 245)
						local tsz = H.text_size(R.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = H.timer_position(pc.x - lw * 0.5, pc.y - 44, lw, lh)
						H.panel_fill(lx, ly, lw, lh, H.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(R.font_b, 11, txt, Vec2(lx + 6, ly + 3), tcol)
					end
				else
					local p2, v2 = Render.WorldToScreen(cmp.pos)
					if v1 and v2 then
						Render.Line(p1, p2, Color(135, 230, 115, 200), 1.6)
						local txt = L("chn_lbl_farm")
						local tsz = H.text_size(R.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = H.timer_position(p2.x - lw * 0.5, p2.y - 44, lw, lh)
						H.panel_fill(lx, ly, lw, lh, H.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(R.font_b, 11, txt, Vec2(lx + 6, ly + 3), Color(155, 245, 135, 240))
					end
				end
			end
		end
		-- Stack-count badges + clickable Stack / Skip / Block buttons on ALL visible camps
		local show_btns = (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()
		local show_box_all = (not ui.stk_show_box) or ui.stk_show_box:Get()
		local mx, my = Input.GetCursorPos()
		local camp_modes, bws, tot_w = nil, nil, 0
		if show_btns then
			local stk_lbl = L("chn_cm_stack")
			local cuc = R.camp_ui_cache
			if (not cuc) or cuc.key ~= stk_lbl or cuc.font ~= R.font_b then
				local cm = {
					{ k = "stack", lbl = stk_lbl, col = Color(90, 215, 255, 255) },
					{ k = "skip", lbl = L("chn_cm_skip"), col = Color(255, 188, 72, 255) },
					{ k = "block", lbl = L("chn_cm_block"), col = Color(242, 96, 98, 255) },
				}
				local ws, tw = {}, 0
				for bi, bm in ipairs(cm) do
					local bw = math.max(38, math.ceil(H.text_size(R.font_b, 10, bm.lbl).x + 12))
					ws[bi] = bw
					tw = tw + bw + ((bi > 1) and 3 or 0)
				end
				cuc = { key = stk_lbl, font = R.font_b, modes = cm, bws = ws, tot_w = tw }
				R.camp_ui_cache = cuc
			end
			camp_modes, bws, tot_w = cuc.modes, cuc.bws, cuc.tot_w
		end
		if STK and STK.camps then
			local unit_by_id = nil
			for _, c in ipairs(STK.camps) do
				if c.mid then
					local cmode = (STK.get_camp_mode and STK.get_camp_mode(c.key)) or "stack"
					local pc, vc = Render.WorldToScreen(c.mid)
					-- Highlight blocked camp box & draw line from assigned blocker creep
					if cmode == "block" then
						if not unit_by_id then
							unit_by_id = {}
							for _, u in ipairs(S.units or {}) do unit_by_id[H.idx(u)] = u end
						end
						if show_box_all and c.corners and #c.corners == 4 then
							for i = 1, 4 do
								local c1, vc1 = Render.WorldToScreen(c.corners[i])
								local c2, vc2 = Render.WorldToScreen(c.corners[i % 4 + 1])
								if vc1 and vc2 then Render.Line(c1, c2, Color(242, 96, 98, 175), 1.6) end
							end
						end
						local bpos = H.camp_block_pos(c)
						local pb, vb = bpos and Render.WorldToScreen(bpos)
						local buid = STK.block_assign and STK.block_assign[c.key]
						local bu = buid and unit_by_id[buid]
						local bstate = (STK.block_state and STK.block_state[c.key]) or "no_unit"
						if vb then
							Render.Circle(pb, 11, Color(242, 96, 98, (bstate == "active") and 235 or 140), 2.0)
							Render.FilledCircle(pb, 4, Color(242, 96, 98, (bstate == "active") and 245 or 140))
							if bstate == "active" and bu and H.alive_npc(bu) then
								local bup = Entity.GetAbsOrigin(bu)
								local pu, vu = bup and Render.WorldToScreen(bup)
								if vu then Render.Line(pu, pb, Color(242, 96, 98, 210), 1.8) end
							end
						end
					end
					if vc then
						local lbl_y = pc.y - 44
						local btn_y = pc.y + 18
						if (not drawn_camps[c.number]) and (show_count or cmode ~= "stack") then
							local tracked = STK.camp_stacks and STK.camp_stacks[c.number]
							local cs = (tracked ~= nil) and tracked or ((not c.clear and c.count and c.count > 0) and (c.count + 1) or 0)
							local tag = c.tag or ("#" .. tostring(c.number))
							local bstate = (cmode == "block") and ((STK.block_state and STK.block_state[c.key]) or "no_unit") or nil
							local rem = nil
							if bstate == "wait_time" then
								local dsec = H.dota_time() % 60
								rem = (dsec < 45.0) and math.ceil(45.0 - dsec) or 0
							end
							local clc = R.camp_lbl_cache
							if not clc then clc = {}; R.camp_lbl_cache = clc end
							local lk = c.key or c.number
							local lrec = clc[lk]
							local txt, tcol
							local cur_lang = L("chn_cm_skip_lbl")
							if lrec and lrec.lang == cur_lang and lrec.tag == tag and lrec.cmode == cmode and lrec.cs == cs and lrec.cap == cap
								and lrec.sc == show_count and lrec.bs == bstate and lrec.rem == rem then
								txt, tcol = lrec.txt, lrec.tcol
							else
								local cs_lbl = (cs >= 2) and string.format("x%d/%d (+%d)", cs, cap, cs - 1)
									or (cs == 1) and string.format("x1/%d", cap)
									or string.format("0/%d", cap)
								if cmode == "block" then
									local blbl
									if bstate == "active" then
										blbl = L("chn_cm_block_lbl")
										tcol = Color(255, 112, 114, 248)
									elseif bstate == "wait_clear" then
										blbl = L("chn_cm_block_creeps")
										tcol = Color(255, 198, 96, 242)
									elseif bstate == "wait_time" then
										blbl = string.format(L("chn_cm_block_time"), rem)
										tcol = Color(255, 165, 130, 240)
									else
										blbl = L("chn_cm_block_wait")
										tcol = Color(255, 112, 114, 248)
									end
									txt = show_count and string.format("%s  %s  %s", tag, blbl, cs_lbl) or string.format("%s  %s", tag, blbl)
								elseif cmode == "skip" then
									txt = show_count and string.format("%s  %s  %s", tag, L("chn_cm_skip_lbl"), cs_lbl) or string.format("%s  %s", tag, L("chn_cm_skip_lbl"))
									tcol = Color(255, 198, 96, 235)
								else
									txt = string.format("%s  %s", tag, cs_lbl)
									tcol = (cs >= cap) and Color(112, 248, 152, 245)
										or (cs >= 2) and Color(255, 212, 110, 238)
										or (cs == 1) and Color(215, 232, 245, 225)
										or Color(165, 175, 190, 195)
								end
								clc[lk] = { lang = cur_lang, tag = tag, cmode = cmode, cs = cs, cap = cap, sc = show_count, bs = bstate, rem = rem, txt = txt, tcol = tcol }
							end
							local tsz = H.text_size(R.font_b, 11, txt)
							local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
							local lx, ly = H.timer_position(pc.x - lw * 0.5, lbl_y, lw, lh)
							H.panel_fill(lx, ly, lw, lh, H.panel_alpha(pal.bg, (cmode == "block" or cs > 0) and 0.84 or 0.68), 4)
							if cmode == "block" then
								Render.Rect(Vec2(lx, ly), Vec2(lx + lw, ly + lh), Color(242, 96, 98, 190), 4, Enum.DrawFlags.RoundCornersAll, 1)
							end
							Render.Text(R.font_b, 11, txt, Vec2(lx + 6, ly + 3), tcol)
						end
						-- 3-button selector bar: Stack / Skip / Block
						if camp_modes then
							local b_fs, b_h, b_gap = 10, 17, 3
							local row_x, row_y = H.timer_position(pc.x - tot_w * 0.5, btn_y, tot_w, b_h)
							local cx_btn = row_x
							for bi, bm in ipairs(camp_modes) do
								local bw = bws[bi]
								local act = (cmode == bm.k)
								local hov = mx >= cx_btn and mx <= cx_btn + bw and my >= row_y and my <= row_y + b_h
								local bg = act and H.panel_alpha(bm.col, hov and 0.36 or 0.26)
									or H.panel_alpha(pal.bg, hov and 0.94 or 0.72)
								local bdr = act and H.panel_alpha(bm.col, 0.92)
									or H.panel_alpha(hov and bm.col or pal.card_bdr, hov and 0.72 or 0.65)
								local tc = act and Color(255, 255, 255, 255)
									or (hov and pal.readable(bm.col) or pal.muted)
								H.panel_fill(cx_btn, row_y, bw, b_h, bg, 4)
								Render.Rect(Vec2(cx_btn, row_y), Vec2(cx_btn + bw, row_y + b_h), bdr, 4, Enum.DrawFlags.RoundCornersAll, 1)
								local bsz = H.text_size(R.font_b, b_fs, bm.lbl)
								Render.Text(R.font_b, b_fs, bm.lbl, Vec2(math.floor(cx_btn + (bw - bsz.x) * 0.5), math.floor(row_y + (b_h - bsz.y) * 0.5)), tc)
								R.camp_btns[#R.camp_btns + 1] = { key = c.key, mode = bm.k, x = cx_btn, y = row_y, w = bw, h = b_h }
								cx_btn = cx_btn + bw + b_gap
							end
						end
					end
				end
			end
		end
	end
	if ui.vis_ranges:Get() then
		local ok_p, pen = H.can_cast(me, "penitence", false)
		local rng = H.cast_range(me, pen, K.SPELLS.penitence)
		local mp_pos = Entity.GetAbsOrigin(me)
		if mp_pos then
			local col = ok_p and Color(90, 215, 255, 155) or Color(180, 185, 195, 95)
			H.draw_world_ring(mp_pos.x, mp_pos.y, mp_pos.z, rng, col, 1.5, nil, "pen_rng", fid)
		end
	end
	if H.attackable(S.active_target) then
		local tp = Entity.GetAbsOrigin(S.active_target)
		local mp_t = Entity.GetAbsOrigin(me)
		local p1, v1 = mp_t and Render.WorldToScreen(mp_t)
		local p2, v2 = tp and Render.WorldToScreen(tp)
		local base_col = (ui.tgt_ind_color and ui.tgt_ind_color:Get()) or Color(235, 92, 86, 225)
		local al = ((ui.tgt_ind_alpha and ui.tgt_ind_alpha:Get()) or 95) / 100
		local tcol = H.panel_alpha(base_col, al)
		if v1 and v2 and ((not ui.target_tracer) or ui.target_tracer:Get()) then
			Render.Line(p1, p2, H.panel_alpha(base_col, al * 0.78), 1.6)
		end
		if tp and ui.vis_target and ui.vis_target:Get() then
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

function H.is_ctrl_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function H.is_alt_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT, true)
end

function H.is_my_hero_hud_active(me)
	if not me then return false end
	local pl = Players and Players.GetLocal and Players.GetLocal() or nil
	if not pl or not Player or type(Player.GetSelectedUnits) ~= "function" then return false end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel == 0 or not H.same(sel[1], me) then
		return false
	end
	if R.lower_hud_panel and R.lower_hud_panel:IsValid() and not R.lower_hud_panel:IsVisible() then
		return false
	end
	return true
end

function H.refresh_inv_rects(scr, now)
	local has_inv = (R.inv_rects and next(R.inv_rects) ~= nil)
	local ttl = has_inv and 2.5 or 0.65
	if (now >= (R.inv_rects_at or 0)) and (now - (R.inv_rects_at or 0) < ttl) and R.inv_rects_w == scr.x and R.inv_rects_h == scr.y then
		return
	end
	R.inv_rects_at = now
	R.inv_rects_w = scr.x
	R.inv_rects_h = scr.y
	R.inv_rects = {}
	R.inv_panels = {}
	if not Panorama or type(Panorama.GetPanelByPath) ~= "function" then return end
	local hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	R.lower_hud_panel = hud
	local function add_slot(slot, name)
		local p = hud and hud:FindChildTraverse(name) or (Panorama.GetPanelByName and Panorama.GetPanelByName(name, false))
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
				R.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
				R.inv_panels[slot] = p
			end
		end
	end
	for slot = 0, 5 do
		add_slot(slot, "inventory_slot_" .. slot)
	end
	add_slot(16, "inventory_neutral_slot")
end

function H.draw_inv_badges(me)
	local ih = R.inv_hits
	if ih then
		for i = #ih, 1, -1 do ih[i] = nil end
	else
		R.inv_hits = {}
	end
	if not (ui.inv_badges and ui.inv_badges:Get()) or not H.alive_npc(me) then return end
	if not NPC.GetItemByIndex then return end
	if not (Engine and Engine.IsInGame and Engine.IsInGame()) then return end
	if Menu and type(Menu.Opened) == "function" and Menu.Opened() then return end
	if not H.is_my_hero_hud_active(me) then
		R.inv_was_hero_hud = false
		return
	end
	if not R.inv_was_hero_hud then
		R.inv_was_hero_hud = true
		R.inv_rects_at = -1
		R.inv_badge_cache_at = -1
	end
	local scr = Render.ScreenSize()
	local clk = os.clock()
	H.ensure_render()
	H.refresh_inv_rects(scr, clk)
	local th = H.panel_theme()
	local ac = th.primary
	if not R.inv_item_map then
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
		R.inv_item_map = item_map
	end
	local item_map = R.inv_item_map
	if (not R.inv_badge_cache_at) or (clk - R.inv_badge_cache_at) >= 0.12 or clk < R.inv_badge_cache_at then
		R.inv_badge_cache_at = clk
		local nc = {}
		for _, slot in ipairs({ 0, 1, 2, 3, 4, 5, 16 }) do
			local it = NPC.GetItemByIndex(me, slot)
			if it and Entity.IsAbility(it) then
				local nm = Ability.GetName(it) or ""
				local info = item_map[nm]
				if info and ui[info.w] then
					local is_on
					if info.item then
						is_on = (ui[info.w]:Get(info.item) == true)
					else
						is_on = (ui[info.w]:Get() == true)
					end
					nc[slot] = { info = info, on = is_on, nm = nm }
				end
			end
		end
		R.inv_badge_cache = nc
	end
	if not R.inv_badge_cache or next(R.inv_badge_cache) == nil then return end
	local fsz = math.max(9, math.floor(scr.y / 102))
	local on_lbl = L("chn_badge_on")
	local off_lbl = L("chn_badge_off")
	local bw_fixed = math.max(30, math.floor(math.max(H.text_size(R.font_b, fsz, on_lbl).x, H.text_size(R.font_b, fsz, off_lbl).x) + 10))
	local ctrl_req = ui.inv_ctrl_toggle and ui.inv_ctrl_toggle:Get()
	local ctrl_down = ctrl_req and H.is_ctrl_down()
	local alt_down = (not ctrl_req) and ui.inv_hotkey_toggle and ui.inv_hotkey_toggle:Get() and H.is_alt_down()
	local mx, my = Input.GetCursorPos()
	for _, slot in ipairs({ 0, 1, 2, 3, 4, 5, 16 }) do
		local c = R.inv_badge_cache[slot]
		local b = R.inv_rects and R.inv_rects[slot]
		local sp = R.inv_panels and R.inv_panels[slot]
		local sp_vis = (not sp) or (not sp:IsValid()) or sp:IsVisible()
		if c and b and sp_vis then
			local lbl = c.on and on_lbl or off_lbl
			local bw = bw_fixed
			local tsz = H.text_size(R.font_b, fsz, lbl)
			local bh = math.max(15, math.floor(tsz.y + 4))
			local bx = math.floor(b.x + b.w - bw - 1)
			local by = math.floor(b.y + 1)
			local hx, hy, hw, hh = bx - 3, by - 2, bw + 6, bh + 4
			local hov = ctrl_req and (ctrl_down and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h)
				or ((not ctrl_req) and alt_down and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h)
				or ((not ctrl_req) and (not alt_down) and mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh)
			H.panel_fill(bx, by, bw, bh, H.panel_alpha(th.main_background, 0.92), 3)
			if c.on then
				H.panel_fill(bx, by, bw, bh, H.panel_alpha(ac, 0.18), 3)
			end
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), hov and ac or (c.on and H.panel_alpha(ac, 0.65) or th.outline), 3, Enum.DrawFlags.RoundCornersAll, 1.0)
			Render.Text(R.font_b, fsz, lbl, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), c.on and ac or th.primary_widgets_text)
			if ctrl_req then
				if ctrl_down then
					R.inv_hits[#R.inv_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, slot = slot, info = c.info }
				end
			elseif alt_down then
				R.inv_hits[#R.inv_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, slot = slot, info = c.info }
			else
				R.inv_hits[#R.inv_hits + 1] = { x = hx, y = hy, w = hw, h = hh, slot = slot, info = c.info }
			end
		end
	end
end

function H.camp_btns_on_key(data)
	if not S.is_hero_active or not data then return true end
	if not (ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()) then return true end
	if ui.stk_camp_btns and not ui.stk_camp_btns:Get() then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if R.camp_swallow_up then R.camp_swallow_up = false; return false end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Input.IsInputCaptured() then return true end
	local mx, my = Input.GetCursorPos()
	for _, b in ipairs(R.camp_btns or {}) do
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
			if STK and STK.set_camp_mode then STK.set_camp_mode(b.key, b.mode) end
			R.camp_swallow_up = true
			return false
		end
	end
	return true
end

function H.inv_badges_on_key(data)
	if not S.is_hero_active or not data or not (ui.inv_badges and ui.inv_badges:Get()) then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if R.inv_swallow_up then R.inv_swallow_up = false; return false end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Input.IsInputCaptured() then return true end
	if not H.is_my_hero_hud_active(H.local_chen()) then return true end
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
				if R.inv_badge_cache and R.inv_badge_cache[h.slot] then
					R.inv_badge_cache[h.slot].on = new_on
				end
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
-- GitHub Auto-Updater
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
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-ChenPro", ["Cache-Control"] = "no-cache", ["Pragma"] = "no-cache" } }, function(res)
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

function H.upd_extract_sha(body)
	if type(body) ~= "string" then return nil end
	local sha = body:match('Grit::Commit/([0-9a-fA-F]+)')
	if sha and #sha == 40 then return sha end
	sha = body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"')
	if sha and #sha == 40 then return sha end
	return nil
end

function H.upd_resolve_head_ref(on_done, is_stale_fn)
	local srcs = {}
	if K.UPD_HEAD_ATOM and K.UPD_HEAD_ATOM ~= "" then
		local cb = (os and type(os.time) == "function") and ("?t=" .. tostring(math.floor(os.time()))) or ""
		srcs[#srcs + 1] = K.UPD_HEAD_ATOM .. cb
	end
	if K.UPD_HEAD_API and K.UPD_HEAD_API ~= "" then srcs[#srcs + 1] = K.UPD_HEAD_API end
	if #srcs == 0 then on_done("main"); return end
	H.upd_fetch(srcs, 1, 6, function(body)
		return H.upd_extract_sha(body) ~= nil
	end, function(ok, body)
		if is_stale_fn and is_stale_fn() then return end
		local sha = ok and H.upd_extract_sha(body) or nil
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
	if manual then H.upd_resolve_head_ref(dl, is_stale)
	elseif u.head_sha and #u.head_sha == 40 then dl(u.head_sha)
	else H.upd_resolve_head_ref(dl, is_stale) end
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
	local a245 = math.floor(245 * e)
	local col_line = Color(224, 228, 236, a245)
	local col_dot = H.panel_alpha(ac, 0.9 * e)
	local col_ver_bg_first = H.panel_alpha(ac, 0.18)
	local col_ver_bg_rest = Color(255, 255, 255, math.floor(255 * 0.08))
	local col_ver_fg_first = H.panel_alpha(ac, e)
	local col_ver_fg_rest = Color(190, 196, 208, math.floor(255 * e))
	for si, sec in ipairs(layout.sections) do
		local sy = base_y + sec.y0
		local sy_end = base_y + sec.y1
		if sy > body_bot then break end
		if sy_end >= body_top then
			if layout.multi_ver and (sy + 18) >= body_top then
				Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + sec.vpw, sy + 18), (si == 1) and col_ver_bg_first or col_ver_bg_rest, 4, Enum.DrawFlags.RoundCornersAll)
				Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), (si == 1) and col_ver_fg_first or col_ver_fg_rest)
			end
			for _, b in ipairs(sec.bullets) do
				local by = base_y + b.y0
				if by > body_bot then break end
				if (base_y + b.y1) >= body_top then
					if (by + 11) >= body_top and (by + 5) <= body_bot then
						Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					end
					for j, ln in ipairs(b.lines) do
						local ly = by + (j - 1) * 17
						if ly > body_bot then break end
						if (ly + 17) >= body_top then
							Render.Text(R.font_n, 13, ln, Vec2(px + pad + 14, ly), col_line)
						end
					end
				end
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
	pcall(STK.on_projectile, proj)
	local now = H.now()
	-- Track Chen's own and controlled creeps' attack projectile launch (for Hit & Run + stack aggro confirmation)
	local me = H.local_chen()
	local is_atk = (proj.isAttack == true or (proj.isAttack == nil and proj.ability == nil))
	if me and proj.source and is_atk then
		if H.same(proj.source, me) then
			S.last_atk_launch_at = now
			if proj.target and H.attackable(proj.target) and not Entity.IsSameTeam(proj.target, me) then
				S.hero_proj_target = proj.target
				S.hero_proj_at = now
				S.hero_stop_until = 0
				S.tick_t = 0
			end
		else
			local sid = H.idx(proj.source)
			if S.units_map[sid] then
				S.stack_hits[sid] = { target_idx = proj.target and H.idx(proj.target) or -1, at = now }
			end
		end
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
	elseif #units == 0 and data.player then
		units = Player.GetSelectedUnits(data.player) or {}
	end
	local my = H.idx(me)
	local mine, others = 0, 0
	for _, u in ipairs(units) do
		local id = H.idx(u)
		if id == my then
			others = others + 1
			if data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target and not Entity.IsSameTeam(data.target, me) then
				S.hero_target = data.target
				S.hero_stop_until = 0
				S.tick_t = 0
			elseif data.order == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_STOP or data.order == ORDER.DOTA_UNIT_ORDER_HOLD_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
				local had_tgt = (S.hero_target ~= nil) or (S.hero_proj_target ~= nil) or (next(S.fight_active_units) ~= nil)
				S.hero_target = nil
				S.hero_proj_target = nil
				S.hero_proj_at = 0
				S.last_atk_target = nil
				S.last_atk_launch_at = 0
				if data.order ~= ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
					S.hero_stop_until = now + 0.35
				end
				if had_tgt then S.tick_t = 0 end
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
	if not S.is_chen_in_game and not S.is_hero_active then return true end
	if Menu and Menu.Opened and Menu.Opened() then
		if not (ui.hide_menu and ui.hide_menu:Get()) then
			if not H.hud_menu_drag(data) then return false end
		end
		return true
	end
	if S.hud.menu_press then
		S.hud.menu_press = nil
		if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			if S.hud.drag_target then S.hud.drag_target = nil; S.hud.pending_btn = nil; H.save_hud_prefs() end
			return false
		end
	end
	if (S.hud.drag_target or S.hud.pending_btn) and not H.hud_on_key(data, false) then return false end
	if S.is_hero_active then
		if not H.camp_btns_on_key(data) then return false end
		if not H.inv_badges_on_key(data) then return false end
	end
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
	local is_chen_game = (in_game and me_raw ~= nil and NPC.GetUnitName(me_raw) == K.HERO_NAME and ui.enable:Get())
	S.is_chen_in_game = is_chen_game
	S.is_hero_active = (is_chen_game and Entity.IsAlive(me_raw))
	H.check_conflict()
	if not is_chen_game then return end
	if GameRules and GameRules.IsPaused and GameRules.IsPaused() then return end

	local me = me_raw
	local now = H.now()
	if S.last_game_time and (now + 5.0) < S.last_game_time then script.OnGameEnd() end
	S.last_game_time = now
	S.team = Entity.GetTeamNum(me)
	S.pid = Hero.GetPlayerID and Hero.GetPlayerID(me) or 0

	H.hud_update_drag(Render.ScreenSize())
	if not S.is_hero_active then
		H.collect_creeps(me, now)
		return
	end
	H.tick_pending_vec(now)
	H.tick_active_casts(now)
	H.update_trackers(me, now)

	-- Hotkey: Send all controlled NPCs to stack (updates Unit Control Panel)
	if not Input.IsInputCaptured() then
		local stk_dn = (ui.stk_all_key and ui.stk_all_key.IsDown and ui.stk_all_key:IsDown()) or false
		if stk_dn and not S.stk_all_key_was then
			H.send_all_to_stack()
		end
		S.stk_all_key_was = stk_dn
	else
		S.stk_all_key_was = false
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

	-- Combo / Harass / Manual Anoint+Martyrdom combo assist
	if not Input.IsInputCaptured() then
		local combo_dn = ui.combo_key:IsDown()
		local harass_dn = ui.harass_key:IsDown()
		local z_burst_dn = (ui.z_burst_key and ui.z_burst_key.IsDown and ui.z_burst_key:IsDown()) or false
		local z_manual_t = (S.z and S.z.chain and S.z.chain.manual and H.attackable(S.z.chain.target)) and S.z.chain.target or nil
		S.combo_held = (combo_dn == true)
		if combo_dn or harass_dn then
			local t = H.combo_target(me)
			if t then
				H.run_combo(me, t, now, harass_dn and not combo_dn)
				if combo_dn then H.control_combo_units(me, t, now) end
			elseif combo_dn and not H.synergy_yield(now) and now >= (S.manual_pause_until or 0) then
				H.move_chen_to_cursor(me, now)
			end
		elseif z_burst_dn or z_manual_t then
			local t = z_manual_t
			if not t then
				local prev_lock = S.combo_locked
				t = H.combo_target(me)
				S.combo_locked = prev_lock
			end
			if t then
				H.run_combo(me, t, now, false)
				H.control_combo_units(me, t, now)
			end
		else
			S.combo_locked = nil
			S.last_atk_target = nil
		end
	else
		S.combo_held = false
	end

	-- Creep controller & selection guard
	H.tick_creeps(me, now)
	H.guard_selection(me, now)
end

function script.OnDraw()
	if not S.is_chen_in_game then
		if not (ui.enable and ui.enable:Get()) then
			R.pnl_motion, R.hint_motion = nil, nil
		end
		return
	end
	local menu_open = (Menu and Menu.Opened and Menu.Opened()) or false
	local hide_menu = (ui.hide_menu and ui.hide_menu:Get() == true)
	if menu_open and hide_menu then
		H.poll_panel_input(false)
		return
	end
	local scr = Render.ScreenSize()
	R.scr_w, R.scr_h = scr.x, scr.y
	local now = H.now()
	H.poll_panel_input(menu_open)
	if S.is_hero_active and not menu_open then
		local me = H.local_chen()
		if me then
			H.draw_world(me, scr, now)
			H.draw_inv_badges(me)
			H.draw_conflict(scr)
		end
	end
	H.draw_unit_panel(scr, now)
	H.draw_hud_hint(scr, os.clock())
end

function script.OnEntityHurt(e)
	pcall(STK.on_entity_hurt, e)
end

function script.OnUnitAnimation(e)
	pcall(STK.on_unit_animation, e)
end

function script.OnJungleCampStackSuccess(camp)
	pcall(STK.on_stack_success, camp)
end

function script.OnEntityKilled(e)
	pcall(STK.on_entity_killed, e)
end

function script.OnEntityDestroy(u)
	pcall(STK.on_entity_destroy, u)
end

function script.OnGameEnd()
	S.goal_cache, S.wave_cache, S.wave_cache_t, S.wave_team, S.trackers_t = {}, {}, 0, nil, 0
	S.units, S.units_map, S.scan, S.busy, S.sent, S.slot, S.spells = {}, {}, {}, {}, {}, {}, {}
	S.unit_mode, S.unit_camp, S.unit_lane, S.camp_cleared, S.stack_st, S.int_chase = {}, {}, {}, {}, {}, {}
	S.farm_skip, S.farm_skip_min = {}, nil
	S.stack_hits, S.flee_st, S.enemy_mem, S.tp_arrivals, S.unit_claims, S.force_one = {}, {}, {}, {}, {}, {}
	S.cast_lock, S.active_casts, S.vel, S.cast_cd, S.pers_cd = {}, {}, {}, {}, {}
	S.allies, S.enemies, S.vis_alive, S.last_min = {}, {}, 0, -1
	S.last_cast_t, S.last_hog_t, S.last_df_t, S.last_pers_t = 0, 0, 0, 0
	S.last_zealot_t, S.last_int_t, S.last_ks_t, S.last_wand_t, S.last_sup_t = 0, 0, 0, 0, 0
	STK.on_game_end()
	S.mode, S.active_target, S.hero_target, S.combo_locked = nil, nil, nil, nil
	S.hero_stop_until, S.fight_active_units = 0, {}
	S.cc_claim, S.unit_target, S.def_block_sent = {}, {}, {}
	S.chen_prev_pos, S.chen_vel_x, S.chen_vel_y, S.chen_vel_t = nil, 0, 0, 0
	S.hero_proj_target, S.hero_proj_at = nil, 0
	S.combo_held, S.bb_track, S.bb_sent = false, nil, {}
	S.stk_all_key_was = false
	S.last_atk_at, S.last_atk_launch_at, S.last_atk_target = 0, 0, nil
	S.last_move_at, S.last_move_pos = 0, nil
	S.last_unit_order_at = 0
	S.combo_unit_sent, S.combo_last_tid = {}, nil
	S.force_mode_tick = false
	S.pending_vec, S.hog_alert, S.projs = nil, nil, {}
	S.z = { creeps = {}, chain = nil, preview = nil, armed = nil, automatic = nil, held = false, burst_was = false, scan_at = 0, markers = {}, marker_t = 0, in_flight = {} }
	S.last_game_time = nil
	S.hud.menu_lmb, S.hud.menu_press, S.hud.drag_target, S.hud.pending_btn = nil, nil, nil, nil
	R.pnl_motion, R.hint_motion, R.ring_world = nil, nil, {}
	R.hover_id, R.timer_count = nil, 0
	R.camp_btns, R.camp_swallow_up = {}, false
	R.pnl_row_cache, R.z_hb_off, R.fit_cache, R.fit_count = {}, {}, {}, 0
	R.inv_rects, R.inv_panels, R.inv_hits, R.camp_lbl_cache = {}, {}, {}, {}
end

return script
