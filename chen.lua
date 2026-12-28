-- Chen Pro v1.6.8 (Patch 7.42a / Umbrella API v2.0)

local qLocalization = (function()
	local lib = {}

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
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
			if Steam and Steam.GetGameLanguage then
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
					methods.apply(object, kind, path, language_index)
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

		chn_enable = "Enable Chen Pro",
		chn_enable_tip = "Master switch for Chen Pro v1.6.8 (Patch 7.42a).",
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
		chn_z_burst_key = "Sacrifice creeps Anoint + Martyrdom",
		chn_z_burst_key_tip = "Press/hold: combo + killsteal check + casts Anoint + Martyrdom sequentially up to the configured creep count.",
		chn_gear_z_burst = "Martyrdom key limit",
		chn_z_burst_creeps = "Creeps to sacrifice",
		chn_z_burst_creeps_tip = "How many creeps to sacrifice when pressing the Anoint + Martyrdom key (1-5).",
		chn_pen_first = "Penitence first",
		chn_pen_first_tip = "Cast Penitence (60/120/180/240 pure) before item burst & creep swings.",
		chn_df_combo = "Divine Favor in combo",
		chn_df_combo_tip = "Cast Divine Favor on Chen or threatened nearby ally during combo.",
		chn_df_before_hog = "Divine Favor before Hand of God",
		chn_df_before_hog_tip = "Before casting Hand of God, automatically cast Divine Favor on Chen or a nearby low-HP ally (skipped on lethal/critical saves).",

		chn_target_alt = "Alternative mode",
		chn_target_alt_tip = "On: search around the cursor first.\nOff: pick the enemy closest to Chen.",
		chn_target_style = "Style",
		chn_target_style_tip = "Locked keeps your current target until it leaves range or dies; Free follows cursor.",
		chn_ts_locked = "Locked",
		chn_ts_free = "Free",
		chn_target_rad2 = "Search radius",
		chn_target_rad2_tip = "Maximum range for target acquisition (around cursor or hero).",
		chn_vis_target = "Target indicator",
		chn_gear_tgt_ind = "Indicator settings",
		chn_tgt_ind_size = "Circle size",
		chn_tgt_ind_alpha = "Opacity %",
		chn_tgt_ind_color = "Color",
		chn_target_tracer = "Line to target",
		chn_target_tracer_tip = "Draw a line from Chen to the active combo target.",
		chn_target_move_cursor = "Move to cursor",
		chn_target_move_cursor_tip = "While holding Combo with no target in range, walk Chen toward the cursor.",
		chn_target_works_on2 = "Works on",
		chn_target_works_on2_tip = "Additional unit types eligible as combo targets (Spirit Bear, Clones, Illusions).",
		chn_target_unsafe = "Unsafe target select",
		chn_target_unsafe_tip = "Prefer closest enemy hero to Chen even when outside the cursor search radius.",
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
		chn_unit_control_tip = "Command illusions and non-persuaded summons in combo; yields illusions to Illusion Controller when its Auto Control is enabled.",
		chn_unit_types = "Controlled Unit Types",
		chn_unit_attack = "Attack Combo Target",

		chn_z_show = "Show chain damage label",
		chn_z_show_tip = "Display exact Anoint + Martyrdom sacrifice damage (incl. ready Zealot summon) above visible enemy heroes.",
		chn_gear_z_lbl = "Label settings",
		chn_z_autokill = "Martyrdom auto-killsteal",
		chn_z_autokill_tip = "Auto-sacrifice creep chain when lethal (counts talent HP, amp, armor/MR & barriers).",
		chn_gear_z_ak = "Martyrdom limit",
		chn_z_max_creeps = "Max creeps to sacrifice",
		chn_z_max_creeps_tip = "Maximum creeps sacrificed for Martyrdom. Also caps the damage preview label and KILL indicator.",
		chn_z_resurrect = "Auto Zealot resurrect",
		chn_z_resurrect_tip = "Cast active Zealot resurrect when off cooldown and no live zealot is up.",
		chn_z_autosave = "Martyrdom auto-save",
		chn_z_autosave_tip = "Controlled creeps use Martyrdom (or Anoint + Martyrdom) to heal Chen or ally heroes below the HP threshold.",
		chn_gear_z_as = "Martyrdom auto-save",
		chn_z_autosave_hp = "Heal below HP%",
		chn_z_autosave_hp_tip = "Cast Martyrdom heal when Chen or a nearby ally hero drops to or below this HP percentage.",
		chn_z_ox = "Label X offset (px)",
		chn_z_oy = "Label height (px)",
		chn_z_scale = "Label scale (%)",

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

		chn_upd_mode = "Mode",
		chn_upd_mode_tip = "Ask: shows update card with changelog and choice. Auto: installs silently in menu. Off: manual only.",
		chn_upd_m_ask = "Ask me",
		chn_upd_m_auto = "Auto",
		chn_upd_m_off = "Off",
		chn_upd_status_lbl = "v1.6.8",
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

		chn_hog_on = "Hand of God auto save",
		chn_gear_hog = "Hand of God settings",
		chn_hog_ally_hp = "Ally save HP%",
		chn_hog_self_hp = "Self save HP%",
		chn_hog_proj = "Predict lethal projectiles",
		chn_hog_hud = "Show Hand of God panel",
		chn_hog_hud_tip = "Show draggable panel with ally portraits to choose who receives Hand of God auto-save",
		chn_hog_hud_title = "Auto-save",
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

		chn_uc_guard = "Keep selection clean",
		chn_uc_guard_tip = "Removes script-driven creeps from selection when Chen is selected.",
		chn_gear_uc = "Order budget",
		chn_uc_block_clicks = "Ignore my clicks on driven creeps",
		chn_uc_block_clicks_tip = "Drops manual orders issued only to script-driven creeps.",
		chn_uc_rate = "Order rate (orders/s)",
		chn_uc_rate_tip = "Global order budget respecting Humanizer ticks.",
		chn_uc_mm_hum = "Minimap humanizer",
		chn_uc_mm_hum_tip = "Humanizes all creep modes (Follow, Push, Max, Stack, Farm): routes off-screen orders via minimap so the replay camera stays still, adds adaptive click pacing and subtle position spread. Stack, block, and interrupt points remain exact.",
		chn_gear_mm = "Minimap settings",
		chn_uc_mm_delay = "Click interval",
		chn_uc_mm_delay_tip = "Base pause between off-screen minimap clicks. Faster within one area and slower when switching across the map; on-screen orders use a lighter pause.",
		chn_uc_mm_jitter = "Click spread",
		chn_uc_mm_jitter_tip = "Random offset in world units for push, max, farm, and follow moves (smaller when on-screen). Set 0 for exact points.",
		chn_uc_mm_queue = "Max order queue",
		chn_uc_mm_queue_tip = "Pauses new off-screen orders when Humanizer queue reaches this limit.",
		chn_uc_fight = "Fight with Chen",
		chn_uc_fight_tip = "Follow-mode creeps attack when Chen attacks and stop immediately when Chen stops.",
		chn_gear_fight = "Fight settings",
		chn_uc_focus = "Focus priority",
		chn_uc_focus_tip = "How creeps pick a target when fighting: your target, lowest HP, or nearest enemy.",
		chn_uc_foc_hero = "Your target",
		chn_uc_foc_low = "Lowest HP",
		chn_uc_foc_near = "Nearest",
		chn_uc_fight_rad = "Fight radius",
		chn_uc_fight_rad_tip = "Max distance from Chen to engage enemies in Fight and Autonomous modes.",
		chn_uc_stance = "Tactical stance",
		chn_uc_stance_tip = "Follow-mode creep AI:\n• Defensive: peel divers & cover retreat\n• Aggressive: rescue close dive & focus\n• Autonomous: mass fight, split CC & dmg\n• Standard: legacy Fight with Chen only",
		chn_gear_stance = "Tactical stance settings",
		chn_st_def = "Defensive",
		chn_st_agg = "Aggressive",
		chn_st_auto = "Autonomous",
		chn_st_norm = "Standard",
		chn_uc_protect_rad = "Threat radius",
		chn_uc_protect_rad_tip = "Range around Chen to detect divers, channelers, and chasing enemies.",
		chn_uc_retreat_cover = "Cover retreat",
		chn_uc_retreat_cover_tip = "When Chen retreats (low HP or moving away), creeps stay back to CC and block pursuers.",
		chn_uc_smart_cc = "Smart CC distribution",
		chn_uc_smart_cc_tip = "Reserves stun/root targets so creeps never stack CC on one hero (except channels). Nukes focus stunned or low-HP enemies.",
		chn_uc_protect_block = "Bodyblock divers",
		chn_uc_protect_block_tip = "Moves up to 2 non-CC creeps between a diver/pursuer and Chen while CC is on CD.",
		chn_uc_mytarget = "Attack my target",
		chn_uc_mytarget_tip = "Creeps assist whatever Chen right-clicks (including creeps & neutrals).",
		chn_uc_follow = "Escort Chen (formation)",
		chn_gear_follow = "Formation settings",
		chn_uc_bodyblock = "Combo enemy bodyblock",
		chn_uc_bodyblock_tip = "While holding the combo key, uses the best Follow-mode creep to bodyblock fleeing enemy heroes along their escape vector (~0.18s cadence).",
		chn_gear_bb = "Combo enemy bodyblock",
		chn_uc_bodyblock_surround = "Surround enemy",
		chn_uc_bodyblock_surround_tip = "Assigns up to 4 Follow-mode creeps to block the target front, flanks, and rear.",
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
		chn_pnl_auto_compact_tip = "Collapse 'Chen Units' panel to a header pill when the mouse is not hovering over it.",
		chn_vis_on = "Show world visuals",
		chn_vis_camps = "Stack / farm camp lines",
		chn_vis_ranges = "Penitence range ring",
		chn_vis_hog = "Hand of God alert pill",
		chn_group_hud_ind = "Item Indicators",
		chn_inv_badges = "HUD Inventory Item Toggle (On/Off)",
		chn_inv_badges_tip = "Click On/Off directly on inventory item slots to enable/disable in combo.",
		chn_inv_hotkey_toggle = "Quick Alt + Click Anywhere on Slot",
		chn_inv_hotkey_toggle_tip = "Allow Alt+LMB anywhere on an inventory slot to toggle combo usage.",
		chn_inv_ctrl_toggle = "Misclick Guard (Require Ctrl + Click)",
		chn_inv_ctrl_toggle_tip = "Prevents accidental toggling when dragging items between inventory slots. Hold Ctrl and click an item to toggle it.",
		chn_badge_on = "ON",
		chn_badge_off = "OFF",

		chn_stk_mode = "Timing mode",
		chn_stk_mode_tip = "Auto: solver window with balanced pull lead. Classic (x2-x6): multi-stack table (:54.4/:53.6/:52.9/:52.2/:51.6).",
		chn_stk_m_auto = "Auto",
		chn_stk_m_cls = "Classic (x2-x6)",
		chn_stk_offset = "Timing offset",
		chn_stk_offset_tip = "Shift pull time earlier (<0) or later (>0) in seconds.",
		chn_stk_double = "Double stacks (ranged)",
		chn_stk_double_tip = "Allow ranged Chen creeps to stack 2 visible adjacent camps at once.",
		chn_stk_learn = "Auto-learn timing",
		chn_stk_learn_tip = "Adjust camp timing automatically after observing failed pulls.",
		chn_stk_avoid = "Avoid enemies (850u)",
		chn_stk_avoid_tip = "Skip camps and pull routes near visible enemy heroes.",
		chn_stk_own_side = "Own side camps only",
		chn_stk_own_side_tip = "Auto-detect your team and default your 14 camps to Stack while setting the 14 enemy camps to Skip (manual clicks are kept).",
		chn_stk_box = "Show spawn boxes",
		chn_stk_route = "Show route & exit",
		chn_stk_reset = "Reset learned timings",
		chn_stk_reset_tip = "Clear automatic timing adjustments learned in this match.",
		chn_stk_max4 = "Max stacks per camp",
		chn_stk_max4_tip = "Stop stacking a camp once it reaches this count and move to the next camp.",
		chn_stk_sticky = "Stay on camp until full",
		chn_stk_sticky_tip = "Keep each unit stacking the same camp until it reaches the stack limit.",
		chn_stk_arc = "Arc exit on x4+",
		chn_stk_arc_tip = "Briefly arc sideways after aggro on x4+ stacks so rear creeps flow around front creeps.",
		chn_stk_time = "Show pull time",
		chn_stk_time_tip = "Display the calculated pull second (e.g. :53.4) above the camp being stacked.",
		chn_stk_count = "Show stack count",
		chn_stk_count_tip = "Display current stacks vs limit (e.g. x4/5) on active and stacked camps.",
		chn_stk_ret_delay = "Return delay after pull",
		chn_stk_ret_delay_tip = "Wait this many seconds after X:00 before returning to the camp so returning neutrals do not re-aggro and kill the unit.",
		chn_stk_all_key = "Send all to stack",
		chn_stk_all_key_tip = "Hotkey to switch ALL controlled NPCs to Stack mode and update the Unit Control Panel.",
		chn_stance_key = "Cycle creep stance",
		chn_stance_key_tip = "Hotkey to cycle creep tactical stance (Defensive / Aggressive / Autonomous / Standard).",
		chn_stk_all_toast = "Chen Pro: All NPCs -> Stack",
		chn_stk_camp_btns = "Camp action buttons",
		chn_stk_camp_btns_tip = "Show clickable Stack / Skip / Block buttons directly on every visible neutral camp.",
		chn_cm_stack = "Stack",
		chn_cm_skip = "Skip",
		chn_cm_block = "Block",
		chn_cm_skip_lbl = "SKIP",
		chn_cm_block_lbl = "BLOCK",
		chn_cm_block_wait = "BLOCK (NO FOLLOW UNIT)",
		chn_cm_block_time = "BLOCK · %ds",
		chn_cm_block_creeps = "BLOCK · CREEPS",

		chn_pnl_title = "CHEN UNITS",
		chn_pnl_all = "ALL",
		chn_pnl_fol = "Follow",
		chn_pnl_psh = "Push",
		chn_pnl_max = "Max",
		chn_pnl_stk = "Stack",
		chn_pnl_frm = "Farm",
		chn_pnl_empty = "No controlled units",
		chn_pnl_show_spells = "Show abilities & target",
		chn_pnl_show_spells_tip = "Adds up to 3 spell chips (gold=ready CC, green=ready, dim+num=CD, blue=no mana) and the live attack target in each HUD row.",
		chn_pnl_compact_tip = "Uses tighter row height in the Chen Units panel.",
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

		chn_hud_hints = "HUD hover hints",
		chn_hud_hints_tip = "Show subtle tooltip after hovering 0.45s over HUD elements.",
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
		chn_stk_st_stack = "STACK",
		chn_stk_st_pause = "PAUSE",
		chn_stk_st_low_hp = "LOW HP",
		chn_stk_st_cc = "DISABLED",
		chn_stk_st_cancel = "CANCEL",
		chn_stk_st_out_of_range = "OUT OF RANGE",
		chn_stk_st_enemy_near = "ENEMY NEAR",
		chn_stk_st_camp_empty = "CAMP EMPTY",
		chn_stk_st_skip_2f = "SKIP (2F)",
		chn_stk_st_no_path_time = "NO PATH / TIME",
		chn_stk_st_camps_fmt = "CAMPS %d/%d",
		chn_stk_st_wait_ret_fmt = "WAIT RET %s · %d S",
		chn_stk_st_arc = "ARC",
		chn_stk_st_outside = "OUTSIDE",
		chn_stk_st_no_aggro = "NO AGGRO",
		chn_stk_st_exit = "EXIT",
		chn_stk_st_no_exit = "NO EXIT",
		chn_stk_st_wait_hit = "WAIT HIT",
		chn_stk_st_second = "SECOND",
		chn_stk_st_switch = "SWITCH CAMP",
		chn_stk_st_alt_exit = "ALT EXIT",
		chn_stk_st_no_window = "NO WINDOW",
		chn_stk_st_scout = "SCOUT",
		chn_stk_st_reposition = "REPOSITION",
		chn_stk_st_to_camp = "TO CAMP",
		chn_stk_st_empty = "EMPTY",
		chn_stk_st_sec_sfx = " S",
		chn_stk_st_vision = "VISION",
		chn_stk_st_path_blocked = "PATH BLOCKED",
		chn_stk_st_approach = "APPROACH",
		chn_stk_st_stack_wait = "STACK • WAIT",
		chn_stk_st_aggro = "AGGRO",
		chn_stk_st_wait_tgt = "WAIT TGT",
	},
	ru = {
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

		chn_enable = "Включить Chen Pro",
		chn_enable_tip = "Главный переключатель Chen Pro v1.6.8 (патч 7.42a).",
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
		chn_z_burst_key = "Слив крипов Anoint + Martyrdom",
		chn_z_burst_key_tip = "Нажатие/удержание: комбо + проверка киллстила + поочерёдный Anoint + Martyrdom заданным числом крипов.",
		chn_gear_z_burst = "Лимит кнопки Martyrdom",
		chn_z_burst_creeps = "Крипов для слива",
		chn_z_burst_creeps_tip = "Сколько крипов пожертвовать по нажатию клавиши Anoint + Martyrdom (1-5).",
		chn_pen_first = "Сначала Penitence",
		chn_pen_first_tip = "Сначала накладывать Penitence (60/120/180/240 чистый) перед уроном и крипами.",
		chn_df_combo = "Divine Favor в комбо",
		chn_df_combo_tip = "Давать Divine Favor на Чена или раненого союзника рядом в комбо.",
		chn_df_before_hog = "Divine Favor перед Hand of God",
		chn_df_before_hog_tip = "Автоматически вешать Divine Favor на Чена или лоу-HP союзника рядом перед кастом Hand of God (кроме критических/летальных сейвов).",

		chn_target_alt = "Альтернативный режим",
		chn_target_alt_tip = "Вкл: искать цель сначала возле курсора.\nВыкл: брать ближайшего врага к Чену.",
		chn_target_style = "Стиль",
		chn_target_style_tip = "Фиксированный держит цель до смерти или выхода из радиуса; Свободный - за курсором.",
		chn_ts_locked = "Фиксированный",
		chn_ts_free = "Свободный",
		chn_target_rad2 = "Радиус поиска",
		chn_target_rad2_tip = "Максимальный радиус поиска цели (вокруг курсора или вокруг Чена).",
		chn_vis_target = "Индикатор цели",
		chn_gear_tgt_ind = "Настройки индикатора",
		chn_tgt_ind_size = "Размер круга",
		chn_tgt_ind_alpha = "Прозрачность %",
		chn_tgt_ind_color = "Цвет",
		chn_target_tracer = "Линия до цели",
		chn_target_tracer_tip = "Рисует линию от Чена до активной цели комбо.",
		chn_target_move_cursor = "Перемещение к курсору",
		chn_target_move_cursor_tip = "Если в комбо нет цели в радиусе, двигать Чена к курсору.",
		chn_target_works_on2 = "Работает на",
		chn_target_works_on2_tip = "Дополнительные цели для комбо (медведь, клоны, иллюзии).",
		chn_target_unsafe = "Небезопасный выбор",
		chn_target_unsafe_tip = "Брать ближайшего к Чену врага даже далеко от курсора.",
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
		chn_unit_control = "Юниты в комбо",
		chn_unit_control_tip = "Управлять иллюзиями и сторонним призывом в комбо; автоматически уступает иллюзии, если включён Автоконтроль иллюзий.",
		chn_unit_types = "Типы юнитов",
		chn_unit_attack = "Атаковать цель комбо",

		chn_z_show = "Показывать урон цепочки",
		chn_z_show_tip = "Метка точного урона Anoint + Martyrdom над врагами (учитывает готовый призыв Zealot).",
		chn_gear_z_lbl = "Настройки метки",
		chn_z_autokill = "Авто-киллстил Martyrdom",
		chn_z_autokill_tip = "Автоматически жертвует цепочку крипов при летальном уроне (талант HP, амплификатор, броня/резист и барьеры).",
		chn_gear_z_ak = "Лимит Martyrdom",
		chn_z_max_creeps = "Макс. крипов для жертвы",
		chn_z_max_creeps_tip = "Сколько максимум крипов жертвовать для Martyrdom. Также ограничивает расчёт метки урона цепочки и отметку УБЬЁТ.",
		chn_z_resurrect = "Авто-воскрешение Zealot",
		chn_z_resurrect_tip = "Использует активку Zealot при откате, если живого фанатика нет.",
		chn_z_autosave = "Авто-сейв Martyrdom",
		chn_z_autosave_tip = "Подконтрольные крипы используют Martyrdom (или Anoint + Martyrdom) для автохила Чена и союзников ниже порога HP.",
		chn_gear_z_as = "Настройки авто-сейва",
		chn_z_autosave_hp = "Порог HP для автохила",
		chn_z_autosave_hp_tip = "Использовать автохил Martyrdom, когда HP Чена или союзного героя падает до этого процента или ниже.",
		chn_z_ox = "Смещение X (пкс)",
		chn_z_oy = "Высота над врагом (пкс)",
		chn_z_scale = "Размер метки (%)",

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

		chn_upd_mode = "Режим",
		chn_upd_mode_tip = "Спрашивать: показывает карточку обновления с выбором. Авто: ставит сам в меню. Выкл: только вручную.",
		chn_upd_m_ask = "Спрашивать",
		chn_upd_m_auto = "Авто",
		chn_upd_m_off = "Выкл",
		chn_upd_status_lbl = "v1.6.8",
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

		chn_hog_on = "Авто-сейв Hand of God",
		chn_gear_hog = "Настройки Hand of God",
		chn_hog_ally_hp = "HP% союзника",
		chn_hog_self_hp = "HP% себя",
		chn_hog_proj = "Учитывать летящие тычки/спеллы",
		chn_hog_hud = "Панель Hand of God",
		chn_hog_hud_tip = "Показать перетаскиваемую панель с портретами союзников для выбора, кого сейвить ультой Hand of God",
		chn_hog_hud_title = "Авто-сейв",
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

		chn_uc_guard = "Чистое выделение",
		chn_uc_guard_tip = "Убирает ведомых крипов из выделения, когда выбран Чен.",
		chn_gear_uc = "Бюджет приказов",
		chn_uc_block_clicks = "Игнорировать мои клики по крипам",
		chn_uc_block_clicks_tip = "Гасит ручные приказы, отданные строго ведомым крипам.",
		chn_uc_rate = "Темп приказов (в сек)",
		chn_uc_rate_tip = "Общий бюджет приказов с учётом тиков Humanizer.",
		chn_uc_mm_hum = "Хуманайзер миникарты",
		chn_uc_mm_hum_tip = "Работает во всех режимах (Строй, Пуш, Макс, Стак, Фарм): приказы вне экрана идут через миникарту без рывков камеры на реплее, с живыми паузами и небольшим разбросом клика. Стак, блок и автосбив остаются точными.",
		chn_gear_mm = "Настройки миникарты",
		chn_uc_mm_delay = "Пауза между кликами",
		chn_uc_mm_delay_tip = "Базовый интервал между кликами по миникарте. Быстрее внутри одной зоны и медленнее при переходе в другой край карты; на экране пауза короче.",
		chn_uc_mm_jitter = "Разброс клика",
		chn_uc_mm_jitter_tip = "Случайное смещение точки клика для пуша, макса, фарма и строя (на экране меньше). 0 — без смещения.",
		chn_uc_mm_queue = "Лимит очереди приказов",
		chn_uc_mm_queue_tip = "Придерживает новые приказы вне экрана, пока очередь Humanizer не станет ниже лимита.",
		chn_uc_fight = "Бить вместе с Ченом",
		chn_uc_fight_tip = "Крипы в «Строю» атакуют, когда бьёт Чен, и сразу останавливаются вместе с ним.",
		chn_gear_fight = "Настройки боя",
		chn_uc_focus = "Приоритет фокуса",
		chn_uc_focus_tip = "Выбор цели крипами в бою: цель героя, враг с меньшим HP или ближайший.",
		chn_uc_foc_hero = "Цель героя",
		chn_uc_foc_low = "Меньше HP",
		chn_uc_foc_near = "Ближайший",
		chn_uc_fight_rad = "Радиус боя",
		chn_uc_fight_rad_tip = "Макс. дистанция от Чена для боя крипов и самостоятельного файта.",
		chn_uc_stance = "Тактика крипов",
		chn_uc_stance_tip = "ИИ крипов в «Строю»:\n• Защитный: ловит дайв и кроет отход\n• Агрессивный: фокус и сейв вплотную\n• Самостоятельный: файт, делит CC/урон\n• Обычный: только «Бить с Ченом»",
		chn_gear_stance = "Настройки тактики",
		chn_st_def = "Защитный",
		chn_st_agg = "Агрессивный",
		chn_st_auto = "Самостоятельный",
		chn_st_norm = "Обычный",
		chn_uc_protect_rad = "Радиус угрозы",
		chn_uc_protect_rad_tip = "Радиус вокруг Чена для реакции на дайв, ченнелинг и преследователей.",
		chn_uc_retreat_cover = "Прикрытие отступления",
		chn_uc_retreat_cover_tip = "При отходе Чена (лоу-HP или бег назад) крипы держат и блочат врагов сзади.",
		chn_uc_smart_cc = "Умное распределение CC",
		chn_uc_smart_cc_tip = "Резервирует цели станов/рутов, не сливая CC в одного героя (кроме ченнелинга). Урон идёт по застаненным и лоу-HP.",
		chn_uc_protect_block = "Блочить инициаторов",
		chn_uc_protect_block_tip = "Ставит до 2 крипов без готового CC между врагом-дайвером и Ченом.",
		chn_uc_mytarget = "Бить мою цель",
		chn_uc_mytarget_tip = "Крипы подхватывают всё, что атакует Чен (включая крипов и нейтралов).",
		chn_uc_follow = "Строй вокруг Чена",
		chn_gear_follow = "Настройки строя",
		chn_uc_bodyblock = "Блок врагов в комбо",
		chn_uc_bodyblock_tip = "Во время удержания клавиши комбо берёт лучшего крипа из «Строя» и стопит убегающего врага по его вектору движения (~0.18с).",
		chn_gear_bb = "Блок врагов в комбо",
		chn_uc_bodyblock_surround = "Окружать врага",
		chn_uc_bodyblock_surround_tip = "Берёт до 4 крипов из «Строя», чтобы перекрыть врагу пути отхода спереди, по бокам и сзади.",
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
		chn_uc_hurricane_tip = "2-шаговый векторный каст (EF:0, задержка 0.075с) - задувает врагов к союзникам или вышке.",
		chn_uc_purge = "Умный диспел Сатира",
		chn_uc_purge_tip = "Снимает Ghost/Windrun/Surge/Ion Shell с врагов или замедления/сало с союзников.",
		chn_uc_skeletons = "Авто-скелеты Тролля",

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
		chn_pnl_auto_compact_tip = "Сворачивать «Юниты Чена» в компактную плашку, когда мышь не наведена на панель.",
		chn_vis_on = "Визуалы в мире",
		chn_vis_camps = "Линии стака / фарма",
		chn_vis_ranges = "Радиус Penitence",
		chn_vis_hog = "Плашка Hand of God",
		chn_group_hud_ind = "Индикаторы предметов",
		chn_inv_badges = "Индикатор предметов (Вкл/Выкл в инвентаре)",
		chn_inv_badges_tip = "Кликабельные кнопки Вкл/Выкл прямо на слотах предметов справа снизу.",
		chn_inv_hotkey_toggle = "Быстрый Alt + ЛКМ по всему слоту",
		chn_inv_hotkey_toggle_tip = "Разрешить переключать Вкл/Выкл по Alt+ЛКМ на любом месте слота.",
		chn_inv_ctrl_toggle = "Защита от мисклика (Ctrl + ЛКМ)",
		chn_inv_ctrl_toggle_tip = "Предотвращает случайное переключение при перетаскивании предметов. Удерживайте Ctrl и кликните по слоту.",
		chn_badge_on = "ВКЛ",
		chn_badge_off = "ВЫКЛ",

		chn_stk_mode = "Расчёт тайминга",
		chn_stk_mode_tip = "Авто: окно солвера с ранне-безопасным пуллом. Классика (x2–x6): таблица мультистаков (:54.4/:53.6/:52.9/:52.2/:51.6).",
		chn_stk_m_auto = "Авто",
		chn_stk_m_cls = "Классика (x2–x6)",
		chn_stk_offset = "Поправка тайминга",
		chn_stk_offset_tip = "Сдвинуть удар раньше (<0) или позже (>0) в секундах.",
		chn_stk_double = "Двойные стаки (дальники)",
		chn_stk_double_tip = "Разрешить дальнобойным крипам Чена стакать 2 соседних видимых кемпа сразу.",
		chn_stk_learn = "Самообучение тайминга",
		chn_stk_learn_tip = "Автоматически подправлять тайминг кемпа после наблюдения за неудачным стаком.",
		chn_stk_avoid = "Обходить врагов (850u)",
		chn_stk_avoid_tip = "Избегать кемпов и маршрутов отвода рядом с видимыми вражескими героями.",
		chn_stk_own_side = "Только своя сторона",
		chn_stk_own_side_tip = "Определяет вашу сторону: 14 своих кемпов по умолчанию «Стакать», 14 вражеских - «Не стакать» (ручные клики сохраняются).",
		chn_stk_box = "Границы спавн-боксов",
		chn_stk_route = "Маршрут и выход",
		chn_stk_reset = "Сбросить обучение",
		chn_stk_reset_tip = "Очистить накопленные поправки тайминга за текущий матч.",
		chn_stk_max4 = "Лимит стаков на кемпе",
		chn_stk_max4_tip = "После достижения этого числа стаков крип автоматически перейдёт на следующий кемп.",
		chn_stk_sticky = "Добивать кемп до лимита",
		chn_stk_sticky_tip = "Удерживать крипа на одном кемпе, пока не наберётся заданное число стаков.",
		chn_stk_arc = "Отвод по дуге на x4+",
		chn_stk_arc_tip = "На x4+ слегка уходить в сторону после агра, чтобы задние крипы обходили передних.",
		chn_stk_time = "Показывать время стака",
		chn_stk_time_tip = "Отображать расчётную секунду отвода (например, :53.4) над кемпом.",
		chn_stk_count = "Показывать кол-во стаков",
		chn_stk_count_tip = "Отображать текущее число стаков (например, x4/5) на активных и уже застаканных кемпах.",
		chn_stk_ret_delay = "Задержка возврата к кемпу",
		chn_stk_ret_delay_tip = "Сколько секунд после X:00 ждать снаружи перед возвратом, чтобы не сагрить возвращающихся крипов и не умереть.",
		chn_stk_all_key = "Отправить всех стакать",
		chn_stk_all_key_tip = "Кнопка/бинд, который отправляет всех подконтрольных НПЦ стакать кемпы и переключает команду в панели управления.",
		chn_stance_key = "Смена тактики крипов",
		chn_stance_key_tip = "Клавиша/бинд для переключения режимов тактики крипов (Защитный / Агрессивный / Самостоятельный / Обычный).",
		chn_stk_all_toast = "Chen Pro: Все НПЦ -> Стак",
		chn_stk_camp_btns = "Кнопки выбора на кемпах",
		chn_stk_camp_btns_tip = "Показывать кликабельные кнопки Стакать / Не стакать / Блок прямо на каждом видимом кемпе.",
		chn_cm_stack = "Стакать",
		chn_cm_skip = "Не стакать",
		chn_cm_block = "Блок",
		chn_cm_skip_lbl = "ПРОПУСК",
		chn_cm_block_lbl = "БЛОК",
		chn_cm_block_wait = "БЛОК (НЕТ В СТРОЮ)",
		chn_cm_block_time = "БЛОК · %d С",
		chn_cm_block_creeps = "БЛОК · КРИПЫ",

		chn_pnl_title = "ЮНИТЫ ЧЕНА",
		chn_pnl_all = "ВСЕ",
		chn_pnl_fol = "Строй",
		chn_pnl_psh = "Пуш",
		chn_pnl_max = "Макс",
		chn_pnl_stk = "Стак",
		chn_pnl_frm = "Фарм",
		chn_pnl_empty = "Нет подконтрольных юнитов",
		chn_pnl_show_spells = "Показывать спеллы и цель",
		chn_pnl_show_spells_tip = "До 3 иконок спеллов (золото=готов CC, зелёный=готов, число=КД, синий=нет маны) и живая цель атаки в строке крипа.",
		chn_pnl_compact_tip = "Уменьшает высоту строк в панели «Юниты Чена».",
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

		chn_hud_hints = "Подсказки при наведении",
		chn_hud_hints_tip = "Показывает подсказку через 0,45 с при наведении на элементы HUD.",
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
		chn_stk_st_stack = "СТАК",
		chn_stk_st_pause = "ПАУЗА",
		chn_stk_st_low_hp = "МАЛО HP",
		chn_stk_st_cc = "КОНТРОЛЬ",
		chn_stk_st_cancel = "ОТМЕНА",
		chn_stk_st_out_of_range = "НЕТ В РАДИУСЕ",
		chn_stk_st_enemy_near = "ВРАГ У КЕМПА",
		chn_stk_st_camp_empty = "КЕМП ПУСТ",
		chn_stk_st_skip_2f = "ПРОПУСК (2 ОШ.)",
		chn_stk_st_no_path_time = "НЕТ ПУТИ / ВРЕМЕНИ",
		chn_stk_st_camps_fmt = "КЕМПЫ %d/%d",
		chn_stk_st_wait_ret_fmt = "ЖДУ ВОЗВРАТ %s · %d С",
		chn_stk_st_arc = "ДУГА",
		chn_stk_st_outside = "ВНЕ КЕМПА",
		chn_stk_st_no_aggro = "БЕЗ АГРА",
		chn_stk_st_exit = "ВЫХОД",
		chn_stk_st_no_exit = "НЕТ ВЫХОДА",
		chn_stk_st_wait_hit = "ЖДУ УДАР",
		chn_stk_st_second = "ВТОРОЙ",
		chn_stk_st_switch = "СМЕНА КЕМПА",
		chn_stk_st_alt_exit = "ДРУГОЙ ВЫХОД",
		chn_stk_st_no_window = "НЕТ ОКНА",
		chn_stk_st_scout = "РАЗВЕДКА",
		chn_stk_st_reposition = "ПЕРЕСТРОЕНИЕ",
		chn_stk_st_to_camp = "К ЛАГЕРЮ",
		chn_stk_st_empty = "ПУСТО",
		chn_stk_st_sec_sfx = " С",
		chn_stk_st_vision = "ОБЗОР",
		chn_stk_st_path_blocked = "ПУТЬ ЗАКРЫТ",
		chn_stk_st_approach = "ПОДХОД",
		chn_stk_st_stack_wait = "СТАК • ЖДУ",
		chn_stk_st_aggro = "АГР",
		chn_stk_st_wait_tgt = "ЖДУ ЦЕЛЬ",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local cfg = {
	HERO_NAME = "npc_dota_hero_chen",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_chen_png.vtex_c",
	TAB_NAME = "Chen Pro",
	FINGERPRINT_KEY = "chn_group_core",
	DB_KEY = "chen_pro",
	VERSION = "v1.6.8",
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
			"Хуманайзер миникарты: управление крипами вне экрана через миникарту во всех режимах (Строй, Пуш, Макс, Стак, Фарм) с настройками паузы, разброса клика и лимита очереди (стак, блок и автосбив остаются точными)",
			"Панель авто-сейва Hand of God: вместо слайдера мин. союзников добавлена перетаскиваемая панель с портретами союзников для выбора, кого сейвить ультой (позиция сохраняется)",
			"Тактика крипов: в свёрнутой панели «Юниты Чена» отображается текущий режим тактики, а в «Ядро и Комбо» добавлен бинд смены тактики по кругу",
			"Авто-сейв Martyrdom: автохил Чена и союзных героев через Martyrdom (или Anoint + Martyrdom) с настройкой порога HP (10–80%, по умолчанию 35%)",
			"Автостакер: переработаны тайминги для режимов «Авто» и «Классика», исправлено автообучение, подсчёт стаков и временный пропуск проблемных кемпов после неудач; счётчики больше не мигают",
			"Демо-режим: скрыты лишние надписи и визуалы автостакера на пробной карте без обычных кемпов",
			"Работа после смерти: крипы продолжают выполнять Стак, Пуш, Макс, Фарм и Блок, даже когда Чен мёртв",
			"Плавность на реплее: точнее проверяются границы экрана, дальние атаки в комбо идут через миникарту, обнулена лишняя координата у Hold Position и добавлена короткая пауза между далёкими срочными кликами",
			"Визуалы и интерфейс: починены отображение урона цепочки, метки Martyrdom/Zealot, иконка и шапка панели Hand of God",
		},
		en = {
			"Minimap humanizer: routes off-screen creep orders via minimap across all modes (Follow, Push, Max, Stack, Farm) with click spacing, spread, and queue limit settings (stack, block, and interrupts stay exact)",
			"Hand of God auto-save panel: replaced the min allies slider with a draggable ally-portrait panel to toggle who receives Hand of God (position is saved)",
			"Creep stance HUD & hotkey: collapsed Chen Units panel now shows the active stance, and Core & Combo adds a hotkey to cycle stances",
			"Martyrdom auto-save: controlled creeps heal Chen or ally heroes via Martyrdom (or Anoint + Martyrdom) with a configurable HP threshold (10–80%, default 35%)",
			"Auto-stacker: recalibrated Auto and Classic pull timings, fixed auto-learning, stack counting, and temporary skip of failed camps; stack labels no longer flicker",
			"Demo mode: hides extra stacker visuals on the small hero demo map without regular jungle camps",
			"Dead-hero operation: creeps keep running Stack, Push, Max, Farm, and Block while Chen is dead",
			"Smoother replays: tightened server camera bounds check, routed off-screen combo attacks via minimap, zeroed HOLD_POSITION coordinates, and paced distant urgent minimap clicks",
			"Visuals & UI: fixed chain damage preview, Martyrdom/Zealot target markers, and Hand of God panel icon and header layout",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.6.8",
			ru = {
				"Хуманайзер миникарты: управление крипами вне экрана через миникарту во всех режимах (Строй, Пуш, Макс, Стак, Фарм) с настройками паузы, разброса клика и лимита очереди (стак, блок и автосбив остаются точными)",
				"Панель авто-сейва Hand of God: вместо слайдера мин. союзников добавлена перетаскиваемая панель с портретами союзников для выбора, кого сейвить ультой (позиция сохраняется)",
				"Тактика крипов: в свёрнутой панели «Юниты Чена» отображается текущий режим тактики, а в «Ядро и Комбо» добавлен бинд смены тактики по кругу",
				"Авто-сейв Martyrdom: автохил Чена и союзных героев через Martyrdom (или Anoint + Martyrdom) с настройкой порога HP (10–80%, по умолчанию 35%)",
				"Автостакер: переработаны тайминги для режимов «Авто» и «Классика», исправлено автообучение, подсчёт стаков и временный пропуск проблемных кемпов после неудач; счётчики больше не мигают",
				"Демо-режим: скрыты лишние надписи и визуалы автостакера на пробной карте без обычных кемпов",
				"Работа после смерти: крипы продолжают выполнять Стак, Пуш, Макс, Фарм и Блок, даже когда Чен мёртв",
				"Плавность на реплее: точнее проверяются границы экрана, дальние атаки в комбо идут через миникарту, обнулена лишняя координата у Hold Position и добавлена короткая пауза между далёкими срочными кликами",
				"Визуалы и интерфейс: починены отображение урона цепочки, метки Martyrdom/Zealot, иконка и шапка панели Hand of God",
			},
			en = {
				"Minimap humanizer: routes off-screen creep orders via minimap across all modes (Follow, Push, Max, Stack, Farm) with click spacing, spread, and queue limit settings (stack, block, and interrupts stay exact)",
				"Hand of God auto-save panel: replaced the min allies slider with a draggable ally-portrait panel to toggle who receives Hand of God (position is saved)",
				"Creep stance HUD & hotkey: collapsed Chen Units panel now shows the active stance, and Core & Combo adds a hotkey to cycle stances",
				"Martyrdom auto-save: controlled creeps heal Chen or ally heroes via Martyrdom (or Anoint + Martyrdom) with a configurable HP threshold (10–80%, default 35%)",
				"Auto-stacker: recalibrated Auto and Classic pull timings, fixed auto-learning, stack counting, and temporary skip of failed camps; stack labels no longer flicker",
				"Demo mode: hides extra stacker visuals on the small hero demo map without regular jungle camps",
				"Dead-hero operation: creeps keep running Stack, Push, Max, Farm, and Block while Chen is dead",
				"Smoother replays: tightened server camera bounds check, routed off-screen combo attacks via minimap, zeroed HOLD_POSITION coordinates, and paced distant urgent minimap clicks",
				"Visuals & UI: fixed chain damage preview, Martyrdom/Zealot target markers, and Hand of God panel icon and header layout",
			},
		},
		{
			ver = "v1.6.7",
			ru = {
				"Пропуск — версия для тестирования и тестеров",
			},
			en = {
				"Skipped — internal testing build for testers",
			},
		},
		{
			ver = "v1.6.6",
			ru = {
				"Полная переработка скрипта",
			},
			en = {
				"Complete script rework",
			},
		},
		{
			ver = "v1.6.5",
			ru = {
				"Фикс FPS",
			},
			en = {
				"Fix FPS",
			},
		},
		{
			ver = "v1.6.4",
			ru = {
				"Тактики крипов, иконки спеллов и цели в панели, пуш всех зданий по лайну, кэширование HUD",
			},
			en = {
				"Creep stances, HUD spell CD/target, full-structure lane push, and HUD caching",
			},
		},
		{
			ver = "v1.6.2",
			ru = {
				"Режимы тактики (Защитный / Агрессивный / Самостоятельный / Обычный), блок дайва и распределение станов",
			},
			en = {
				"Tactical creep stances (Defensive / Aggressive / Autonomous / Standard), dive block, and stun split",
			},
		},
		{
			ver = "v1.6.1",
			ru = {
				"Улучшено ожидание призыва Zealot и сглажена остановка крипов",
			},
			en = {
				"Improved Zealot summon wait and smoothed creep stopping",
			},
		},
		{
			ver = "v1.6.0",
			ru = {
				"Убран спам приказов и лаг при управлении юнитами в комбо",
			},
			en = {
				"Fixed order spam and lag spikes during combo unit control",
			},
		},
		{
			ver = "v1.5.99",
			ru = {
				"Пуш и Макс: фокус ближайшего уязвимого Трона и T4 на вражеской базе",
			},
			en = {
				"Push & Max: prioritize nearby vulnerable Ancient and T4 inside enemy base",
			},
		},
		{
			ver = "v1.5.98",
			ru = {
				"Авто-киллстил Martyrdom теперь учитывает и призывает готового Zealot",
			},
			en = {
				"Martyrdom auto-killsteal now counts and summons a ready Zealot",
			},
		},
		{
			ver = "v1.5.97",
			ru = {
				"Пуш и Макс: возвращено сопровождение пачки вне T3/T4/Трона",
			},
			en = {
				"Push & Max: restored wave escort outside T3/T4/Ancient range",
			},
		},
		{
			ver = "v1.5.88",
			ru = {
				"Фарм: только свои маленькие кемпы, деление 3 + 2 для 5 крипов, убрано метание",
			},
			en = {
				"Farm: own-side small camps only, 3 + 2 split for 5 creeps, fixed jitter",
			},
		},
		{
			ver = "v1.5.74",
			ru = {
				"Добавлены все 7 новых нейтральных крипов патча 7.42a и поправлены 3 спелла",
			},
			en = {
				"Added all 7 patch 7.42a neutral creeps and fixed 3 spell specs",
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
		bkb = { name = "item_black_king_bar", menu = "item_black_king_bar", icon = "panorama/images/items/black_king_bar_png.vtex_c", range = 0, target = "none", def = false },
		hex = { name = "item_sheepstick", menu = "item_sheepstick", icon = "panorama/images/items/sheepstick_png.vtex_c", range = 800, target = "unit", int = true, linken = true },
		nullifier = { name = "item_nullifier", menu = "item_nullifier", icon = "panorama/images/items/nullifier_png.vtex_c", range = 900, target = "unit", linken = true },
		abyssal = { name = "item_abyssal_blade", menu = "item_abyssal_blade", icon = "panorama/images/items/abyssal_blade_png.vtex_c", range = 160, target = "unit", int = true, linken = true },
		orchid = { name = "item_orchid", menu = "item_orchid", icon = "panorama/images/items/orchid_png.vtex_c", range = 900, target = "unit", linken = true },
		bloodthorn = { name = "item_bloodthorn", menu = "item_bloodthorn", icon = "panorama/images/items/bloodthorn_png.vtex_c", range = 900, target = "unit", linken = true },
		blink = { name = "item_blink", aliases = { "item_arcane_blink", "item_swift_blink", "item_overwhelming_blink", "item_blink" }, menu = "item_blink", icon = "panorama/images/items/blink_png.vtex_c", range = 1200, target = "pos", def = false },
		refresher = { name = "item_refresher", aliases = { "item_refresher", "item_refresher_shard" }, menu = "item_refresher", icon = "panorama/images/items/refresher_png.vtex_c", range = 0, target = "none", def = false },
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
for i, r in ipairs(cfg.PERS_LIST) do
	cfg.PERS_BY_UNIT[r.unit] = { rec = r, idx = i }
end

local ORDER = Enum.UnitOrder
local ISSUER = Enum.PlayerOrderIssuer
local AB = Enum.AbilityBehavior
local TEAM = Enum.TargetTeam

local state = {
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
	unit_mode = {},
	unit_camp = {},
	unit_lane = {},
	stack_st = {},
	stack_hits = {},
	flee_st = {},
	enemy_mem = {},
	tp_arrivals = {},
	unit_claims = {},
	int_chase = {},
	force_one = {},
	force_mode_tick = false,
	combo_locked = nil,
	mode = nil,
	dir_x = 1,
	dir_y = 0,
	rr = 0,
	budget = 12,
	budget_t = 0,
	gate = true,
	mm_next_t = 0,
	mm_last_t = 0,
	mm_last_pos = nil,
	mm_unit_dst = {},
	tick_t = 0,
	spell_t = 0,
	guard_t = 0,
	goal_t = 0,
	goal_cache = {},
	wave_cache = {},
	wave_cache_t = 0,
	wave_team = nil,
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
	hud = {
		pnl_pos = { x = 22, y = 260 },
		pnl_w = 560,
		pnl_row_h = 40,
		pnl_rect = nil,
		pnl_grip = nil,
		pnl_btns = {},
		hog_pos = { x = 22, y = 180 },
		hog_rect = nil,
		hog_bounds = nil,
		hog_btns = {},
		hog_disabled = {},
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

local hud = {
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

local core = {}
local zealot = {}
local stacker = {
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
	cache = { camps = {}, tuning = {}, ids = {}, next_id = 28 },
	refresh = -100,
	brain_tick = 0,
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

do
	local tab = UI.Create("Heroes", "Hero List", cfg.TAB_NAME)
	if tab then tab:Image(cfg.HERO_ICON) end

	local p_main = tab:Create(L("chn_tab_main"))
	local p_stk = tab:Create(L("chn_tab_stk"))
	local p_panels = tab:Create(L("chn_tab_panels"))
	local p_extra = tab:Create(L("chn_tab_extra"))

	local g_core = p_main:Create(cfg.FINGERPRINT_KEY, Enum.GroupSide.Left)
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

	ui.combo_key = g_core:Bind(L("chn_combo_key"), Enum.ButtonCode.KEY_NONE, "\u{f71c}")
	ui.combo_key:ToolTip("chn_combo_key_tip")
	ui.harass_key = g_core:Bind(L("chn_harass_key"), Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
	ui.harass_key:ToolTip("chn_harass_key_tip")
	ui.z_burst_key = g_core:Bind(L("chn_z_burst_key"), Enum.ButtonCode.KEY_NONE, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_burst_key:ToolTip("chn_z_burst_key_tip")
	local g_z_burst = ui.z_burst_key:Gear(L("chn_gear_z_burst"))
	ui.z_burst_creeps = g_z_burst:Slider("chn_z_burst_creeps", 1, 5, 4, "%d")
	ui.z_burst_creeps:Icon("\u{f0c0}")
	ui.z_burst_creeps:ToolTip("chn_z_burst_creeps_tip")
	ui.pen_first = g_core:Switch("chn_pen_first", true, "panorama/images/spellicons/chen_penitence_png.vtex_c")
	ui.pen_first:ToolTip("chn_pen_first_tip")
	ui.df_combo = g_core:Switch("chn_df_combo", true, "panorama/images/spellicons/chen_divine_favor_png.vtex_c")
	ui.df_combo:ToolTip("chn_df_combo_tip")
	local g_df_combo = ui.df_combo:Gear(L("chn_gear_df"))
	ui.df_before_hog = g_df_combo:Switch("chn_df_before_hog", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	ui.df_before_hog:ToolTip("chn_df_before_hog_tip")
	ui.stance_cycle_key = g_core:Bind(L("chn_stance_key"), Enum.ButtonCode.KEY_NONE, "\u{f3ed}")
	ui.stance_cycle_key:ToolTip("chn_stance_key_tip")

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
	ui.z_autosave = g_zealot:Switch("chn_z_autosave", false, "\u{f004}")
	ui.z_autosave:ToolTip("chn_z_autosave_tip")
	local g_z_as = ui.z_autosave:Gear(L("chn_gear_z_as"))
	ui.z_autosave_hp = g_z_as:Slider("chn_z_autosave_hp", 10, 80, 35, "%d%%")
	ui.z_autosave_hp:Icon("\u{f21e}")
	ui.z_autosave_hp:ToolTip("chn_z_autosave_hp_tip")

	local function build_item_list(ids)
		local list = {}
		for _, id in ipairs(ids) do
			local d = cfg.ITEMS[id]
			if d then list[#list + 1] = { d.menu, d.icon, d.def ~= false } end
		end
		return list
	end
	local team_fmt = L("chn_team_fmt")
	local l_item_use = g_items:Label(L("chn_item_use_lbl"), "\u{f009}")
	local g_item_use = l_item_use:Gear(L("chn_gear_item_use"))
	ui.items_imp = g_item_use:MultiSelect("chn_items_imp", build_item_list(cfg.ITEMS_IMP), true)
	ui.items_imp:DragAllowed(true)
	ui.items_semi = g_item_use:MultiSelect("chn_items_semi", build_item_list(cfg.ITEMS_SEMI), true)
	ui.items_semi:DragAllowed(true)
	ui.items_other = g_item_use:MultiSelect("chn_items_other", build_item_list(cfg.ITEMS_OTHER), true)
	ui.items_other:DragAllowed(true)
	ui.items_add = g_item_use:MultiSelect("chn_items_add", build_item_list(cfg.ITEMS_ADD), true)
	ui.items_add:DragAllowed(true)
	ui.items_neu = g_item_use:MultiSelect("chn_items_neu", build_item_list(cfg.ITEMS_NEU), true)
	ui.items_neu:DragAllowed(true)
	ui.blink_dist = g_item_use:Slider("chn_blink_dist", 100, 900, 450, "%d")
	ui.blink_dist:Image(cfg.ITEMS.blink.icon)
	ui.pike_mode = g_item_use:Combo("chn_pike_mode", { "chn_pike_push", "chn_pike_off" }, 0)
	ui.pike_mode:Image(cfg.ITEMS.hurricane_pike.icon)

	local l_item_team = g_items:Label(L("chn_item_team_lbl"), "\u{f4c2}")
	local g_item_team = l_item_team:Gear(L("chn_gear_team_items"))
	ui.team_greaves_n = g_item_team:Slider("chn_team_greaves", 1, 5, 2, team_fmt)
	ui.team_greaves_n:Image(cfg.ITEMS.greaves.icon)
	ui.team_mek_n = g_item_team:Slider("chn_team_mek", 1, 5, 2, team_fmt)
	ui.team_mek_n:Image(cfg.ITEMS.mekansm.icon)
	ui.team_bearing_n = g_item_team:Slider("chn_team_bearing", 1, 5, 2, team_fmt)
	ui.team_bearing_n:Image(cfg.ITEMS.bearing.icon)
	ui.team_drum_n = g_item_team:Slider("chn_team_drum", 1, 5, 2, team_fmt)
	ui.team_drum_n:Image(cfg.ITEMS.drum.icon)
	ui.team_pipe_n = g_item_team:Slider("chn_team_pipe", 1, 5, 2, team_fmt)
	ui.team_pipe_n:Image(cfg.ITEMS.pipe.icon)
	ui.team_crimson_n = g_item_team:Slider("chn_team_crimson", 1, 5, 2, team_fmt)
	ui.team_crimson_n:Image(cfg.ITEMS.crimson.icon)

	local l_item_cond = g_items:Label(L("chn_item_cond_lbl"), "\u{f1de}")
	local g_item_cond = l_item_cond:Gear(L("chn_gear_item_cond"))
	ui.items_on = g_item_cond:Switch("chn_items_on", true, "\u{f290}")
	ui.bkb_enemies = g_item_cond:Slider("chn_bkb_enemies", 1, 5, 2, "%d")
	ui.bkb_enemies:Image(cfg.ITEMS.bkb.icon)
	ui.bkb_hp = g_item_cond:Slider("chn_bkb_hp", 10, 90, 45, "%d%%")
	ui.bkb_hp:Image(cfg.ITEMS.bkb.icon)
	ui.use_in_stun = g_item_cond:MultiSelect("chn_use_in_stun", build_item_list(cfg.USE_IN_STUN_ITEMS), true)
	ui.use_in_stun:Icon("\u{f556}")
	ui.bloodstone_hp = g_item_cond:Slider("chn_bloodstone_hp", 10, 80, 35, "%d%%")
	ui.bloodstone_hp:Image(cfg.ITEMS.bloodstone.icon)
	ui.wand_hp = g_item_cond:Slider("chn_wand_hp", 10, 70, 32, "%d%%")
	ui.wand_hp:Image(cfg.ITEMS.wand.icon)
	ui.soul_ring_hp = g_item_cond:Slider("chn_soul_ring_hp", 15, 85, 30, "%d%%")
	ui.soul_ring_hp:Image(cfg.ITEMS.soul_ring.icon)
	ui.neu_save_hp = g_item_cond:Slider("chn_neu_save_hp", 15, 85, 45, "%d%%")
	ui.neu_save_hp:Icon("\u{f132}")
	ui.hex_no_overlap = g_item_cond:Switch("chn_hex_no_overlap", true, "\u{f017}")
	ui.root_in_hex = g_item_cond:Switch("chn_root_in_hex", false, cfg.ITEMS.atos.icon)

	local linken_list = {
		{ cfg.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
	}
	for _, id in ipairs(cfg.LINKEN_ITEMS) do
		local d = cfg.ITEMS[id]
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
	local int_list = build_item_list(cfg.INT_ITEMS)
	for _, cs in ipairs(cfg.INT_CREEP_LIST) do
		int_list[#int_list + 1] = { cs.name, cs.icon, true }
	end
	ui.int_tools = g_auto:MultiSelect("chn_int_tools", int_list, false)
	ui.int_tools:Icon("\u{f05e}")
	ui.int_tools:DragAllowed(true)
	ui.ks_on = g_auto:Switch("chn_ks_on", true, "\u{f54c}")
	ui.ks_tools = g_auto:MultiSelect("chn_ks_tools", {
		{ cfg.SPELLS.penitence.menu, "panorama/images/spellicons/chen_penitence_png.vtex_c", true },
		{ cfg.ITEMS.dagon.menu, cfg.ITEMS.dagon.icon, true },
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

	ui.hog_on = g_hog:Switch("chn_hog_on", true, "panorama/images/spellicons/chen_hand_of_god_png.vtex_c")
	local g_hog_cfg = ui.hog_on:Gear(L("chn_gear_hog"))
	ui.hog_ally_hp = g_hog_cfg:Slider("chn_hog_ally_hp", 10, 60, 28, "%d%%")
	ui.hog_self_hp = g_hog_cfg:Slider("chn_hog_self_hp", 10, 65, 32, "%d%%")
	ui.hog_proj = g_hog_cfg:Switch("chn_hog_proj", true, "\u{f0e7}")
	ui.hog_hud = g_hog_cfg:Switch("chn_hog_hud", true, "\u{f004}")
	ui.hog_hud:ToolTip("chn_hog_hud_tip")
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

	ui.stk_all_key = g_stk:Bind(L("chn_stk_all_key"), Enum.ButtonCode.KEY_NONE, "\u{f5fd}")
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
		if stacker and stacker.reset_learning then stacker.reset_learning() end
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

	local g_tgt = p_extra:Create("chn_group_target", Enum.GroupSide.Left)
	local g_uc = p_extra:Create("chn_group_uc", Enum.GroupSide.Left)
	local g_hr = p_extra:Create("chn_group_hitrun", Enum.GroupSide.Right)
	local g_unt = p_extra:Create("chn_group_units_combo", Enum.GroupSide.Right)

	ui.pers_auto = g_pers:Switch("chn_pers_auto", false, "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c")
	ui.pers_mode = g_pers:Combo("chn_pers_mode", { "chn_pm_off", "chn_pm_prio", "chn_pm_fill" }, 2)
	local p_items = {}
	for _, r in ipairs(cfg.PERS_LIST) do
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
	ui.uc_mm_hum = g_uc:Switch("chn_uc_mm_hum", true, "\u{f279}")
	ui.uc_mm_hum:ToolTip("chn_uc_mm_hum_tip")
	local g_mm = ui.uc_mm_hum:Gear(L("chn_gear_mm"))
	ui.uc_mm_delay = g_mm:Slider("chn_uc_mm_delay", 0.05, 0.50, 0.14, "%.2f s")
	ui.uc_mm_delay:ToolTip("chn_uc_mm_delay_tip")
	ui.uc_mm_jitter = g_mm:Slider("chn_uc_mm_jitter", 0, 120, 45, "%d")
	ui.uc_mm_jitter:ToolTip("chn_uc_mm_jitter_tip")
	ui.uc_mm_queue = g_mm:Slider("chn_uc_mm_queue", 1, 6, 3, "%d")
	ui.uc_mm_queue:ToolTip("chn_uc_mm_queue_tip")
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
	local in_game = Engine.IsInGame()
	local me = in_game and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me) or (NPC.GetUnitName(me) == cfg.HERO_NAME)
	local binds_on = on and hero_ok

	for _, wk in ipairs({ "combo_key", "harass_key", "z_burst_key", "stk_all_key", "stance_cycle_key" }) do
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
	local mm_on = on and ui.uc_mm_hum and ui.uc_mm_hum:Get()
	if ui.uc_mm_hum then ui.uc_mm_hum:Disabled(not on) end
	if ui.uc_mm_delay then ui.uc_mm_delay:Disabled(not mm_on) end
	if ui.uc_mm_jitter then ui.uc_mm_jitter:Disabled(not mm_on) end
	if ui.uc_mm_queue then ui.uc_mm_queue:Disabled(not mm_on) end
	if ui.df_hp then ui.df_hp:Disabled(not on or not ui.df_auto:Get()) end
	if ui.df_before_hog then ui.df_before_hog:Disabled(not on) end
	if ui.hog_hud then ui.hog_hud:Disabled(not on or not (ui.hog_on and ui.hog_on:Get())) end
	if ui.z_ox then ui.z_ox:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_oy then ui.z_oy:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_scale then ui.z_scale:Disabled(not on or not ui.z_show:Get()) end
	if ui.z_max_creeps then ui.z_max_creeps:Disabled(not on or (not ui.z_autokill:Get() and not ui.z_show:Get())) end
	if ui.z_autosave_hp then ui.z_autosave_hp:Disabled(not on or not (ui.z_autosave and ui.z_autosave:Get())) end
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
ui.hog_on:SetCallback(refresh_disabled)
ui.z_show:SetCallback(refresh_disabled)
ui.z_autokill:SetCallback(refresh_disabled)
ui.z_autosave:SetCallback(refresh_disabled)
ui.hitrun:SetCallback(refresh_disabled)
ui.hide_menu:SetCallback(refresh_disabled)
ui.pnl_on:SetCallback(refresh_disabled)
ui.vis_camps:SetCallback(refresh_disabled)
ui.vis_on:SetCallback(refresh_disabled)
ui.inv_badges:SetCallback(refresh_disabled)
ui.unit_control:SetCallback(refresh_disabled)
ui.stk_own_side:SetCallback(function()
	if stacker and stacker.apply_side_defaults then stacker.apply_side_defaults(true) end
end)

function core.log(msg)
	if ui.debug and ui.debug:Get() then
		Log.Write("[Chen Pro] " .. tostring(msg))
	end
end

function core.clamp(v, lo, hi)
	return (v < lo and lo) or (v > hi and hi) or v
end

function core.now()
	return GameRules.GetGameTime() or os.clock()
end

function core.dota_time()
	return GameRules.GetDOTATime(false, true) or 0
end

function core.ping()
	if NetChannel and NetChannel.GetAvgLatency and Enum.Flow and Enum.Flow.FLOW_OUTGOING then
		local v = NetChannel.GetAvgLatency(Enum.Flow.FLOW_OUTGOING)
		if type(v) == "number" then return core.clamp(v, 0.0, 0.35) end
	end
	return 0.05
end

function core.idx(u)
	return (u and Entity.IsEntity(u)) and (Entity.GetIndex(u) or -1) or -1
end

function core.same(a, b)
	return a ~= nil and b ~= nil and Entity.IsEntity(a) and Entity.IsEntity(b) and Entity.GetIndex(a) == Entity.GetIndex(b)
end

function core.dist2d(a, b)
	return (a and b) and a:Distance2D(b) or 1e9
end

function core.cell(pos)
	return math.floor(pos.x / 150) .. ":" .. math.floor(pos.y / 150)
end

function core.has_bit(mask, bit)
	return (mask and mask > 0) and (math.floor(mask / bit) % 2 == 1) or false
end

function core.alive_npc(n)
	return n ~= nil and NPCs.Contains(n) and Entity.IsAlive(n) and not Entity.IsDormant(n)
end

function core.attackable(n)
	if not core.alive_npc(n) or not NPC.IsVisible(n) then return false end
	for _, st in ipairs(cfg.BAD_STATES) do
		if NPC.HasState(n, st) then return false end
	end
	return true
end

function core.can_target_spell(t, ab, check_magic_immune)
	if not core.attackable(t) then return false end
	if check_magic_immune then
		local pierce = false
		if ab and Entity.IsAbility(ab) and Ability.GetAbilityImmunityType then
			local yes_val = Enum.ImmunityTypes and Enum.ImmunityTypes.SPELL_IMMUNITY_ENEMIES_YES
			if yes_val and Ability.GetAbilityImmunityType(ab) == yes_val then pierce = true end
		end
		if not pierce then
			local mi = Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE
			local di = Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE
			if (mi and NPC.HasState(t, mi)) or (di and NPC.HasState(t, di)) then return false end
		end
	end
	return true
end

function core.muted(n)
	if not core.alive_npc(n) then return true end
	for _, st in ipairs(cfg.MUTE_STATES) do
		if NPC.HasState(n, st) then return true end
	end
	return false
end

function core.stealth(me)
	if not core.alive_npc(me) then return false end
	return NPC.HasModifier(me, "modifier_invisible")
		or NPC.HasModifier(me, "modifier_smoke_of_deceit")
		or NPC.HasModifier(me, "modifier_item_glimmer_cape_fade")
end

function core.hog_channel(me)
	if not core.alive_npc(me) then return false end
	return NPC.IsChannellingAbility(me) and NPC.HasModifier(me, "modifier_chen_hand_of_god_channel")
end

function core.hp_pct(u)
	return core.alive_npc(u) and (Entity.GetHealth(u) * 100.0 / math.max(1, Entity.GetMaxHealth(u))) or 0
end

function core.fountain(team)
	return (team == Enum.TeamNum.TEAM_DIRE) and cfg.FOUNTAIN_DIRE or cfg.FOUNTAIN_RAD
end

function core.norm2d(x, y)
	local l = math.sqrt(x * x + y * y)
	if l < 0.001 then return 1, 0, 0 end
	return x / l, y / l, l
end

function core.extend2d(a, b, d)
	local dx, dy, l = core.norm2d(b.x - a.x, b.y - a.y)
	if l < 0.001 then return a end
	return Vector(a.x + dx * d, a.y + dy * d, b.z or a.z or 128)
end

function core.clamp_traversable(origin, dst)
	if not origin or not dst then return dst or origin end
	if GridNav.IsTraversable(dst) then return dst end
	local dx, dy = dst.x - origin.x, dst.y - origin.y
	for i = 4, 1, -1 do
		local f = i / 5
		local p = Vector(origin.x + dx * f, origin.y + dy * f, origin.z)
		if GridNav.IsTraversable(p) then return p end
	end
	return origin
end

function core.forward_of(n)
	local f = Entity.GetRotation(n):GetForward()
	local l = math.sqrt(f.x * f.x + f.y * f.y)
	if l < 0.01 then return 1, 0 end
	return f.x / l, f.y / l
end

function core.facing_hero(me)
	local x, y = core.forward_of(me)
	if x * state.dir_x + y * state.dir_y < 0.77 then
		state.dir_x, state.dir_y = x, y
	end
	return state.dir_x, state.dir_y
end

function core.turned(center, dx, dy, ang, r)
	local c, s = math.cos(ang), math.sin(ang)
	return Vector(center.x + (dx * c - dy * s) * r, center.y + (dx * s + dy * c) * r, center.z)
end

function core.local_chen()
	local me = Heroes.GetLocal() or nil
	if me and NPCs.Contains(me) and NPC.GetUnitName(me) == cfg.HERO_NAME and Entity.IsAlive(me) then
		return me
	end
	return nil
end

function core.synergy_yield(now)
	if ui.synergy and ui.synergy:Get() and now < (state.ext_cast_yield_until or 0) then
		return true
	end
	return false
end

function core.refill_budget(now)
	local rate = ui.uc_rate and ui.uc_rate:Get() or 12
	if state.budget_t == 0 or now < state.budget_t then state.budget_t = now end
	state.budget = math.min(rate, state.budget + (now - state.budget_t) * rate)
	state.budget_t = now
end

function core.update_gate()
	state.gate = true
	if Humanizer and Humanizer.OrdersCanBeCastedThisTick then
		local n = Humanizer.OrdersCanBeCastedThisTick()
		if (type(n) == "number" and n <= 0) or n == false then state.gate = false end
	end
	if state.gate and Humanizer and Humanizer.IsSafeToCastOrder then
		if Humanizer.IsSafeToCastOrder() == false then state.gate = false end
	end
end

function core.can_order()
	return state.gate and state.budget >= 1
end

local MM_POS_ORDERS = {
	[ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION] = true,
	[ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE] = true,
	[ORDER.DOTA_UNIT_ORDER_CAST_POSITION] = true,
	[ORDER.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION] = true,
}

function core.mm_enabled()
	return (not ui.uc_mm_hum) or ui.uc_mm_hum:Get() == true
end

function core.is_demo_map()
	if GlobalVars and GlobalVars.GetMapGroupName then
		local mg = tostring(GlobalVars.GetMapGroupName() or ""):lower()
		if mg:find("hero_demo", 1, true) or mg:find("demo", 1, true) then
			return true
		end
	end
	return false
end

function core.hide_stacker_vis()
	return core.is_demo_map() and not (stacker and stacker.has_real_camps == true)
end

function core.in_server_cam(pos)
	if not pos then return true end
	if Humanizer and Humanizer.IsInServerCameraBounds then
		if Humanizer.IsInServerCameraBounds(pos) ~= true then return false end
	end
	if Humanizer and Humanizer.GetClientCameraPos then
		local cam = Humanizer.GetClientCameraPos()
		if cam and (math.abs(cam.x - pos.x) > 650 or math.abs(cam.y - pos.y) > 450) then return false end
	end
	return true
end

function core.order_queue_len()
	if Humanizer and Humanizer.GetOrderQueue then
		local q = Humanizer.GetOrderQueue()
		if type(q) == "table" then return #q end
	end
	return 0
end

function core.mm_should_use(kind, pos, target)
	if not core.mm_enabled() or not MM_POS_ORDERS[kind] then return false end
	local p = pos
	if (not p or (p.x == 0 and p.y == 0)) and target and core.alive_npc(target) then
		p = Entity.GetAbsOrigin(target)
	end
	if not p or (p.x == 0 and p.y == 0) then return false end
	return not core.in_server_cam(p)
end

function core.mm_is_precision(tag, u_mode)
	if u_mode == "stack" then return true end
	if not tag then return false end
	local s3 = tag:sub(1, 3)
	if s3 == "stk" or s3 == "blk" then return true end
	if tag:sub(1, 2) == "bb" or tag:sub(1, 5) == "intmv" or tag:sub(1, 6) == "defblk" then return true end
	if tag:find("flee", 1, true) then return true end
	return false
end

function core.mm_jitter_pos(kind, pos, tag, u_mode, is_mm)
	if not pos or not core.mm_enabled() then return pos end
	if kind ~= ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION and kind ~= ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
		return pos
	end
	if pos.x == 0 and pos.y == 0 then return pos end
	if core.mm_is_precision(tag, u_mode) then return pos end
	local r = ui.uc_mm_jitter and ui.uc_mm_jitter:Get() or 45
	if r <= 0 then return pos end
	if not is_mm then r = math.min(24, math.floor(r * 0.5)) end
	if r <= 0 then return pos end
	local ang = math.random() * math.pi * 2
	local dist = (0.35 + math.random() * 0.65) * r
	local cand = Vector(pos.x + math.cos(ang) * dist, pos.y + math.sin(ang) * dist, pos.z)
	if GridNav.IsTraversable(cand) then return cand end
	return pos
end

function core.mm_gap_ok(now, urgent, is_mm)
	if urgent or not core.mm_enabled() then return true end
	local q_max = ui.uc_mm_queue and ui.uc_mm_queue:Get() or 3
	if core.order_queue_len() >= q_max then return false end
	return now >= (state.mm_next_t or 0)
end

-- Адаптивная пауза: по одной зоне и на экране кликаем быстрее, при перескоке по карте медленнее
function core.mm_record(now, pos, idx, is_mm, kind)
	if not core.mm_enabled() then return end
	local base = ui.uc_mm_delay and ui.uc_mm_delay:Get() or 0.14
	local mult
	if is_mm then
		mult = 0.72 + math.random() * 0.62
		if state.mm_last_pos and pos then
			local d = core.dist2d(state.mm_last_pos, pos)
			if d < 650 then
				mult = mult * 0.58
			elseif d > 1400 then
				mult = mult * 1.25
			end
		end
	else
		mult = 0.45 * (0.75 + math.random() * 0.50)
	end
	state.mm_next_t = now + math.max(0.04, base * mult)
	if is_mm and pos and not (pos.x == 0 and pos.y == 0) then
		state.mm_last_t = now
		state.mm_last_pos = Vector(pos.x, pos.y, pos.z)
		if idx and idx >= 0 and (kind == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE) then
			state.mm_unit_dst[idx] = { t = now, pos = Vector(pos.x, pos.y, pos.z) }
		end
	end
end

function core.issue_unit(kind, target, pos, u, ab, exec_fast, use_mm)
	if not core.alive_npc(u) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local mm = use_mm
	if mm == nil then mm = core.mm_should_use(kind, pos, target) end
	state.budget = math.max(0, state.budget - 1)
	Player.PrepareUnitOrders(pl, kind, target, pos, ab,
		ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, (exec_fast == true), mm and "chen_pro_mm" or nil, mm == true)
	if not exec_fast then
		core.mm_record(core.now(), pos, core.idx(u), mm == true, kind)
	elseif mm == true and pos and not (pos.x == 0 and pos.y == 0) then
		state.mm_last_t = core.now()
		state.mm_last_pos = Vector(pos.x, pos.y, pos.z)
	end
end

function core.order_one(u, kind, pos, tag, hold, target, force)
	local idx = core.idx(u)
	if idx < 0 or not state.units_map[idx] then return false end
	local u_mode = state.unit_mode[idx] or state.mode
	if u_mode == "stack" and (kind == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE)
		and (not tag or tag:sub(1, 6) ~= "stkhit") then
		return false
	end
	state.busy[idx] = true
	local now = core.now()
	if (not force) and core.unit_casting(u, idx, now) then return false end
	local is_panel_force = (state.force_one[idx] == true)
	local f_now = (force == true) or is_panel_force
	local s = state.sent[idx]
	local hold_lim = (s and s.hold_until) or ((s and s.t or 0) + (hold or 0.8))
	if s and s.key == tag and (not is_panel_force) and now < hold_lim then
		return false
	end
	if not f_now then
		if s and s.key == tag and NPC.IsAttacking(u) then return false end
		local min_lim = (s and s.min_until) or ((s and s.t or 0) + 0.42)
		if s and now < min_lim then return false end
	end
	local urgent = (force == true) and tag ~= nil and (tag:sub(1, 5) == "intmv" or tag:sub(1, 6) == "stkhit" or tag:sub(1, 7) == "stkstop" or tag:sub(1, 7) == "stkdrag")
	-- В Пуш/Макс/Фарм вне экрана заменяем ATTACK_TARGET на ATTACK_MOVE по миникарте, чтобы камера не прыгала
	if core.mm_enabled() and kind == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET
		and (u_mode == "push" or u_mode == "push_max" or u_mode == "farm") then
		local tp = (pos and not (pos.x == 0 and pos.y == 0)) and pos or (target and core.alive_npc(target) and Entity.GetAbsOrigin(target))
		if tp and not core.in_server_cam(tp) then
			kind = ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE
			target = nil
			pos = tp
		end
	end
	local use_mm = core.mm_should_use(kind, pos, target)
	if use_mm and (not f_now) and (not core.mm_is_precision(tag, u_mode))
		and (kind == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE)
		and pos and not (pos.x == 0 and pos.y == 0) then
		local prev = state.mm_unit_dst[idx]
		if prev and (now - prev.t) < 1.6 and core.dist2d(pos, prev.pos) < 110
			and (not NPC.IsMoving or NPC.IsMoving(u)) then
			return false
		end
	end
	if not core.mm_gap_ok(now, urgent, use_mm) then return false end
	if urgent and use_mm and core.mm_enabled() and state.mm_last_pos and pos
		and (now - (state.mm_last_t or -1)) < 0.14
		and core.dist2d(state.mm_last_pos, pos) > 1400 then
		return false
	end
	if not core.can_order() then return false end
	local send_pos = core.mm_jitter_pos(kind, pos, tag, u_mode, use_mm)
	local hum_on = core.mm_enabled() and not f_now and u_mode ~= "stack"
	local hold_eff = (hold or 0.8) * (hum_on and (0.88 + math.random() * 0.28) or 1.0)
	local min_eff = hum_on and (0.40 + math.random() * 0.16) or 0.42
	state.force_one[idx] = nil
	state.sent[idx] = { key = tag, t = now, hold_until = now + hold_eff, min_until = now + min_eff }
	core.issue_unit(kind, target, send_pos, u, nil, urgent, use_mm)
	if use_mm and pos and not (pos.x == 0 and pos.y == 0)
		and (kind == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE) then
		state.mm_unit_dst[idx] = { t = now, pos = Vector(pos.x, pos.y, pos.z) }
	end
	return true
end

function core.slot_of(u)
	local idx = core.idx(u)
	local n = state.slot[idx]
	if n then return n end
	local used = {}
	for _, v in pairs(state.slot) do used[v] = true end
	for i = 1, cfg.SLOTS do
		if not used[i] then state.slot[idx] = i; return i end
	end
	state.slot[idx] = 1
	return 1
end

function core.special(ab, key, fallback)
	if ab and Entity.IsAbility(ab) then
		local val = Ability.GetLevelSpecialValueFor(ab, key)
		if type(val) == "number" and val > 0 then return val end
	end
	return fallback
end

function core.special_any(ab, keys, fallback)
	if ab and Entity.IsAbility(ab) and keys then
		for _, k in ipairs(keys) do
			local v = core.special(ab, k, nil)
			if v and v > 0 then return v end
		end
	end
	return fallback
end

function core.has_shard(me)
	return core.alive_npc(me) and (NPC.HasShard(me) or NPC.HasModifier(me, "modifier_item_aghanims_shard"))
end

function core.has_purge_talent(me)
	if not core.alive_npc(me) then return false end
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

function core.penitence_dmg(me)
	local ab = NPC.GetAbility(me, cfg.SPELLS.penitence.name)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0 end
	local lvl = Ability.GetLevel(ab)
	local tbl = { 60, 120, 180, 240 }
	return core.special(ab, "damage", tbl[lvl] or 60)
end

function core.persuade_limits(me)
	local ab = NPC.GetAbility(me, cfg.SPELLS.persuasion.name)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0, 0, 0 end
	local lvl = Ability.GetLevel(ab)
	local max_u = core.special(ab, "max_units", lvl)
	local req = core.special(ab, "level_req", lvl >= 4 and 6 or (lvl == 3 and 5 or (lvl == 2 and 4 or 3)))
	local max_anc = 0
	if core.has_shard(me) then
		local hog = NPC.GetAbility(me, cfg.SPELLS.hand_of_god.name)
		max_anc = hog and Ability.GetLevel(hog) or 0
	end
	return math.floor(max_u), math.floor(req), math.floor(max_anc)
end

function core.mitigate(t, raw, kind)
	if not core.alive_npc(t) or raw <= 0 then return 0 end
	local mult = 1.0
	if kind == "magic" then
		mult = NPC.GetMagicalArmorDamageMultiplier(t) or 0.75
	elseif kind == "phys" then
		mult = NPC.GetArmorDamageMultiplier(t) or 0.75
	end
	local shields = NPC.GetBarriers(t) or {}
	local all_s = (shields.all and shields.all.current) or 0
	local typed = (kind == "magic" and shields.magic and shields.magic.current)
		or (kind == "phys" and shields.physical and shields.physical.current) or 0
	return math.max(0, raw * mult - all_s - typed)
end

function core.get_action(me, id)
	local sp = cfg.SPELLS[id]
	if sp then
		local ab = NPC.GetAbility(me, sp.name)
		if ab and Entity.IsAbility(ab) and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then
			return ab, sp
		end
		return nil, sp
	end
	local it = cfg.ITEMS[id]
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

function core.can_cast(me, id, allow_hog)
	if not core.alive_npc(me) then return false, nil, nil end
	if not allow_hog and core.hog_channel(me) then return false, nil, nil end
	local ent, def = core.get_action(me, id)
	if not ent or not def then return false, nil, def end
	if Ability.IsCastable(ent, NPC.GetMana(me)) then
		return true, ent, def
	end
	return false, ent, def
end

function core.cast_range(me, ent, def)
	local cr = (ent and Ability.GetCastRange(ent)) or (def and def.range) or 600
	if cr <= 0 then cr = (def and def.range) or 600 end
	local bonus = (NPC.GetCastRangeBonus(me)) or 0
	return cr + bonus
end

function core.cast_hero(me, id, tgt, pos)
	local ok, ent, def = core.can_cast(me, id, id == "hand_of_god")
	if not ok or not ent or not def then return false end
	local now = core.now()
	if (now - state.last_cast_t) < 0.08 then return false end
	if def.target == "none" then
		Ability.CastNoTarget(ent)
	elseif def.target == "pos" then
		local p = pos or (tgt and Entity.GetAbsOrigin(tgt)) or Entity.GetAbsOrigin(me)
		if not p then return false end
		Ability.CastPosition(ent, p)
	else
		if not tgt or not core.alive_npc(tgt) then return false end
		Ability.CastTarget(ent, tgt)
	end
	state.last_cast_t = now
	state.last_atk_target = nil
	if id == "hand_of_god" then state.last_hog_t = now
	elseif id == "divine_favor" then state.last_df_t = now
	elseif id == "persuasion" then state.last_pers_t = now
	elseif id == "zealot" then state.last_zealot_t = now end
	return true
end

function core.ensure_render()
	if hud.inited then return end
	hud.inited = true
	hud.font_n = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	hud.font_b = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 700)
	local fa = Render.LoadFont("FontAwesomeEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 400)
	hud.font_fa = (fa and fa ~= -1) and fa or hud.font_n
end

function core.img(path)
	if not path or path == "" then return nil end
	local v = hud.imgs[path]
	if v ~= nil then return v or nil end
	local h = Render.LoadImage(path)
	if h then hud.imgs[path] = h; return h end
	hud.imgs[path] = false
	return nil
end

function core.hud_image(tex, pos, size, tint, radius)
	if not tex or size.x <= 0 or size.y <= 0 then return end
	local cache = hud.hud_ratios
	if not cache then cache = {}; hud.hud_ratios = cache end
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

function core.text_size(font, sz, txt)
	if not font then return Vec2(#tostring(txt or "") * sz * 0.55, sz) end
	local s = (type(txt) == "string") and txt or tostring(txt or "")
	local cache = hud.tsz_cache
	if not cache then
		cache = {}
		hud.tsz_cache = cache
		hud.tsz_count = 0
	end
	local by_sz = cache[font]
	if by_sz then
		local by_s = by_sz[sz]
		if by_s then
			local v = by_s[s]
			if v then return v end
		end
	end
	if (hud.tsz_count or 0) > 1024 then
		cache = {}
		hud.tsz_cache = cache
		hud.tsz_count = 0
	end
	local v = Render.TextSize(font, sz, s)
	by_sz = cache[font]
	if not by_sz then by_sz = {}; cache[font] = by_sz end
	local by_s = by_sz[sz]
	if not by_s then by_s = {}; by_sz[sz] = by_s end
	by_s[s] = v
	hud.tsz_count = (hud.tsz_count or 0) + 1
	return v
end

function core.fit_text(font, sz, txt, width)
	txt = (type(txt) == "string") and txt or tostring(txt or "")
	if width <= 8 then return txt end
	local fc = hud.fit_cache
	if fc then
		local f1 = fc[font]
		local f2 = f1 and f1[sz]
		local f3 = f2 and f2[width]
		local hit = f3 and f3[txt]
		if hit ~= nil then return hit end
	end
	if core.text_size(font, sz, txt).x <= width then
		if not fc then fc = {}; hud.fit_cache = fc; hud.fit_count = 0 end
		if (hud.fit_count or 0) > 256 then fc = {}; hud.fit_cache = fc; hud.fit_count = 0 end
		local f1 = fc[font]; if not f1 then f1 = {}; fc[font] = f1 end
		local f2 = f1[sz]; if not f2 then f2 = {}; f1[sz] = f2 end
		local f3 = f2[width]; if not f3 then f3 = {}; f2[width] = f3 end
		f3[txt] = txt
		hud.fit_count = (hud.fit_count or 0) + 1
		return txt
	end
	local suffix = "…"
	if core.text_size(font, sz, suffix).x > width then return "" end
	local i = #txt
	local out = suffix
	while i > 0 do
		while i > 1 and txt:byte(i) >= 128 and txt:byte(i) < 192 do i = i - 1 end
		i = i - 1
		local cut = txt:sub(1, i) .. suffix
		if core.text_size(font, sz, cut).x <= width then
			out = cut
			break
		end
	end
	if not fc then fc = {}; hud.fit_cache = fc; hud.fit_count = 0 end
	if (hud.fit_count or 0) > 256 then fc = {}; hud.fit_cache = fc; hud.fit_count = 0 end
	local f1 = fc[font]; if not f1 then f1 = {}; fc[font] = f1 end
	local f2 = f1[sz]; if not f2 then f2 = {}; f1[sz] = f2 end
	local f3 = f2[width]; if not f3 then f3 = {}; f2[width] = f3 end
	f3[txt] = out
	hud.fit_count = (hud.fit_count or 0) + 1
	return out
end

function core.hud_luminance(bg)
	return ((bg.r or 0) * 0.299 + (bg.g or 0) * 0.587 + (bg.b or 0) * 0.114) / 255
end

function core.clone_palette(theme)
	if hud.clone_colors and hud.clone_colors.theme == theme then return hud.clone_colors end
	local surface = theme.main_background or Color(14, 16, 21, 240)
	local bg = Color(surface.r or 14, surface.g or 16, surface.b or 21, 246)
	local is_dark = core.hud_luminance(bg) < 0.5
	local edge = is_dark and Color(255, 255, 255, 255) or Color(0, 0, 0, 255)
	local function readable(ink)
		local c = Color((ink and ink.r) or 255, (ink and ink.g) or 255, (ink and ink.b) or 255, 255)
		local lum = core.hud_luminance(c)
		if is_dark and lum < 0.45 then return core.panel_lerp_col(c, edge, 0.55) end
		if (not is_dark) and lum > 0.55 then return core.panel_lerp_col(c, edge, 0.55) end
		return c
	end
	local function wash(ink, amount)
		return core.panel_lerp_col(bg, ink, amount)
	end
	local primary = readable(theme.primary or Color(80, 175, 255, 255))
	local normal = readable(theme.active_widgets_text or edge)
	local secondary = theme.primary_widgets_text or normal
	local good = theme.indication_active or Color(98, 224, 138, 240)
	local colors = {
		theme = theme,
		bg = bg,
		is_dark = is_dark,
		text = normal,
		muted = readable(secondary),
		accent = primary,
		rail = core.panel_lerp_col(bg, edge, is_dark and 0.09 or 0.10),
		card = core.panel_lerp_col(bg, edge, is_dark and 0.045 or 0.05),
		card_bdr = core.panel_alpha(edge, is_dark and 0.08 or 0.12),
		strip = core.panel_lerp_col(bg, edge, is_dark and 0.035 or 0.04),
		btn_idle = core.panel_lerp_col(bg, edge, is_dark and 0.06 or 0.065),
		btn_hov = core.panel_lerp_col(bg, edge, is_dark and 0.12 or 0.11),
		btn_bdr = core.panel_alpha(edge, is_dark and 0.10 or 0.14),
		divider = core.panel_alpha(edge, is_dark and 0.08 or 0.11),
		hot = wash(primary, 0.19),
		farm = readable(good),
		warn = readable(Color(255, 188, 72, 255)),
		danger = readable(Color(248, 108, 108, 255)),
		readable = readable,
		wash = wash,
	}
	hud.clone_colors = colors
	return colors
end

function core.hud_tween(a, key, target, time, duration, initial)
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

function core.hud_contains(r, x, y)
	return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

function core.hud_menu_area(mx, my)
	if Input.IsInputCaptured() or (Input.IsPopupOpen()) then return false end
	if not (Menu.Pos and Menu.Size) then return false end
	local pos, size = Menu.Pos(), Menu.Size()
	if not pos or not size or size.x <= 0 or size.y <= 0 then return false end
	return mx < pos.x or mx > pos.x + size.x or my < pos.y or my > pos.y + size.y
end

function core.panel_style()
	local v = (ui.ui_style and ui.ui_style:Get()) or 0
	if v == 1 then return 2 elseif v == 2 then return 3 end
	return 0
end

function core.panel_alpha(color, alpha)
	local a = core.clamp(alpha or 1, 0, 1)
	if not color then return Color(255, 255, 255, math.floor(255 * a + 0.5)) end
	return Color(color.r or 255, color.g or 255, color.b or 255, math.floor((color.a or 255) * a + 0.5))
end

function core.panel_lerp_col(c1, c2, t, alpha_mul)
	local k = core.clamp(t or 0, 0, 1)
	local am = core.clamp(alpha_mul or 1, 0, 1)
	local r = math.floor((c1.r or 255) + ((c2.r or 255) - (c1.r or 255)) * k + 0.5)
	local g = math.floor((c1.g or 255) + ((c2.g or 255) - (c1.g or 255)) * k + 0.5)
	local b = math.floor((c1.b or 255) + ((c2.b or 255) - (c1.b or 255)) * k + 0.5)
	local a = math.floor(((c1.a or 255) + ((c2.a or 255) - (c1.a or 255)) * k) * am + 0.5)
	return Color(r, g, b, a)
end

function core.panel_orb_colors(t, alpha)
	local p = (t or 0) * 1.4
	local q = Color(70, 225, 255, 240)
	local w = Color(95, 145, 255, 240)
	local e = Color(255, 196, 64, 240)
	local function sample(ph)
		local m = ph % 3
		if m < 1 then return core.panel_lerp_col(q, w, m, alpha)
		elseif m < 2 then return core.panel_lerp_col(w, e, m - 1, alpha)
		else return core.panel_lerp_col(e, q, m - 2, alpha) end
	end
	return sample(p), sample(p + 0.85), sample(p + 1.70), sample(p + 2.45)
end

function core.panel_theme()
	local clk = os.clock()
	if not hud.panel_theme or not hud.panel_theme_at or clk >= hud.panel_theme_at or (clk + 1) < hud.panel_theme_at then
		local s = (Menu and Menu.Style and Menu.Style()) or {}
		hud.panel_theme = {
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
		if not hud.panel_blur then
			hud.panel_blur = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")
		end
		local bval = hud.panel_blur and hud.panel_blur:Get() or 0
		hud.panel_blur_strength = core.clamp(tonumber(bval) or 0, 0, 1.5)
		hud.panel_theme_at = clk + ((Menu.Opened()) and 0.50 or 1.50)
		hud.clone_colors = nil
	end
	return hud.panel_theme
end

function core.panel_fill(x, y, w, h, color, radius)
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
	Render.FilledRect(Vec2(ix, iy), Vec2(ix + iw, iy + ih), color, radius or 0, Enum.DrawFlags.RoundCornersAll)
end

function core.panel_frame(x, y, w, h, theme, color, radius, alpha, frameless, no_blur)
	local ix, iy = math.floor(x + 0.5), math.floor(y + 0.5)
	local iw, ih = math.max(2, math.floor(w + 0.5)), math.max(2, math.floor(h + 0.5))
	local rad = radius or 0
	local al = core.clamp(alpha or 1, 0, 1)
	local st = core.panel_style()
	local a, b = Vec2(ix, iy), Vec2(ix + iw, iy + ih)
	if st >= 1 and al >= 0.08 and iw >= 6 and ih >= 6 then
		if st == 1 then
			Render.Shadow(a, b, Color(0, 0, 0, math.floor(105 * al + 0.5)), 12, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 2))
		elseif st == 2 then
			Render.Shadow(a, b, core.panel_alpha(theme.primary, 0.40 * al), 16, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		elseif st == 3 then
			local o1 = core.panel_orb_colors(hud.panel_time, 0.48 * al)
			Render.Shadow(a, b, o1, 18, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		end
		if (not no_blur) and (hud.panel_blur_strength or 0) > 0.02 and ((color and color.a or 255) * al) < 235 then
			Render.Blur(a, b, hud.panel_blur_strength, al, rad, Enum.DrawFlags.RoundCornersAll)
		end
	end
	Render.FilledRect(a, b, core.panel_alpha(color, al), rad, Enum.DrawFlags.RoundCornersAll)
	if st >= 1 and iw > rad * 2 + 8 and al >= 0.15 then
		local sheen = math.floor(18 * al + 0.5)
		Render.Gradient(Vec2(ix + rad, iy + 1), Vec2(ix + iw - rad, iy + 2), Color(255, 255, 255, 0), Color(255, 255, 255, sheen), Color(255, 255, 255, 0), Color(255, 255, 255, sheen))
	end
	if st == 2 then
		local pulse = 0.48 + 0.34 * math.sin((hud.panel_time or 0) * 2.4)
		local c_pri = core.panel_alpha(theme.primary, pulse * al)
		local c_out = core.panel_alpha(theme.outline, al)
		Render.OutlineGradient(a, b, c_pri, c_out, c_out, c_pri, rad, Enum.DrawFlags.RoundCornersAll, 1.2)
	elseif st == 3 then
		local o1, o2, o3, o4 = core.panel_orb_colors(hud.panel_time, al * 0.88)
		Render.OutlineGradient(a, b, o1, o2, o4, o3, rad, Enum.DrawFlags.RoundCornersAll, 1.35)
	elseif not frameless then
		Render.Rect(a, b, core.panel_alpha(theme.outline, al), rad, Enum.DrawFlags.RoundCornersAll, 1)
	end
end

function core.ctrl_held()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function core.can_drag_hud()
	if ui.ctrl_drag and ui.ctrl_drag:Get() then return core.ctrl_held() end
	return true
end

function core.pretty_unit_name(un)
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

function core.load_hud_prefs()
	local h = state.hud
	if h.prefs_loaded then return end
	h.prefs_loaded = true
	if Config.ReadString then
		local px = tonumber(Config.ReadString(cfg.DB_KEY, "pnl_x", ""))
		local py = tonumber(Config.ReadString(cfg.DB_KEY, "pnl_y", ""))
		if px and py then h.pnl_pos.x, h.pnl_pos.y = px, py end
		local pw = tonumber(Config.ReadString(cfg.DB_KEY, "pnl_w", ""))
		local rh = tonumber(Config.ReadString(cfg.DB_KEY, "pnl_rh", ""))
		if pw then h.pnl_w = core.clamp(pw, 480, 980) end
		if rh then h.pnl_row_h = core.clamp(rh, 30, 56) end
		local hx = tonumber(Config.ReadString(cfg.DB_KEY, "hog_x", ""))
		local hy = tonumber(Config.ReadString(cfg.DB_KEY, "hog_y", ""))
		if hx and hy then h.hog_pos.x, h.hog_pos.y = hx, hy end
	end
end

function core.save_hud_prefs()
	if not Config.WriteString then return end
	local h = state.hud
	Config.WriteString(cfg.DB_KEY, "pnl_x", tostring(math.floor(h.pnl_pos.x)))
	Config.WriteString(cfg.DB_KEY, "pnl_y", tostring(math.floor(h.pnl_pos.y)))
	Config.WriteString(cfg.DB_KEY, "pnl_w", tostring(math.floor(h.pnl_w or 560)))
	Config.WriteString(cfg.DB_KEY, "pnl_rh", tostring(math.floor(h.pnl_row_h or 40)))
	Config.WriteString(cfg.DB_KEY, "hog_x", tostring(math.floor(h.hog_pos.x)))
	Config.WriteString(cfg.DB_KEY, "hog_y", tostring(math.floor(h.hog_pos.y)))
end

function core.collect_creeps(me, now)
	local my = core.idx(me)
	local pid = Hero.GetPlayerID(me) or state.pid
	if now >= state.scan_t then
		state.scan_t = now + 0.45
		local found = {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if core.alive_npc(u) then
				local name = NPC.GetUnitName(u) or ""
				if NPC.IsControllableByPlayer(u, pid) and core.idx(u) ~= my
					and Entity.IsSameTeam(u, me) and not NPC.IsHero(u) and not NPC.IsIllusion(u)
					and not NPC.IsCourier(u) and not NPC.IsWard(u) and not NPC.IsStructure(u)
					and not cfg.SKIP_UNIT[name] then
					found[#found + 1] = u
				end
			end
		end
		table.sort(found, function(a, b) return core.idx(a) < core.idx(b) end)
		state.scan = found
	end
	local list, map = {}, {}
	for _, u in ipairs(state.scan) do
		if core.alive_npc(u) and not NPC.IsWaitingToSpawn(u) then
			local id = core.idx(u)
			map[id] = u
			list[#list + 1] = u
		end
	end
	state.units, state.units_map = list, map
	for id in pairs(state.slot) do
		if not map[id] then
			state.slot[id], state.sent[id], state.spells[id], state.unit_mode[id], state.unit_camp[id], state.unit_lane[id] = nil, nil, nil, nil, nil, nil
			state.flee_st[id], state.force_one[id], state.stack_st[id], state.int_chase[id], state.stack_hits[id], state.cast_lock[id], state.active_casts[id] = nil, nil, nil, nil, nil, nil, nil
		end
	end
	return list, map
end

function core.unit_spells(u, idx, now)
	local c = state.spells[idx]
	if c and now < c.t then return c.list end
	local list = {}
	for i = 0, 5 do
		local ab = NPC.GetAbilityByIndex(u, i)
		if ab and Entity.IsAbility(ab) and Ability.GetLevel(ab) > 0 and not Ability.IsPassive(ab) and not Ability.IsHidden(ab) then
			local beh = Ability.GetBehavior(ab)
			local skip = core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_PASSIVE)
				or core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_HIDDEN)
				or core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_NOT_LEARNABLE)
				or core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_TOGGLE)
				or core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_AURA)
				or core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_ATTACK)
			local name = Ability.GetName(ab) or ""
			if not skip and not cfg.NEVER_SPELL[name] and name:sub(1, 5) ~= "chen_" then
				local score = cfg.SPELL_PRIO[name]
				if not score then
					score = core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) and 50
						or (core.has_bit(beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) and 45 or 40)
				end
				list[#list + 1] = {
					ab = ab, key = idx .. ":" .. i, beh = beh, name = name, score = score,
					team = Ability.GetTargetTeam(ab), cr = Ability.GetCastRange(ab),
				}
			end
		end
	end
	state.spells[idx] = { t = now + 3.0, list = list }
	return list
end

function core.wounded_ally(u, pos, range)
	local pct = (ui.uc_spells_ally_hp and ui.uc_spells_ally_hp:Get() or 72) / 100
	local best, bv = nil, nil
	for _, n in ipairs(NPCs.InRadius(pos, range, Entity.GetTeamNum(u), Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if core.alive_npc(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) and not NPC.IsStructure(n) then
			local v = Entity.GetHealth(n) / math.max(1, Entity.GetMaxHealth(n))
			if v < pct and (not bv or v < bv) then best, bv = n, v end
		end
	end
	return best
end

function core.wasteful_spell(sp, t, is_hero, save)
	if sp.team == TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then return false end
	if save and cfg.HERO_ONLY_SPELL[sp.name] and not is_hero then return true end
	if not t then return false end
	local d = cfg.DISABLE_KIND[sp.name]
	if d == "stun" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED) then return true end
	if d == "root" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return true end
	if sp.name == "satyr_soulstealer_mana_burn" and NPC.GetMana(t) < 60 then return true end
	return false
end

function core.unit_casting(u, idx, now)
	if not core.alive_npc(u) then return false end
	if NPC.IsChannellingAbility(u) then return true end
	if (state.cast_lock[idx] or 0) > now then return true end
	if Ability.IsInAbilityPhase then
		local cache = state.spells[idx]
		if cache and cache.list then
			for _, sp in ipairs(cache.list) do
				if sp.ab and Entity.IsAbility(sp.ab) and Ability.IsInAbilityPhase(sp.ab) then
					return true
				end
			end
		end
	end
	return false
end

function core.lock_cast(u, idx, ab, extra, now)
	local cp = (ab and Entity.IsAbility(ab) and Ability.GetCastPoint(ab)) or 0.35
	state.cast_lock[idx] = now + core.clamp(cp + core.ping() + (extra or 0.14), 0.12, 1.35)
end

function core.update_unit_vel(u, pos, now)
	if not u or not pos then return end
	local id = core.idx(u)
	if id < 0 then return end
	local v = state.vel[id]
	if v then
		local dt = now - v.at
		if dt >= 0.03 and dt <= 0.35 then
			local ms = (NPC.GetMoveSpeed(u)) or 340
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
		state.vel[id] = { x = pos.x, y = pos.y, vx = 0, vy = 0, at = now }
	end
end

function core.unit_velocity(t, now)
	if not core.alive_npc(t) or Entity.IsDormant(t) or not NPC.IsVisible(t) then return 0, 0 end
	if NPC.IsChannellingAbility(t)
		or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ROOTED) then
		return 0, 0
	end
	if NPC.IsRunning and not NPC.IsRunning(t) then
		return 0, 0
	end
	local tpos = Entity.GetAbsOrigin(t)
	if tpos then core.update_unit_vel(t, tpos, now) end
	local id = core.idx(t)
	local v = state.vel[id]
	if v and (now - v.at) <= 0.35 then
		local sp = math.sqrt(v.vx * v.vx + v.vy * v.vy)
		if sp > 18 then return v.vx, v.vy end
	end
	if NPC.IsRunning(t) then
		local fx, fy = core.forward_of(t)
		local ms = (NPC.GetMoveSpeed(t)) or 320
		return fx * ms * 0.90, fy * ms * 0.90
	end
	return 0, 0
end

function core.predict_unit_pos(u, tgt, base_delay, proj_speed, now)
	local upos = Entity.GetAbsOrigin(u)
	local tpos = Entity.GetAbsOrigin(tgt)
	if not (upos and tpos) then return tpos, base_delay or 0, 0, 0, 0 end
	local vx, vy = core.unit_velocity(tgt, now or core.now())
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

function core.creep_spell_spec(sp)
	local spec = cfg.CREEP_SPELL_SPEC[sp.name]
	if spec then return spec end
	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		return { kind = "self_aoe", radius = 260, radius_keys = { "radius", "aoe_radius", "area_of_effect", "aftershock_range" }, cp = 0.40 }
	elseif core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		return { kind = "point_aoe", radius = 225, radius_keys = { "radius", "aoe_radius", "area_of_effect", "width" }, speed_keys = { "speed", "projectile_speed" }, cp = 0.35 }
	end
	return { kind = "unit_target", cp = 0.35 }
end

function core.is_target_cc(tgt)
	if not tgt or not core.alive_npc(tgt) then return false end
	if NPC.IsChannellingAbility(tgt) then return true end
	if NPC.HasState and (NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_ROOTED)) then
		return true
	end
	if NPC.IsRunning and not NPC.IsRunning(tgt) then return true end
	return false
end

function core.point_to_seg_dist2d(px, py, ax, ay, bx, by)
	local abx, aby = bx - ax, by - ay
	local ab2 = abx * abx + aby * aby
	if ab2 < 1 then
		local dx, dy = px - ax, py - ay
		return math.sqrt(dx * dx + dy * dy), 0
	end
	local t = ((px - ax) * abx + (py - ay) * aby) / ab2
	local tc = core.clamp(t, 0, 1)
	local cx, cy = ax + abx * tc, ay + aby * tc
	local dx, dy = px - cx, py - cy
	return math.sqrt(dx * dx + dy * dy), t
end

function core.creep_spell_margin(r, rem, is_cc)
	if is_cc then return math.min(r * 0.15, 16) end
	return math.max(28, math.min(r * 0.36, 20 + rem * 42))
end

function core.creep_spell_will_hit(u, sp, tgt, cast_pos, origin, rem_delay, now, farm_only, is_cancel)
	if not (u and sp and sp.ab and tgt) then return false, "invalid" end
	if not core.alive_npc(u) or not core.alive_npc(tgt) then return false, "dead" end
	if not Entity.IsAbility(sp.ab) then return false, "no_ab" end
	local valid_tgt = farm_only and core.alive_npc(tgt) or core.can_target_spell(tgt, sp.ab, true)
	if not valid_tgt then return false, "immune" end
	local upos = origin or Entity.GetAbsOrigin(u)
	local tp = Entity.GetAbsOrigin(tgt)
	if not (upos and tp) then return false, "no_pos" end
	local spec = core.creep_spell_spec(sp)
	local cr = (sp.cr and sp.cr > 0) and sp.cr or 0
	if cr > 0 and NPC.GetCastRangeBonus then
		cr = cr + (NPC.GetCastRangeBonus(u) or 0)
	end
	if spec.kind == "summon" then
		return core.dist2d(upos, tp) <= (spec.radius or 550) + (is_cancel and 120 or 0), "range"
	end
	local is_cc = core.is_target_cc(tgt)
	local rem = math.max(0.03, rem_delay or 0.1)

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
		if cr <= 0 then cr = 420 end
		local d = core.dist2d(upos, tp)
		if is_cancel then
			return d <= cr + 95, "ut_range"
		end
		local vx, vy = core.unit_velocity(tgt, now)
		local rx, ry, rl = core.norm2d(tp.x - upos.x, tp.y - upos.y)
		local radial_away = (rl > 1) and (vx * rx + vy * ry) or 0
		local margin = (radial_away > 40) and math.min(60, radial_away * math.min(0.25, rem)) or 0
		return d <= (cr - margin), "ut_range"
	end

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		if cr <= 0 then cr = ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420 end
		local r = core.special_any(sp.ab, spec.radius_keys, spec.radius or 225)
		local spd = core.special_any(sp.ab, spec.speed_keys, spec.speed or 0)
		local pred, t_imp, _, _, move_d = core.predict_unit_pos(u, tgt, rem, spd, now)
		local eff_r = math.max(24, r - core.creep_spell_margin(r, math.max(rem, t_imp), is_cc))
		if spec.kind == "line" then
			local max_r = math.max(cr, core.special_any(sp.ab, spec.range_keys, cr))
			if is_cancel and cast_pos then
				local end_p = core.extend2d(upos, cast_pos, max_r)
				local perp, proj_t = core.point_to_seg_dist2d(pred.x, pred.y, upos.x, upos.y, end_p.x, end_p.y)
				if proj_t < -0.05 or proj_t > 1.02 or perp > eff_r then
					return false, "line_miss"
				end
				return true, "ok"
			end
			local d_pred = core.dist2d(upos, pred)
			if d_pred > max_r - 16 then return false, "line_range" end
			return true, "ok"
		else
			if is_cancel and cast_pos then
				if core.dist2d(cast_pos, pred) > eff_r then
					return false, "pt_miss"
				end
				return true, "ok"
			end
			if (spec.kind == "point_delay" or rem >= 0.70) and (not farm_only) and (not is_cc) and move_d > (r * 0.65) then
				return false, "pt_dodge"
			end
			local d_pred = core.dist2d(upos, pred)
			if d_pred > (cr - 8) then return false, "pt_range" end
			return true, "ok"
		end
	end

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		local r = core.special_any(sp.ab, spec.radius_keys, spec.radius or math.min(280, ui.uc_spells_rad and ui.uc_spells_rad:Get() or 280))
		if spec.kind == "forward_leap" then
			local hop = core.special_any(sp.ab, spec.dist_keys, spec.dist or 400)
			local pred = core.predict_unit_pos(u, tgt, rem + (spec.delay or 0.35), 0, now)
			local fx, fy = core.forward_of(u)
			local dx, dy, l = core.norm2d(pred.x - upos.x, pred.y - upos.y)
			if l <= 20 or (dx * fx + dy * fy) < (is_cancel and 0.80 or 0.86) then
				return false, "leap_dir"
			end
			local land = Vector(upos.x + fx * hop, upos.y + fy * hop, upos.z)
			local eff_r = math.max(30, r - (is_cc and 15 or 45))
			if core.dist2d(land, pred) > eff_r then return false, "leap_miss" end
			return true, "ok"
		end
		local pred = core.predict_unit_pos(u, tgt, rem, 0, now)
		local eff_r = math.max(24, r - core.creep_spell_margin(r, rem, is_cc))
		if core.dist2d(upos, pred) > eff_r then return false, "aoe_miss" end
		if (not is_cancel) and (not is_cc) and core.dist2d(upos, tp) > (r + 12) then
			return false, "aoe_far"
		end
		return true, "ok"
	end

	return false, "unknown"
end

function core.tick_active_casts(now)
	if not next(state.active_casts) then return end
	local stop_ord = ORDER.DOTA_UNIT_ORDER_STOP
	for idx, ac in pairs(state.active_casts) do
		if (not ac) or (not core.alive_npc(ac.u)) or (not Entity.IsAbility(ac.ab)) or now >= (ac.cast_end + 0.08) then
			state.active_casts[idx] = nil
		elseif (now - ac.start_at) >= 0.05 and now < (ac.cast_end - 0.03) then
			local in_phase = Ability.IsInAbilityPhase ~= nil and Ability.IsInAbilityPhase(ac.ab) == true
			if in_phase or (now - ac.start_at) < 0.16 then
				local rem = math.max(0.03, ac.cast_end - now) + core.ping()
				local spec = core.creep_spell_spec(ac.sp)
				local cur_u = (spec.kind == "self_aoe" or spec.kind == "forward_leap") and Entity.GetAbsOrigin(ac.u) or ac.origin
				local ok, reason = core.creep_spell_will_hit(ac.u, ac.sp, ac.tgt, ac.pos, cur_u, rem, now, ac.farm_only, true)
				if not ok then
					state.active_casts[idx] = nil
					state.cast_lock[idx] = 0
					state.cast_cd[ac.sp.key] = now + 0.25
					state.spell_t = 0
					core.issue_unit(stop_ord, nil, Vector(0, 0, 0), ac.u, nil, true)
					core.log("spell_cancel: " .. tostring(ac.sp.name))
				end
			else
				state.active_casts[idx] = nil
			end
		end
	end
end

function core.eval_creep_spell(u, sp, tgt, now, farm_only, ignore_wasteful)
	if not tgt or not sp or not sp.ab then return nil end
	local valid_tgt = farm_only and core.alive_npc(tgt) or core.can_target_spell(tgt, sp.ab, true)
	if not valid_tgt then return nil end
	local is_hero = Entity.IsHero(tgt)
	if (not ignore_wasteful) and core.wasteful_spell(sp, tgt, is_hero, (ui.uc_spells_save and ui.uc_spells_save:Get()) and not farm_only) then
		return nil
	end
	local upos, tp = Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(tgt)
	if not (upos and tp) then return nil end
	local spec = core.creep_spell_spec(sp)
	local cp = (Entity.IsAbility(sp.ab) and Ability.GetCastPoint(sp.ab)) or spec.cp or 0.35
	local ping = core.ping()
	local cr = (sp.cr and sp.cr > 0) and sp.cr or 0
	if cr > 0 and NPC.GetCastRangeBonus then
		cr = cr + (NPC.GetCastRangeBonus(u) or 0)
	end

	if spec.kind == "summon" then
		if core.dist2d(upos, tp) <= (spec.radius or 550) then
			return ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, upos, 0.14
		end
		return nil
	end

	local face_t = core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT)
		and core.clamp((NPC.GetTimeToFacePosition(u, tp)) or 0.08, 0, 0.35)
		or 0
	local ok = core.creep_spell_will_hit(u, sp, tgt, nil, upos, face_t + cp + ping, now, farm_only, false)
	if not ok then return nil end

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
		return ORDER.DOTA_UNIT_ORDER_CAST_TARGET, tgt, tp, 0.14
	end

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_POINT) then
		local spd = core.special_any(sp.ab, spec.speed_keys, spec.speed or 0)
		local pred = core.predict_unit_pos(u, tgt, face_t + cp + ping + (spec.delay or 0), spd, now)
		if cr <= 0 then cr = ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420 end
		local d_pred = core.dist2d(upos, pred)
		if d_pred > cr - 8 then pred = core.extend2d(upos, pred, math.max(60, cr - 10)) end
		return ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, face_t + 0.16
	end

	if core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		local ex = (spec.kind == "forward_leap") and ((spec.delay or 0.35) + 0.15) or 0.14
		return ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, upos, ex
	end

	return nil
end

-- 2-шаговый векторный каст Hurricane
function core.tick_pending_vec(now)
	local pv = state.pending_vec
	if not pv then return end
	if not core.alive_npc(pv.u) or not core.can_target_spell(pv.t, pv.ab, true) or not Entity.IsAbility(pv.ab) then
		state.pending_vec = nil
		return
	end
	if now >= pv.due_at then
		state.pending_vec = nil
		local idx = core.idx(pv.u)
		local p = core.predict_unit_pos(pv.u, pv.t, core.ping() + 0.08, 0, now) or Entity.GetAbsOrigin(pv.t)
		core.lock_cast(pv.u, idx, pv.ab, 0.20, now)
		if core.has_bit(Ability.GetBehavior(pv.ab), AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
			core.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, pv.t, p, pv.u, pv.ab, false)
		else
			core.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_POSITION, nil, p, pv.u, pv.ab, false)
		end
	end
end

function core.try_hurricane_vector(me, u, t, now)
	if not (ui.uc_hurricane and ui.uc_hurricane:Get()) or state.pending_vec then return false end
	local idx = core.idx(u)
	if core.unit_casting(u, idx, now) then return false end
	local ab = NPC.GetAbility(u, "enraged_wildkin_hurricane")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	if not core.can_target_spell(t, ab, true) or not NPC.IsHero(t) then return false end
	local up, tp, mp = Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(t), Entity.GetAbsOrigin(me)
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 500 end
	if NPC.GetCastRangeBonus then cr = cr + (NPC.GetCastRangeBonus(u) or 0) end
	local face_t = core.clamp((NPC.GetTimeToFacePosition(u, tp)) or 0.06, 0, 0.30)
	local pred = core.predict_unit_pos(u, t, 0.08 + core.ping() + face_t, 0, now)
	if core.dist2d(up, tp) > cr or core.dist2d(up, pred) > (cr - 10) then return false end
	if (state.cast_cd[idx .. ":hurr"] or 0) > now then return false end
	local dest = core.extend2d(pred, (core.dist2d(pred, mp) > 150) and mp or core.fountain(state.team), 420)
	if not core.can_order() then return false end
	state.cast_cd[idx .. ":hurr"] = now + 2.5
	state.busy[idx] = true
	core.lock_cast(u, idx, ab, 0.28 + face_t, now)
	core.issue_unit(ORDER.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION, nil, dest, u, ab, false)
	state.pending_vec = { u = u, t = t, ab = ab, start_pos = pred, due_at = now + 0.075 }
	return true
end

function core.try_satyr_purge(u, t, now)
	if not (ui.uc_purge and ui.uc_purge:Get()) then return false end
	local idx = core.idx(u)
	if core.unit_casting(u, idx, now) then return false end
	local ab = NPC.GetAbility(u, "satyr_trickster_purge")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return false end
	if not Ability.IsCastable(ab, NPC.GetMana(u)) then return false end
	if (state.cast_cd[idx .. ":prg"] or 0) > now then return false end
	local up = Entity.GetAbsOrigin(u)
	if not up then return false end
	local cr = Ability.GetCastRange(ab); if cr <= 0 then cr = 350 end
	if t then
		for _, h in ipairs(Heroes.InRadius(up, cr + 100, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
			if core.can_target_spell(h, ab, true) and core.dist2d(up, Entity.GetAbsOrigin(h)) <= cr then
				for mod_name in pairs(cfg.DISPEL_ENEMY_MODS) do
					if NPC.HasModifier(h, mod_name) and core.can_order() then
						state.cast_cd[idx .. ":prg"] = now + 1.5
						state.busy[idx] = true
						core.lock_cast(u, idx, ab, 0.14, now)
						core.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, h, Entity.GetAbsOrigin(h), u, ab, false)
						return true
					end
				end
			end
		end
	end
	for _, h in ipairs(Heroes.InRadius(up, cr + 100, state.team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if core.alive_npc(h) and core.dist2d(up, Entity.GetAbsOrigin(h)) <= cr then
			for mod_name in pairs(cfg.DISPEL_ALLY_MODS) do
				if NPC.HasModifier(h, mod_name) and core.can_order() then
					state.cast_cd[idx .. ":prg"] = now + 1.5
					state.busy[idx] = true
					core.lock_cast(u, idx, ab, 0.14, now)
					core.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TARGET, h, Entity.GetAbsOrigin(h), u, ab, false)
					return true
				end
			end
		end
	end
	return false
end

function core.try_harpy_vision(u, in_fight, now)
	if not (ui.uc_harpy and ui.uc_harpy:Get()) then return end
	if (NPC.GetUnitName(u) or "") ~= "npc_dota_neutral_harpy_scout" then return end
	local ab = NPC.GetAbility(u, "harpy_scout_take_off")
	if not ab or not Entity.IsAbility(ab) or Ability.GetLevel(ab) <= 0 then return end
	local idx = core.idx(u)
	if (state.cast_cd[idx .. ":fly"] or 0) > now then return end
	local active = Ability.GetToggleState(ab) or false
	local mp_pct = NPC.GetMana(u) * 100 / math.max(1, NPC.GetMaxMana(u))
	local want = in_fight and mp_pct > 20
	if (want and not active) or ((not want) and active and mp_pct < 25) then
		if core.can_order() then
			state.cast_cd[idx .. ":fly"] = now + 1.2
			core.issue_unit(ORDER.DOTA_UNIT_ORDER_CAST_TOGGLE, nil, Entity.GetAbsOrigin(u), u, ab, false)
		end
	end
end

function core.stance_mode()
	if not ui.uc_stance then return 0 end
	local v = ui.uc_stance:Get()
	if type(v) ~= "number" then return 0 end
	return v
end

function core.update_chen_motion(me, now)
	local mp = me and Entity.GetAbsOrigin(me) or nil
	if not mp then return end
	if not state.chen_prev_pos or now < (state.chen_vel_t or 0) or (now - (state.chen_vel_t or 0)) > 0.6 then
		state.chen_prev_pos = Vector(mp.x, mp.y, mp.z)
		state.chen_vel_x, state.chen_vel_y = 0, 0
		state.chen_vel_t = now
		return
	end
	local dt = now - (state.chen_vel_t or 0)
	if dt >= 0.05 then
		local rvx = (mp.x - state.chen_prev_pos.x) / dt
		local rvy = (mp.y - state.chen_prev_pos.y) / dt
		local spd = math.sqrt(rvx * rvx + rvy * rvy)
		if spd < 1000 then
			state.chen_vel_x = (state.chen_vel_x or 0) * 0.4 + rvx * 0.6
			state.chen_vel_y = (state.chen_vel_y or 0) * 0.4 + rvy * 0.6
		end
		state.chen_prev_pos = Vector(mp.x, mp.y, mp.z)
		state.chen_vel_t = now
	end
end

function core.prune_cc_claims(now)
	if not state.cc_claim then state.cc_claim = {}; return end
	for tid, rec in pairs(state.cc_claim) do
		if (not rec) or now >= (rec.until_t or 0) then
			state.cc_claim[tid] = nil
		end
	end
end

function core.cc_is_claimed(tid, by_uid, now)
	local rec = state.cc_claim and state.cc_claim[tid] or nil
	if not rec then return false end
	if now >= (rec.until_t or 0) then state.cc_claim[tid] = nil; return false end
	return rec.by ~= by_uid
end

function core.claim_cc(tid, by_uid, kind, dur, now)
	if not state.cc_claim then state.cc_claim = {} end
	if tid >= 0 then
		state.cc_claim[tid] = { until_t = now + math.max(0.45, dur or 0.9), by = by_uid, kind = kind }
	end
end

function core.unit_has_ready_cc(u, idx, now)
	if not core.alive_npc(u) or core.muted(u) then return false end
	local spells = core.unit_spells(u, idx, now)
	local mana = NPC.GetMana(u)
	for _, sp in ipairs(spells) do
		local d = cfg.DISABLE_KIND[sp.name]
		if (d == "stun" or d == "root") and (state.cast_cd[sp.key] or 0) <= now and Ability.IsCastable(sp.ab, mana) then
			return true
		end
	end
	return false
end

function core.short_target_name(t)
	if not t or not core.alive_npc(t) then return nil end
	local un = (NPC.GetUnitName(t)) or ""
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
	if un:find("^npc_dota_neutral_") then return core.pretty_unit_name(un) end
	if un:find("tower") then return "Tower" end
	if un:find("fort") then return "Ancient" end
	if un:find("rax") or un:find("barracks") then return "Rax" end
	if un:find("roshan") then return "Roshan" end
	if un:find("creep") then return "Creep" end
	local s = un:gsub("^npc_dota_", ""):gsub("_", " ")
	return (s:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end

function core.find_diver_threat(me, now)
	core.update_chen_motion(me, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp or not Heroes or not Heroes.InRadius then return {}, nil, false, nil end
	local protect_rad = (ui.uc_protect_rad and ui.uc_protect_rad:Get()) or 750
	local fight_rad = (ui.uc_fight_rad and ui.uc_fight_rad:Get()) or 1100
	local scan_r = math.max(protect_rad + 200, fight_rad)
	local enemies = Heroes.InRadius(mp, scan_r, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}
	local cvx, cvy = state.chen_vel_x or 0, state.chen_vel_y or 0
	local cspd = math.sqrt(cvx * cvx + cvy * cvy)
	local chen_hp = core.hp_pct(me)
	local cover_on = (not ui.uc_retreat_cover) or ui.uc_retreat_cover:Get()
	local is_retreat = false
	local pursuer, pursuer_d = nil, math.huge
	local threats = {}
	for _, h in ipairs(enemies) do
		if core.attackable(h) and not (NPC.IsIllusion(h)) then
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local d = core.dist2d(mp, hp)
				local atk_t = (NPC.GetAttackTarget and NPC.GetAttackTarget(h)) or nil
				local atk_me = (atk_t ~= nil and core.same(atk_t, me))
				local chan = (NPC.IsChannellingAbility(h) == true) or false
				local stunned = (NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_STUNNED) == true) or false
				local rooted = (NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ROOTED) == true) or false
				local eh_pct = core.hp_pct(h)
				local ax, ay = core.norm2d(hp.x - mp.x, hp.y - mp.y)
				local away_dot = (cspd >= 90) and ((cvx / cspd) * ax + (cvy / cspd) * ay) or 0
				if cover_on and d <= (protect_rad + 180) and (chen_hp <= 55 or away_dot < -0.25 or (atk_me and cspd >= 70)) then
					is_retreat = true
					if d < pursuer_d then pursuer_d = d; pursuer = h end
				end
				local evx, evy = core.unit_velocity(h, now)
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
					id = core.idx(h),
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

function core.def_bodyblock_units(me, list, threat_u, max_n, now)
	if not (ui.uc_protect_block and ui.uc_protect_block:Get()) or not core.attackable(threat_u) then
		return {}, list
	end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(threat_u)
	if not mp or not tp then return {}, list end
	local d_mt = core.dist2d(mp, tp)
	if d_mt < 60 or d_mt > 950 then return {}, list end
	local nx, ny = core.norm2d(mp.x - tp.x, mp.y - tp.y)
	local cands = {}
	for _, u in ipairs(list) do
		local uid = core.idx(u)
		if uid >= 0 and core.alive_npc(u) and not core.unit_casting(u, uid, now)
			and not (NPC.IsStunned(u))
			and not (NPC.IsRooted and NPC.IsRooted(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up and core.dist2d(up, tp) <= 680 then
				local has_cc = core.unit_has_ready_cc(u, uid, now)
				local ar = (NPC.GetAttackRange(u)) or 150
				local sc = core.dist2d(up, tp) + (has_cc and 180 or 0) + ((ar <= 220) and -60 or 40)
				cands[#cands + 1] = { u = u, id = uid, sc = sc }
			end
		end
	end
	table.sort(cands, function(a, b) return a.sc < b.sc end)
	local used, attackers = {}, {}
	local tid = core.idx(threat_u)
	local take = math.min(max_n or 2, #cands)
	for i = 1, take do
		local c = cands[i]
		used[c.id] = true
		state.unit_target[c.id] = threat_u
		local off = (i == 1) and 0 or ((i % 2 == 0) and 0.55 or -0.55)
		local bx = math.cos(off) * nx - math.sin(off) * ny
		local by = math.sin(off) * nx + math.cos(off) * ny
		local dist_blk = core.clamp(d_mt * 0.40, 72, 130)
		local dst = Vector(tp.x + bx * dist_blk, tp.y + by * dist_blk, tp.z)
		if core.is_walkable(dst) then
			local rec = state.def_block_sent and state.def_block_sent[c.id] or nil
			if (not rec) or (now - (rec.t or 0)) >= 0.35 or (rec.pos and core.dist2d(rec.pos, dst) > 45) then
				if not state.def_block_sent then state.def_block_sent = {} end
				state.def_block_sent[c.id] = { t = now, pos = dst }
				core.order_one(c.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, dst, "defblk" .. tid .. "_" .. core.cell(dst), 0.38)
			end
		end
	end
	for _, u in ipairs(list) do
		if not used[core.idx(u)] then attackers[#attackers + 1] = u end
	end
	return used, attackers
end

function core.cast_creep_spells(me, list, t, now, farm_only, stance_ctx)
	if not (ui.uc_spells and ui.uc_spells:Get()) or now < state.spell_t then return end
	state.spell_t = now + 0.08
	if (now - state.last_cast_t) < (ui.uc_spells_gap and ui.uc_spells_gap:Get() or 0.35) then return end
	if not farm_only then core.prune_cc_claims(now) end
	local smart_cc = (not farm_only) and (core.stance_mode() ~= 3) and (not ui.uc_smart_cc or ui.uc_smart_cc:Get())
	local is_retreat = stance_ctx and stance_ctx.is_retreat == true
	local threats = stance_ctx and stance_ctx.threats or nil
	local threat_map = nil
	if threats and #threats > 0 then
		threat_map = {}
		for _, tr in ipairs(threats) do threat_map[tr.id] = tr end
	end
	local has_threat = (t ~= nil) or (threats ~= nil and #threats > 0)
	local is_hero = t ~= nil and core.alive_npc(t) and Entity.IsHero(t)
	local enemy_on = ui.uc_spells_enemy and ui.uc_spells_enemy:Get()
	local ally_on = ui.uc_spells_ally and ui.uc_spells_ally:Get()
	local best = nil
	local function try_enemy(u, idx, sp, is_cc_sp, eh)
		if not eh or not core.attackable(eh) then return nil end
		local eid = core.idx(eh)
		local tr_info = threat_map and threat_map[eid] or nil
		local is_chan = (tr_info and tr_info.chan) or (NPC.IsChannellingAbility(eh) == true) or false
		if smart_cc and is_cc_sp and (not is_chan) and core.cc_is_claimed(eid, idx, now) then
			return nil
		end
		local k2, ct2, cp2, ex2 = core.eval_creep_spell(u, sp, eh, now, farm_only, false)
		if not k2 then return nil end
		if farm_only and k2 == ORDER.DOTA_UNIT_ORDER_CAST_TARGET and core.mm_enabled() and not core.in_server_cam(cp2) then
			return nil
		end
		local sc = sp.score
		if smart_cc and Entity.IsHero(eh) then
			local stunned = (tr_info and tr_info.stunned) or (NPC.HasState(eh, Enum.ModifierState.MODIFIER_STATE_STUNNED) == true)
			local rooted = (tr_info and tr_info.rooted) or (NPC.HasState(eh, Enum.ModifierState.MODIFIER_STATE_ROOTED) == true)
			if is_cc_sp then
				if is_chan then sc = sc + 55 end
				if tr_info and tr_info.is_diver then sc = sc + 45 end
				if tr_info and tr_info.atk_me then sc = sc + 20 end
				if is_retreat then sc = sc + 35 end
				if not stunned and not rooted then sc = sc + 25 end
			else
				if stunned or rooted then sc = sc + 28 end
				if core.hp_pct(eh) <= 45 then sc = sc + 22 end
			end
			if t and core.same(eh, t) and (not is_cc_sp) then sc = sc + 12 end
		end
		if (not best) or sc > best.score then
			return { k = k2, ct = ct2, cp = cp2, ex = ex2, tgt = eh, sc = sc }
		end
		return nil
	end
	for _, u in ipairs(list) do
		local idx = core.idx(u)
		if core.alive_npc(u) and not core.muted(u) and not core.unit_casting(u, idx, now) then
			if (not farm_only) and is_hero then
				if core.try_hurricane_vector(me, u, t, now) then return end
			end
			if (not farm_only) and core.try_satyr_purge(u, t, now) then return end
			core.try_harpy_vision(u, is_hero, now)
			local spells = core.unit_spells(u, idx, now)
			local upos, mana = Entity.GetAbsOrigin(u), NPC.GetMana(u)
			local ally, nearby_heroes = nil, nil
			for _, sp in ipairs(spells) do
				if farm_only and not cfg.FARM_SPELLS[sp.name] then goto cont_sp end
				if sp.name == "dark_troll_warlord_raise_dead" and (not (ui.uc_skeletons and ui.uc_skeletons:Get()) or (not t and not farm_only)) then goto cont_sp end
				if (state.cast_cd[sp.key] or 0) <= now and Ability.IsCastable(sp.ab, mana) then
					local cr = (sp.cr and sp.cr > 0) and sp.cr or (ui.uc_spells_rad and ui.uc_spells_rad:Get() or 420)
					local dk = cfg.DISABLE_KIND[sp.name]
					local is_cc_sp = (dk == "stun" or dk == "root")
					local kind, ct, cpos, lock_ex, eval_tgt, eff_score
					if sp.team == TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
						if ally_on and core.has_bit(sp.beh, AB.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
							if ally == nil then ally = core.wounded_ally(u, upos, cr) or false end
							if ally and core.dist2d(upos, Entity.GetAbsOrigin(ally)) <= cr then
								kind, ct, cpos, lock_ex, eval_tgt = ORDER.DOTA_UNIT_ORDER_CAST_TARGET, ally, Entity.GetAbsOrigin(ally), 0.14, ally
								eff_score = sp.score + ((is_retreat and core.same(ally, me)) and 35 or 0)
							end
						end
					elseif enemy_on and has_threat then
						local picked = nil
						if t then
							picked = try_enemy(u, idx, sp, is_cc_sp, t)
						end
						if (not picked) and (not farm_only) and threats and #threats > 0 then
							for _, tr in ipairs(threats) do
								if (not t) or (not core.same(tr.unit, t)) then
									local res = try_enemy(u, idx, sp, is_cc_sp, tr.unit)
									if res and ((not picked) or res.sc > picked.sc) then picked = res end
								end
							end
						elseif (not picked) and (not farm_only) then
							if nearby_heroes == nil then
								local scan_r = math.max(cr, 500) + 160
								nearby_heroes = Heroes.InRadius(upos, scan_r, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}
								table.sort(nearby_heroes, function(a, b)
									return (Entity.GetHealth(a) / math.max(1, Entity.GetMaxHealth(a)))
										< (Entity.GetHealth(b) / math.max(1, Entity.GetMaxHealth(b)))
								end)
							end
							for _, eh in ipairs(nearby_heroes) do
								if (not t) or (not core.same(eh, t)) then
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
	if best and core.can_order() then
		local spec = core.creep_spell_spec(best.sp)
		local cp = (Entity.IsAbility(best.sp.ab) and Ability.GetCastPoint(best.sp.ab)) or spec.cp or 0.35
		local face_ex = (best.lock_ex and best.lock_ex > 0.14) and (best.lock_ex - 0.14) or 0
		state.cast_cd[best.sp.key] = now + 1.0
		state.last_cast_t = now
		state.busy[best.idx] = true
		if best.eval_tgt and best.sp.team ~= TEAM.DOTA_UNIT_TARGET_TEAM_FRIENDLY and spec.kind ~= "summon" then
			if smart_cc and (best.dk == "stun" or best.dk == "root") then
				core.claim_cc(core.idx(best.eval_tgt), best.idx, best.dk, cp + face_ex + 0.90, now)
			end
			state.active_casts[best.idx] = {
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
		core.lock_cast(best.u, best.idx, best.sp.ab, best.lock_ex or 0.14, now)
		core.issue_unit(best.kind, best.t, best.pos, best.u, best.sp.ab, false)
	end
end

function core.enemy_team(team)
	local t = team or state.team
	return (t == Enum.TeamNum.TEAM_RADIANT) and Enum.TeamNum.TEAM_DIRE or Enum.TeamNum.TEAM_RADIANT
end

function core.ensure_team(me)
	local t = (me and Entity.GetTeamNum(me)) or state.team
	if t == Enum.TeamNum.TEAM_RADIANT or t == Enum.TeamNum.TEAM_DIRE then
		if state.wave_team ~= t then
			state.team = t
			state.wave_team = t
			state.goal_cache = {}
			state.wave_cache = {}
			state.wave_cache_t = 0
		end
	end
	return state.team
end

function core.lane_key_of(pos)
	if not pos then return "mid" end
	local diff = pos.y - pos.x
	if diff >= 2600 then return "top" end
	if diff <= -2600 then return "bot" end
	return "mid"
end

function core.lane_next_wp(team, lk, from_pos, to_pos)
	local pts = cfg.LANE_PTS and cfg.LANE_PTS[lk]
	if (not pts) or (#pts < 2) or (not from_pos) or (not to_pos) then return to_pos, 0 end
	if core.dist2d(from_pos, to_pos) <= 1350 then return to_pos, 0 end
	local best_s, best_t, best_d = 1, 0, math.huge
	local to_s, to_t, to_d = 1, 0, math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local abx, aby = b.x - a.x, b.y - a.y
		local ab2 = abx * abx + aby * aby
		if ab2 > 1 then
			local tf = core.clamp(((from_pos.x - a.x) * abx + (from_pos.y - a.y) * aby) / ab2, 0, 1)
			local pfx, pfy = a.x + abx * tf, a.y + aby * tf
			local df = (from_pos.x - pfx) * (from_pos.x - pfx) + (from_pos.y - pfy) * (from_pos.y - pfy)
			if df < best_d then best_d = df; best_s = i; best_t = tf end
			local tt = core.clamp(((to_pos.x - a.x) * abx + (to_pos.y - a.y) * aby) / ab2, 0, 1)
			local ptx, pty = a.x + abx * tt, a.y + aby * tt
			local dt = (to_pos.x - ptx) * (to_pos.x - ptx) + (to_pos.y - pty) * (to_pos.y - pty)
			if dt < to_d then to_d = dt; to_s = i; to_t = tt end
		end
	end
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

function core.refresh_wave_cache(me, now)
	local team = core.ensure_team(me)
	if state.wave_cache_t > 0 and now < state.wave_cache_t then return state.wave_cache end
	state.wave_cache_t = now + 0.35
	local own_f = core.fountain(team)
	local by_lane = { top = {}, mid = {}, bot = {} }
	local furthest = { top = nil, mid = nil, bot = nil }
	local furthest_d = { top = -1, mid = -1, bot = -1 }
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if core.alive_npc(u) and Entity.IsSameTeam(u, me) and NPC.IsLaneCreep(u)
			and not (NPC.IsNeutral(u))
			and not (NPC.IsSummoned and NPC.IsSummoned(u))
			and not (NPC.IsIllusion(u)) then
			local p = Entity.GetAbsOrigin(u)
			if p then
				local lk = core.lane_key_of(p)
				local d_f = core.dist2d(p, own_f)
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
				if core.dist2d(it.p, fp) <= 750 then
					sx, sy, sz, cnt = sx + it.p.x, sy + it.p.y, sz + (it.p.z or 128), cnt + 1
				end
			end
			local center = (cnt > 0) and Vector(sx / cnt, sy / cnt, sz / cnt) or fp
			local escort = core.extend2d(fp, own_f, 260)
			if not core.is_walkable(escort) then
				escort = core.clamp_traversable(fp, escort)
			end
			out[lk] = { front = fp, center = center, escort = escort, count = cnt, d_from_own = furthest_d[lk] }
		end
	end
	state.wave_cache = out
	return out
end

function core.lane_goal_for(me, lane_key)
	local now = core.now()
	local team = core.ensure_team(me)
	local c = state.goal_cache[lane_key]
	if c and c.team == team and now < c.t and ((not c.unit) or core.alive_npc(c.unit)) then return c.unit, c.pos end
	local gr = hud.goal_ranks
	if not gr then gr = {}; hud.goal_ranks = gr end
	local rk_key = tostring(team) .. ":" .. tostring(lane_key)
	local rank = gr[rk_key]
	if not rank then
		local names = cfg.GOALS[team] and cfg.GOALS[team][lane_key]
		if not names then return nil, nil end
		rank = {}
		for i, nm in ipairs(names) do rank[nm] = i end
		gr[rk_key] = rank
	end
	local best, br = nil, nil
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if core.alive_npc(u) and NPC.IsStructure(u) and not Entity.IsSameTeam(u, me) then
			local r = rank[NPC.GetUnitName(u) or ""]
			if r and (not br or r < br) then best, br = u, r end
		end
	end
	local pos = best and Entity.GetAbsOrigin(best) or nil
	state.goal_cache[lane_key] = { team = team, t = now + 2.0, unit = best, pos = pos }
	return best, pos
end

function core.pick_lane(me, pos, mode_idx)
	if mode_idx == 2 then return "top"
	elseif mode_idx == 3 then return "mid"
	elseif mode_idx == 4 then return "bot" end
	local team = core.ensure_team(me)
	local waves = core.refresh_wave_cache(me, core.now())
	if mode_idx == 1 then
		local best_k, best_sc = "mid", -1e9
		for _, lk in ipairs({ "top", "mid", "bot" }) do
			local tw = core.lane_goal_for(me, lk)
			if tw and core.alive_npc(tw) then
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
	local own_f = core.fountain(team)
	if pos and core.dist2d(pos, own_f) >= 2400 then
		return core.lane_key_of(pos)
	end
	local best_k, bd = "mid", math.huge
	for _, lk in ipairs({ "top", "mid", "bot" }) do
		local w = waves and waves[lk]
		local ref = (w and w.front) or select(2, core.lane_goal_for(me, lk))
		if ref then
			local d = core.dist2d(pos, ref)
			if d < bd then bd = d; best_k = lk end
		end
	end
	return best_k
end

function core.special_target_prio(u)
	if not u then return 0 end
	local nm = NPC.GetUnitName(u) or ""
	if nm == "" then return 0 end
	local p = cfg.SPECIAL_TARGETS[nm]
	if p then return p end
	if nm:find("%d$") then
		local base = nm:match("^(.-)_?%d+$")
		if base and cfg.SPECIAL_TARGETS[base] then return cfg.SPECIAL_TARGETS[base] end
	end
	return 0
end

function core.is_walkable(pt)
	if not pt then return false end
	return GridNav.IsTraversable(pt) == true
end

function core.danger_score(pos, now)
	if not pos then return 0 end
	local score = 0
	for id, tr in pairs(state.enemies or {}) do
		if tr.alive and tr.vis and tr.pos and not tr.invuln and not tr.out then
			local d = core.dist2d(pos, tr.pos)
			if d < 1450 then
				score = score + (1 - d / 1450) * 1.6
			end
		elseif tr.alive then
			local mem = state.enemy_mem[id]
			if mem and mem.pos then
				local age = now - (mem.at or now)
				if age >= 0 and age < 18 then
					local reach = 900 + age * math.min(mem.speed or 320, 360) * 0.7
					local d = core.dist2d(pos, mem.pos)
					if d < reach then
						local wt = math.max(0.22, 1 - age / 24)
						score = score + (1 - d / reach) * wt
					end
				end
			end
		end
	end
	for _, tp in pairs(state.tp_arrivals or {}) do
		if tp and tp.pos and now <= (tp.until_t or 0) then
			local d = core.dist2d(pos, tp.pos)
			if d < 1500 then score = score + (1 - d / 1500) * 1.2 end
		end
	end
	if state.threat_state == "DARK" or state.threat_state == "RISK" then
		local own_f = core.fountain(state.team)
		local en_f = core.fountain((state.team == Enum.TeamNum.TEAM_RADIANT) and Enum.TeamNum.TEAM_DIRE or Enum.TeamNum.TEAM_RADIANT)
		local d_own = core.dist2d(pos, own_f)
		local d_en = core.dist2d(pos, en_f)
		local depth = d_own / math.max(1, d_own + d_en)
		if depth > 0.52 then
			score = score + (depth - 0.52) * ((state.threat_state == "DARK") and 1.35 or 0.7)
		end
	end
	return score
end

function core.should_flee(u, now, enter_hp, exit_hp, threat_rad)
	local idx = core.idx(u)
	local hp = core.hp_pct(u)
	local up = Entity.GetAbsOrigin(u)
	local st = state.flee_st[idx]
	local en_cnt = threat_rad and core.count_enemies(up, threat_rad) or 0
	if st and st.active then
		if hp >= exit_hp and en_cnt == 0 and now >= (st.until_t or 0) then
			state.flee_st[idx] = nil
			return false
		end
		return true
	end
	if hp <= enter_hp or (threat_rad and en_cnt > 0) then
		state.flee_st[idx] = { active = true, until_t = now + 1.8 }
		return true
	end
	return false
end

function core.tower_tanked(me, tw, min_creeps, rad_opt)
	if not tw or not core.alive_npc(tw) then return true end
	local hp_r = Entity.GetHealth(tw) / math.max(1, Entity.GetMaxHealth(tw))
	if hp_r < 0.18 then return true end
	local team = core.ensure_team(me)
	local tp = Entity.GetAbsOrigin(tw)
	if not tp then return true end
	local need = min_creeps or 2
	local rad = rad_opt or 710
	local lane_creeps = 0
	for _, n in ipairs(NPCs.InRadius(tp, rad, team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if core.alive_npc(n) and NPC.IsLaneCreep(n)
			and not (NPC.IsSummoned and NPC.IsSummoned(n))
			and not (NPC.IsIllusion(n)) then
			lane_creeps = lane_creeps + 1
			if lane_creeps >= need then return true end
		end
	end
	return false
end

function core.push_units(me, list, now, lane_override, force_cmd)
	local r = 980
	local pack_t = nil
	local team = core.ensure_team(me)
	local own_f = core.fountain(team)
	local en_f = core.fountain(core.enemy_team(team))
	local waves = core.refresh_wave_cache(me, now)
	local mp = Entity.GetAbsOrigin(me)
	local chen_r = (NPC.GetAttackRange(me)) or 650
	local chen_dmg = (NPC.GetTrueMaximumDamage(me)) or 55
	local forced_lk = (lane_override and lane_override ~= "max") and lane_override or nil
	local claims = state.unit_claims
	local tank_cache = {}
	for _, u in ipairs(list) do
		local up = Entity.GetAbsOrigin(u)
		if up and core.should_flee(u, now, 18, 42, nil) then
			if core.dist2d(up, own_f) > 350 then
				core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "pflee", 1.2, nil, true)
			end
		elseif up then
			local uid_p = core.idx(u)
			local is_max = (lane_override == "max")
			local lk = forced_lk
			if not lk then
				if not is_max then
					if not state.unit_lane then state.unit_lane = {} end
					lk = state.unit_lane[uid_p]
					if not lk then
						lk = core.pick_lane(me, up, 0)
						if uid_p >= 0 then state.unit_lane[uid_p] = lk end
					end
				else
					lk = core.pick_lane(me, up, 1)
				end
			end
			local g_unit, g_pos = core.lane_goal_for(me, lk)
			-- Приоритет зданий: трон > T1-T3 > казармы > T4 (без фонтана)
			local near_fort, near_fort_d = nil, 2201
			local near_t4, near_t4_d = nil, 1601
			local best_st, best_st_pos, best_st_sc, best_st_tag = nil, nil, -1e9, nil
			for _, st in ipairs(NPCs.InRadius(up, 2200, team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
				if core.alive_npc(st) and NPC.IsStructure(st) and not NPC.HasState(st, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
					local snm = NPC.GetUnitName(st) or ""
					if not snm:find("fountain", 1, true) then
						local sp = Entity.GetAbsOrigin(st)
						if sp then
							local sd = core.dist2d(up, sp)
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
									st_tag = "prax" .. core.idx(st)
								end
							elseif sd <= 950 then
								st_sc, st_tag = 1200 - sd * 0.5, "pbld" .. core.idx(st)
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
			local tw_alive = (g_unit and core.alive_npc(g_unit))
			local g_name = tw_alive and (NPC.GetUnitName(g_unit) or "") or ""
			local is_fort_or_t4 = (g_name:find("fort", 1, true) ~= nil) or (g_name:find("tower4", 1, true) ~= nil)
			local is_base_push = (not tw_alive)
				or (g_name:find("tower3", 1, true) ~= nil)
				or is_fort_or_t4
			local tw_safe = (not tw_alive) or is_base_push or is_max
			if not tw_safe then
				local gid = core.idx(g_unit)
				local cached_tk = tank_cache[gid]
				if cached_tk == nil then
					cached_tk = core.tower_tanked(me, g_unit, 2, 710)
					if gid >= 0 then tank_cache[gid] = cached_tk end
				end
				tw_safe = cached_tk
			end
			local d_tw = core.dist2d(up, g_pos)
			local g_invuln = tw_alive and NPC.HasState(g_unit, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			local fort_focus = tw_alive and is_fort_or_t4 and (not g_invuln) and d_tw <= 1750
			local wave = waves and waves[lk]
			local near_wave = wave and (core.dist2d(up, wave.front) <= 920)
			local low_hp_solo = (not is_max) and (not is_base_push) and tw_alive and (not tw_safe) and (not near_wave) and (core.hp_pct(u) < 60)
			-- В «Пуш» отводим лоу-HP соло-крипа от T1/T2 без волны
			if low_hp_solo and d_tw <= 780 then
				local wait_pt = core.extend2d(g_pos, own_f, 940)
				core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "pback" .. core.cell(wait_pt), 0.9, nil, true)
			else
				local u_dmg = (NPC.GetTrueMaximumDamage(u)) or 40
				local best, best_sc = nil, -1e9
				for _, n in ipairs(NPCs.InRadius(up, r, team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
					if core.attackable(n) and not NPC.IsStructure(n) and not NPC.IsCourier(n) and not (NPC.IsNeutral(n)) then
						local sp = core.special_target_prio(n)
						local is_ward = NPC.IsWard(n)
						if sp > 0 or not is_ward then
							local np = Entity.GetAbsOrigin(n)
							local d = core.dist2d(up, np)
							local in_danger_tw = low_hp_solo and (core.dist2d(np, g_pos) <= 780)
							if (not in_danger_tw) and (is_base_push or is_max or near_wave or sp > 0 or d <= 720) then
								local nid = core.idx(n)
								local hp = Entity.GetHealth(n)
								local rem = hp - (claims[nid] or 0)
								if sp > 0 or rem > 0 or #list == 1 then
									local sc = 0
									if sp > 0 then
										sc = 4000 + sp * 400 - d * 0.5
									elseif NPC.IsHero(n) then
										sc = 900 - d * 0.6 - hp * 0.25
									else
										local protect_cs = (core.dist2d(mp, np) <= chen_r + 140) and (hp <= chen_dmg * 1.15)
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
				local wave_between = wave and wave.escort and (core.dist2d(wave.escort, own_f) < core.dist2d(g_pos, own_f) - 80)
				local wave_ahead = wave_between and (core.dist2d(wave.escort, g_pos) + 180 < d_tw)
				if best_st and (not low_hp_solo) and (not best or (not NPC.IsHero(best) and core.special_target_prio(best) == 0)) then
					core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, best_st_pos, best_st_tag, 1.4, best_st, force_cmd)
				elseif fort_focus and (not best or (not NPC.IsHero(best) and core.special_target_prio(best) == 0)) then
					core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, g_name:find("fort", 1, true) and "pfort" or "pt4", 1.4, g_unit, force_cmd)
				elseif best and best_sc > 0 then
					pack_t = pack_t or best
					local bid = core.idx(best)
					claims[bid] = (claims[bid] or 0) + u_dmg
					core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(best), "p" .. bid, 1.0, best, force_cmd)
				elseif is_base_push and ((not wave_ahead) or (tw_alive and d_tw <= (is_fort_or_t4 and 1800 or (r + 140))) or ((not tw_alive) and core.dist2d(up, en_f) <= 2600)) then
					if tw_alive and (not g_invuln) and d_tw <= (is_fort_or_t4 and 1650 or r) then
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, g_name:find("fort", 1, true) and "pfort" or "ptw", 1.5, g_unit, force_cmd)
					else
						local push_goal = tw_alive and g_pos or en_f
						if core.dist2d(up, push_goal) > 250 then
							local wp, wpi = core.lane_next_wp(team, lk, up, push_goal)
							core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, force_cmd)
						end
					end
				elseif tw_alive and d_tw <= r + 140 then
					if not low_hp_solo then
						if (not g_invuln) and d_tw <= r then
							core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, g_pos, "ptw", 1.8, g_unit, force_cmd)
						else
							core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, g_pos, "pm" .. lk, 1.4, nil, force_cmd)
						end
					else
						local wait_pt = core.extend2d(g_pos, own_f, 940)
						if core.dist2d(up, wait_pt) > 130 then
							core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "pwait" .. core.cell(wait_pt), 1.2, nil, force_cmd)
						else
							core.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, Vector(0, 0, 0), "phold" .. lk, 3.5, nil, false)
						end
					end
				elseif wave_between then
					local d_w = core.dist2d(up, wave.escort)
					if d_w > 340 then
						local wp, wpi = core.lane_next_wp(team, lk, up, wave.escort)
						local kind = (d_w <= 950 and near_wave and not low_hp_solo) and ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE or ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION
						core.order_one(u, kind, wp, "pwv" .. lk .. wpi, 1.1, nil, force_cmd)
					elseif d_w > 140 then
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wave.escort, "pwv" .. lk, 1.1, nil, force_cmd)
					else
						local wp, wpi = core.lane_next_wp(team, lk, up, g_pos or en_f)
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, false)
					end
				else
					local wp, wpi = core.lane_next_wp(team, lk, up, g_pos or en_f)
					core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, wp, "ppush" .. lk .. wpi, 1.4, nil, force_cmd)
				end
			end
		end
	end
	if pack_t then
		core.cast_creep_spells(me, list, pack_t, now, true)
	end
	return pack_t
end

function core.attack_all(list, t)
	local tp, tag = Entity.GetAbsOrigin(t), "t" .. core.idx(t)
	for _, u in ipairs(list) do
		core.order_one(u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.2, t)
	end
end

function core.formation(me, list, r)
	local pos = Entity.GetAbsOrigin(me)
	local dx, dy = core.facing_hero(me)
	local n = #list
	if n == 0 then return end
	for k = 1, n do
		local u = list[(state.rr + k - 1) % n + 1]
		local slot = core.slot_of(u)
		local base_ang = math.pi + ((slot - 0.5) / cfg.SLOTS - 0.5) * math.pi * 1.4
		local p = core.turned(pos, dx, dy, base_ang, r)
		if not core.is_walkable(p) then
			for _, off in ipairs({ 0.35, -0.35, 0.7, -0.7, 1.05, -1.05 }) do
				local cand = core.turned(pos, dx, dy, base_ang + off, r)
				if core.is_walkable(cand) then p = cand; break end
			end
		end
		if core.dist2d(Entity.GetAbsOrigin(u), p) > 220 then
			core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "f" .. core.cell(p), 1.2)
		end
	end
	state.rr = (state.rr + 1) % n
end

function core.in_camp_box(p, box, pad)
	if not p or not box then return false end
	local pd = pad or 0
	return p.x >= (box.min_x - pd) and p.x <= (box.max_x + pd)
		and p.y >= (box.min_y - pd) and p.y <= (box.max_y + pd)
end

function core.compute_camp_points(pos, box, fpos)
	local b = box or { min_x = pos.x - 360, min_y = pos.y - 360, max_x = pos.x + 360, max_y = pos.y + 360 }
	local fdx, fdy = core.norm2d((fpos and fpos.x or 0) - pos.x, (fpos and fpos.y or 0) - pos.y)
	local function walkable(pt)
		return GridNav.IsTraversable(pt) == true
	end
	local stand_pos, pull_pos, best_dir_x, best_dir_y = nil, nil, fdx, fdy
	local best_sc = -1e9
	local angs = { 0, 0.39, -0.39, 0.78, -0.78, 1.18, -1.18, 1.57, -1.57, 1.96, -1.96, 2.35, -2.35, 2.75, -2.75, math.pi }
	for _, a in ipairs(angs) do
		local c, s = math.cos(a), math.sin(a)
		local dx, dy = fdx * c - fdy * s, fdx * s + fdy * c
		for _, dist_s in ipairs({ 520, 580, 640 }) do
			local st = Vector(pos.x + dx * dist_s, pos.y + dy * dist_s, pos.z or 128)
			if (not core.in_camp_box(st, b, 65)) and walkable(st) then
				local pl = Vector(pos.x + dx * 920, pos.y + dy * 920, pos.z or 128)
				local pl_ok = (not core.in_camp_box(pl, b, 240)) and walkable(pl)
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

function core.load_camps()
	if state.camps_loaded and #state.camps > 0 then return end
	local fpos = core.fountain(state.team)
	local out = {}
	if Camps.GetAll then
		local raw = Camps.GetAll()
		if type(raw) == "table" and #raw > 0 then
			for i = 1, #raw do
				local ec = raw[i]
				if ec then
					local pos, tier, box = nil, 1, nil
					if type(ec) == "table" then
						pos = ec.pos
						if type(ec.tier) == "number" then tier = core.clamp(ec.tier, 0, 3) end
					else
						if Entity.IsEntity(ec) then pos = Entity.GetAbsOrigin(ec) end
						if Camp.GetType then
							local ct = Camp.GetType(ec)
							if type(ct) == "number" then tier = core.clamp(ct, 0, 3) end
						end
						if Camp.GetCampBox then
							local bx = Camp.GetCampBox(ec)
							if bx then
								local bmin, bmax = bx.min, bx.max
								if bmin and bmax then
									box = { min_x = bmin.x, min_y = bmin.y, max_x = bmax.x, max_y = bmax.y }
								end
							end
						end
					end
					if pos then
						local stand, pull, b = core.compute_camp_points(pos, box, fpos)
						out[#out + 1] = { id = i, pos = pos, tier = tier, box = b, stand_pos = stand, pull_pos = pull }
					end
				end
			end
		end
	end
	if #out == 0 then
		for i, fc in ipairs(cfg.FALLBACK_CAMPS) do
			local pos = Vector(fc.x, fc.y, fc.z)
			local box = (fc.bmin and fc.bmax) and { min_x = fc.bmin[1], min_y = fc.bmin[2], max_x = fc.bmax[1], max_y = fc.bmax[2] } or nil
			local stand, pull, b = core.compute_camp_points(pos, box, fpos)
			out[#out + 1] = { id = i, pos = pos, tier = fc.tier, box = b, stand_pos = stand, pull_pos = pull }
		end
	end
	state.camps = out
	state.camps_loaded = true
end

function core.camp_neutrals(camp)
	local res = {}
	if not camp or not camp.pos then return res end
	for _, n in ipairs(NPCs.InRadius(camp.pos, 600, state.team, Enum.TeamType.TEAM_ENEMY, false, false) or {}) do
		if core.alive_npc(n) and (NPC.IsNeutral(n)) and not (NPC.IsRoshan(n)) then
			local np = Entity.GetAbsOrigin(n)
			if (not camp.box) or core.in_camp_box(np, camp.box, 140) or core.dist2d(np, camp.pos) <= 440 then
				res[#res + 1] = n
			end
		end
	end
	return res
end

function core.camp_own_side(c)
	if not c or not c.pos then return false end
	local is_dire = ((c.pos.x + c.pos.y) >= 0)
	if state.team == Enum.TeamNum.TEAM_DIRE then return is_dire end
	if state.team == Enum.TeamNum.TEAM_RADIANT then return not is_dire end
	return true
end

function core.is_small_farm_camp(c)
	if not c or (c.tier ~= 0) then return false end
	if not core.camp_own_side(c) then return false end
	return true
end

function core.pick_camp(pos, used, for_farm, cur_min, now)
	core.load_camps()
	local t_now = now or core.now()
	local best, bsc = nil, math.huge
	for _, c in ipairs(state.camps) do
		if not used[c.id] then
			if for_farm then
				if state.camp_cleared[c.id] == cur_min then goto next_c end
				if not core.is_small_farm_camp(c) then goto next_c end
			end
			local d = core.dist2d(pos, c.pos)
			local dng = core.danger_score(c.pos, t_now)
			if dng > 0.35 then d = d + dng * 3200 end
			if d < bsc then bsc = d; best = c end
		end
		::next_c::
	end
	return best
end

do
	local E, N = Entity, NPC
	local pos_fn, id_fn = E.GetAbsOrigin, E.GetIndex
	local min, max, abs = math.min, math.max, math.abs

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
	for n, route in ipairs(routes) do
		route.index = n
	end

	local CAMP_SIDE = {
		[1] = "rad", [3] = "rad", [5] = "rad", [9] = "rad", [12] = "rad", [14] = "rad", [16] = "rad",
		[17] = "rad", [19] = "rad", [23] = "rad", [24] = "rad", [25] = "rad", [26] = "rad", [27] = "rad",
		[2] = "dire", [4] = "dire", [6] = "dire", [7] = "dire", [8] = "dire", [10] = "dire", [11] = "dire",
		[13] = "dire", [15] = "dire", [18] = "dire", [20] = "dire", [21] = "dire", [22] = "dire", [28] = "dire",
	}

	local function camp_side(camp)
		if camp and camp.slot and CAMP_SIDE[camp.slot] then return CAMP_SIDE[camp.slot] end
		if camp and camp.mid then return ((camp.mid.x + camp.mid.y) >= 0) and "dire" or "rad" end
		return nil
	end

	local camp_pairs = {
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
		return fn(...)
	end

	local function finite(n)
		return type(n) == "number" and n > -math.huge and n < math.huge
	end

	local function report(e)
		core.log("[STK] " .. tostring(e))
	end

	local function ground(x, y, z)
		local gz = z or 0
		if World and World.GetGroundZ then
			local mob = World.GetGroundZ(x, y)
			if type(mob) == "number" then gz = mob end
		end
		return Vector(x, y, gz)
	end

	local function clock()
		local now = GameRules.GetDOTATime(false, true) or 0
		if GameRules.GetGameStartTime then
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
		if not (E.IsEntity(a) and E.IsEntity(b)) then return false end
		local i, key = id_fn(a), id_fn(b)
		return i ~= nil and i == key
	end

	local function inside(camp, pos, pad)
		if not camp or not pos then return false end
		local m = pad or 0
		return pos.x >= camp.lo.x - m and pos.x <= camp.hi.x + m and pos.y >= camp.lo.y - m and pos.y <= camp.hi.y + m
	end

	local function crosses(a, b, camp, pad)
		local low, high = 0, 1
		local m = pad or 0
		local function axis(x, d, lo, hi)
			if abs(d) < 0.001 then return x >= lo and x <= hi end
			local l, route = (lo - x) / d, (hi - x) / d
			low, high = max(low, min(l, route)), min(high, max(l, route))
			return low <= high
		end
		return axis(a.x, b.x - a.x, camp.lo.x - m, camp.hi.x + m)
			and axis(a.y, b.y - a.y, camp.lo.y - m, camp.hi.y + m)
	end

	local function clear_camps(a, b, own, pad)
		local pos = pad or 125
		for _, camp in ipairs(stacker.camps) do
			if camp.key ~= own and crosses(a, b, camp, pos) then return false end
		end
		return true
	end

	local function route_for(camp)
		local best, d = nil, 230
		for _, route in ipairs(routes) do
			local pos = { x = route[1], y = route[2] }
			local delta = min(dist(pos, camp.spawn), dist(pos, camp.mid))
			if delta < d and inside(camp, pos, 100) then best, d = route, delta end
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

	local function near(pos, list, route)
		local best
		for _, mob in ipairs(list) do
			local d = dist(pos, mob.p)
			if d < route then best, route = mob, d end
		end
		return best, route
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
		local function clear(mob, route)
			local key = min(1, max(0, ((mob.p.x - a.x) * dx + (mob.p.y - a.y) * dy) / len2))
			local d = dist(a, mob.p)
			if d <= route then return dist(b, mob.p) > d and key == 0 end
			local ex, ey = a.x + key * dx - mob.p.x, a.y + key * dy - mob.p.y
			return (ex * ex + ey * ey) > (route * route)
		end
		for _, mob in ipairs(stacker.towers) do
			if not clear(mob, mob.r) then return false end
		end
		if avoid and ((not ui.stk_avoid_enemies) or ui.stk_avoid_enemies:Get() == true) then
			for _, mob in ipairs(stacker.foes) do
				if not clear(mob, 850) then return false end
			end
		end
		return true
	end

	local function is_trav(a, b)
		return GridNav.IsTraversableFromTo(a, b, false) == true
	end

	local function corridor(a, b, own, pad)
		return clear_camps(a, b, own, pad) and safe(a, b, true) and is_trav(a, b)
	end

	local function path_points(a, b)
		local pts = GridNav.BuildPath(a, b, false)
		if type(pts) ~= "table" then return nil end
		if type(pts[1]) == "table" and not pts[1].x then return pts[1] end
		return pts
	end

	local function path_len(a, b)
		if not safe(a, b, true) then return nil end
		if is_trav(a, b) then return dist(a, b) end
		local points = path_points(a, b)
		if not points or #points == 0 then return nil end
		local len, prev = 0, a
		for _, dst in ipairs(points) do
			if not safe(prev, dst, true) then return nil end
			len, prev = len + dist(prev, dst), dst
		end
		if dist(prev, b) < 155 and safe(prev, b, true) then return len + dist(prev, b) end
		return nil
	end

	local function walk(a, b, key, pad)
		if corridor(a, b, key, pad) then return dist(a, b) end
		local points = path_points(a, b)
		if not points or #points == 0 then return nil end
		local prev, len = a, 0
		for _, pos in ipairs(points) do
			if not clear_camps(prev, pos, key, pad) or not safe(prev, pos, true) then return nil end
			len, prev = len + dist(prev, pos), pos
		end
		if dist(prev, b) < 120 and corridor(prev, b, key, pad) and len < dist(a, b) * 1.5 + 100 then
			return len + dist(prev, b)
		end
		return nil
	end

	local function travel(camp, a, b, pad)
		local pts
		if not is_trav(a, b) then
			pts = path_points(a, b)
			if not pts or #pts == 0 or dist(pts[#pts], b) > 160 then return nil, nil end
		end
		local length, edge, prev = 0, nil, a
		local npts = pts and #pts or 0
		for i = 1, npts + 1 do
			local pos = (pts and pts[i]) or b
			if not clear_camps(prev, pos, camp.key, 90) then return nil, nil end
			local len = dist(prev, pos)
			if not edge and not inside(camp, pos, pad) then
				local function cut(x, dx, lo, hi)
					if abs(dx) < 0.001 then return math.huge end
					return ((dx > 0 and hi + pad or lo - pad) - x) / dx
				end
				local f = min(cut(prev.x, pos.x - prev.x, camp.lo.x, camp.hi.x), cut(prev.y, pos.y - prev.y, camp.lo.y, camp.hi.y))
				edge = length + len * max(0, min(1, f))
			end
			length, prev = length + len, pos
		end
		return edge, length
	end

	local function max_stacks()
		return math.min(5, (ui.stk_max_stacks and ui.stk_max_stacks:Get()) or 4)
	end

	-- GetKnownStackCount с нуля (0 = 1 пачка)
	local function camp_packs(camp)
		if not camp or camp.clear then return 0 end
		return (camp.count and camp.count > 0) and (camp.count + 1) or 0
	end

	local function camp_stacks(camp)
		if not camp then return 0 end
		local tracked = stacker.camp_stacks[camp.number]
		if tracked ~= nil then return tracked end
		return camp_packs(camp)
	end

	local function camp_full(camp)
		if not camp then return false end
		return camp_stacks(camp) >= max_stacks()
	end

	local function arc_point(camp, start_pt, dest_pt, speed, rem_t)
		if not camp or not start_pt or not dest_pt then return nil end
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
			if time_ok and total_len <= d + 120 and not inside(camp, pt, 20)
				and clear_camps(start_pt, pt, camp.key, 95) and clear_camps(pt, dest_pt, camp.key, 95)
				and corridor(start_pt, pt, camp.key, 95) and corridor(pt, dest_pt, camp.key, 95) then
				return pt
			end
		end
		return nil
	end

	local function mirror_unit(st)
		if not st then return end
		local job = st.job
		if not job then
			state.unit_camp[st.k] = nil
			state.stack_st[st.k] = nil
			stacker.tasks[st.k] = nil
			return
		end
		local camp = job.c
		local ph = (job.flee or job.strike) and "drag" or (job.shot and "aggro") or "stage"
		local cur_st = camp_stacks(camp)
		local cap = max_stacks()
		local base_txt = st.text or (L("chn_stk_st_stack") .. " " .. (job.tag or ""))
		state.unit_camp[st.k] = {
			id = camp.number,
			pos = camp.mid,
			tier = 1,
			box = { min_x = camp.lo.x, min_y = camp.lo.y, max_x = camp.hi.x, max_y = camp.hi.y },
			stand_pos = job.wait,
			pull_pos = job.out,
			via_pos = ((not job.arc_done) and job.arc_pt) or job.via,
			second_pos = job.second and job.second.c and job.second.c.mid or nil,
			corners = camp.corners,
			tag = job.tag,
		}
		state.stack_st[st.k] = {
			camp_id = camp.number,
			min = math.floor((job.minute or stacker.t or 0) / 60),
			phase = ph,
			text = base_txt,
			cur_st = cur_st,
			cap = cap,
			solver = job.solver,
			impact = job.impact,
			earliest = job.earliest,
			latest = job.latest,
			trig_sec = job.impact and (job.impact % 60) or nil,
			next_st = job.next_st or min(cap, cur_st + 1),
		}
		stacker.tasks[st.k] = job
	end

	local function discard(st)
		if not st then return end
		local booked = stacker.booked
		if st.job then
			local other = (st.job.second and st.job.second.c and st.job.second.c.key) or st.job.previous
			if other and booked[other] == st.k then booked[other] = nil end
			if st.job.c and booked[st.job.c.key] == st.k then booked[st.job.c.key] = nil end
		end
		st.job, st.pending, st.text, st.order = nil, nil, nil, nil
		st.detour_key, st.detour_wp, st.detour_until, st.detour_check_at = nil, nil, nil, nil
		st.detour_skip, st.detour_target = nil, nil
		st.lock, st.ready, st.sent, st.search = -1, -1, -5, nil
		state.unit_camp[st.k] = nil
		state.stack_st[st.k] = nil
		stacker.tasks[st.k] = nil
	end

	local function release(st, delay)
		if not st then return end
		local job = st.job
		if not job then return end
		if delay and job.c then
			stacker.skip[job.c.key] = max(stacker.skip[job.c.key] or 0, stacker.t + delay)
		end
		discard(st)
		stacker.brain_tick = stacker.t
	end

	local function ping()
		return min(0.3, core.ping())
	end

	local function anim(u)
		local point = read(N.GetAttackAnimPoint, u)
		return max(0.04, point or 0.35)
	end

	local function wind(st, mob)
		local face = (N.GetTimeToFacePosition and read(N.GetTimeToFacePosition, st.u, mob.p)) or 0.1
		return anim(st.u) + min(0.45, max(0, face)) + ping() + 0.025
	end

	local function flight(st, d)
		if st.melee then return 0 end
		local speed = read(N.GetAttackProjectileSpeed, st.u) or 0
		return d / (speed > 0 and speed or 900)
	end

	local function label(st, l)
		st.text = l
	end

	local function valid_handle(u, key)
		if not u or read(id_fn, u) ~= key or not read(E.IsAlive, u) then return false end
		local current = E.Get and read(E.Get, key) or nil
		return not current or (same(current, u) and read(N.GetUnitName, current) == read(N.GetUnitName, u))
	end

	local function unavailable(u)
		if read(N.IsStunned, u) or (N.IsChannellingAbility and read(N.IsChannellingAbility, u)) then return true end
		if N.HasState and stacker.cache.blockers then
			for _, st in ipairs(stacker.cache.blockers) do
				if read(N.HasState, u, st) then return true end
			end
		end
		return (N.IsRooted and read(N.IsRooted, u)) or (N.IsDisarmed and read(N.IsDisarmed, u)) or false
	end

	local function send_order(st, kind, target, dst, tag, hold_sec, force)
		if not st or not valid_handle(st.u, st.k) then return false end
		local by_map = (kind == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or kind == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE)
		local send_target = by_map and nil or target
		local send_pos = dst or Vector(0, 0, 0)
		local ok = core.order_one(st.u, kind, send_pos, tag, hold_sec or 0.45, send_target, force == true)
		if ok then
			st.sent = stacker.t
			if dst then st.progress = stacker.t end
			if st.job and not st.job.sent_at then
				st.job.sent_at = stacker.t
				st.job.depart = stacker.t
			end
		end
		return ok
	end

	local function hold(st, l, force)
		label(st, l)
		local t = stacker.t
		local auto_atk = (read(N.IsAttacking, st.u) == true) or (N.GetAttackTarget and read(N.GetAttackTarget, st.u) ~= nil)
		local cancel_atk = auto_atk and (t - (st.sent or -5) >= 0.18)
		if (st.order ~= "hold" or cancel_atk) and (force or cancel_atk or (t >= st.lock and t - st.sent >= 0.15)) then
			local ord = ORDER.DOTA_UNIT_ORDER_STOP
			if send_order(st, ord, nil, Vector(0, 0, 0), "stkstop" .. (st.job and st.job.c.number or 0), cancel_atk and 0.18 or 0.75, force or cancel_atk or (st.order ~= "hold")) then
				st.order = "hold"
			end
		end
	end

	local function avoid_camp_detour(st, target, own_key, avoid_enemies)
		if not st or not st.p or not target or not stacker.camps or #stacker.camps == 0 then
			return target
		end
		local t = stacker.t or clock()
		if (not st.detour_target) or dist(st.detour_target, target) > 220 then
			st.detour_target = target
			st.detour_skip = nil
			st.detour_wp, st.detour_key, st.detour_until = nil, nil, nil
		end
		if st.detour_wp then
			if dist(st.p, st.detour_wp) <= 95 then
				if st.detour_key then
					st.detour_skip = st.detour_skip or {}
					local rec = st.detour_skip[st.detour_key]
					if (not rec) or t >= (rec.until_t or 0) then
						rec = { cnt = 0, until_t = t + 8.0 }
						st.detour_skip[st.detour_key] = rec
					end
					rec.cnt = rec.cnt + 1
					rec.until_t = t + 8.0
				end
				st.detour_wp, st.detour_key, st.detour_until = nil, nil, nil
				st.detour_check_at = nil
			elseif t < (st.detour_until or 0) and safe(st.p, st.detour_wp, avoid_enemies) then
				return st.detour_wp
			else
				st.detour_wp, st.detour_key, st.detour_until = nil, nil, nil
			end
		end
		-- Кэш/троттлинг проверок GridNav, чтобы не дёргать каждый тик
		if st.detour_check_at and t < st.detour_check_at then
			return st.detour_wp or target
		end
		st.detour_check_at = t + 0.35

		local function first_cross(a, b)
			local pts = (dist(a, b) > 160) and path_points(a, b) or nil
			local legs = {}
			if pts and #pts > 0 then
				local prev = a
				for _, pos in ipairs(pts) do
					legs[#legs + 1] = { prev, pos }
					prev = pos
				end
				if dist(prev, b) > 25 then legs[#legs + 1] = { prev, b } end
			else
				legs[1] = { a, b }
			end
			for _, leg in ipairs(legs) do
				local p1, p2 = leg[1], leg[2]
				local best_c, best_d = nil, math.huge
				for _, camp in ipairs(stacker.camps) do
					local sk = st.detour_skip and st.detour_skip[camp.key]
					local bypassed = sk and t < (sk.until_t or 0) and (sk.cnt or 0) >= 2
					if (not bypassed) and (not camp.clear) and (not own_key or camp.key ~= own_key) and (not inside(camp, target, 40)) then
						if crosses(p1, p2, camp, 35) then
							local cd = dist(p1, camp.mid)
							if cd < best_d then best_c, best_d = camp, cd end
						end
					end
				end
				if best_c then return best_c end
			end
			return nil
		end

		local blk = first_cross(st.p, target)
		if not blk then
			st.detour_key, st.detour_wp, st.detour_until = nil, nil, nil
			return target
		end

		if inside(blk, st.p, 0) then
			local m = 145
			local exits = {
				ground(blk.lo.x - m, st.p.y, st.p.z),
				ground(blk.hi.x + m, st.p.y, st.p.z),
				ground(st.p.x, blk.lo.y - m, st.p.z),
				ground(st.p.x, blk.hi.y + m, st.p.z),
			}
			local best, score = nil, math.huge
			for _, ex in ipairs(exits) do
				if safe(st.p, ex, avoid_enemies) and is_trav(st.p, ex) then
					local sc = dist(st.p, ex) * 1.5 + dist(ex, target) * 0.5
					if sc < score then best, score = ex, sc end
				end
			end
			if best then
				st.detour_key, st.detour_wp, st.detour_until = blk.key, best, t + 1.5
				return best
			end
			return target
		end

		local pm = 145
		local cur_d = dist(st.p, target)
		local corners = {
			ground(blk.lo.x - pm, blk.lo.y - pm, st.p.z),
			ground(blk.lo.x - pm, blk.hi.y + pm, st.p.z),
			ground(blk.hi.x + pm, blk.lo.y - pm, st.p.z),
			ground(blk.hi.x + pm, blk.hi.y + pm, st.p.z),
		}
		local best, score = nil, math.huge
		for pass = 1, 2 do
			for _, wp in ipairs(corners) do
				local d_wp_t = dist(wp, target)
				if dist(st.p, wp) > 100 and d_wp_t <= (cur_d + 600) and safe(st.p, wp, avoid_enemies) and (not crosses(st.p, wp, blk, 25)) then
					local ok_path = (pass == 1) and is_trav(st.p, wp) or (path_len(st.p, wp) ~= nil)
					if ok_path then
						local sc = dist(st.p, wp) + d_wp_t
						if not clear_camps(st.p, wp, own_key, 35) then sc = sc + 500 end
						if not crosses(wp, target, blk, 35) then sc = sc - 300 end
						if sc < score then best, score = wp, sc end
					end
				end
			end
			if best then break end
		end
		if best then
			st.detour_key, st.detour_wp, st.detour_until = blk.key, best, t + 3.5
			return best
		end
		st.detour_key, st.detour_wp, st.detour_until = nil, nil, nil
		return target
	end

	local function move(st, dst, l, avoid, force, avoid_camps, own_key)
		if not dst then
			return hold(st, L("chn_stk_st_pause"), false)
		end
		if avoid_camps then
			dst = avoid_camp_detour(st, dst, own_key, avoid)
		end
		if not safe(st.p, dst, avoid) then
			return hold(st, L("chn_stk_st_pause"), false)
		end
		label(st, l)
		local t = stacker.t
		local force_now = (force == true)
		if (not force_now) and (t < st.lock or t - st.sent < (st.job and 0.14 or 0.25)) then return end
		if (not force_now) and st.order == "move" and st.dest then
			local pre_pull = st.job and (not st.job.flee) and (not st.job.shot) and (t < (st.job.minute or 0) - 9.5)
			if pre_pull and t - st.sent < 0.90 and dist(dst, st.dest) < 120 then return end
			if t - st.sent < 0.42 and dist(dst, st.dest) < (st.job and 65 or 240) then return end
			if dist(dst, st.dest) < (st.job and 32 or 95) then
				local elapsed = t - st.sent
				if elapsed < 0.55 then return end
				local left = dist(st.p, st.dest)
				if left < (st.move_left or math.huge) - 35 then
					st.move_left, st.progress = left, t
				end
				if t - (st.progress or t) < 0.55 and dist(dst, st.dest) < 35 then return end
			end
		end
		local tag = (st.job and st.job.flee and "stkdrag" or "stkmov") .. (st.job and st.job.c.number or 0)
		local ok = send_order(st, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, tag, 0.45, force_now or st.order ~= "move")
		if ok then
			st.move_left, st.progress = dist(st.p, dst), t
			st.order, st.dest = "move", dst
		end
	end

	local function hit(st, mob, l)
		local t = stacker.t
		if t < st.ready or t < st.lock or not safe(st.p, mob.p, false) then return false end
		label(st, l)
		local lib = XHelpers and XHelpers.XNPC
		local use_map = false
		if lib and ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE and
			((st.job and (st.job.tries or 0) > 0)
			or (Humanizer and read(Humanizer.IsSafeTarget, mob.u) == false)
			or (core.mm_enabled() and not core.in_server_cam(mob.p))) then
			local radius = read(lib.GetAttackAcquisitionRange, lib, st.u)
			local predicted = radius and read(lib.RGetAutoAttackTarget, lib, st.p, stacker.team, radius, read(N.GetHullRadius, st.u) or 24, nil)
			use_map = same(predicted, mob.u) and st.job and inside(st.job.c, mob.p, 55)
		end
		local ok
		if use_map then
			ok = send_order(st, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, mob.u, mob.p, "stkhit" .. st.job.c.number, 0.35, true)
		else
			ok = send_order(st, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, mob.u, mob.p, "stkhit" .. st.job.c.number, 0.35, true)
		end
		if not ok then return false end
		st.order = "hit"
		st.lock = t + wind(st, mob)
		st.ready = t + max(0.35, (N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, st.u, false)) or 1.4)
		if not st.melee then
			local grace = 0.55
			st.pending = { target = mob.k, at = t, period = st.ready - t, point = anim(st.u), timeout = st.lock + grace }
			st.lock = st.pending.timeout
		else
			st.pending = nil
		end
		return true
	end

	local function scan_camps()
		local t = stacker.t
		if t < stacker.refresh then return end
		stacker.refresh = t + 3
		local cache = stacker.cache
		local previous = cache.camps or {}
		local camps = {}
		local new_map = {}

		local function add_camp(u, managed)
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
				local camp = {
					lo = ground(x1, y1, origin.z),
					hi = ground(x2, y2, origin.z),
					mid = mid,
					spawn = ground(origin.x, origin.y, origin.z),
					key = string.format("%.0f %.0f", mid.x, mid.y),
					clear = false,
					count = 0,
				}
				if managed then
					camp.clear = (u.is_farmed and read(u.is_farmed, u)) or (u.is_farmed_ == true) or false
				elseif Camp then
					camp.clear = (Camp.IsKnownClear and read(Camp.IsKnownClear, u)) or false
					local raw_cnt = Camp.GetKnownStackCount and read(Camp.GetKnownStackCount, u)
					if type(raw_cnt) == "number" then
						camp.count = raw_cnt
						camp.has_count = true
					else
						camp.count = 0
						camp.has_count = false
					end
				end
				camp.epoch = math.floor(t / 60)
				camp.p = inside(camp, camp.spawn, 0) and camp.spawn or mid
				camp.route = route_for(camp)
				camp.corners = { Vector(x1, y1, mid.z), Vector(x1, y2, mid.z), Vector(x2, y2, mid.z), Vector(x2, y1, mid.z) }
				if x2 > x1 and y2 > y1 and not new_map[camp.key] then
					camps[#camps + 1] = camp
					new_map[camp.key] = camp
				end
			end
		end

		local function collect(list, managed)
			for _, u in pairs(list or {}) do
				add_camp(u, managed)
			end
		end

		collect(Camps and read(Camps.GetAll), false)
		local jcm = (_G and _G.JungleCampsManager) or JungleCampsManager
		if #camps < #routes and type(jcm) == "table" then
			collect(jcm.camps, true)
		end
		stacker.has_real_camps = (#camps > 0)
		if #camps == 0 and cfg.FALLBACK_CAMPS then
			for _, fc in ipairs(cfg.FALLBACK_CAMPS) do
				if fc.bmin and fc.bmax then
					add_camp({
						position_ = Vector(fc.x, fc.y, fc.z or 128),
						box = { min = Vector(fc.bmin[1], fc.bmin[2], fc.z or 128), max = Vector(fc.bmax[1], fc.bmax[2], fc.z or 128) },
						is_farmed_ = false,
					}, true)
				end
			end
		end

		for key, camp in pairs(previous) do
			if not new_map[key] then
				if camp.epoch ~= math.floor(t / 60) then camp.clear, camp.count = false, 0 end
				new_map[key] = camp
				camps[#camps + 1] = camp
				stacker.refresh = min(stacker.refresh, t + 0.6)
			end
		end

		if #camps == 0 then stacker.refresh = t + 0.5 end
		table.sort(camps, function(a, b) return a.key < b.key end)
		local used = {}
		cache.ids = cache.ids or {}
		for _, camp in ipairs(camps) do
			camp.slot = nil
			if camp.route and not used[camp.route.index] then
				camp.slot = camp.route.index
				used[camp.slot] = true
			end
			if not camp.slot then
				if not cache.ids[camp.key] then
					cache.next_id = (cache.next_id or #routes) + 1
					cache.ids[camp.key] = cache.next_id
				end
			end
			camp.number = camp.slot or cache.ids[camp.key]
			camp.tag = string.format("#%02d", camp.number)
			local locked = t < ((stacker.camp_lock_until and stacker.camp_lock_until[camp.number]) or 0)
			local has_live = false
			for _, mob in ipairs(stacker.neutrals or {}) do
				if inside(camp, mob.p, 85) then has_live = true; break end
			end
			-- Не сбрасываем счётчик и clear, если в лагере реально видны нейтралы
			if camp.clear and has_live then camp.clear = false end
			local c_packs = camp_packs(camp)
			if camp.clear then
				stacker.camp_stacks[camp.number] = 0
				if stacker.camp_lock_until then stacker.camp_lock_until[camp.number] = nil end
				if stacker.camp_fails then stacker.camp_fails[camp.key] = nil end
			elseif c_packs > 0 then
				if locked then
					stacker.camp_stacks[camp.number] = max(stacker.camp_stacks[camp.number] or 0, c_packs)
				else
					stacker.camp_stacks[camp.number] = c_packs
				end
			elseif has_live then
				if (stacker.camp_stacks[camp.number] or 0) < 1 then
					stacker.camp_stacks[camp.number] = 1
				end
			elseif stacker.camp_stacks[camp.number] == nil then
				stacker.camp_stacks[camp.number] = 0
			end
		end
		table.sort(camps, function(a, b) return a.number < b.number end)
		stacker.camps = camps
		cache.camps = new_map
		if stacker.apply_side_defaults then stacker.apply_side_defaults(false) end
	end

	local function get_mob(camp, pos)
		local best, d = nil, math.huge
		for _, mob in ipairs(stacker.neutrals) do
			if inside(camp, mob.p, 85) then
				local delta = dist(pos, mob.p)
				if delta < d then best, d = mob, delta end
			end
		end
		return best, d
	end

	local function scan_env(stack_list, force_ids)
		local t = stacker.t
		local cache = stacker.cache
		local team = stacker.team
		local foes, towers, neutrals = {}, {}, {}
		local new_hist = {}
		local live = {}

		if not cache.blockers then
			cache.blockers = {}
			for _, key in ipairs({ "ROOTED", "STUNNED", "DISARMED", "COMMAND_RESTRICTED", "IGNORING_MOVE_AND_ATTACK_ORDERS", "IGNORING_MOVE_ORDERS", "OUT_OF_GAME" }) do
				local st = Enum.ModifierState and Enum.ModifierState["MODIFIER_STATE_" .. key]
				if st then cache.blockers[#cache.blockers + 1] = st end
			end
		end

		local units = {}
		for _, u in ipairs(stack_list or {}) do
			if core.alive_npc(u) then
				local key = id_fn(u)
				local name = (read(N.GetUnitName, u) or ""):lower()
				local st = stacker.states[key]
				if not st or st.name ~= name then
					st = { k = key, name = name, sent = -5, ready = -1, lock = -1, flee_sent = false, camp_fails = {}, skip_camps = {} }
				else
					st.camp_fails = st.camp_fails or {}
					st.skip_camps = st.skip_camps or {}
				end
				st.u = u
				st.p = pos_fn(u)
				st.melee = not (read(N.IsRanged, u) == true)
				local speed = read(N.GetMoveSpeed, u) or 0
				st.speed = speed > 0 and speed or 300
				local reach = atk_reach(u)
				st.r = reach > 0 and reach or (st.melee and 130 or 450)
				st.life = E.GetHealth(u) / max(1, E.GetMaxHealth(u) or 1)
				st.ttl = math.huge
				if force_ids and force_ids[key] then st.force_move = true end
				local hp_lim = (st.job and (st.job.shot or st.job.flee)) and 0.08 or (st.melee and 0.22 or 0.16)
				st.reason = (st.life < hp_lim and L("chn_stk_st_low_hp")) or (unavailable(u) and L("chn_stk_st_cc")) or nil
				st.free = not st.reason
				live[key] = st
				units[#units + 1] = st
			end
		end

		for key, old in pairs(stacker.states) do
			if not live[key] then discard(old) end
		end
		stacker.states = live
		table.sort(units, function(a, b) return a.k < b.k end)

		local sec = t % 60
		local fresh = not cache.entities or t >= (cache.scan_at or -100) or not E.Get
		if fresh then
			cache.scan_at = t + (sec >= 44 and 0.18 or 0.40)
			cache.entities = {}
			local function add(u)
				if not u or not E.IsEntity(u) then return end
				local key = read(id_fn, u)
				if not key or cache.entities[key] or not read(E.IsAlive, u) then return end
				local side = read(E.GetTeamNum, u)
				if side == team or read(E.IsDormant, u) then return end
				if not (read(N.IsTower, u) or read(E.IsHero, u) or side == 4 or read(N.IsNeutral, u)) then return end
				cache.entities[key] = u
			end
			for _, u in pairs(read(NPCs.GetAll) or {}) do
				add(u)
			end
			if E.Get then
				for key in pairs(stacker.history) do
					local u = read(E.Get, key)
					if u and E.IsEntity(u) and not cache.entities[key] and read(E.IsAlive, u) and not read(E.IsDormant, u)
						and read(N.IsVisible, u) and read(E.GetTeamNum, u) ~= team then
						cache.entities[key] = u
					end
				end
			end
			local jcm = (_G and _G.JungleCampsManager) or JungleCampsManager
			if type(jcm) == "table" and type(jcm.camps) == "table" then
				for _, managed in pairs(jcm.camps) do
					for _, entry in pairs(managed.creeps_alive or {}) do
						local u = entry.ref
						local key = u and E.IsEntity(u) and read(id_fn, u)
						if key and not cache.entities[key] and read(E.IsAlive, u) and not read(E.IsDormant, u)
							and read(N.IsVisible, u) then
							cache.entities[key] = u
						end
					end
				end
			end
		end

		local function inspect(key, handle)
			local u = handle
			if E.Get then
				local cur = read(E.Get, key)
				if cur then u = cur end
			end
			if not u or not E.IsEntity(u) then cache.entities[key] = nil; return end
			if not read(E.IsAlive, u) or read(E.IsDormant, u) then return end
			local side = read(E.GetTeamNum, u)
			if side == team then return end
			if read(N.IsTower, u) then
				towers[#towers + 1] = { p = pos_fn(u), r = max(810, range(u) + 115) }
			elseif read(N.IsVisible, u) and not read(N.IsWaitingToSpawn, u) then
				local mob = { u = u, k = key, p = pos_fn(u), hp = read(E.GetHealth, u) or 0 }
				if read(E.IsHero, u) then
					foes[#foes + 1] = mob
				elseif (side == 4 or read(N.IsNeutral, u)) and not read(N.IsBoss, u)
					and (read(N.IsCreep, u) or (read(N.GetUnitName, u) or ""):find("npc_dota_neutral_", 1, true)) then
					neutrals[#neutrals + 1] = mob
					new_hist[key] = mob
				end
			end
		end

		for key, u in pairs(cache.entities or {}) do
			inspect(key, u)
		end

		if fresh and E.GetUnitsInRadius and Enum.TeamType and Enum.TeamType.TEAM_ENEMY then
			for _, st in ipairs(units) do
				if st.job and dist(st.p, st.job.c.p) < 1450 then
					local nearby = read(E.GetUnitsInRadius, st.u, 1550, Enum.TeamType.TEAM_ENEMY, false, true)
					for _, mob in pairs(nearby or {}) do
						local key = read(id_fn, mob)
						if key and not cache.entities[key] and read(E.GetTeamNum, mob) ~= team then
							cache.entities[key] = mob
							inspect(key, mob)
						end
					end
				end
			end
		end

		stacker.foes, stacker.towers, stacker.neutrals, stacker.history = foes, towers, neutrals, new_hist
		return units
	end

	local function timing_key(st, camp, next_st)
		local tier = (next_st and next_st >= 5) and "high"
			or (next_st == 4 and "mid")
			or (next_st == 3 and "x3")
			or "x2"
		return camp.key .. (st.melee and "/melee/" or "/ranged/") .. tier
	end

	local function attack_slows(unit, target)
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

	local function slow_at(effects, elapsed)
		if not effects then return nil end
		local adjusted = {}
		for i, e in ipairs(effects) do adjusted[i] = { e[1], e[2], (e[3] or 0) - elapsed } end
		return adjusted
	end

	local function calculate_camp(camp, wait, goals, speed, turn, reach, sight, pack, data, slows, map)
		local grid, guards = XHelpers.XGridNav, XHelpers.XNeutralCamps
		local kind = guards:GetCampPullType(camp.spawn)
		if kind == nil then return nil end
		local leash = guards.GetPullTypeMaxDistance(kind)
		if not leash or leash <= 0 then return nil end
		local origin = data[pack[1].ref].origin
		local direction = wait:DirectionTo(origin)
		local gap = max(min(reach, sight, origin:Distance2D(wait)), guards.AggroDistance + 32)
		local path_out = GridNav.BuildPath(origin:Extrapolate(direction, -gap), wait, false, map)
		local tracks = {}
		local min_delay, max_delay = math.huge, 0
		for i, entry in ipairs(pack) do
			local u = data[entry.ref]
			local delay = 0
			local period = u.attack_time + u.attack_backswing_time
			if gap <= u.attack_range and period > 0 then
				local span = grid:GetTravelTime(grid:CutPath(path_out, u.attack_range), direction * speed, turn)
				delay = math.ceil(span / period) * period
			end
			min_delay, max_delay = min(min_delay, delay), max(max_delay, delay)
			tracks[i] = { time = 0, p = u.origin, dir = u.forward_direction, path = {}, effects = (i == 1) and slows or nil }
		end
		for _, goal in ipairs(goals) do
			local requests = {}
			for i, entry in ipairs(pack) do
				local u, tr = data[entry.ref], tracks[i]
				local route = grid:BuildPathForNPC(entry.ref, goal, map, tr.p)
				local length = max(0, leash - u.origin:Distance2D(tr.p))
				requests[i] = { grid:CutPath(route, length), tr.dir * u.movespeed, u.turn_rate,
					u.collision_size, max(0, guards.GuardLossAggroDelay - tr.time), slow_at(tr.effects, tr.time) }
			end
			local solved = grid:GetTravelTimes(table.unpack(requests))
			if #solved ~= #pack then return { can_stack = false } end
			for i, leg in ipairs(solved) do
				local tr = tracks[i]
				tr.time, tr.p, tr.dir = tr.time + leg.travel_time, leg.reached_point, leg.reached_direction
				if #requests[i][1] > 0 then
					local segment = grid:CutPath(requests[i][1], leg.traveled_distance)
					for _, pos in ipairs(segment) do tr.path[#tr.path + 1] = pos end
					tr.path[#tr.path + 1] = tr.p
				end
			end
		end
		local exits = {}
		local chase_min, chase_max, return_min, clearance = math.huge, 0, math.huge, math.huge
		for i, entry in ipairs(pack) do
			local tr, u = tracks[i], data[entry.ref]
			local pos = XHelpers.xmath.polyline_box_intersection(camp.lo, camp.hi, tr.path)
			if not pos then return { can_stack = false } end
			pos = World.GetGroundPosition(pos)
			local d = u.origin:Distance2D(pos)
			local outside = u.origin:Extend2D(pos, d + 2 * u.hull_size)
			local back = u.origin:Extend2D(pos, d + u.hull_size)
			exits[i] = { grid:BuildPathForNPC(entry.ref, outside, map), u.forward_direction * u.movespeed,
				u.turn_rate, u.collision_size, -1, tr.effects }
			local route = GridNav.BuildPath(tr.p, back, false, map)
			local length = GridNav.GetPathLength(route)
			local duration = grid:GetTravelTime(route, tr.dir * u.movespeed, u.turn_rate, slow_at(tr.effects, tr.time))
			if length <= 0 or duration <= 0 then return { can_stack = false } end
			clearance, return_min = min(clearance, length), min(return_min, duration)
			chase_min, chase_max = min(chase_min, tr.time), max(chase_max, tr.time)
		end
		local times = grid:GetTravelTimes(table.unpack(exits))
		if #times ~= #pack then return { can_stack = false } end
		local exit_max = 0
		for _, entry in ipairs(times) do exit_max = max(exit_max, entry.travel_time) end
		local room = 1.5 * XHelpers.XNPC.HullSize.DOTA_HULL_SIZE_HERO * #pack
		local ok = finite(exit_max) and finite(chase_min) and finite(chase_max) and finite(return_min)
			and exit_max < chase_max + return_min and clearance > room
		return {
			can_stack = ok,
			stack_min = 60 - chase_min - return_min,
			stack_max = 60 - exit_max,
			neutrals_attack_before_move_time_min = min_delay,
			neutrals_attack_before_move_time_max = max_delay,
		}
	end

	local function run_calculation(st, job, pack, map)
		local lib, guards = XHelpers.XNPC, XHelpers.XNeutralCamps
		local stats_by_handle = {}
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
			stats_by_handle[u] = {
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
			return dist(stats_by_handle[a.ref].origin, job.wait) < dist(stats_by_handle[b.ref].origin, job.wait)
		end)
		local points = job.via and { job.via, job.out } or { job.out }
		local sight = (lib.GetCurrentVisionRange and read(lib.GetCurrentVisionRange, lib, st.u))
			or read(N.GetCurrentVisionRange, st.u) or 800
		return calculate_camp(job.c, job.wait, points, st.speed, read(N.GetTurnRate, st.u) or 0.6, st.r,
			sight, pack, stats_by_handle, attack_slows(st.u, pack[1].ref), map)
	end

	local function reference_window(st, job)
		local t = stacker.t
		if not XHelpers or not XHelpers.XNPC or not XHelpers.XGridNav or not XHelpers.XNeutralCamps
			or not XHelpers.xmath or not GridNav or not GridNav.CreateNpcMap or not GridNav.ReleaseNpcMap
			or (stacker.cache.retry_solver or 0) > t then return nil end
		local guards = XHelpers.XNeutralCamps
		if not guards.GetCampPullType or not guards.GetPullTypeMaxDistance then
			stacker.cache.retry_solver = math.huge
			return nil
		end
		local pack, ignore = {}, { st.u, stacker.hero }
		for _, mob in ipairs(stacker.neutrals) do
			if inside(job.c, mob.p, 35) then
				pack[#pack + 1] = { ref = mob.u }
				ignore[#ignore + 1] = mob.u
			end
		end
		if #pack == 0 then return nil end
		local map = read(GridNav.CreateNpcMap, ignore, true)
		if not map then return nil end
		local res = run_calculation(st, job, pack, map)
		GridNav.ReleaseNpcMap(map)
		if not res then
			stacker.cache.retry_solver = t + 15
			return nil
		end
		if res and res.can_stack == false then return false end
		if res and finite(res.stack_min) and finite(res.stack_max) and res.stack_min < res.stack_max
			and res.stack_min > 35 and res.stack_max < 60 then
			return job.minute - 60 + res.stack_min - res.neutrals_attack_before_move_time_min,
				job.minute - 60 + res.stack_max - res.neutrals_attack_before_move_time_max
		end
		return nil
	end

	local function window(st, job, force)
		local t = stacker.t
		if not force and job.calc_at and t < job.calc_at then return job.impact end
		local camp = job.c
		local back, exit, n = math.huge, 0, 0
		local pack_n, has_ranged_mob, has_slow_mob = 0, false, false
		for _, mob in ipairs(stacker.neutrals) do
			if inside(camp, mob.p, 35) then
				pack_n = pack_n + 1
				if read(N.IsRanged, mob.u) or atk_reach(mob.u) > 220 then has_ranged_mob = true end
				local nm = (read(N.GetUnitName, mob.u) or ""):lower()
				if nm:find("ghost", 1, true) or nm:find("frost", 1, true) or nm:find("ice_shaman", 1, true) or nm:find("chill", 1, true) then
					has_slow_mob = true
				end
			end
		end
		local c_packs_pre = camp_packs(camp)
		local pre_cur = (c_packs_pre > 0) and max(c_packs_pre, (t < ((stacker.camp_lock_until and stacker.camp_lock_until[camp.number]) or 0)) and camp_stacks(camp) or 0)
			or max(1, camp_stacks(camp))
		local pre_next = min(6, pre_cur + 1)
		job.profile = timing_key(st, camp, pre_next)
		local lower, upper = reference_window(st, job)
		if lower == false then return nil end
		if lower then
			back, exit, n = job.minute - lower, job.minute - upper, max(1, pack_n)
		else
			for _, mob in ipairs(stacker.neutrals) do
				if inside(camp, mob.p, 35) then
					local hull = (N.GetHullRadius and read(N.GetHullRadius, mob.u)) or 24
					local edge, len = travel(camp, mob.p, job.via or job.out, 2 * hull)
					if job.via then
						local tail = walk(job.via, job.out, camp.key, 75)
						if not tail or not edge then return nil end
						len = len + tail
					end
					if not edge and job.pin_out then
						-- Запасной восточный выход для кемпа #25
						local dst = job.via or job.out
						local dx, dy = dst.x - mob.p.x, dst.y - mob.p.y
						local pad = 2 * hull
						local function cut(x, d, lo, hi)
							if abs(d) < 0.001 then return math.huge end
							return ((d > 0 and hi + pad or lo - pad) - x) / d
						end
						local f = min(1, max(0, min(cut(mob.p.x, dx, camp.lo.x, camp.hi.x), cut(mob.p.y, dy, camp.lo.y, camp.hi.y))))
						local tot_d = max(1, dist(mob.p, dst))
						edge, len = max(1, tot_d * f), tot_d
					end
					if not edge then return nil end
					n = n + 1
					local speed = read(N.GetMoveSpeed, mob.u) or 0
					if speed <= 0 then speed = 300 end
					local route = atk_reach(mob.u)
					local attack_delay = 0
					local gap = min(st.r, dist(job.wait, mob.p))
					if route >= max(280, gap) and read(N.IsRanged, mob.u) then
						local cycle = (N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, mob.u, false)) or 1.3
						local swing = anim(mob.u)
						local lib = XHelpers and XHelpers.XNPC
						local tail = read(N.GetAttackBackswingTime, mob.u) or (lib and read(lib.GetAttackBackswingTime, lib, mob.u))
						attack_delay = min(1.7, max(swing, (tail and (swing + tail)) or cycle or 1.3))
					end
					local turn = min(0.4, (N.GetTimeToFacePosition and read(N.GetTimeToFacePosition, mob.u, job.out)) or 0.12)
					local guard = XHelpers and XHelpers.XNeutralCamps
					local loss = guard and guard.GuardLossAggroDelay
					if type(loss) ~= "number" or loss <= 0 then loss = 5 end
					local furthest = min(len - max(0, route - 50), loss * speed)
					if furthest < edge + 1.5 * hull then return nil end
					local chase = min(loss, furthest / speed)
					local return_time = max(loss, chase + attack_delay) + (furthest - edge) / speed + turn
					back = min(back, return_time)
					exit = max(exit, edge / speed + turn + attack_delay)
				end
			end
		end
		if n == 0 then
			job.impact, job.latest, job.calc_at = job.minute - 5.2, job.minute - 3.3, t + 0.21
			job.earliest = job.minute - 7.0
			job.known = false
			return job.impact
		end
		local locked_c = t < ((stacker.camp_lock_until and stacker.camp_lock_until[camp.number]) or 0)
		local c_packs = camp_packs(camp)
		if c_packs > 0 then
			stacker.camp_stacks[camp.number] = locked_c and max(stacker.camp_stacks[camp.number] or 0, c_packs) or c_packs
		elseif pack_n > 0 and (stacker.camp_stacks[camp.number] or 0) < 1 then
			stacker.camp_stacks[camp.number] = 1
		end
		-- Считаем по подтверждённым стакам, чтобы одна пачка из 4 мобов не завышала x2 и не мигала
		local est_cur = (c_packs > 0) and (locked_c and max(c_packs, camp_stacks(camp)) or c_packs)
			or max(1, camp_stacks(camp))
		-- Если GetKnownStackCount молчит или устарел, по числу реально видимых мобов корректируем только тайминг
		if pack_n >= 8 and est_cur < 3 then est_cur = 3
		elseif pack_n >= 6 and est_cur < 2 then est_cur = 2
		elseif not locked_c and c_packs >= 2 and pack_n >= 1 and pack_n <= 4 and dist(st.p, camp.p) <= 950 then est_cur = 1 end
		local next_st = min(6, est_cur + 1)
		job.next_st = next_st
		job.profile = timing_key(st, camp, next_st)
		local wide_box = (max(camp.hi.x - camp.lo.x, camp.hi.y - camp.lo.y) >= 900)
		local use_classic = (ui.stk_mode and ui.stk_mode:Get() == 1)
		job.solver = (lower and "XGridNav" or "GridNav") .. " x" .. next_st .. (use_classic and " [cls]" or " [auto]")
		local earliest = job.minute - back
		local latest = job.minute - exit - 0.18 - max(0, n - 3) * 0.08 - min(0.28, ping() + 0.04)
		local reaction = st.melee and 0.18 or 0
		local lo, hi = earliest - reaction, latest - reaction
		if hi <= lo + 0.12 then return nil end
		local user_offset = (ui.stk_offset and ui.stk_offset:Get()) or 0
		local aim
		if use_classic then
			local sec = (next_st == 2) and 54.40
				or (next_st == 3 and 53.60)
				or (next_st == 4 and 52.90)
				or (next_st == 5 and 52.20)
				or 51.60
			if has_ranged_mob then sec = sec - 0.35 end
			if has_slow_mob then sec = sec - 0.20 end
			sec = max(51.0, min(54.8, sec))
			aim = max(lo + 0.45, (job.minute - 60) + sec)
		else
			local w_table = {
				[2] = wide_box and 0.34 or 0.38,
				[3] = wide_box and 0.30 or 0.34,
				[4] = wide_box and 0.25 or 0.29,
				[5] = wide_box and 0.21 or 0.25,
				[6] = 0.19,
			}
			local weight = w_table[next_st] or 0.30
			local mob_shift = (has_ranged_mob and 0.20 or 0) + (has_slow_mob and 0.15 or 0)
			aim = lo + (hi - lo) * weight
			-- Нижний порог от раннего пула; дальнобойные/медленные не прижимаем ближе lo+0.45
			local min_lead = (next_st == 4 and 0.85) or (next_st == 5 and 0.70) or (next_st >= 6 and 0.60) or 1.00
			local floor_sec = (next_st >= 6 and 51.10)
				or (next_st == 5 and (wide_box and 51.40 or 51.70))
				or (next_st == 4 and (wide_box and 51.85 or 52.15))
				or (next_st == 3 and (wide_box and 52.40 or 52.70))
				or (wide_box and 53.10 or 53.40)
			local min_aim = max(lo + min_lead, (job.minute - 60) + floor_sec)
			if aim < min_aim then aim = min_aim end
			aim = max(lo + 0.45, aim - mob_shift)
			-- Потолок применяем до bias, чтобы автообучение могло сдвинуть re-entry кемпы позже
			local max_tbl = {
				[2] = (camp.slot == 25) and 54.25 or 54.40,
				[3] = (camp.slot == 25) and 53.60 or 53.75,
				[4] = (camp.slot == 25) and 53.00 or 53.15,
				[5] = (camp.slot == 25) and 52.40 or 52.55,
				[6] = 52.00,
			}
			local max_sec = max_tbl[next_st] or 53.75
			local max_aim = (job.minute - 60) + max_sec
			if aim > max_aim then aim = max_aim end
			if aim < lo + 0.45 then aim = lo + 0.45 end
		end
		local bias = ((not ui.stk_auto_learn or ui.stk_auto_learn:Get()) and stacker.cache.tuning and stacker.cache.tuning[job.profile]) or 0
		local camp_offset = (camp.slot == 25) and -0.02
			or ((camp.slot == 19) and -0.15
			or ((camp.slot == 9 and next_st >= 4) and 0.45 or 0))
		local tuned = aim + bias + camp_offset
		job.earliest, job.latest = lo, hi
		job.dbg_lo, job.dbg_hi, job.dbg_bias = lo, hi, bias
		job.dbg_mode = use_classic and "cls" or "auto"
		job.dbg_fix = job.fixed ~= nil and 1 or 0
		job.impact = max(lo + 0.12, min(hi - 0.12, job.fixed or (tuned + user_offset)))
		job.calc_at, job.known = t + 0.48, true
		return job.impact
	end

	local function reference(st, camp, minute, first)
		local route = camp.route
		if not route then return nil end
		local out = ground(route[5], route[6], camp.mid.z)
		if route.index == 25 then
			-- Фиксированный восточный выход кемпа #25
			if inside(camp, out, 150) then
				return nil
			end
			for i = first, 7, 4 do
				local wait = ground(route[i], route[i + 1], camp.mid.z)
				local len = path_len(st.p, wait) or dist(st.p, wait)
				local reach = dist(wait, camp.p)
				local eta = stacker.t + len / st.speed + max(0, reach - st.r) / st.speed + flight(st, min(reach, st.r)) + 0.35
				if eta <= minute - 3.2 and safe(wait, out, true) then
					return { c = camp, wait = wait, out = out, minute = minute, preset = i, length = len, pin_out = true }
				end
			end
			return nil
		end
		if inside(camp, out, 150) or not clear_camps(camp.p, out, camp.key, 115) then return nil end
		for i = first, 7, 4 do
			local wait = ground(route[i], route[i + 1], camp.mid.z)
			local len = path_len(st.p, wait)
			if len and clear_camps(wait, wait, camp.key, 95) and walk(wait, out, camp.key, 115)
				and walk(camp.p, out, camp.key, 95) then
				local reach = dist(wait, camp.p)
				if stacker.t + len / st.speed + max(0, reach - st.r) / st.speed + flight(st, min(reach, st.r)) + 0.35 <= minute - 3.2 then
					return { c = camp, wait = wait, out = out, minute = minute, preset = i, length = len }
				end
			end
		end
		return nil
	end

	local function evaluate_route(st, camp, best)
		local t = stacker.t
		local len = best.length
		local pull = window(st, best, true)
		if not pull then return nil, best.preset end
		local creep = get_mob(camp, best.wait)
		local reach = dist(best.wait, creep and creep.p or camp.p)
		local point = anim(st.u) + ping() + 0.15
		best.impact = pull
		best.start = pull - max(0, reach - st.r) / st.speed - point - 0.12 - flight(st, min(st.r, reach))
		best.last_progress = t
		best.left = len
		best.tag = camp.tag
		local eta = t + len / st.speed + max(0, reach - st.r + 25) / st.speed + point + flight(st, min(st.r, reach))
		if eta > best.latest - 0.09 then return nil, best.preset end
		best.slack = best.latest - eta
		return best
	end

	local function candidate(st, camp, minute, first)
		local best = reference(st, camp, minute, first)
		if best then return evaluate_route(st, camp, best) end
		local options = {}
		local home = stacker.home or core.fountain(stacker.team)
		for i = 0, 11 do
			local a = i * math.pi / 6
			local x, y = math.cos(a), math.sin(a)
			local edge = min((camp.hi.x - camp.lo.x) / max(0.001, 2 * abs(x)), (camp.hi.y - camp.lo.y) / max(0.001, 2 * abs(y)))
			local function at(rad) return ground(camp.mid.x + x * rad, camp.mid.y + y * rad, camp.mid.z) end
			local wait = at(edge + 140)
			if corridor(camp.p, wait, camp.key, 145) then
				for _, extra in ipairs({ 940, 760, 610, 485 }) do
					local out = at(edge + extra)
					if corridor(wait, out, camp.key, 145) and clear_camps(camp.p, out, camp.key, 145) then
						local value = dist(st.p, wait) + edge * 1.6 + dist(home, out) * 0.1 + (940 - extra) * 1.8
						for _, mob in ipairs(stacker.neutrals) do
							if inside(camp, mob.p, 60) and not clear_camps(mob.p, out, camp.key, 145) then
								value = math.huge
								break
							end
						end
						if value < math.huge then
							options[#options + 1] = { c = camp, wait = wait, out = out, minute = minute, cost = value, ray = i }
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
			option.length = path_len(st.p, option.wait)
			if option.length then
				local job = evaluate_route(st, camp, option)
				if job then return job end
			end
		end
		return nil
	end

	local function plan(st, camp, minute)
		local first = 3
		repeat
			local job, rejected = candidate(st, camp, minute, first)
			if job or not rejected then return job end
			first = rejected + 4
		until first > 11
		return nil
	end

	local function in_reach(pos, camp, speed, range_hint, seconds)
		local d = dist(pos, camp.p)
		return d <= 9000 and max(0, d - range_hint - 240) / max(1, speed) < seconds
	end

	local function try_pair(st, one, two, route, index)
		local camp = one.c
		local wait = ground(route[index], route[index + 1], camp.p.z)
		local out = ground(route[5], route[6], camp.p.z)
		local a, da = get_mob(camp, wait)
		local b, db = get_mob(two, wait)
		if not a or not b or da > st.r - 15 or inside(camp, out, 150) or inside(two, out, 150) then return nil end
		local dst = step(wait, b.p, max(0, db - st.r + 35))
		if not clear_camps(wait, dst, camp.key, 80) or inside(camp, dst, 80) or not walk(dst, out, two.key, 85)
			or not clear_camps(dst, out, two.key, 85) or not safe(wait, out, true) then return nil end
		local between = walk(wait, dst, camp.key, 75)
		local length = path_len(st.p, wait)
		if not between or not length then return nil end
		local job = { c = camp, minute = one.minute, wait = wait, out = out, length = length, via = dst }
		local key = { c = two, minute = one.minute, wait = dst, out = out, length = between }
		if not evaluate_route(st, camp, job) or not evaluate_route(st, two, key) or not job.known or not key.known
			or job.latest - job.earliest < 0.5 or key.latest - key.earliest < 0.5 then return nil end
		local first_lead = wind(st, a) + flight(st, da)
		local next_lead = wind(st, b) + flight(st, dist(dst, b.p))
		local interval = max((N.GetSecondsPerAttack and read(N.GetSecondsPerAttack, st.u, false)) or 1.4,
			wind(st, a) + between / st.speed + 0.15) + 0.15
		local end_at = key.latest - next_lead - 0.16
		local start_at = max(job.earliest - first_lead + 0.25, stacker.t + length / st.speed + 0.15)
		local last_at = min(job.latest - first_lead - 0.15, end_at - interval)
		if last_at < start_at then return nil end
		local hit_at = max(start_at, min(job.impact - first_lead, last_at))
		job.impact = hit_at + first_lead
		key.impact = min(key.latest - 0.14, max(key.impact, hit_at + interval + next_lead))
		job.fixed, key.fixed = job.impact, key.impact
		job.start, key.start = hit_at - 0.16, key.impact - next_lead - 0.16
		job.initial, key.initial = camp.count, two.count
		job.depart, job.second, job.tag = stacker.t, key, camp.tag .. " + " .. two.tag
		return job
	end

	local function upgrade_pairs(minute)
		if ui.stk_double and not ui.stk_double:Get() then return end
		local slots = {}
		for _, camp in ipairs(stacker.camps) do
			if camp.slot then slots[camp.slot] = camp end
		end
		for _, route in ipairs(camp_pairs) do
			local camp, two = slots[route[1]], slots[route[2]]
			local st = camp and stacker.states[stacker.booked[camp.key]]
			local job = st and st.job
			if job and job.minute == minute and job.c == camp and not job.pin_out and not job.second and not job.previous
				and not job.sent_at and not st.melee and two and not camp_full(two) and not stacker.booked[two.key]
				and (stacker.skip[two.key] or 0) <= stacker.t and (not st.skip_camps or (st.skip_camps[two.key] or 0) <= stacker.t)
				and not near(two.p, stacker.foes, 850) and dist(st.p, two.p) <= 3000 then
				local pair = try_pair(st, job, two, route, 3)
				if not pair and route[7] then pair = try_pair(st, job, two, route, 7) end
				if pair then
					st.job = pair
					stacker.booked[two.key] = st.k
				end
			end
		end
	end

	local function schedule(units)
		local t = stacker.t
		local booked = {}
		stacker.booked = booked
		local sec = t % 60
		local minute = math.max(120, (math.floor(t / 60) + 1) * 60)
		local cache = stacker.cache

		for _, st in ipairs(units) do
			local job = st.job
			if job then
				local camp = cache.camps[job.c.key]
				if camp then job.c = camp end
				local ret_delay = job.strike and ((ui.stk_return_delay and ui.stk_return_delay:Get()) or 4.5) or 0.5
				if t >= job.minute + ret_delay or not st.free then
					release(st)
				elseif not camp then
					release(st)
					if job.sent_at then hold(st, L("chn_stk_st_cancel"), false) end
				elseif not job.shot and not job.flee and stacker.camp_mode and (stacker.camp_mode[camp.key] == "skip" or stacker.camp_mode[camp.key] == "block") then
					release(st)
					if job.sent_at then hold(st, L("chn_stk_st_cancel"), false) end
				elseif not job.shot and not job.flee and (near(camp.p, stacker.foes, 780) or not safe(st.p, job.wait, true)) then
					release(st, 1)
					if job.sent_at then hold(st, L("chn_stk_st_pause"), false) end
				else
					booked[camp.key] = st.k
					if job.previous then booked[job.previous] = st.k end
					if job.second then
						local other = cache.camps[job.second.c.key]
						local other_m = other and (stacker.camp_mode and stacker.camp_mode[other.key]) or "stack"
						if other and other_m == "stack" and not near(other.p, stacker.foes, 850) and (not other.clear or get_mob(other, other.p)) then
							job.second.c, booked[other.key] = other, st.k
						else
							job.second, job.fixed, job.via, job.tag, job.calc_at = nil, nil, nil, camp.tag, nil
						end
					end
				end
			end
		end

		if sec > 55.5 or t < stacker.brain_tick then
			if sec > 55.5 and #units > 0 and t >= (stacker.diag_at or 0) then
				local idle_n = 0
				for _, st in ipairs(units) do if st.free and not st.job then idle_n = idle_n + 1 end end
				if idle_n > 0 then
					stacker.diag_at = t + 4
					core.log(string.format("[STK] wait_sec=%.1f idle=%d camps=%d", sec, idle_n, #(stacker.camps or {})))
				end
			end
			return
		end
		stacker.brain_tick = t + (sec < 43 and 0.45 or 0.18)

		local sticky_on = (not ui.stk_sticky) or ui.stk_sticky:Get()
		local cap = max_stacks()
		local pool, visible = {}, {}
		local d_free, d_mode, d_full, d_skip, d_reach, d_foe, d_clear, d_plan = 0, 0, 0, 0, 0, 0, 0, 0
		for _, st in ipairs(units) do
			if st.free and not st.job then
				d_free = d_free + 1
				local row = { s = st, choices = {} }
				local fallback = {}
				local clear_fallback = {}
				st.search = L("chn_stk_st_out_of_range")
				local full_seen = false
				for _, camp in ipairs(stacker.camps) do
					local d = dist(st.p, camp.p)
					local cmode = (stacker.camp_mode and stacker.camp_mode[camp.key]) or "stack"
					if cmode == "skip" or cmode == "block" then
						d_mode = d_mode + 1
						if st.sticky_camp == camp.key then st.sticky_camp = nil end
					elseif camp_full(camp) then
						d_full = d_full + 1
						if st.sticky_camp == camp.key then st.sticky_camp = nil end
						if d <= 9000 then full_seen = true end
					else
						local skip_unit = st.skip_camps and (st.skip_camps[camp.key] or 0) > t
						local skip_camp = (stacker.skip[camp.key] or 0) > t
						if (skip_unit or skip_camp) and st.sticky_camp == camp.key then st.sticky_camp = nil end
						if not booked[camp.key] and d <= 9000 and #row.choices == 0 then
							st.search = near(camp.p, stacker.foes, 850) and L("chn_stk_st_enemy_near") or camp.clear and L("chn_stk_st_camp_empty") or skip_camp and L("chn_stk_st_skip_2f") or L("chn_stk_st_no_path_time")
						end
						if booked[camp.key] or skip_camp then
							d_skip = d_skip + 1
						elseif not in_reach(st.p, camp, st.speed, st.r, max(4.5, 57 - sec)) then
							d_reach = d_reach + 1
						elseif near(camp.p, stacker.foes, 850) or not safe(st.p, camp.p, true) then
							d_foe = d_foe + 1
						else
							if visible[camp.key] == nil then visible[camp.key] = get_mob(camp, camp.p) or false end
							if not camp.clear or visible[camp.key] then
								local cost = d / st.speed + (visible[camp.key] and -1 or 0)
								if sticky_on and st.sticky_camp == camp.key then cost = cost - 100 end
								if camp.route then
									local wait = { x = camp.route[3], y = camp.route[4] }
									cost = cost + 0.6 * (dist(st.p, wait) - d) / st.speed + max(0, dist(wait, camp.p) - st.r) / st.speed
								end
								if skip_unit then
									if camp.key ~= st.last_failed_camp then
										fallback[#fallback + 1] = { c = camp, cost = cost + 500 }
									end
								else
									row.choices[#row.choices + 1] = { c = camp, cost = cost }
								end
							else
								d_clear = d_clear + 1
								if not skip_unit then
									local cost = d / st.speed
									if sticky_on and st.sticky_camp == camp.key then cost = cost - 100 end
									clear_fallback[#clear_fallback + 1] = { c = camp, cost = cost + 1000, clear_pick = true }
								end
							end
						end
					end
				end
				if #row.choices == 0 and #fallback > 0 then
					row.choices = fallback
				elseif #row.choices == 0 and #clear_fallback > 0 and sec < 52 then
					-- Если все кемпы помечены пустыми (демо или устаревший IsKnownClear), ждём снаружи ближайшего
					row.choices = clear_fallback
				end
				if #row.choices == 0 and full_seen then
					st.search = string.format(L("chn_stk_st_camps_fmt"), cap, cap)
				end
				if #row.choices > 0 then
					st.search = L("chn_stk_st_no_path_time")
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

		local owner = {}
		local budget = 4
		local function match(row, seen)
			if seen[row] then return false end
			seen[row] = true
			for pass = 1, 2 do
				for _, choice in ipairs(row.choices) do
					local key = choice.c.key
					local prior = owner[key]
					if (pass == 1 and not prior) or (pass == 2 and prior and not seen[prior]) then
						local edge = row.s.k .. "/" .. key
						if choice.job == nil and budget > 0 and (stacker.attempts[edge] or 0) <= t then
							budget = budget - 1
							choice.job = plan(row.s, choice.c, minute) or false
							if not choice.job then
								d_plan = d_plan + 1
								stacker.attempts[edge] = t + (sec < 46 and 1.25 or 0.38)
							elseif choice.clear_pick then
								choice.job.clear_pick = true
							end
						end
						if choice.job and (not prior or match(prior, seen)) then
							row.job = choice.job
							owner[key] = row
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
		if d_free > 0 and not next(owner) and t >= (stacker.diag_at or 0) then
			stacker.diag_at = t + 4
			core.log(string.format("[STK] none sec=%.1f camps=%d free=%d skip_m=%d full=%d bkd=%d far=%d foe=%d clr=%d pool=%d pfail=%d",
				sec, #(stacker.camps or {}), d_free, d_mode, d_full, d_skip, d_reach, d_foe, d_clear, #pool, d_plan))
		end
		for key, row in pairs(owner) do
			row.s.job = row.job
			local skipped_u = row.s.skip_camps and (row.s.skip_camps[key] or 0) > t
			if not skipped_u then
				row.s.sticky_camp = key
			elseif row.s.sticky_camp == key then
				row.s.sticky_camp = nil
			end
			local job = row.job
			job.depart, job.initial = t, job.c.count
			row.s.search, row.s.text = nil, nil
			row.s.sent, row.s.order = t - 1, nil
			booked[key] = row.s.k
		end
		if next(owner) then upgrade_pairs(minute) end
	end

	local function strike_lock(st, job)
		local now = clock()
		local lock_t = now + 0.03
		if job and job.impact and now < job.impact - 0.10 then
			local hp = (st and st.u and read(E.GetHealth, st.u)) or 1
			local mhp = (st and st.u and read(E.GetMaxHealth, st.u)) or 1
			if (hp / max(1, mhp)) >= 0.25 then
				lock_t = min(job.impact - 0.06, (job.latest or job.minute) - 0.10)
			end
		end
		return max(now + 0.03, lock_t)
	end

	local function exit_camp(st, job)
		local t = stacker.t
		local camp = job.c
		local f = (job.force_exit == true)
		job.force_exit = false
		if job.strike and not job.exit_t then
			job.exit_t = t
			if stacker.results[camp.key] then stacker.results[camp.key].exit_t = t end
		end
		-- Выносим точку выхода дальше на x4+ стаках и широких боксах
		local goal_out = job.ext_out or job.out
		local is_wide = (max(camp.hi.x - camp.lo.x, camp.hi.y - camp.lo.y) >= 900)
		if job.strike and ((job.next_st or 0) >= 4 or (is_wide and (job.next_st or 0) >= 2)) and not job.ext_tried and not job.via then
			job.ext_tried = true
			local base_ext = ((job.next_st or 0) >= 5) and 360 or (is_wide and 300 or 240)
			local dir_d = max(1, dist(camp.mid, job.out))
			local dx, dy = (job.out.x - camp.mid.x) / dir_d, (job.out.y - camp.mid.y) / dir_d
			for _, extra in ipairs({ base_ext, 240, 160 }) do
				local cand = ground(job.out.x + dx * extra, job.out.y + dy * extra, job.out.z)
				if not inside(camp, cand, 240) and clear_camps(job.out, cand, camp.key, 95)
					and walk(job.out, cand, camp.key, 95) and safe(job.out, cand, true) then
					job.ext_out = cand
					goal_out = cand
					break
				end
			end
		end
		if job.strike and t >= job.minute then
			local ret_delay = (ui.stk_return_delay and ui.stk_return_delay:Get()) or 4.5
			local rem = (job.minute + ret_delay) - t
			if rem > 0 and (not inside(camp, st.p, 160) or dist(st.p, goal_out) < 120) then
				return hold(st, string.format(L("chn_stk_st_wait_ret_fmt"), job.tag, math.ceil(rem)), false)
			end
		end
		if ((not ui.stk_arc) or ui.stk_arc:Get()) and (job.next_st or 0) >= 4 and (not job.arc_done) and (not job.via) and job.strike then
			if not job.arc_pt and not job.arc_tried then
				job.arc_tried = true
				job.arc_pt = arc_point(camp, st.p, goal_out, st.speed, job.minute - t)
			end
			if job.arc_pt then
				local arc_fin = (dist(st.p, job.arc_pt) <= 135 or not inside(camp, st.p, 35) or t >= job.minute - 4.2)
				if arc_fin then
					job.arc_done = true
					f = true
				else
					return move(st, job.arc_pt, L("chn_stk_st_arc") .. " " .. job.tag, true, f)
				end
			end
		end
		if not inside(camp, st.p, 190) and dist(st.p, goal_out) < 75 and clear_camps(st.p, st.p, camp.key, 110) then
			return hold(st, (job.strike and L("chn_stk_st_outside") .. " " or L("chn_stk_st_no_aggro") .. " ") .. job.tag, false)
		end
		if (not f) and job.recheck and t < job.recheck and safe(st.p, goal_out, true) then
			return move(st, goal_out, (job.strike and L("chn_stk_st_exit") .. " " or L("chn_stk_st_no_aggro") .. " ") .. job.tag, true, false)
		end
		job.recheck = t + 0.45
		if (not job.pin_out) and (not walk(st.p, goal_out, camp.key, 115)) then
			if job.blocked_until and t < job.blocked_until then
				job.recheck = nil
				return hold(st, L("chn_stk_st_no_exit") .. " " .. job.tag, false)
			end
			local best, score = nil, math.huge
			for i = 0, 15 do
				local angle = i * math.pi / 8
				for _, route in ipairs({ 1040, 850, 680, 550 }) do
					local dst = ground(camp.mid.x + route * math.cos(angle), camp.mid.y + route * math.sin(angle), camp.mid.z)
					local value = dist(dst, job.out) + dist(st.p, dst) * 0.34
					if value < score and not inside(camp, dst, 200) and clear_camps(camp.p, dst, camp.key, 115)
						and corridor(st.p, dst, camp.key, 115) then
						best, score = dst, value
					end
				end
			end
			if not best then
				job.recheck, job.blocked_until = nil, t + 0.25
				return hold(st, L("chn_stk_st_no_exit") .. " " .. job.tag, false)
			end
			job.out, job.ext_out, goal_out = best, nil, best
		end
		return move(st, goal_out, (job.strike and L("chn_stk_st_exit") .. " " or L("chn_stk_st_no_aggro") .. " ") .. job.tag, true, f)
	end

	local function stack_step(st)
		local t = stacker.t
		local job = st.job
		local tag = " " .. (job.tag or "")
		local shot = job.shot
		local fm = (st.force_move == true)
		st.force_move = false

		if shot and not job.strike then
			local target = stacker.history[shot.k]
			if target and ((st.melee and shot.swing and t >= shot.point)
				or (target.hp < shot.hp and t >= shot.point)
				or (t >= shot.point and N.GetAttackTarget and same(read(N.GetAttackTarget, target.u), st.u))) then
				job.strike = true
				job.atk_done = true
			elseif t < shot.timeout and t < (job.latest or job.minute) then
				return label(st, L("chn_stk_st_wait_hit") .. tag)
			elseif (not job.atk_done) and (job.tries or 0) < 2 and target and t + wind(st, target) + flight(st, dist(st.p, target.p)) < (job.latest or job.minute) then
				job.shot, st.pending, st.ready = nil, nil, t
			else
				job.atk_done = true
				job.flee = true
				job.force_exit = true
			end
		end

		if job.strike and job.second and job.shot then
			local key = job.second
			local b = get_mob(key.c, st.p)
			local length = b and walk(st.p, key.wait, job.c.key, 70)
			local eta = length and max(st.ready, t + length / st.speed) + wind(st, b) + flight(st, dist(key.wait, b.p))
			if eta and eta <= key.latest - 0.06 and safe(key.wait, key.out, true) and not near(key.c.p, stacker.foes, 850) then
				key.previous, key.depart, key.sent_at = job.c.key, job.depart, job.sent_at
				key.last_progress, key.left, key.calc_at = t, length, nil
				st.job, st.order, st.pending, st.sent = key, nil, nil, t - 1
				if length > 45 then return move(st, key.wait, L("chn_stk_st_second") .. " " .. key.tag, true, true, true, job.c.key) end
				return label(st, L("chn_stk_st_second") .. " " .. key.tag)
			end
			stacker.booked[key.c.key], job.second, job.tag = nil, nil, job.c.tag
		end

		if job.second and (job.flee or (job.strike and not job.shot) or t > (job.latest or job.minute)) then
			stacker.booked[job.second.c.key], job.second, job.tag = nil, nil, job.c.tag
		end

		if job.strike or job.flee or t > min(job.latest or job.minute, job.minute - 1.6) then
			if not job.flee then job.force_exit = true end
			job.flee = true
			return exit_camp(st, job)
		end

		if not safe(job.wait, job.out, true) then
			release(st, 2)
			return hold(st, L("chn_stk_st_switch"), false)
		end

		local left = dist(st.p, job.wait)
		local val, d = get_mob(job.c, st.p)
		if job.focus then
			local prev = stacker.history[job.focus]
			if prev and inside(job.c, prev.p, 55) and dist(st.p, prev.p) <= d + 65 then
				val, d = prev, dist(st.p, prev.p)
			end
		end
		if val and job.focus ~= val.k then
			job.focus, job.calc_at, job.approach = val.k, nil, false
		end
		if val and not job.shot and (not job.approach or not job.known) then
			local reach = dist(job.wait, val.p)
			if not window(st, job, not job.known) then
				if job.previous then
					job.flee, job.force_exit = true, true
					return exit_camp(st, job)
				end
				local alternate = plan(st, job.c, job.minute)
				if alternate then
					if job.second then stacker.booked[job.second.c.key] = nil end
					alternate.depart, alternate.initial, alternate.sent_at = job.depart, job.initial, job.sent_at
					st.job, st.order, st.sent = alternate, nil, t - 1
					return move(st, alternate.wait, L("chn_stk_st_alt_exit") .. " " .. job.tag, true, true, true, nil)
				end
				stacker.attempts[st.k .. "/" .. job.c.key] = t + 0.65
				release(st)
				return hold(st, L("chn_stk_st_no_window") .. tag, false)
			end
			job.start = job.impact - max(0, reach - st.r + 30) / st.speed - wind(st, val) - flight(st, min(st.r, reach)) - 0.14
		end
		if val and not job.approach and left > 55 and t < (job.start or job.minute) and t >= (job.route_check or 0) then
			job.route_check = t + 0.35
			local remaining = path_len(st.p, job.wait)
			if not remaining or t + remaining / st.speed > job.start + 0.12 then
				local direct = max(0, d - st.r + 30) / st.speed + wind(st, val) + flight(st, min(st.r, d))
				if t + direct >= job.impact - 0.25 then job.approach = true end
			end
		end
		if not val and not job.known and not job.scouted and not job.c.clear and left < 65 and t < (job.start or job.minute) then
			local lib = XHelpers and XHelpers.XNPC
			local sight = (lib and read(lib.GetCurrentVisionRange, lib, st.u)) or read(N.GetCurrentVisionRange, st.u) or 600
			local gap = dist(st.p, job.c.p)
			local goal = max(330, min(480, sight - 100))
			if gap > goal + 65 then
				local scout = step(st.p, job.c.p, gap - goal)
				if walk(st.p, scout, job.c.key, 75) then
					job.wait, job.scouted, job.left, job.last_progress = scout, true, gap - goal, t
					return move(st, scout, L("chn_stk_st_scout") .. tag, true, true, true, job.c.key)
				end
			end
		end
		if t < (job.start or job.minute) and not job.approach then
			if left > 55 then
				local detouring = (st.detour_wp ~= nil and t < (st.detour_until or 0))
				local moved_far = (job.anchor and dist(st.p, job.anchor) > (detouring and 50 or 90))
				if left < (job.left or math.huge) - 45 or moved_far then
					job.left, job.last_progress, job.anchor = left, t, st.p
				elseif not job.anchor then
					job.anchor = st.p
				end
				if t - (job.last_progress or t) > (detouring and 4.5 or 2.5) then
					stacker.attempts[st.k .. "/" .. job.c.key] = t + 4
					release(st)
					return hold(st, L("chn_stk_st_reposition"), false)
				end
				return move(st, job.wait, L("chn_stk_st_to_camp") .. tag, true, fm, true, nil)
			end
			job.last_progress = t
			if not val and t < job.start - 2 then
				job.empty_since = job.empty_since or t
				if t - job.empty_since > 0.8 and dist(st.p, job.c.p) < 600 and job.c.clear then
					if job.clear_pick then
						return hold(st, L("chn_stk_st_empty") .. tag, false)
					end
					release(st, max(4, job.minute - t))
					return hold(st, L("chn_stk_st_empty") .. tag, false)
				end
			else
				job.empty_since = nil
				if val then job.clear_pick = nil end
			end
			return hold(st, L("chn_stk_st_stack") .. tag .. " · " .. math.ceil(job.start - t) .. L("chn_stk_st_sec_sfx"), false)
		end
		if not val then
			if job.clear_pick then
				return hold(st, L("chn_stk_st_empty") .. tag, false)
			end
			job.no_sight = job.no_sight or t
			if dist(st.p, job.c.p) > 250 then
				return move(st, step(st.p, job.c.p, dist(st.p, job.c.p) - 210), L("chn_stk_st_scout") .. tag, true, fm, true, job.c.key)
			end
			if t - job.no_sight < 0.35 and t + 0.6 < (job.latest or job.minute) then return hold(st, L("chn_stk_st_vision") .. tag, false) end
			job.flee, job.force_exit = true, true
			return exit_camp(st, job)
		end
		job.no_sight = nil
		job.approach = true
		-- Одна тычка для агра, стоп атаки, отвод
		if job.atk_done then
			job.flee, job.force_exit = true, true
			return exit_camp(st, job)
		end
		if d > st.r + 5 then
			if t + max(0, d - st.r) / st.speed + wind(st, val) + flight(st, st.r) > (job.latest or job.minute) then
				job.flee, job.force_exit = true, true
				return exit_camp(st, job)
			end
			local dst = step(st.p, val.p, max(0, d - st.r + 30))
			if not walk(st.p, dst, job.c.key, 70) then
				release(st, 1)
				return hold(st, L("chn_stk_st_path_blocked") .. tag, false)
			end
			return move(st, dst, L("chn_stk_st_approach") .. tag, true, fm)
		end
		local lead = wind(st, val) + flight(st, d)
		if t + lead > (job.latest or job.minute) or t + lead > job.minute - 1.45 then
			job.flee, job.force_exit = true, true
			return exit_camp(st, job)
		end
		local due = job.impact - lead - 0.025
		if t < max(st.ready, due) then
			if not st.melee and st.order == "move" and st.dest and max(st.ready, due) - t < 0.24
				and dist(st.dest, val.p) < st.r + 10 and dist(st.dest, val.p) > st.r - 85 then
				return label(st, L("chn_stk_st_stack_wait") .. tag)
			end
			return hold(st, L("chn_stk_st_stack_wait") .. tag, false)
		end
		if hit(st, val, L("chn_stk_st_aggro") .. tag) then
			job.pack = {}
			for _, mob in ipairs(stacker.neutrals) do
				if inside(job.c, mob.p, 55) then job.pack[mob.k] = { origin = mob.p, name = read(N.GetUnitName, mob.u) } end
			end
			job.tries = (job.tries or 0) + 1
			job.shot = { k = val.k, hp = val.hp, point = t + wind(st, val), timeout = t + wind(st, val) + 0.55 }
		else
			label(st, L("chn_stk_st_wait_tgt") .. tag)
		end
	end

	local function run_unit(st)
		local t = stacker.t
		if not st then return end
		if st.reason == L("chn_stk_st_low_hp") then
			if st.job then release(st) end
			local own_f = core.fountain(stacker.team)
			if core.dist2d(st.p or Entity.GetAbsOrigin(st.u), own_f) > 350 then
				local first_flee = not st.flee_sent
				st.flee_sent = true
				core.order_one(st.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "stkflee", 1.2, nil, first_flee)
			end
			return
		end
		st.flee_sent = false
		local job = st.job
		if not job or not st.free then
			-- Гасим автоатаку Dota даже в ожидании в режиме стака
			if st.free and ((read(N.IsAttacking, st.u) == true) or (N.GetAttackTarget and read(N.GetAttackTarget, st.u) ~= nil)) then
				if t - (st.sent or -5) >= 0.18 then
					local ord = ORDER.DOTA_UNIT_ORDER_STOP
					send_order(st, ord, nil, Vector(0, 0, 0), "stkstop0", 0.18, true)
					st.order = "hold"
				end
			end
			return
		end
		if job.shot and not job.strike and st.melee and read(N.IsAttacking, st.u) then
			local mob = N.GetAttackTarget and read(N.GetAttackTarget, st.u)
			if not mob or read(id_fn, mob) == job.shot.k then job.shot.swing = true end
		end
		if not job.shot and not job.flee and t >= job.minute - 9 and N.GetAttackTarget and dist(st.p, job.c.p) < 1100 then
			for _, mob in ipairs(stacker.neutrals) do
				if inside(job.c, mob.p, 75) and same(read(N.GetAttackTarget, mob.u), st.u) then
					job.strike, job.pack = true, {}
					for _, mob in ipairs(stacker.neutrals) do
						if inside(job.c, mob.p, 75) then job.pack[mob.k] = { origin = mob.p, name = read(N.GetUnitName, mob.u) } end
					end
					break
				end
			end
		end
		if job.shot and not job.strike and job.pack and N.GetAttackTarget and t >= (job.shot.point or 0) then
			for key in pairs(job.pack) do
				local mob = stacker.history[key]
				if mob and same(read(N.GetAttackTarget, mob.u), st.u) then
					job.strike, st.pending, st.lock = true, nil, strike_lock(st, job)
					break
				end
			end
		end
		if t >= st.lock then
			stack_step(st)
		end
		if st.job and st.job.strike and not st.job.recorded then
			local rj = st.job
			rj.recorded = true
			local bl = 0
			for _, mv in ipairs(stacker.neutrals or {}) do
				if inside(rj.c, mv.p, 120) then bl = bl + 1 end
			end
			stacker.results[rj.c.key] = {
				minute = rj.minute,
				before = rj.initial,
				before_st = camp_stacks(rj.c),
				before_live = bl,
				profile = rj.profile,
				pack = rj.pack or {},
				c = rj.c,
				impact = rj.impact,
				exit_t = rj.exit_t,
				unit = st.k,
				next_st = rj.next_st,
				lo = rj.dbg_lo,
				hi = rj.dbg_hi,
				bias = rj.dbg_bias,
				mode = rj.dbg_mode,
				fix = rj.dbg_fix,
			}
		end
		mirror_unit(st)
	end

	local function observe()
		local t = stacker.t
		for _, route in pairs(stacker.results) do
			if t >= route.minute - 8 and t < route.minute and not route.checked then
				local camp = route.c
				if near(camp.p, stacker.foes, 850) then route.cancelled = true end
				for key, pos in pairs(route.pack) do
					local mob = stacker.history[key]
					if mob and read(N.GetUnitName, mob.u) == pos.name then
						local d = dist(mob.p, pos.origin)
						local pad = max(12, read(N.GetHullRadius, mob.u) or 24)
						local within = inside(camp, mob.p, pad)
						local clearly_out = not inside(camp, mob.p, max(60, pad + 35))
						if clearly_out and not pos.outside then pos.outside = t end
						if pos.outside and within and not pos.reentry and (pos.peak or 0) > max(d + 110, 180) and (t - pos.outside) >= 0.45 then
							pos.reentry = t
						end
						if t >= route.minute - 0.55 then
							pos.seen_late = true
							pos.late_within = within
						end
						if pos.last and t > pos.last and t - pos.last < 0.40 then
							pos.speed = (d - pos.d) / (t - pos.last)
						else
							pos.speed = nil
						end
						pos.last, pos.d, pos.within, pos.peak = t, d, within, max(d, pos.peak or 0)
					end
				end
			end
		end
	end

	local function learn(route)
		if ui.stk_auto_learn and not ui.stk_auto_learn:Get() then return end
		if route.cancelled or not route.profile or route.confirmed then return end
		stacker.cache.tuning_fails = stacker.cache.tuning_fails or {}
		local fails = (stacker.cache.tuning_fails[route.profile] or 0) + 1
		stacker.cache.tuning_fails[route.profile] = fails
		local cur_bias = stacker.cache.tuning[route.profile] or 0
		local is_high = route.profile:find("/high", 1, true) ~= nil
		local is_mid = route.profile:find("/mid", 1, true) ~= nil
		local early, late = 0, 0
		local re_n, out_n, late_n, pack_n = 0, 0, 0, 0
		for _, pos in pairs(route.pack) do
			pack_n = pack_n + 1
			if pos.outside then out_n = out_n + 1 end
			local at_end = (pos.seen_late and pos.late_within) or (pos.last and route.minute - pos.last < 0.55 and pos.within)
			if pos.reentry then
				re_n = re_n + 1
				early = max(early, max(0.25, route.minute - pos.reentry + 0.25))
			elseif at_end then
				late_n = late_n + 1
				local camp = route.c
				local mob = pos.origin
				local edge = min(mob.x - camp.lo.x, camp.hi.x - mob.x, mob.y - camp.lo.y, camp.hi.y - mob.y)
				local spd = (pos.speed and pos.speed > 45) and pos.speed or 280
				late = max(late, 0.28 + max(0, edge - (pos.d or 0)) / max(100, spd))
			end
		end
		stacker.cache.tuning_dir = stacker.cache.tuning_dir or {}
		local max_pos = (is_high or is_mid) and 0.45 or 0.55
		if fails >= 2 and cur_bias > 0 and late > early then
			local reset_bias = max(-0.85, cur_bias - 0.22)
			stacker.cache.tuning[route.profile] = reset_bias
			stacker.cache.tuning_dir[route.profile] = -1
			stacker.cache.tuning_fails[route.profile] = 0
			core.log(string.format("[STK] learn %s reset %.2f->%.2f re=%d out=%d/%d late=%d", route.profile, cur_bias, reset_bias, re_n, out_n, pack_n, late_n))
			return
		end
		local correction, reason
		if early > 0 and late == 0 then
			correction, reason = min(0.28, max(0.15, early * 0.35)), "re"
			stacker.cache.tuning_dir[route.profile] = 1
		elseif late > 0 and early == 0 then
			correction, reason = -min(0.30, max(0.18, late * 0.38)), "late"
			stacker.cache.tuning_dir[route.profile] = -1
		elseif out_n > 0 and re_n == 0 and late_n == 0 then
			-- Все видимые мобы вышли без reentry: проверяем шаг -0.20, но не загоняем удар в край lo+0.25
			local dir = stacker.cache.tuning_dir[route.profile] or -1
			local lim_neg = (pack_n >= 2 and out_n < pack_n) and -0.25 or -0.45
			local near_lo = (route.lo and route.impact and route.impact <= route.lo + 0.25)
			if dir < 0 and (near_lo or (cur_bias - 0.20) < lim_neg) then
				dir = 1
			elseif dir > 0 and (cur_bias + 0.20) > max_pos then
				dir = -1
			end
			stacker.cache.tuning_dir[route.profile] = dir
			correction, reason = dir * 0.20, (dir < 0 and "probe-" or "probe+")
		end
		if not correction then return end
		local bias = max(-0.85, min(max_pos, cur_bias + correction))
		stacker.cache.tuning[route.profile] = bias
		for _, st in pairs(stacker.states or {}) do
			if st.job and st.job.profile == route.profile then st.job.calc_at = nil end
		end
		core.log(string.format("[STK] learn %s %s %.2f->%.2f re=%d out=%d/%d late=%d", route.profile, reason, cur_bias, bias, re_n, out_n, pack_n, late_n))
	end

	local function verify()
		local t = stacker.t
		local total, confirmed, changed = 0, 0, false
		local ret_wait = min(9.0, max(3.4, ((ui.stk_return_delay and ui.stk_return_delay:Get()) or 4.5) + 2.8))
		for key, route in pairs(stacker.results) do
			if t >= route.minute + 0.30 and not route.checked then
				local camp = stacker.cache.camps[key]
				local live_now = 0
				if camp then
					for _, nv in ipairs(stacker.neutrals or {}) do
						if inside(camp, nv.p, 120) then live_now = live_now + 1 end
					end
				end
				local grew_live = (route.before_live and route.before_live > 0 and live_now >= route.before_live + 2)
				if route.event or (camp and route.before and camp.count > route.before) or grew_live then
					route.checked, route.confirmed, changed = true, true, true
					if route.profile and stacker.cache.tuning_fails then stacker.cache.tuning_fails[route.profile] = 0 end
					if stacker.cache.fog_prev then stacker.cache.fog_prev[key] = nil end
					if stacker.camp_fails then stacker.camp_fails[key] = nil end
					local su = route.unit and stacker.states[route.unit]
					if su then
						if su.camp_fails then su.camp_fails[key] = nil end
						if su.skip_camps then su.skip_camps[key] = nil end
						if su.last_failed_camp == key then su.last_failed_camp = nil end
					end
					if camp then
						local next_val = max(camp_packs(camp), (route.before_st or stacker.camp_stacks[camp.number] or 0) + 1)
						stacker.camp_stacks[camp.number] = next_val
						stacker.camp_lock_until = stacker.camp_lock_until or {}
						stacker.camp_lock_until[camp.number] = t + 5.0
					end
				elseif t >= route.minute + ((live_now < (route.before_live or 0) and not (camp and camp.clear)) and ret_wait or 3.4) then
					local fog_miss = (live_now == 0 and (route.before_live or 0) > 0 and not (camp and camp.clear))
					if fog_miss then
						-- Кемп не попал в вижен до возврата: не баним, но при застое 2+ мин подряд слегка сдвигаем bias
						stacker.cache.fog_prev = stacker.cache.fog_prev or {}
						local prev = stacker.cache.fog_prev[key]
						local stalled = prev and (route.minute - prev.min) <= 125
							and (route.before or 0) <= (prev.before or 0)
							and (route.before_live or 0) <= (prev.live or 0) + 1
						local streak = stalled and ((prev.streak or 1) + 1) or 1
						stacker.cache.fog_prev[key] = { before = route.before, live = route.before_live, min = route.minute, streak = streak }
						if streak >= 2 and streak <= 4 and route.profile then
							learn(route)
						elseif streak >= 5 then
							-- После нескольких неудач в тумане даём кемпу остыть 2 мин, чтобы крип не залипал
							stacker.cache.fog_prev[key].streak = 0
							stacker.skip[key] = max(stacker.skip[key] or 0, t + 120)
						end
						core.log(string.format("[STK] fog_skip %s b_cnt=%s b_live=%s hit=%.2f min=%.2f streak=%d",
							((route.c and route.c.tag) or key),
							tostring(route.before), tostring(route.before_live),
							route.impact or 0, route.minute or 0, streak))
						route.checked, changed = true, true
					else
						local saw_out, saw_re = 0, 0
						for _, pos in pairs(route.pack or {}) do
							if pos.outside then saw_out = 1 end
							if pos.reentry then saw_re = 1 end
						end
						core.log(string.format("[STK] fail %s b_cnt=%s a_cnt=%s b_live=%s a_live=%s out=%d re=%d hit=%.2f min=%.2f st=%d lo=%.2f hi=%.2f b=%.2f m=%s fix=%d",
							((route.c and route.c.tag) or key),
							tostring(route.before), tostring(camp and camp.count),
							tostring(route.before_live), tostring(live_now),
							saw_out, saw_re, route.impact or 0, route.minute or 0,
							route.next_st or 0, route.lo or 0, route.hi or 0, route.bias or 0,
							tostring(route.mode or "?"), route.fix or 0))
						learn(route)
						stacker.camp_fails = stacker.camp_fails or {}
						local gcf = (stacker.camp_fails[key] or 0) + 1
						stacker.camp_fails[key] = gcf
						local su = route.unit and stacker.states[route.unit]
						local cf = 0
						if su then
							su.camp_fails = su.camp_fails or {}
							su.skip_camps = su.skip_camps or {}
							cf = (su.camp_fails[key] or 0) + 1
							su.camp_fails[key] = cf
						end
						if cf >= 2 or gcf >= 2 then
							stacker.camp_fails[key] = 0
							stacker.skip[key] = max(stacker.skip[key] or 0, t + 180)
							if su then
								su.camp_fails[key] = 0
								su.skip_camps[key] = t + 300
								su.last_failed_camp = key
							end
							for _, st in pairs(stacker.states) do
								if st.sticky_camp == key then st.sticky_camp = nil end
								if st.job and st.job.c and st.job.c.key == key and not st.job.shot then
									release(st)
								elseif st.job and st.job.second and st.job.second.c and st.job.second.c.key == key and not st.job.shot then
									st.job.second, st.job.fixed, st.job.via, st.job.tag, st.job.calc_at = nil, nil, nil, (st.job.c and st.job.c.tag) or nil, nil
								end
							end
							report("camp fail x2: " .. ((route.c and route.c.tag) or key))
						end
						route.checked, changed = true, true
					end
				end
			end
			if t > route.minute + ret_wait + 1.5 then
				stacker.results[key] = nil
			else
				total = total + 1
				if route.confirmed then confirmed = confirmed + 1 end
			end
		end
	end

	function stacker.reset(keep_tuning)
		local old_tuning = (keep_tuning and stacker.cache and stacker.cache.tuning) or {}
		local old_ids = (keep_tuning and stacker.cache and stacker.cache.ids) or {}
		local old_next = (keep_tuning and stacker.cache and stacker.cache.next_id) or #routes
		stacker.states, stacker.history, stacker.results = {}, {}, {}
		stacker.booked, stacker.skip, stacker.attempts = {}, {}, {}
		stacker.camp_fails = {}
		stacker.foes, stacker.towers, stacker.neutrals = {}, {}, {}
		stacker.tasks = {}
		stacker.brain_tick = 0
		stacker.diag_at = 0
		stacker.last_tick = -100
		if not keep_tuning or not stacker.camps or #stacker.camps == 0 then
			stacker.refresh = -100
		end
		if not keep_tuning then
			stacker.camps = {}
			stacker.has_real_camps = nil
			stacker.camp_stacks = {}
			stacker.camp_lock_until = {}
			stacker.camp_mode = {}
			stacker.camp_mode_inited = {}
			stacker.block_assign = {}
			stacker.block_unit = {}
			stacker.block_state = {}
			stacker.block_seen_creeps = {}
			stacker.refresh = -100
			stacker.t, stacker.hero, stacker.player, stacker.pid, stacker.home, stacker.team = nil, nil, nil, nil, nil, nil
		end
		stacker.cache = {
			camps = (keep_tuning and stacker.cache and stacker.cache.camps) or {},
			tuning = old_tuning,
			ids = old_ids,
			next_id = old_next,
		}
	end

	function stacker.reset_learning()
		if stacker.cache then
			stacker.cache.tuning = {}
			stacker.cache.tuning_fails = {}
			stacker.cache.tuning_dir = {}
			stacker.cache.fog_prev = {}
		end
		for _, st in pairs(stacker.states or {}) do
			if st.job then st.job.calc_at = nil end
		end
	end

	function stacker.on_game_end()
		stacker.reset(false)
	end

	function stacker.clear_unit(u_idx)
		local st = stacker.states[u_idx]
		if st then
			discard(st)
			stacker.states[u_idx] = nil
		end
		stacker.tasks[u_idx] = nil
		state.unit_camp[u_idx] = nil
		state.stack_st[u_idx] = nil
	end

	function stacker.get_camp_mode(key)
		return (key and stacker.camp_mode and stacker.camp_mode[key]) or "stack"
	end

	function stacker.apply_side_defaults(force)
		local my_team = stacker.team or state.team
		if not my_team then
			local me = Heroes.GetLocal()
			if me then my_team = Entity.GetTeamNum(me) end
		end
		if my_team ~= Enum.TeamNum.TEAM_RADIANT and my_team ~= Enum.TeamNum.TEAM_DIRE then return end
		local my_side = (my_team == Enum.TeamNum.TEAM_DIRE) and "dire" or "rad"
		local own_only = (not ui.stk_own_side) or ui.stk_own_side:Get()
		stacker.camp_mode = stacker.camp_mode or {}
		stacker.camp_mode_inited = stacker.camp_mode_inited or {}
		local changed = false
		for _, camp in ipairs(stacker.camps or {}) do
			local cs = camp_side(camp)
			camp.side = cs
			if camp.key and cs and (force or stacker.camp_mode_inited[camp.key] ~= my_side) then
				stacker.camp_mode_inited[camp.key] = my_side
				local want = (own_only and cs ~= my_side) and "skip" or nil
				if stacker.camp_mode[camp.key] ~= want then
					if stacker.camp_mode[camp.key] == "block" and want ~= "block" then
						stacker.release_blocker(camp.key)
					end
					stacker.camp_mode[camp.key] = want
					changed = true
					if want == "skip" then
						for uid, st in pairs(stacker.states or {}) do
							if st.sticky_camp == camp.key then st.sticky_camp = nil end
							if st.job and st.job.c and st.job.c.key == camp.key and not st.job.shot then
								release(st)
							end
						end
					end
				end
			end
		end
		if changed then stacker.brain_tick = 0 end
	end

	function stacker.release_blocker(key)
		if not key or not stacker.block_assign then return end
		local uid = stacker.block_assign[key]
		stacker.block_assign[key] = nil
		if uid then
			if stacker.block_unit and stacker.block_unit[uid] == key then stacker.block_unit[uid] = nil end
			state.unit_camp[uid] = nil
			state.sent[uid] = nil
			state.force_one[uid] = true
			state.tick_t = 0
			state.force_mode_tick = true
		end
	end

	function stacker.release_blocker_unit(uid)
		if not uid or not stacker.block_unit then return end
		local key = stacker.block_unit[uid]
		stacker.block_unit[uid] = nil
		if key and stacker.block_assign and stacker.block_assign[key] == uid then
			stacker.block_assign[key] = nil
		end
	end

	function stacker.set_camp_mode(key, mode)
		if not key then return end
		if mode ~= "stack" and mode ~= "skip" and mode ~= "block" then mode = "stack" end
		stacker.camp_mode = stacker.camp_mode or {}
		local prev = stacker.camp_mode[key] or "stack"
		if prev == mode then return end
		stacker.camp_mode[key] = (mode == "stack") and nil or mode
		if prev == "block" and mode ~= "block" then
			stacker.release_blocker(key)
		end
		if mode == "skip" or mode == "block" then
			for uid, st in pairs(stacker.states or {}) do
				if st.sticky_camp == key then st.sticky_camp = nil end
				if st.job and st.job.c and st.job.c.key == key and not st.job.shot then
					release(st)
				end
			end
		end
		stacker.brain_tick = 0
		state.tick_t = 0
		state.force_mode_tick = true
		local camp = stacker.cache and stacker.cache.camps and stacker.cache.camps[key]
		local tag = (camp and camp.tag) or key
		local mlbl = (mode == "block") and L("chn_cm_block") or ((mode == "skip") and L("chn_cm_skip") or L("chn_cm_stack"))
		if Render.CenteredNotification then
			Render.CenteredNotification(string.format("%s: %s", tag, mlbl), 1.8)
		end
	end

	function stacker.on_projectile(pos)
		if not stacker.t or not next(stacker.booked) or not pos or not pos.source or not pos.target or not pos.isAttack then return end
		local tid = read(id_fn, pos.target)
		local sid = read(id_fn, pos.source)
		local recipient = tid and stacker.states[tid]
		local job = recipient and recipient.job
		if job and job.shot and job.shot.k == sid then
			job.strike = true
			recipient.pending = nil
			recipient.lock = strike_lock(recipient, job)
		end
		local st = sid and stacker.states[sid]
		if not st or not st.pending or st.pending.target ~= tid then return end
		local now = clock()
		if now < st.pending.at or now > st.pending.timeout + 0.15 then return end
		if st.job and st.job.shot and st.job.shot.k == st.pending.target then st.job.strike = true end
		st.lock = now + 0.035
		st.ready = max(st.ready, now + max(0.12, st.pending.period - st.pending.point))
		st.pending = nil
	end

	function stacker.on_entity_hurt(e)
		if not stacker.t or not next(stacker.booked) or not e or not e.source or not e.target then return end
		local function confirm(u, mob, own)
			local uid = read(id_fn, u)
			local vid = read(id_fn, mob)
			local st = uid and stacker.states[uid]
			local job = st and st.job
			if job and job.shot and job.shot.k == vid and (not own or st.melee) then
				job.strike, st.lock, st.pending = true, strike_lock(st, job), nil
			end
		end
		confirm(e.source, e.target, true)
		confirm(e.target, e.source, false)
	end

	function stacker.on_unit_animation(e)
		if not stacker.t or not next(stacker.booked) or not e or not e.unit or not (e.sequenceName or ""):find("attack", 1, true) then return end
		local uid = read(id_fn, e.unit)
		local st = uid and stacker.states[uid]
		if st and st.job and st.job.shot and st.melee then
			local shot = st.job.shot
			shot.swing = true
			shot.point = max(shot.point, clock() + max(0.035, min(1.5, e.castpoint or anim(st.u))))
			shot.timeout = shot.point + 0.45
			st.lock = shot.point
		elseif N.GetAttackTarget and uid and stacker.history[uid] then
			local mob = read(N.GetAttackTarget, e.unit)
			local vid = mob and read(id_fn, mob)
			local victim = vid and stacker.states[vid]
			local job = victim and victim.job
			if job and job.shot and job.shot.k == uid then
				job.strike, victim.lock, victim.pending = true, strike_lock(victim, job), nil
			end
		end
	end

	function stacker.on_stack_success(camp)
		if not camp or not stacker.t or not next(stacker.results) then return end
		local function location()
			if camp.position then return camp:position() end
			if camp.position_ then return camp.position_ end
			if camp.position_string then
				local x, y = camp:position_string():match("Vector%( *([%d%.%-]+), *([%d%.%-]+)")
				if x and y then return Vector(tonumber(x), tonumber(y), 0) end
			end
		end
		local pos = read(location) or read(pos_fn, camp)
		if not pos then return end
		local now_c = clock()
		for _, route in pairs(stacker.results) do
			if not route.checked and abs(now_c - route.minute) < 5.0 and (min(dist(pos, route.c.spawn), dist(pos, route.c.mid)) < 260 or inside(route.c, pos, 120)) then
				route.event = true
			end
		end
	end

	local function reconcile_camp_counts(me)
		local t = stacker.t or clock()
		local sec = t % 60
		local observers = {}
		if me and read(E.IsAlive, me) then
			local mp = read(pos_fn, me)
			if mp then observers[#observers + 1] = mp end
		end
		for _, u in ipairs(state.units or {}) do
			if core.alive_npc(u) then
				local up = read(pos_fn, u)
				if up then observers[#observers + 1] = up end
			end
		end
		for _, camp in ipairs(stacker.camps or {}) do
			local live_n = 0
			for _, mob in ipairs(stacker.neutrals or {}) do
				if inside(camp, mob.p, 110) then live_n = live_n + 1 end
			end
			local is_pulling = (stacker.booked[camp.key] ~= nil) and (sec >= 49.5 or sec <= 5.0)
			local locked = t < ((stacker.camp_lock_until and stacker.camp_lock_until[camp.number]) or 0)
			if camp.clear and live_n == 0 then
				stacker.camp_stacks[camp.number] = 0
				if stacker.camp_lock_until then stacker.camp_lock_until[camp.number] = nil end
			elseif live_n > 0 then
				local vis_st = max(1, math.ceil(live_n / 3))
				local eng_packs = camp.has_count and ((camp.count or 0) + 1) or 0
				if is_pulling or locked then
					stacker.camp_stacks[camp.number] = max(stacker.camp_stacks[camp.number] or 0, (eng_packs > 0) and eng_packs or vis_st)
				elseif eng_packs > 0 then
					stacker.camp_stacks[camp.number] = eng_packs
				else
					stacker.camp_stacks[camp.number] = vis_st
				end
			elseif not is_pulling and not locked then
				local fog_vis = (FogOfWar and FogOfWar.IsPointVisible) and read(FogOfWar.IsPointVisible, camp.mid)
				local near_obs = (fog_vis == true)
				if fog_vis == nil then
					for _, op in ipairs(observers) do
						if dist(op, camp.mid) <= 320 then
							near_obs = true
							break
						end
					end
				end
				if near_obs then
					stacker.camp_stacks[camp.number] = 0
				else
					local c_packs = camp_packs(camp)
					if c_packs > 0 then
						stacker.camp_stacks[camp.number] = c_packs
					end
				end
			end
		end
	end

	function stacker.on_entity_killed(e)
		local target = e and e.target
		local key = target and read(id_fn, target)
		if not key then return end
		local st = stacker.states[key]
		if st and same(target, st.u) then
			discard(st)
			stacker.states[key] = nil
			stacker.brain_tick = 0
		end
		local nm = (read(N.GetUnitName, target) or ""):lower()
		local is_neut = (read(N.IsNeutral, target) == true) or nm:find("npc_dota_neutral_", 1, true)
		if is_neut or stacker.history[key] then
			local kp = (stacker.history[key] and stacker.history[key].p) or read(pos_fn, target)
			stacker.refresh = -1
			if stacker.cache then stacker.cache.scan_at = -1 end
			stacker.vis_refresh_at = 0
			if kp then
				for _, camp in ipairs(stacker.camps or {}) do
					if inside(camp, kp, 150) then
						if stacker.camp_lock_until then stacker.camp_lock_until[camp.number] = nil end
						local cur = stacker.camp_stacks[camp.number] or 0
						if cur > 0 then
							local rem = 0
							for hk, hv in pairs(stacker.history or {}) do
								if hk ~= key and hv.p and inside(camp, hv.p, 120) then rem = rem + 1 end
							end
							if rem == 0 then
								stacker.camp_stacks[camp.number] = 0
								if stacker.block_seen_creeps then stacker.block_seen_creeps[camp.key] = nil end
							else
								local est = max(1, math.ceil(rem / 3))
								stacker.camp_stacks[camp.number] = min(cur, est)
							end
						end
					end
				end
			end
		end
		stacker.history[key] = nil
		if stacker.cache.entities then stacker.cache.entities[key] = nil end
	end

	function stacker.refresh_visuals(me)
		if not me then return end
		local t = clock()
		if t < (stacker.vis_refresh_at or 0) then return end
		stacker.vis_refresh_at = t + 0.35
		stacker.hero = me
		stacker.team = state.team or read(E.GetTeamNum, me)
		stacker.t = t
		scan_camps()
		local list = {}
		local hist = {}
		local team = stacker.team
		for _, u in pairs(read(NPCs.GetAll) or {}) do
			if u and read(E.IsAlive, u) and not read(E.IsDormant, u) and read(N.IsVisible, u)
				and not read(N.IsWaitingToSpawn, u) then
				local side = read(E.GetTeamNum, u)
				if side ~= team and (side == 4 or read(N.IsNeutral, u)) and not read(N.IsBoss, u) then
					local nm = read(N.GetUnitName, u) or ""
					if read(N.IsCreep, u) or nm:find("npc_dota_neutral_", 1, true) then
						local key = read(id_fn, u)
						local mob = { u = u, k = key, p = pos_fn(u), hp = read(E.GetHealth, u) or 0 }
						list[#list + 1] = mob
						if key then hist[key] = mob end
					end
				end
			end
		end
		stacker.neutrals = list
		stacker.history = hist
		reconcile_camp_counts(me)
	end

	function stacker.on_entity_destroy(u)
		if not u or not stacker.t then return end
		local key = read(id_fn, u)
		if key and (stacker.states[key] or stacker.history[key]) then
			stacker.on_entity_killed({ target = u })
		end
	end

	function stacker.tick(me, stack_list, now, cur_min, force_ids)
		if not me then return end
		local t = clock()
		if (stacker.hero and not same(stacker.hero, me)) or (stacker.t and t < stacker.t - 0.25) then
			stacker.reset(false)
		end
		stacker.hero = me
		stacker.player = Players.GetLocal() or nil
		stacker.team = state.team or read(E.GetTeamNum, me)
		stacker.pid = state.pid or (Hero.GetPlayerID and read(Hero.GetPlayerID, me)) or 0
		stacker.home = core.fountain(stacker.team)
		stacker.t = t

		local sec = t % 60
		local minute = math.max(120, (math.floor(t / 60) + 1) * 60)
		local first = (stacker.cache.cycle ~= minute)
		if first then
			for _, st in pairs(stacker.states) do st.search = nil end
			stacker.cache.cycle, stacker.cache.scan_at, stacker.refresh = minute, -1, -1
			-- Чистим только истёкшие паузы, чтобы бан кемпа на 180с после 2 ошибок не сбрасывался каждую минуту
			for k, exp_t in pairs(stacker.skip) do
				if (exp_t or 0) <= t then stacker.skip[k] = nil end
			end
			stacker.attempts = {}
			stacker.cache.verify_at = minute + 0.32
			stacker.brain_tick = 0
		end
		if stacker.cache.verify_at and t >= stacker.cache.verify_at then
			stacker.refresh, stacker.cache.verify_at = -1, nil
			if next(stacker.results) and sec < 3 then stacker.cache.verify_at = t + 0.65 end
		end

		scan_camps()
		verify()

		if (not stack_list) or #stack_list == 0 then
			for key, old in pairs(stacker.states) do discard(old); stacker.states[key] = nil end
			return
		end

		local units = scan_env(stack_list, force_ids)
		reconcile_camp_counts(me)
		observe()
		schedule(units)
		for _, st in ipairs(units) do
			run_unit(st)
		end
		stacker.last_tick = t
	end
end

function core.run_farm_group(me, farm_list, now, cur_min)
	if not farm_list or #farm_list == 0 then return end
	core.load_camps()
	if state.farm_skip_min ~= cur_min then
		state.farm_skip = {}
		state.farm_skip_min = cur_min
	end
	local active = {}
	local camp_units = {}
	local camp_neut_cache = {}
	local camp_hp_cache = {}
	local camp_anc_cache = {}
	local function get_neut(c)
		local n = camp_neut_cache[c.id]
		if n == nil then
			n = core.camp_neutrals(c)
			camp_neut_cache[c.id] = n
			local hp, has_anc = 0, false
			for _, m in ipairs(n) do
				if core.alive_npc(m) then
					hp = hp + (Entity.GetHealth(m) or 0)
					if NPC.IsAncient(m) then has_anc = true end
				end
			end
			camp_hp_cache[c.id] = hp
			camp_anc_cache[c.id] = has_anc
		end
		return n, camp_hp_cache[c.id] or 0, camp_anc_cache[c.id] == true
	end
	local function farm_camp_ok(c)
		if not core.is_small_farm_camp(c) then return false end
		if state.camp_cleared[c.id] == cur_min or state.farm_skip[c.id] == cur_min then return false end
		if core.danger_score(c.pos, now) > 0.75 then return false end
		local n, hp, has_anc = get_neut(c)
		if has_anc or #n >= 7 or hp >= 2200 then
			state.farm_skip[c.id] = cur_min
			return false
		end
		return true
	end
	local function count_list(list_c)
		local cnt = 0
		for _, o in ipairs(list_c or {}) do if o then cnt = cnt + 1 end end
		return cnt
	end
	for _, u in ipairs(farm_list) do
		local idx = core.idx(u)
		local up = Entity.GetAbsOrigin(u)
		if up then
			if core.should_flee(u, now, 22, 48, 850) then
				state.unit_camp[idx] = nil
				local own_f = core.fountain(state.team)
				if core.dist2d(up, own_f) > 350 then
					core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "frmflee", 1.2, nil, true)
				end
			else
				local c = state.unit_camp[idx]
				if c and not farm_camp_ok(c) then
					c = nil
					state.unit_camp[idx] = nil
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
	-- Свои маленькие кемпы; 5 крипов делим 3+2
	local n_ok = 0
	for _, cc in ipairs(state.camps or {}) do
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
					return core.dist2d(a.p, a.camp.pos) < core.dist2d(b.p, b.camp.pos)
				end)
				for i = cap + 1, #list_c do
					list_c[i].camp = nil
					state.unit_camp[list_c[i].idx] = nil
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
		state.unit_camp[entry.idx] = c
		camp_units[c.id] = camp_units[c.id] or {}
		camp_units[c.id][#camp_units[c.id] + 1] = entry
	end
	for _, entry in ipairs(active) do
		local own_d = entry.camp and core.dist2d(entry.p, entry.camp.pos) or math.huge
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
						local d_other = core.dist2d(entry.p, ref_c.pos)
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
			local chosen, chosen_d = nil, math.huge
			for cid, list_c in pairs(camp_units) do
				local n_here, ref_c = count_list(list_c), nil
				for _, o in ipairs(list_c) do if o then ref_c = ref_c or o.camp end end
				if ref_c and n_here == 1 and farm_camp_ok(ref_c) then
					local dc = core.dist2d(entry.p, ref_c.pos)
					if dc < chosen_d then chosen_d, chosen = dc, ref_c end
				end
			end
			if (not chosen) and n_groups < max_groups then
				local skip_map = {}
				for k, v in pairs(occupied) do skip_map[k] = v end
				for _, cc in ipairs(state.camps or {}) do
					if (not skip_map[cc.id]) and (not farm_camp_ok(cc)) then skip_map[cc.id] = true end
				end
				chosen = core.pick_camp(entry.p, skip_map, true, cur_min, now)
			end
			if not chosen then
				local best_d = math.huge
				for cid, list_c in pairs(camp_units) do
					local n_here, ref_c = count_list(list_c), nil
					for _, o in ipairs(list_c) do if o then ref_c = ref_c or o.camp end end
					local allowed_cap = (n_u == 5 and n_ok >= 2) and (big_group_used and 2 or 3) or max_cap
					if ref_c and n_here > 0 and n_here < allowed_cap and farm_camp_ok(ref_c) then
						local dc = core.dist2d(entry.p, ref_c.pos)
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
				local wait_c, wait_d = nil, math.huge
				for _, cc in ipairs(state.camps or {}) do
					if core.is_small_farm_camp(cc) and core.danger_score(cc.pos, now) <= 0.75 then
						local dc = core.dist2d(entry.p, cc.pos)
						if dc < wait_d then wait_d = dc; wait_c = cc end
					end
				end
				if wait_c then
					local wp = wait_c.stand_pos or wait_c.pos
					if core.dist2d(entry.p, wp) > 280 then
						core.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wp, "frmwait" .. wait_c.id, 2.0, nil, false)
					end
				end
			end
		end
	end
	local cleared_now = {}
	for _, entry in ipairs(active) do
		local camp = entry.camp
		if camp and not cleared_now[camp.id] then
			local neut = get_neut(camp)
			local d = core.dist2d(entry.p, camp.pos)
			if #neut > 0 then
				local claims = state.unit_claims
				local u_dmg = (NPC.GetTrueMaximumDamage(entry.u)) or 40
				local sorted = {}
				for i = 1, #neut do sorted[i] = neut[i] end
				table.sort(sorted, function(a, b)
					local ra = Entity.GetHealth(a) - (claims[core.idx(a)] or 0)
					local rb = Entity.GetHealth(b) - (claims[core.idx(b)] or 0)
					return ra < rb
				end)
				local tgt = sorted[1]
				for _, cand in ipairs(sorted) do
					if (Entity.GetHealth(cand) - (claims[core.idx(cand)] or 0)) > 0 then tgt = cand; break end
				end
				local tid = core.idx(tgt)
				claims[tid] = (claims[tid] or 0) + u_dmg
				core.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(tgt), "frmhit" .. tid, 1.0, tgt)
				if #neut >= 2 or Entity.GetHealth(tgt) >= 220 then
					core.cast_creep_spells(me, { entry.u }, tgt, now, true)
				end
			elseif d < 220 then
				state.camp_cleared[camp.id] = cur_min
				cleared_now[camp.id] = true
				for _, o in ipairs(camp_units[camp.id] or {}) do
					if o then state.unit_camp[o.idx] = nil end
				end
			else
				core.order_one(entry.u, ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE, camp.pos, "frmmv" .. camp.id, 1.5, nil, false)
			end
		end
	end
end

function zealot.spell(unit, name)
	if not core.alive_npc(unit) then return nil end
	local ab = NPC.GetAbility(unit, name)
	if ab and Entity.IsAbility(ab) and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then
		return ab
	end
	return nil
end

function zealot.ready(unit, ab)
	return ab ~= nil and Entity.IsAbility(ab) and Ability.IsCastable(ab, NPC.GetMana(unit))
end

function zealot.sacrifice_dmg(unit, martyr, hp_bonus, amp)
	local hp = Entity.GetHealth(unit)
	if not martyr then hp = hp * (1 + hp_bonus / 100) end
	return (25 + hp * 0.20) * (1 + amp / 100)
end

function zealot.scan(hero, team, pid, target)
	local units = target and (NPCs.InRadius(Entity.GetAbsOrigin(target), 3500, team, Enum.TeamType.TEAM_FRIEND, true, true) or {}) or (NPCs.GetAll() or {})
	local out = {}
	for _, u in ipairs(units) do
		if u ~= hero and core.alive_npc(u) and not (NPC.IsIllusion(u))
			and Entity.GetTeamNum(u) == team and NPC.IsControllableByPlayer(u, pid) then
			local m = zealot.spell(u, "chen_martyrdom")
			if m or zealot.spell(u, "chen_anoint") then
				out[#out + 1] = { unit = u, martyr = m }
			end
		end
	end
	state.z.creeps = out
end

function zealot.barrier_total(target, dtype)
	local shields = NPC.GetBarriers(target) or {}
	local function sh(kind) return (shields[kind] and shields[kind].current) or 0 end
	local typed = 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then typed = sh("magic")
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then typed = sh("physical")
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then typed = math.max(sh("physical"), sh("magic")) end
	return sh("all") + typed
end

function zealot.prune_in_flight(now)
	local list = state.z.in_flight
	if not list or #list == 0 then return end
	local keep = {}
	for i = 1, #list do
		local e = list[i]
		if e and now < (e.impact_at or 0) and core.attackable(e.target) then
			keep[#keep + 1] = e
		end
	end
	state.z.in_flight = keep
end

function zealot.pending_dmg(target, now)
	zealot.prune_in_flight(now)
	local list = state.z.in_flight
	if not list or #list == 0 then return 0 end
	local tid = core.idx(target)
	local sum = 0
	for i = 1, #list do
		local e = list[i]
		if e and e.tid == tid then
			sum = sum + (e.dmg or 0)
		end
	end
	return sum
end

function zealot.push_in_flight(target, dmg, flight_sec, now)
	if not dmg or dmg <= 0 or not core.attackable(target) then return end
	if not state.z.in_flight then state.z.in_flight = {} end
	state.z.in_flight[#state.z.in_flight + 1] = {
		target = target,
		tid = core.idx(target),
		dmg = dmg,
		impact_at = now + math.max(0.25, flight_sec or 0.45) + 0.12,
	}
end

function zealot.plan(hero, target, ignore_dist, cap_override, include_zealot)
	local innate = NPC.GetAbility(hero, "chen_zealot")
	local talent = NPC.GetAbility(hero, "special_bonus_unique_chen_zealot")
	local hp_bonus = (talent and Ability.GetLevel(talent) > 0) and core.special(innate, "bonus_hp", 25) or 0
	local amp = core.special(innate, "damage_bonus", 0)
	local tpos = Entity.GetAbsOrigin(target)
	local ref_martyr = nil
	local candidates = {}
	for _, row in ipairs(state.z.creeps) do
		local u = row.unit
		if core.alive_npc(u) then
			if row.martyr and not ref_martyr then ref_martyr = row.martyr end
			if row.martyr and zealot.ready(u, row.martyr) then
				local r = Ability.GetCastRange(row.martyr); if r <= 0 then r = 500 end
				if ignore_dist or core.dist2d(Entity.GetAbsOrigin(u), tpos) <= r then
					candidates[#candidates + 1] = {
						unit = u,
						is_martyr = true,
						hp = Entity.GetHealth(u),
						raw = zealot.sacrifice_dmg(u, row.martyr, hp_bonus, amp),
					}
				end
			elseif not row.martyr and zealot.ready(u, zealot.spell(u, "chen_anoint")) then
				if ignore_dist or core.dist2d(Entity.GetAbsOrigin(u), tpos) <= 500 then
					candidates[#candidates + 1] = {
						unit = u,
						is_martyr = false,
						hp = Entity.GetHealth(u),
						raw = zealot.sacrifice_dmg(u, nil, hp_bonus, amp),
					}
				end
			end
		end
	end
	if include_zealot and innate and Entity.IsAbility(innate) and not Ability.IsPassive(innate)
		and Ability.GetLevel(innate) > 0 and Ability.IsCastable(innate, NPC.GetMana(hero)) then
		local hpos = Entity.GetAbsOrigin(hero)
		if ignore_dist or (hpos and core.dist2d(hpos, tpos) <= 500) then
			local z_hp = core.special(innate, "health_min", 0)
			if z_hp <= 0 then
				local lvl = (NPC.GetCurrentLevel(hero)) or 1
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
	local barrier = zealot.barrier_total(target, dtype)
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

function zealot.find_replacement_zealot(target, used, hero_opt)
	local tpos = Entity.GetAbsOrigin(target)
	if not tpos then return nil, nil end
	local pid = state.pid or 0
	local function pick_from(list, max_t_dist)
		for _, cand in ipairs(list or {}) do
			if cand and cand ~= hero_opt and core.alive_npc(cand) and not (NPC.IsIllusion(cand))
				and Entity.GetTeamNum(cand) == state.team and NPC.IsControllableByPlayer(cand, pid) then
				local cid = core.idx(cand)
				if not used[cid] then
					local cpos = max_t_dist and Entity.GetAbsOrigin(cand) or nil
					if (not max_t_dist) or (cpos and tpos and core.dist2d(cpos, tpos) <= max_t_dist) then
						local m = zealot.spell(cand, "chen_martyrdom")
						if m and zealot.ready(cand, m) then return cand, cid end
					end
				end
			end
		end
		return nil, nil
	end
	local cand, cid = pick_from(NPCs.InRadius(tpos, 650, state.team, Enum.TeamType.TEAM_FRIEND, true, true), nil)
	if cand then return cand, cid end
	if hero_opt then
		local hpos = Entity.GetAbsOrigin(hero_opt)
		if hpos then
			cand, cid = pick_from(NPCs.InRadius(hpos, 700, state.team, Enum.TeamType.TEAM_FRIEND, true, true), 900)
			if cand then return cand, cid end
		end
	end
	return nil, nil
end

function zealot.advance(now)
	local z = state.z
	local c = z.chain
	if not c then return end
	if not core.attackable(c.target) then
		z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.10
		return
	end
	if now > (c.deadline or 0) then
		core.log("[Z] abort (deadline)")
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

	if c.needs_zealot and not c.zealot_done then
		if not c.zealot_cast then
			local me_z = core.local_chen()
			if me_z and core.cast_hero(me_z, "zealot") then
				c.zealot_cast = true
				c.zealot_at = now
				c.zealot_seen_cd = false
				c.deadline = math.max(c.deadline or 0, now + 3.5)
			else
				c.zealot_done = true
				core.log("[Z] zealot_summon_fail")
			end
		else
			local me_z = core.local_chen()
			local innate = me_z and NPC.GetAbility(me_z, "chen_zealot") or nil
			local z_phase = innate and Entity.IsAbility(innate) and Ability.IsInAbilityPhase and (Ability.IsInAbilityPhase(innate) == true) or false
			local z_cd = innate and Entity.IsAbility(innate) and not Ability.IsCastable(innate, NPC.GetMana(me_z)) or false
			if z_phase or z_cd then c.zealot_seen_cd = true end
			local cand, cid = zealot.find_replacement_zealot(c.target, used, me_z)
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
			elseif (not z_phase) and (not c.zealot_seen_cd) and (now - (c.zealot_at or now)) >= 0.55 then
				c.zealot_done = true
				z.scan_at = now + 1.0
				core.log("[Z] zealot_timeout (no cd)")
			elseif (not z_phase) and (now - (c.zealot_at or now)) >= 2.00 then
				c.zealot_done = true
				z.scan_at = now + 1.0
				core.log("[Z] zealot_timeout")
			end
		end
	end

	for i = 1, #c.steps do
		local st = states[i]
		local u = c.steps[i]
		if st == "sacrifice" then
			local dt = now - (sent[i] or now)
			local dt_first = now - (first_sent[i] or sent[i] or now)
			if not core.alive_npc(u) then
				if dt_first >= 0.20 then
					zealot.push_in_flight(c.target, (c.step_raw[i] or 0) * mult, flight[i] or 0.45, now)
					states[i] = "done"
				else
					states[i] = "skip"
				end
			else
				local m = zealot.spell(u, "chen_martyrdom")
				local in_phase = m and Entity.IsAbility(m) and Ability.IsInAbilityPhase and (Ability.IsInAbilityPhase(m) == true) or false
				if (not m or not zealot.ready(u, m)) and (not in_phase) and dt >= 0.25 then
					zealot.push_in_flight(c.target, (c.step_raw[i] or 0) * mult, flight[i] or 0.45, now)
					states[i] = "done"
				elseif (not in_phase) and dt >= (c.manual and 1.80 or 0.70) then
					if (retries[i] or 0) < 2 and not invuln then
						local cr = m and Ability.GetCastRange(m) or 500; if cr <= 0 then cr = 500 end
						local dist = core.dist2d(Entity.GetAbsOrigin(u), tpos)
						if c.manual or dist <= cr then
							if m then Ability.CastTarget(m, c.target) end
							sent[i] = now
							flight[i] = dist / 1000
							retries[i] = (retries[i] or 0) + 1
							c.deadline = math.max(c.deadline or 0, now + 2.5)
						else
							states[i] = "skip"
						end
					else
						states[i] = "skip"
					end
				end
			end
		elseif st == "anoint" then
			local dt = now - (sent[i] or now)
			if not core.alive_npc(u) then
				local cand, cid = zealot.find_replacement_zealot(c.target, used)
				if cand then
					c.steps[i] = cand
					used[cid] = true
					states[i] = "ready"
					c.step_is_martyr[i] = true
					anointed[i] = true
				elseif dt >= 0.45 then
					states[i] = "skip"
				end
			elseif zealot.spell(u, "chen_martyrdom") then
				states[i] = "ready"
				c.step_is_martyr[i] = true
				anointed[i] = true
			elseif dt >= 0.95 then
				states[i] = "skip"
			end
		elseif st == "approach" then
			local dt = now - (sent[i] or now)
			if not core.alive_npc(u) then
				states[i] = "skip"
			elseif dt >= 2.20 then
				states[i] = "skip"
			else
				local dist = core.dist2d(Entity.GetAbsOrigin(u), tpos)
				if dist <= 520 or zealot.spell(u, "chen_martyrdom") then
					states[i] = "ready"
				elseif (now - (c.move_at or 0)) >= 0.35 then
					c.move_at = now
					local pl = Players.GetLocal() or nil
					if pl then
						Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, tpos, nil,
							ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, nil, false)
					end
					c.deadline = math.max(c.deadline or 0, now + 2.5)
				end
			end
		end
	end

	local pending = zealot.pending_dmg(c.target, now)
	local eff_hp = Entity.GetHealth(c.target) + zealot.barrier_total(c.target, c.dtype) - pending
	local queued_dmg = 0
	for i = 1, #c.steps do
		if states[i] == "sacrifice" or states[i] == "anoint" or states[i] == "approach" or (states[i] == "ready" and anointed[i]) then
			queued_dmg = queued_dmg + (c.step_raw[i] or 0) * mult
		end
	end

	if c.manual then
		-- По одному крипу: Anoint -> Martyrdom
		local busy_now = false
		for i = 1, #c.steps do
			local st = states[i]
			if st == "anoint" or st == "sacrifice" or st == "approach" then
				busy_now = true; break
			end
		end
		if (not busy_now) and (not invuln) then
			local me_ks = core.local_chen()
			if me_ks and ui.ks_on and ui.ks_on:Get() and core.run_killsteal(me_ks, now, c.target) then
				z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.12
				return
			end
			for i = 1, #c.steps do
				if states[i] == "ready" then
					local u = c.steps[i]
					local step_dmg = (c.step_raw[i] or 0) * mult
					if not core.alive_npc(u) then
						states[i] = "skip"
					else
						local dist = core.dist2d(Entity.GetAbsOrigin(u), tpos)
						local m = zealot.spell(u, "chen_martyrdom")
						if m then
							if zealot.ready(u, m) and dist <= 1200 then
								Ability.CastTarget(m, c.target)
								states[i] = "sacrifice"
								sent[i] = now
								first_sent[i] = now
								flight[i] = dist / 1000
								c.deadline = math.max(c.deadline or 0, now + 3.0)
								break
							else
								states[i] = "skip"
							end
						else
							local an = zealot.spell(u, "chen_anoint")
							if zealot.ready(u, an) and dist <= 520 then
								Ability.CastNoTarget(an)
								states[i] = "anoint"
								anointed[i] = true
								sent[i] = now
								c.deadline = math.max(c.deadline or 0, now + 2.8)
								break
							elseif zealot.ready(u, an) and dist <= 1200 then
								states[i] = "approach"
								sent[i] = now
								c.move_at = now
								local pl = Players.GetLocal() or nil
								if pl then
									Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, tpos, nil,
										ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, nil, false)
								end
								c.deadline = math.max(c.deadline or 0, now + 3.2)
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
			if not core.alive_npc(u) then
				states[i] = "skip"
			elseif is_an or eff_hp > queued_dmg then
				local dist = core.dist2d(Entity.GetAbsOrigin(u), tpos)
				local m = zealot.spell(u, "chen_martyrdom")
				if m then
					local cr = Ability.GetCastRange(m); if cr <= 0 then cr = 500 end
					if zealot.ready(u, m) and dist <= cr then
						Ability.CastTarget(m, c.target)
						states[i] = "sacrifice"
						sent[i] = now
						first_sent[i] = now
						flight[i] = dist / 1000
						c.deadline = math.max(c.deadline or 0, now + 2.2)
						if not is_an then queued_dmg = queued_dmg + step_dmg end
					elseif (not zealot.ready(u, m)) or (dist > cr and (now - (c.started_at or now)) >= 0.35) then
						states[i] = "skip"
					end
				else
					local an = zealot.spell(u, "chen_anoint")
					if zealot.ready(u, an) and dist <= 500 then
						Ability.CastNoTarget(an)
						states[i] = "anoint"
						anointed[i] = true
						sent[i] = now
						c.deadline = math.max(c.deadline or 0, now + 2.2)
						queued_dmg = queued_dmg + step_dmg
					elseif (not zealot.ready(u, an)) or (dist > 500 and (now - (c.started_at or now)) >= 0.35) then
						states[i] = "skip"
					end
				end
			end
		end
	end

	local active = (c.needs_zealot and not c.zealot_done) and 1 or 0
	for i = 1, #c.steps do
		local st = states[i]
		if st == "anoint" or st == "sacrifice" or st == "approach" or (st == "ready" and (anointed[i] or c.manual)) then
			active = active + 1
		end
	end
	if active == 0 then
		z.chain, z.armed, z.automatic, z.scan_at = nil, nil, nil, now + 0.12
	end
end

function zealot.player_id(hero)
	local pl = Players.GetLocal() or nil
	if pl and Player.GetPlayerID then
		local id = Player.GetPlayerID(pl)
		if type(id) == "number" then return id end
	end
	if hero and Hero.GetPlayerID then
		local id = Hero.GetPlayerID(hero)
		if type(id) == "number" then return id end
	end
	return state.pid or 0
end

function zealot.target_near_cursor(me)
	local cur = Input.GetWorldCursorPos() or nil
	if cur then
		local best, bd = nil, 420
		for _, h in ipairs(Heroes.GetAll() or {}) do
			if core.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
				local d = core.dist2d(Entity.GetAbsOrigin(h), cur)
				if d < bd then best, bd = h, d end
			end
		end
		if best then return best end
	end
	if Input and Input.GetNearestHeroToCursor then
		local h = Input.GetNearestHeroToCursor(state.team, Enum.TeamType.TEAM_ENEMY)
		if h and core.attackable(h) and not NPC.IsIllusion(h) then return h end
	end
	return nil
end

function zealot.run_autosave(me, now)
	local z = state.z
	if not (ui.z_autosave and ui.z_autosave:Get()) then
		z.save_anoint = nil
		return false
	end
	if z.chain or z.armed then return false end
	if z.save_cd and now < z.save_cd - 5.0 then z.save_cd = 0 end

	local sa = z.save_anoint
	if sa then
		local dt = now - (sa.at or now)
		local tgt = sa.target
		if dt < 0 or dt > 1.8 or not tgt or not core.alive_npc(tgt)
			or NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			or NPC.HasState(tgt, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
			or NPC.HasModifier(tgt, "modifier_ice_blast") then
			z.save_anoint = nil
			return false
		end
		local caster = sa.unit
		local m = (caster and core.alive_npc(caster)) and zealot.spell(caster, "chen_martyrdom") or nil
		if not (m and zealot.ready(caster, m)) then
			if (not caster) or (not core.alive_npc(caster)) then
				local cand = zealot.find_replacement_zealot(tgt, {}, me)
				if cand then
					caster = cand
					sa.unit = cand
					m = zealot.spell(cand, "chen_martyrdom")
				end
			end
		end
		if m and zealot.ready(caster, m) then
			local cr = Ability.GetCastRange(m); if cr <= 0 then cr = 500 end
			local cpos, tpos = Entity.GetAbsOrigin(caster), Entity.GetAbsOrigin(tgt)
			if cpos and tpos and core.dist2d(cpos, tpos) <= cr then
				Ability.CastTarget(m, tgt)
				z.save_anoint = nil
				z.save_cd = now + 0.85
				return true
			end
		end
		if dt >= 0.45 then z.save_anoint = nil; return false end
		return true
	end

	if now < (z.save_cd or 0) then return false end
	local thr = (ui.z_autosave_hp and ui.z_autosave_hp:Get()) or 35
	local low_allies = {}
	for _, atr in pairs(state.allies or {}) do
		if atr.alive and atr.pos and not atr.invuln and not atr.out and not atr.ice_blast
			and atr.hp_pct <= thr then
			low_allies[#low_allies + 1] = atr
		end
	end
	if #low_allies == 0 then return false end
	table.sort(low_allies, function(a, b) return a.hp_pct < b.hp_pct end)

	local pid = zealot.player_id(me)
	for _, best_ally in ipairs(low_allies) do
		local tpos = best_ally.pos
		if best_ally.u and tpos then
			local list = NPCs.InRadius(tpos, 1200, state.team, Enum.TeamType.TEAM_FRIEND, true, true) or {}
			local best_m, best_m_ab, best_m_d = nil, nil, 1e9
			local best_a, best_a_ab, best_a_d = nil, nil, 1e9
			for _, u in ipairs(list) do
				if u ~= me and core.alive_npc(u) and not (NPC.IsIllusion(u))
					and Entity.GetTeamNum(u) == state.team and NPC.IsControllableByPlayer(u, pid) then
					local upos = Entity.GetAbsOrigin(u)
					if upos then
						local d = core.dist2d(upos, tpos)
						local m = zealot.spell(u, "chen_martyrdom")
						if m and zealot.ready(u, m) then
							local cr = Ability.GetCastRange(m); if cr <= 0 then cr = 500 end
							if d <= cr and d < best_m_d then
								best_m, best_m_ab, best_m_d = u, m, d
							end
						elseif not best_m then
							local an = zealot.spell(u, "chen_anoint")
							if an and zealot.ready(u, an) and d <= 500 and d < best_a_d then
								best_a, best_a_ab, best_a_d = u, an, d
							end
						end
					end
				end
			end
			if best_m and best_m_ab then
				Ability.CastTarget(best_m_ab, best_ally.u)
				z.save_cd = now + 0.85
				return true
			end
			if best_a and best_a_ab then
				Ability.CastNoTarget(best_a_ab)
				z.save_anoint = { unit = best_a, target = best_ally.u, at = now }
				z.save_cd = now + 0.35
				return true
			end
		end
	end
	return false
end

function zealot.tick(me, now)
	local z = state.z
	zealot.prune_in_flight(now)

	if ui.z_resurrect and ui.z_resurrect:Get() and (now - state.last_zealot_t) > 2.0 then
		local ok, zab = core.can_cast(me, "zealot", false)
		if ok and zab and not Ability.IsPassive(zab) then
			local has_z = false
			for _, u in ipairs(state.units) do
				if zealot.spell(u, "chen_martyrdom") then has_z = true; break end
			end
			if not has_z then
				if core.cast_hero(me, "zealot") then
				end
			end
		end
	end

	if not Input.IsInputCaptured() then
		local b_dn = (ui.z_burst_key and ui.z_burst_key.IsDown and ui.z_burst_key:IsDown()) or false
		if b_dn and not z.burst_was then
			z.burst_was = true
			if not z.chain then
				local prev_lock = state.combo_locked
				local btgt = core.combo_target(me)
				if not state.combo_held then state.combo_locked = prev_lock end
				if btgt and core.attackable(btgt) then
					if ui.ks_on and ui.ks_on:Get() and core.run_killsteal(me, now, btgt) then
						return
					end
					local pid = zealot.player_id(me)
					local cap = (ui.z_burst_creeps and ui.z_burst_creeps:Get()) or 4
					zealot.scan(me, state.team, pid, btgt)
					local full = zealot.plan(me, btgt, true, 5)
					local btpos = Entity.GetAbsOrigin(btgt)
					local steps, step_raw, step_is_martyr = {}, {}, {}
					for i = 1, #full.steps do
						if #steps >= cap then break end
						local su = full.steps[i]
						if core.alive_npc(su) and core.dist2d(Entity.GetAbsOrigin(su), btpos) <= 1200 then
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
							ch.used[core.idx(ch.steps[i])] = true
						end
						z.chain, z.preview, z.armed, z.automatic = ch, nil, nil, nil
						zealot.advance(now)
						return
					end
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
		zealot.advance(now)
		if not z.chain and not z.armed then z.automatic = nil end
		return
	end
	if zealot.run_autosave(me, now) then return end
	if (now - (z.scan_at or 0)) < 0.16 then return end
	z.scan_at = now
	local pid = zealot.player_id(me)
	local tgt = z.armed or zealot.target_near_cursor(me)
	if not z.armed and ui.z_autokill and ui.z_autokill:Get() then
		zealot.scan(me, state.team, pid, nil)
		local lowest = nil
		for _, h in ipairs(Heroes.GetAll() or {}) do
			if core.attackable(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h) then
				local hp = Entity.GetHealth(h)
				local eff_hp = hp - zealot.pending_dmg(h, now)
				if eff_hp > 0 then
					local p = zealot.plan(me, h, false, nil, true)
					if (not lowest or eff_hp < lowest) and p.amount >= eff_hp and (#p.steps > 0 or p.needs_zealot) then
						lowest, tgt = eff_hp, h
					end
				end
			end
		end
		if lowest then
			z.armed, z.automatic = tgt, true
		end
	end
	z.preview = nil
	if not tgt or not core.attackable(tgt) then z.armed, z.automatic = nil, nil; return end
	local eff_hp = Entity.GetHealth(tgt) - zealot.pending_dmg(tgt, now)
	if eff_hp <= 0 then z.armed, z.automatic = nil, nil; return end
	zealot.scan(me, state.team, pid, tgt)
	z.preview = zealot.plan(me, tgt, false, nil, true)
	if z.automatic and z.preview.amount < eff_hp then z.armed, z.automatic = nil, nil; return end
	if z.armed and z.preview.amount >= eff_hp and (#z.preview.steps > 0 or z.preview.needs_zealot) then
		local ch = z.preview
		ch.states, ch.sent, ch.first_sent, ch.retries, ch.flight, ch.used, ch.anointed = {}, {}, {}, {}, {}, {}, {}
		for i = 1, #ch.steps do
			ch.states[i] = "ready"
			ch.retries[i] = 0
			ch.used[core.idx(ch.steps[i])] = true
		end
		ch.started_at = now
		ch.deadline = now + 3.0
		z.chain, z.preview, z.armed = ch, nil, nil
		zealot.advance(now)
	end
end

function core.update_trackers(me, now)
	if state.trackers_t and now >= state.trackers_t and now < (state.trackers_t + 0.05) and state.allies and next(state.allies) then
		return
	end
	state.trackers_t = now
	local allies, enemies = {}, {}
	local vis_a, tot_a = 0, 0
	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and NPCs.Contains(h) and not NPC.IsIllusion(h) then
			local id = core.idx(h)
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
				local prev = state.allies[id]
				if prev and prev.hp and alive and now > (prev.t or now) then
					local dt = now - prev.t
					if dt >= 0.05 and dt <= 0.5 and hp < prev.hp then
						rec.dot = core.clamp((prev.hp - hp) / dt, 0, 800)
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
						local spd = (NPC.GetMoveSpeed(h)) or 320
						state.enemy_mem[id] = { pos = pos, at = now, speed = spd, unit = h }
						core.update_unit_vel(h, pos, now)
					end
					if (not dorm) and pos and NPC.HasModifier(h, "modifier_teleporting") then
						state.tp_arrivals[id] = { pos = pos, until_t = now + 3.5 }
					end
				else
					state.enemy_mem[id] = nil
					state.tp_arrivals[id] = nil
					state.vel[id] = nil
				end
			end
		end
	end
	state.allies, state.enemies = allies, enemies
	state.vis_alive = vis_a
	local miss = tot_a - vis_a
	if tot_a > 0 and miss >= 3 then state.threat_state = "DARK"
	elseif tot_a > 0 and miss >= 2 then state.threat_state = "RISK"
	else state.threat_state = "SAFE" end

	for k, p in pairs(state.projs) do
		if now > (p.impact_at or 0) + 0.3 then state.projs[k] = nil end
	end
	for id, tp in pairs(state.tp_arrivals) do
		if now > (tp.until_t or 0) then state.tp_arrivals[id] = nil end
	end
	for id, sh in pairs(state.stack_hits) do
		if now > (sh.at or 0) + 4.0 then state.stack_hits[id] = nil end
	end
end

function core.count_enemies(pos, rad)
	local cnt, md = 0, math.huge
	if not pos then return 0, md end
	for _, tr in pairs(state.enemies) do
		if tr.alive and tr.vis and tr.pos and not tr.invuln and not tr.out then
			local d = core.dist2d(pos, tr.pos)
			if d <= rad then cnt = cnt + 1; if d < md then md = d end end
		end
	end
	return cnt, md
end

function core.incoming_dmg(ai, now, win)
	local tot = (state.allies[ai] and state.allies[ai].dot or 0) * win
	for _, p in pairs(state.projs) do
		if p.tgt_idx == ai and p.impact_at >= now - 0.06 and p.impact_at <= now + win then
			tot = tot + (p.dmg or 0)
		end
	end
	return tot
end

function core.item_widget_for(id)
	for _, grp in ipairs({
		{ "items_imp", cfg.ITEMS_IMP },
		{ "items_semi", cfg.ITEMS_SEMI },
		{ "items_other", cfg.ITEMS_OTHER },
		{ "items_add", cfg.ITEMS_ADD },
		{ "items_neu", cfg.ITEMS_NEU },
	}) do
		for _, k in ipairs(grp[2]) do
			if k == id then return grp[1] end
		end
	end
	return nil
end

function core.item_enabled(id)
	local def = cfg.ITEMS[id]
	if not def then return false end
	local wk = core.item_widget_for(id)
	local w = wk and ui[wk]
	return (w ~= nil) and w:Get(def.menu) or false
end

function core.team_count_allies(pos, rad)
	local cnt = 0
	if not pos then return 0 end
	for _, atr in pairs(state.allies) do
		if atr.alive and atr.pos and core.dist2d(pos, atr.pos) <= rad then
			cnt = cnt + 1
		end
	end
	return cnt
end

function core.run_hog_save(me, now)
	if not (ui.hog_on and ui.hog_on:Get()) then state.hog_alert = nil; return false end
	local ok, hog = core.can_cast(me, "hand_of_god", false)
	if not ok or not hog or (now - state.last_hog_t) < 1.0 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local cp = ((Ability.GetCastPoint(hog)) or 0.30) + core.ping() + 0.12
	local a_thr, s_thr, min_a = ui.hog_ally_hp:Get(), ui.hog_self_hp:Get(), 3
	local purge_ok = ui.hog_purge:Get() and core.has_purge_talent(me)
	local hog_off = state.hud.hog_disabled
	local hurt, tgt, rsn, tgt_lethal = 0, nil, nil, false
	for ai, atr in pairs(state.allies) do
		local h_name = atr.u and NPC.GetUnitName(atr.u) or ""
		local is_off = (h_name ~= "" and hog_off and hog_off[h_name] == true)
		if atr.alive and atr.pos and not atr.invuln and not atr.grave and not atr.ice_blast and not is_off then
			local thr = core.same(atr.u, me) and s_thr or a_thr
			local n_en, min_d = core.count_enemies(atr.pos, 950)
			local inc = ui.hog_proj:Get() and core.incoming_dmg(ai, now, cp + 0.25) or 0
			local lethal = inc > 0 and (atr.hp - inc) <= math.max(85, atr.max_hp * 0.12)
			local danger = (n_en > 0) or (inc > 0) or (atr.dot > 35)
			if danger and atr.hp_pct <= 55 then hurt = hurt + 1 end
			local save, r = false, nil
			if lethal then save, r = true, "LETHAL"
			elseif danger and atr.hp_pct <= thr then save, r = true, string.format("HP %.0f%%", atr.hp_pct)
			elseif purge_ok and danger and (atr.stunned or atr.silenced) and atr.hp_pct <= thr + 20 and min_d <= 750 then save, r = true, "PURGE" end
			if (not save) and atr.hp_pct <= thr and (now - (state.hog_dbg_t or 0)) >= 1.5 then
				state.hog_dbg_t = now
				core.log(string.format("[HOG] skip %s hp=%.0f%% thr=%.0f%% n_en=%d inc=%.0f dot=%.0f", h_name, atr.hp_pct, thr, n_en, inc, atr.dot or 0))
			end
			if save then
				if ui.hog_mek_first:Get() and not lethal and atr.hp_pct > 15 and core.dist2d(mp, atr.pos) <= 1150 then
					for _, mid in ipairs(cfg.HOG_FIRST_ITEMS) do
						if ui.items_on:Get() and core.item_enabled(mid) and core.cast_hero(me, mid) then return true end
					end
				end
				tgt, rsn, tgt_lethal = atr, r, lethal; break
			end
		end
	end
	if (not tgt) and hurt >= min_a then tgt, rsn, tgt_lethal = state.allies[core.idx(me)], "TEAM x" .. hurt, false end
	if tgt and ui.df_before_hog and ui.df_before_hog:Get() and (not tgt_lethal) and tgt.hp_pct > 15 then
		local df_ok, df = core.can_cast(me, "divine_favor", false)
		local df_cp = ((df and Ability.GetCastPoint(df)) or 0.30) + core.ping() + 0.12
		if (now - (state.last_df_t or 0)) < df_cp then return true end
		if df_ok and df then
			local cr = core.cast_range(me, df, cfg.SPELLS.divine_favor)
			local df_thr = (ui.df_hp and ui.df_hp:Get()) or 62
			local df_tgt, df_hp = nil, 101
			if tgt.alive and tgt.pos and not tgt.invuln and not tgt.has_df and tgt.hp_pct <= df_thr and core.dist2d(mp, tgt.pos) <= cr then
				df_tgt = tgt
			else
				for _, atr in pairs(state.allies) do
					if atr.alive and atr.pos and not atr.invuln and not atr.has_df
						and atr.hp_pct <= df_thr and core.dist2d(mp, atr.pos) <= cr
						and atr.hp_pct < df_hp then
						df_hp = atr.hp_pct; df_tgt = atr
					end
				end
			end
			if df_tgt and core.cast_hero(me, "divine_favor", df_tgt.u, df_tgt.pos) then
				return true
			end
		end
	end
	if tgt and core.cast_hero(me, "hand_of_god") then
		local un = NPC.GetUnitName(tgt.u) or ""
		local msg = un:gsub("^npc_dota_hero_", ""):upper() .. " • " .. tostring(rsn)
		state.hog_alert = { text = msg, until_at = now + 3.0 }
		return true
	end
	return false
end

function core.run_divine_favor(me, now, in_combo)
	if (now - state.last_df_t) < 0.35 then return false end
	local ok, df = core.can_cast(me, "divine_favor", false)
	if not ok or not df then return false end
	local mp, cr, thr = Entity.GetAbsOrigin(me), core.cast_range(me, df, cfg.SPELLS.divine_favor), ui.df_hp:Get()
	local best, bhp = nil, 101
	for ai, atr in pairs(state.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.has_df and core.dist2d(mp, atr.pos) <= cr then
			local n_en = core.count_enemies(atr.pos, 950)
			local danger = (n_en > 0) or (atr.dot > 20) or (core.incoming_dmg(ai, now, 0.8) > 0)
			local want = (in_combo and ui.df_combo:Get() and n_en > 0 and atr.hp_pct <= 92)
				or (ui.df_auto:Get() and ((danger and atr.hp_pct <= thr) or atr.hp_pct <= math.min(thr, 38)))
			if want and atr.hp_pct < bhp then bhp = atr.hp_pct; best = atr end
		end
	end
	if best then return core.cast_hero(me, "divine_favor", best.u, best.pos) end
	return false
end

function core.run_support_items(me, now)
	if not (ui.items_on:Get() and ui.sup_allies:Get()) or (now - state.last_sup_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local heal_hp, save_hp, aoe_min = ui.sup_heal_hp:Get(), ui.sup_save_hp:Get(), ui.sup_aoe_min:Get()
	local neu_hp = (ui.neu_save_hp and ui.neu_save_hp:Get()) or save_hp
	local allies_n = core.team_count_allies(mp, 1200)
	for _, id in ipairs(cfg.SUP_ITEMS) do
		local def = cfg.ITEMS[id]
		if def and core.item_enabled(id) then
			local ok, ent = core.can_cast(me, id, false)
			if ok and ent then
				local cr = core.cast_range(me, ent, def)
				local req_team = (def.team and ui[def.team] and ui[def.team]:Get()) or 1
				if def.aoe then
					if core.count_enemies(mp, 950) >= aoe_min and allies_n >= req_team and core.cast_hero(me, id) then state.last_sup_t = now; return true end
				elseif def.heal and def.target == "none" then
					if allies_n >= req_team then
						for _, atr in pairs(state.allies) do
							if atr.alive and atr.pos and core.dist2d(mp, atr.pos) <= 1150 and atr.hp_pct <= heal_hp and core.count_enemies(atr.pos, 950) > 0 then
								if core.cast_hero(me, id) then state.last_sup_t = now; return true end
							end
						end
					end
				elseif def.target == "ally" then
					local thr = def.save and save_hp or heal_hp
					local best, bhp = nil, thr + 1
					for _, atr in pairs(state.allies) do
						if atr.alive and atr.pos and not atr.invuln and core.dist2d(mp, atr.pos) <= cr and atr.hp_pct < bhp and core.count_enemies(atr.pos, 950) > 0 then
							bhp = atr.hp_pct; best = atr
						end
					end
					if best and core.cast_hero(me, id, best.u, best.pos) then state.last_sup_t = now; return true end
				end
			end
		end
	end
	for _, id in ipairs(cfg.NEU_DEF) do
		local def = cfg.ITEMS[id]
		if def and core.item_enabled(id) then
			local ok, ent = core.can_cast(me, id, false)
			if ok and ent then
				if id == "n_mana" and (NPC.GetMana(me) * 100 / math.max(1, NPC.GetMaxMana(me))) <= 35 then
					if core.cast_hero(me, id) then state.last_sup_t = now; return true end
				elseif def.target == "none" and core.hp_pct(me) <= neu_hp and core.count_enemies(mp, 900) > 0 then
					if core.cast_hero(me, id) then state.last_sup_t = now; return true end
				elseif def.target == "ally" and core.hp_pct(me) <= math.max(neu_hp, heal_hp) and core.count_enemies(mp, 900) > 0 then
					if core.cast_hero(me, id, me, mp) then state.last_sup_t = now; return true end
				elseif def.target == "pos" and core.hp_pct(me) <= math.max(neu_hp, heal_hp) and core.count_enemies(mp, 900) > 0 then
					if core.cast_hero(me, id, nil, mp) then state.last_sup_t = now; return true end
				end
			end
		end
	end
	return false
end

function core.run_wand(me, now)
	if not ui.items_on:Get() or (now - state.last_wand_t) < 0.35 then return false end
	if core.hp_pct(me) > ui.wand_hp:Get() or core.count_enemies(Entity.GetAbsOrigin(me), 1000) == 0 then return false end
	for _, id in ipairs({ "wand", "faerie" }) do
		if core.item_enabled(id) then
			local ok, ent = core.can_cast(me, id, false)
			if ok and ent then
				local chg = (id == "faerie") or ((Ability.GetCurrentCharges(ent) or 0) > 0)
				if chg and core.cast_hero(me, id) then state.last_wand_t = now; return true end
			end
		end
	end
	return false
end

function core.run_interrupt(me, now)
	if not ui.int_on:Get() or (now - state.last_int_t) < 0.12 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(state.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln then
			local is_tp = NPC.HasModifier(etr.u, "modifier_teleporting")
			local is_ch = NPC.IsChannellingAbility(etr.u)
			if (is_tp and ui.int_tp:Get()) or (is_ch and ui.int_chan:Get()) then
				for _, id in ipairs(cfg.INT_ITEMS) do
					if ui.items_on:Get() and ui.int_tools:Get(cfg.ITEMS[id].menu) then
						local ok, ent = core.can_cast(me, id, false)
						if ok and ent and core.dist2d(mp, etr.pos) <= core.cast_range(me, ent, cfg.ITEMS[id]) then
							if core.cast_hero(me, id, etr.u, etr.pos) then
								state.last_int_t = now
								return true
							end
						end
					end
				end

				local rem_t = 3.0
				if is_tp then
					local mod = NPC.GetModifier(etr.u, "modifier_teleporting")
					if mod then
						local dt_end = Modifier.GetDieTime(mod)
						if type(dt_end) == "number" and dt_end > now then
							rem_t = core.clamp(dt_end - now, 0.35, 5.0)
						end
					end
				end

				local best_chase, best_d = nil, 1101
				for _, u in ipairs(state.units) do
					if core.alive_npc(u) and not core.muted(u) and not core.unit_casting(u, core.idx(u), now) then
						local up = Entity.GetAbsOrigin(u)
						local uid = core.idx(u)
						if ui.int_tools:Get("enraged_wildkin_hurricane") and core.try_hurricane_vector(me, u, etr.u, now) then
							state.last_int_t = now
							state.int_chase[uid] = nil
							return true
						end
						for _, sp in ipairs(core.unit_spells(u, uid, now)) do
							if cfg.INT_CREEP_SPELLS[sp.name] and Ability.IsCastable(sp.ab, NPC.GetMana(u)) then
								local mkey = (sp.name == "mud_golem_hurl_big_boulder") and "mud_golem_hurl_boulder" or sp.name
								local is_root = (cfg.DISABLE_KIND[sp.name] == "root")
								local listed = false
								for _, cs in ipairs(cfg.INT_CREEP_LIST) do
									if cs.name == mkey then listed = true; break end
								end
								local allowed = (not listed) or (ui.int_tools:Get(mkey) == true)
								if is_root and not (is_tp and ui.int_tp:Get()) then allowed = false end
								if allowed then
									local kind, ct, cpos, lock_ex = core.eval_creep_spell(u, sp, etr.u, now, false, true)
									if kind and sp.name ~= "enraged_wildkin_hurricane" and core.can_order() then
										state.last_int_t = now
										state.int_chase[uid] = nil
										state.busy[uid] = true
										core.lock_cast(u, uid, sp.ab, lock_ex or 0.14, now)
										core.issue_unit(kind, ct, cpos, u, sp.ab, true)
										return true
									else
										local spec = core.creep_spell_spec(sp)
										local cr = (sp.cr and sp.cr > 0) and sp.cr
											or core.special_any(sp.ab, spec.radius_keys, spec.radius or 250)
										local d = core.dist2d(up, etr.pos)
										if d > cr and d <= 1100 and d < best_d then
											local ms = (NPC.GetMoveSpeed(u)) or 320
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

				if best_chase then
					local buid = core.idx(best_chase)
					state.int_chase[buid] = { target = etr.u, until_t = now + 0.55 }
					core.order_one(best_chase, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, etr.pos, "intmv" .. core.idx(etr.u), 0.25, nil, true)
					return true
				end
			end
		end
	end
	return false
end

function core.run_killsteal(me, now, only_tgt)
	if not ui.ks_on:Get() or (now - state.last_ks_t) < 0.25 then return false end
	local mp = Entity.GetAbsOrigin(me)
	for _, etr in pairs(state.enemies) do
		if etr.alive and etr.vis and etr.pos and not etr.invuln and not etr.out and ((not only_tgt) or core.same(etr.u, only_tgt)) then
			if ui.ks_tools:Get(cfg.SPELLS.penitence.menu) then
				local ok, pen = core.can_cast(me, "penitence", false)
				if ok and pen and core.dist2d(mp, etr.pos) <= core.cast_range(me, pen, cfg.SPELLS.penitence) then
					local dmg = core.mitigate(etr.u, core.penitence_dmg(me), "pure")
					if dmg > 0 and etr.hp <= dmg then
						state.last_ks_t = now
						return core.cast_hero(me, "penitence", etr.u, etr.pos)
					end
				end
			end
			if ui.items_on:Get() and ui.ks_tools:Get(cfg.ITEMS.dagon.menu) then
				local ok, dag = core.can_cast(me, "dagon", false)
				if ok and dag and core.dist2d(mp, etr.pos) <= core.cast_range(me, dag, cfg.ITEMS.dagon) then
					local raw = core.special(dag, "damage", 400)
					if etr.hp <= core.mitigate(etr.u, raw, "magic") then
						state.last_ks_t = now
						return core.cast_hero(me, "dagon", etr.u, etr.pos)
					end
				end
			end
		end
	end
	return false
end

function core.run_persuade(me, now, force_key)
	local mode = ui.pers_mode:Get()
	if (not force_key) and ((not ui.pers_auto:Get()) or mode == 0) then return false end
	if (now - state.last_pers_t) < 0.90 then return false end
	local ok, p = core.can_cast(me, "persuasion", false)
	if not ok or not p then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not force_key and core.count_enemies(mp, 900) > 0 then return false end
	local max_u, req, max_anc = core.persuade_limits(me)
	if max_u <= 0 then return false end
	local en_map = {}
	for i, nm in ipairs(ui.pers_list:ListEnabled() or {}) do en_map[nm] = i end
	local cr = core.cast_range(me, p, cfg.SPELLS.persuasion)
	local sr = force_key and (cr + 300) or cr
	local pers_cnt, anc_cnt, worst_rk = 0, 0, -1
	for _, u in ipairs(state.units) do
		if core.alive_npc(u) and NPC.HasModifier(u, "modifier_chen_holy_persuasion") then
			pers_cnt = pers_cnt + 1
			if NPC.IsAncient(u) then anc_cnt = anc_cnt + 1 end
			local pi = cfg.PERS_BY_UNIT[NPC.GetUnitName(u) or ""]
			local rk = (pi and en_map[pi.rec.menu]) or 200
			if rk > worst_rk then worst_rk = rk end
		end
	end
	local cur = force_key and Input.GetWorldCursorPos() or nil
	local best, bsc = nil, math.huge
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if core.alive_npc(u) and Entity.GetTeamNum(u) ~= state.team and (NPC.IsNeutral(u))
			and not (NPC.IsRoshan(u)) and not NPC.HasModifier(u, "modifier_chen_holy_persuasion")
			and not NPC.HasModifier(u, "modifier_dominated") and (state.pers_cd[core.idx(u)] or 0) <= now then
			local un = NPC.GetUnitName(u) or ""
			if not un:find("miniboss", 1, true) then
				local pi = cfg.PERS_BY_UNIT[un]
				local is_anc = (NPC.IsAncient(u)) or (pi and pi.rec.anc)
				local lvl = (NPC.GetCurrentLevel(u)) or (pi and pi.rec.lvl) or 3
				local up = Entity.GetAbsOrigin(u)
				if up and lvl <= req and ((not is_anc) or anc_cnt < max_anc) and core.dist2d(mp, up) <= sr then
					local rk = (pi and en_map[pi.rec.menu]) or 200
					local is_en = (pi and en_map[pi.rec.menu] ~= nil)
					local allow = (pers_cnt < max_u and (force_key or mode == 2 or is_en))
						or (pers_cnt >= max_u and (mode == 2 or force_key) and is_en and rk < worst_rk)
					if allow then
						local sc = rk * 1000 + (cur and core.dist2d(cur, up) or core.dist2d(mp, up))
						if sc < bsc then bsc = sc; best = u end
					end
				end
			end
		end
	end
	if best and core.cast_hero(me, "persuasion", best, Entity.GetAbsOrigin(best)) then
		state.pers_cd[core.idx(best)] = now + 2.2
		return true
	end
	return false
end

function core.run_recall_742a(me, now)
	if not ui.pers_recall:Get() or core.hog_channel(me) then return false end
	if (now - (state.last_recall_t or 0)) < 2.5 then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	if core.count_enemies(mp, 600) > 0 then return false end
	local ok, p = core.can_cast(me, "persuasion", false)
	if not ok or not p then return false end
	local thr = ui.pers_recall_hp:Get()
	for _, u in ipairs(state.units) do
		if core.alive_npc(u) then
			local un = NPC.GetUnitName(u) or ""
			local is_pers = NPC.HasModifier(u, "modifier_chen_holy_persuasion")
				or (NPC.IsNeutral(u))
				or (un:find("^npc_dota_neutral_") ~= nil)
			if is_pers and core.hp_pct(u) <= thr then
				local up = Entity.GetAbsOrigin(u)
				if up and core.dist2d(mp, up) > 700 then
					local danger = core.count_enemies(up, 1100) > 0
					if not danger and NPCs and NPCs.InRadius then
						for _, n in ipairs(NPCs.InRadius(up, 750, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
							if core.alive_npc(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) then
								danger = true; break
							end
						end
					end
					if danger and core.cast_hero(me, "persuasion", me, mp) then
						state.last_recall_t = now
						local pname = core.pretty_unit_name(un)
						core.log("recall -> " .. pname)
						return true
					end
				end
			end
		end
	end
	return false
end

function core.hero_is_attacking(me)
	if state.combo_held and core.attackable(state.combo_locked) and not Entity.IsSameTeam(state.combo_locked, me) then
		return state.combo_locked
	end
	if state.hero_target then
		if core.attackable(state.hero_target) and not Entity.IsSameTeam(state.hero_target, me) then
			return state.hero_target
		end
		state.hero_target = nil
	end
	local now = core.now()
	if now >= (state.hero_stop_until or 0) then
		if NPC.GetAttackTarget then
			local at = NPC.GetAttackTarget(me)
			if core.attackable(at) and not Entity.IsSameTeam(at, me)
				and ((NPC.IsAttacking(me)) or not (NPC.IsMoving and NPC.IsMoving(me))) then
				return at
			end
		end
		if state.hero_proj_target and core.attackable(state.hero_proj_target) and not Entity.IsSameTeam(state.hero_proj_target, me) then
			local spa = (NPC.GetSecondsPerAttack(me)) or 1.4
			if spa <= 0 then spa = 1.4 end
			if (now - (state.hero_proj_at or 0)) <= math.max(1.2, spa + 0.55) then
				return state.hero_proj_target
			end
			state.hero_proj_target = nil
		end
	end
	return nil
end

function core.pick_fight_target(me)
	local hero_atk = core.hero_is_attacking(me)
	if not hero_atk then return nil end
	local pos, r = Entity.GetAbsOrigin(me), ui.uc_fight_rad:Get()
	local focus = ui.uc_focus:Get()
	if focus == 0 then
		if core.dist2d(pos, Entity.GetAbsOrigin(hero_atk)) <= r then
			return hero_atk
		end
	end
	local list = {}
	for _, h in ipairs(Heroes.InRadius(pos, r, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if core.attackable(h) and not NPC.IsIllusion(h) then list[#list + 1] = h end
	end
	if #list == 0 then return nil end
	local best, bv = nil, nil
	for _, h in ipairs(list) do
		local v = (focus == 2) and core.dist2d(pos, Entity.GetAbsOrigin(h)) or (Entity.GetHealth(h) / math.max(1, Entity.GetMaxHealth(h)))
		if not bv or v < bv then best, bv = h, v end
	end
	return best
end

function core.target_unit_allowed(h, allow_ill, allow_clone, allow_bear)
	if not core.attackable(h) then return false end
	local un = (NPC.GetUnitName and (NPC.GetUnitName(h) or "")) or ""
	local is_bear = (un:find("spirit_bear", 1, true) ~= nil)
	local is_clone = (NPC.IsTempestDouble and NPC.IsTempestDouble(h))
		or (NPC.HasModifier and (NPC.HasModifier(h, "modifier_arc_warden_tempest_double") or NPC.HasModifier(h, "modifier_meepo_divided_we_stand")))
	local is_ill = (not is_clone) and (NPC.IsIllusion(h))
	if is_bear and not allow_bear then return false end
	if is_clone and not allow_clone then return false end
	if is_ill and not allow_ill then return false end
	return true
end

function core.combo_target(me)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then state.combo_locked = nil; return nil end
	local r = (ui.target_rad and ui.target_rad:Get()) or 800
	local allow_ill = (not ui.target_works_on) or ui.target_works_on:Get("Illusions")
	local allow_clone = (not ui.target_works_on) or ui.target_works_on:Get("Clones")
	local allow_bear = (not ui.target_works_on) or ui.target_works_on:Get("Spirit Bear")
	local alt_mode = (not ui.target_alt) or ui.target_alt:Get()
	local unsafe = (ui.target_unsafe and ui.target_unsafe:Get() == true)
	local locked = (not ui.target_style) or (ui.target_style:Get() == 0)

	if locked and core.target_unit_allowed(state.combo_locked, allow_ill, allow_clone, allow_bear) then
		if core.dist2d(mp, Entity.GetAbsOrigin(state.combo_locked)) <= r then
			return state.combo_locked
		end
	end

	local cands, seen = {}, {}
	local search_r = alt_mode and (r + 500) or r
	if unsafe and alt_mode then search_r = math.max(search_r, r + 400) end
	for _, h in ipairs(Heroes.InRadius(mp, search_r, state.team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		local hid = core.idx(h)
		if hid >= 0 and not seen[hid] and core.target_unit_allowed(h, allow_ill, allow_clone, allow_bear) then
			seen[hid] = true
			cands[#cands + 1] = h
		end
	end
	if allow_bear and NPCs and NPCs.InRadius then
		for _, u in ipairs(NPCs.InRadius(mp, search_r, state.team, Enum.TeamType.TEAM_ENEMY) or {}) do
			local uid = core.idx(u)
			if uid >= 0 and not seen[uid] then
				local un = (NPC.GetUnitName and (NPC.GetUnitName(u) or "")) or ""
				if un:find("spirit_bear", 1, true) and core.target_unit_allowed(u, allow_ill, allow_clone, allow_bear) then
					seen[uid] = true
					cands[#cands + 1] = u
				end
			end
		end
	end

	local cur = Input.GetWorldCursorPos()
	local best, bsc = nil, math.huge
	if alt_mode and cur then
		for _, h in ipairs(cands) do
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local dc = core.dist2d(cur, hp)
				local dm = core.dist2d(mp, hp)
				if dc <= r and dm <= (r + 500) and dc < bsc then
					bsc = dc; best = h
				end
			end
		end
		if (not best) and unsafe then
			for _, h in ipairs(cands) do
				local hp = Entity.GetAbsOrigin(h)
				if hp then
					local dm = core.dist2d(mp, hp)
					if dm <= math.max(r, 1200) and dm < bsc then
						bsc = dm; best = h
					end
				end
			end
		end
	else
		for _, h in ipairs(cands) do
			local hp = Entity.GetAbsOrigin(h)
			if hp then
				local dm = core.dist2d(mp, hp)
				if dm <= r and dm < bsc then
					bsc = dm; best = h
				end
			end
		end
	end
	state.combo_locked = best
	return best
end

function core.move_chen_to_cursor(me, now)
	if not (ui.target_move_cursor and ui.target_move_cursor:Get()) then return end
	if (now - (state.last_move_at or 0)) < 0.15 then return end
	local mp = Entity.GetAbsOrigin(me)
	local cp = Input.GetWorldCursorPos()
	local pl = Players.GetLocal()
	if not mp or not cp or not pl then return end
	local dst = core.clamp_traversable(mp, cp)
	if core.dist2d(mp, dst) < 32 then return end
	if state.last_move_pos and core.dist2d(dst, state.last_move_pos) < 35 and (now - (state.last_move_at or 0)) < 0.35 then return end
	Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, nil,
		ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
	state.last_move_at = now
	state.last_move_pos = Vector(dst.x, dst.y, dst.z)
end

function core.hitrun(me, t, now)
	if not core.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	if not mp or not tp then return end
	local pl = Players.GetLocal()
	if not pl then return end

	local atk_r = (NPC.GetAttackRange(me) or 600) + (NPC.GetAttackRangeBonus(me) or 0)
	local hr_on = (ui.hitrun and ui.hitrun:Get() == true)
	local kite_on = hr_on and (ui.kiting and ui.kiting:Get() == true)
	local keep_pct = (ui.keep_dist and ui.keep_dist:Get()) or 82
	local eff_keep = math.min(atk_r - 25, atk_r * (keep_pct / 100.0))
	local mv = (ui.move_mode and ui.move_mode:Get()) or 0 -- 0=к цели, 1=к курсору, 2=стоять
	local d = core.dist2d(mp, tp)

	local function do_move(dst, min_gap)
		if not dst then return end
		if (now - (state.last_move_at or 0)) < (min_gap or 0.14) then return end
		dst = core.clamp_traversable(mp, dst)
		if core.dist2d(mp, dst) < 28 then return end
		if state.last_move_pos and core.dist2d(dst, state.last_move_pos) < 35 and (now - (state.last_move_at or 0)) < 0.40 then return end
		Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, nil,
			ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
		state.last_move_at = now
		state.last_move_pos = Vector(dst.x, dst.y, dst.z)
	end

	local function move_step()
		if mv == 2 then return end
		if kite_on then
			local target_ring = math.max(100, eff_keep)
			local back_max = target_ring - 25
			local chase_min = math.max(target_ring + 45, atk_r)
			if d < back_max then
				local ax, ay = core.norm2d(mp.x - tp.x, mp.y - tp.y)
				if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
				local nx, ny = ax, ay
				if mv == 1 then
					local cp = Input.GetWorldCursorPos()
					if cp then
						local cx, cy, cl = core.norm2d(cp.x - mp.x, cp.y - mp.y)
						if cl > 45 and (cx * ax + cy * ay) > 0.15 then
							nx, ny = cx, cy
						end
					end
				end
				local step_d = core.clamp(target_ring - d, 65, 220)
				local away = core.clamp_traversable(mp, Vector(mp.x + nx * step_d, mp.y + ny * step_d, mp.z))
				if core.dist2d(mp, away) < 55 then
					local c45, s45 = 0.70710678, 0.70710678
					local a1 = core.clamp_traversable(mp, Vector(mp.x + (nx * c45 - ny * s45) * step_d, mp.y + (nx * s45 + ny * c45) * step_d, mp.z))
					local a2 = core.clamp_traversable(mp, Vector(mp.x + (nx * c45 + ny * s45) * step_d, mp.y + (-nx * s45 + ny * c45) * step_d, mp.z))
					away = (core.dist2d(a1, tp) >= core.dist2d(a2, tp)) and a1 or a2
				end
				do_move(away, 0.14)
				return
			end
			if mv == 0 and d > chase_min then
				local ax, ay = core.norm2d(mp.x - tp.x, mp.y - tp.y)
				local dst = (math.abs(ax) >= 0.01 or math.abs(ay) >= 0.01)
					and Vector(tp.x + ax * target_ring, tp.y + ay * target_ring, tp.z) or tp
				do_move(dst, 0.14)
				return
			end
			if mv == 1 then
				do_move(Input.GetWorldCursorPos(), 0.14)
			end
			return
		end

		if mv == 1 then
			do_move(Input.GetWorldCursorPos(), 0.14)
			return
		end

		local stop_r = hr_on and math.min(atk_r - 25, math.max(eff_keep, 100)) or math.min(atk_r - 35, 510)
		if hr_on and eff_keep > 90 and d < (eff_keep - 45) then
			local ax, ay = core.norm2d(mp.x - tp.x, mp.y - tp.y)
			if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
			do_move(Vector(tp.x + ax * stop_r, tp.y + ay * stop_r, tp.z), 0.16)
			return
		end
		local chase_r = math.max(stop_r + 25, atk_r - 20)
		if d > chase_r then
			local ax, ay = core.norm2d(mp.x - tp.x, mp.y - tp.y)
			local dst = (stop_r > 60 and (math.abs(ax) >= 0.01 or math.abs(ay) >= 0.01))
				and Vector(tp.x + ax * stop_r, tp.y + ay * stop_r, tp.z) or tp
			do_move(dst, 0.16)
		end
	end

	local can_atk = (not ui.attack_in_combo or ui.attack_in_combo:Get())
		and not (NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE))
		and not (NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED))
	local chase_atk_r = (mv == 0) and (atk_r + 200) or (atk_r + 45)
	if (not can_atk) or d > chase_atk_r then
		move_step()
		return
	end

	local atk_cd = (NPC.GetSecondsPerAttack(me, false)) or 0.90
	local since_launch = now - (state.last_atk_launch_at or 0)
	local since_cmd = now - (state.last_atk_at or 0)
	local target_changed = (state.last_atk_target ~= t)
	local attacking_now = (NPC.IsAttacking(me) == true)

	if hr_on then
		local atk_pt = core.clamp(atk_cd * 0.28, 0.14, 0.34)
		local ready = since_launch >= math.max(0.16, atk_cd - atk_pt)
		local atk_pending = (state.last_atk_at or 0) > (state.last_atk_launch_at or 0)
		local swing_wait = core.clamp(atk_cd * 0.60 + 0.35, 0.55, 1.35)

		-- Не отменяем замах атаки
		if atk_pending and (not target_changed) then
			if attacking_now or since_cmd < swing_wait then
				return
			end
		end

		if ready and (not attacking_now or target_changed or since_cmd >= swing_wait) and since_cmd >= 0.14 then
			Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, t, tp, nil,
				ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
			state.last_atk_at = now
			state.last_atk_target = t
			state.last_move_pos = nil
			return
		end

		if (not ready) and (not atk_pending) and since_launch >= 0.02 then
			move_step()
		end
	else
		if (not attacking_now or target_changed) and since_cmd >= 0.25 then
			Player.PrepareUnitOrders(pl, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, t, tp, nil,
				ISSUER.DOTA_ORDER_ISSUER_HERO_ONLY, me, false, false, false, false, nil, false)
			state.last_atk_at = now
			state.last_atk_target = t
			state.last_move_pos = nil
		end
	end
end

function core.illu_ctrl_active()
	local clk = os.clock()
	if clk - (state.illu_ctrl_t or -1) < 0.35 then return state.illu_ctrl_on == true end
	state.illu_ctrl_t = clk
	local on = false
	if not state.illu_en_w then
		state.illu_en_w = Menu.Find("Creeps", "Main", "Illusion Controller", "Main", "General", "Enable")
	end
	if not state.illu_auto_w then
		state.illu_auto_w = Menu.Find("Creeps", "Main", "Illusion Controller", "Main", "General", "Auto Control")
	end
	if state.illu_en_w and state.illu_en_w:Get() == true and state.illu_auto_w and state.illu_auto_w:Get() == true then
		on = true
	end
	state.illu_ctrl_on = on
	return on
end

function core.control_combo_units(me, target, now)
	if not (ui.unit_control and ui.unit_control:Get()) or not (ui.unit_attack and ui.unit_attack:Get()) then return end
	if not core.attackable(target) or Entity.IsSameTeam(target, me) then return end
	local target_id = core.idx(target)
	local same_global = (state.combo_last_tid ~= nil and state.combo_last_tid == target_id)
	local min_global = same_global and 0.45 or 0.20
	if (now - (state.last_unit_order_at or 0)) < min_global then return end
	core.refill_budget(now)
	core.update_gate()
	if not core.can_order() then return end
	local pl = Players.GetLocal()
	local tp = Entity.GetAbsOrigin(target)
	if not pl or not tp then return end
	local allow_illus = (not ui.unit_types) or ui.unit_types:Get("Illusions")
	if allow_illus and core.illu_ctrl_active() then allow_illus = false end
	local allow_summons = (not ui.unit_types) or ui.unit_types:Get("Summons")
	if not allow_illus and not allow_summons then return end
	if not state.combo_unit_sent then state.combo_unit_sent = {} end
	if state.combo_last_tid ~= target_id then
		state.combo_unit_sent = {}
		state.combo_last_tid = target_id
	end
	local my_team = Entity.GetTeamNum(me)
	local sent_n = 0
	local max_per_tick = 3
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if sent_n >= max_per_tick or not core.can_order() then break end
		if u and not core.same(u, me) and core.alive_npc(u) and not Entity.IsDormant(u)
			and Entity.GetTeamNum(u) == my_team
			and not (NPC.IsStructure(u))
			and not (NPC.IsCourier(u)) then
			local owner = Entity.GetOwner(u) or nil
			if (not owner) and Entity.RecursiveGetOwner then owner = Entity.RecursiveGetOwner(u) end
			if owner and (core.same(owner, me) or core.same(owner, pl)) then
				local uid = core.idx(u)
				local skip_role = (uid >= 0 and state.units_map and state.units_map[uid])
					or (state.busy and state.busy[uid])
					or (uid >= 0 and core.unit_casting(u, uid, now))
					or (state.bb_sent and state.bb_sent[uid] and (now - (state.bb_sent[uid].t or 0)) < 0.5)
				if not skip_role then
					local is_illu = (NPC.IsIllusion(u)) == true
					local is_summon = (not is_illu) and not (Entity.IsHero(u))
					if (is_illu and allow_illus) or (is_summon and allow_summons) then
						local cur_atk = (NPC.GetAttackTarget and NPC.GetAttackTarget(u)) or nil
						if cur_atk and core.same(cur_atk, target) then
							if uid >= 0 then state.combo_unit_sent[uid] = { tid = target_id, t = now } end
						else
							local prev = (uid >= 0) and state.combo_unit_sent[uid] or nil
							if not (prev and prev.tid == target_id and (now - (prev.t or 0)) < 1.2) then
								local off_cam = core.mm_enabled() and not core.in_server_cam(tp)
								local ord_kind = off_cam and ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE or ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET
								local ord_tgt = off_cam and nil or target
								if core.mm_gap_ok(now, false, off_cam) then
									state.budget = math.max(0, (state.budget or 0) - 1)
									Player.PrepareUnitOrders(pl, ord_kind, ord_tgt, tp, nil,
										ISSUER.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, off_cam and "chen_pro_mm" or nil, off_cam)
									if off_cam then core.mm_record(now, tp, uid, true, ord_kind) end
									if uid >= 0 then state.combo_unit_sent[uid] = { tid = target_id, t = now } end
									sent_n = sent_n + 1
								end
							end
						end
					end
				end
			end
		end
	end
	state.last_unit_order_at = now
end

function core.run_combo(me, t, now, harass)
	if not core.attackable(t) then return end
	local mp, tp = Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(t)
	if (not harass) and ui.items_on:Get() and NPC.IsLinkensProtected(t) then
		local link_by_menu = { [cfg.SPELLS.penitence.menu] = "penitence" }
		for _, id in ipairs(cfg.LINKEN_ITEMS) do
			if cfg.ITEMS[id] then link_by_menu[cfg.ITEMS[id].menu] = id end
		end
		for _, mname in ipairs(ui.linken_items:ListEnabled() or {}) do
			local id = link_by_menu[mname]
			local def = id and (id == "penitence" and cfg.SPELLS.penitence or cfg.ITEMS[id])
			if id and def and (id ~= "hurricane_pike" or not ui.pike_mode or ui.pike_mode:Get() == 0) then
				local ok, ent = core.can_cast(me, id, false)
				if ok and ent and core.dist2d(mp, tp) <= core.cast_range(me, ent, def) then
					if core.cast_hero(me, id, t, tp) then return end
				end
			end
		end
	end
	if ui.pen_first:Get() then
		local ok, pen = core.can_cast(me, "penitence", false)
		if ok and pen and core.dist2d(mp, tp) <= core.cast_range(me, pen, cfg.SPELLS.penitence) then
			if core.cast_hero(me, "penitence", t, tp) then return end
		end
	end
	if (not harass) and ui.df_combo:Get() then
		if core.run_divine_favor(me, now, true) then return end
	end
	if (not harass) and ui.items_on:Get() then
		local dist_t = core.dist2d(mp, tp)
		local my_hp = core.hp_pct(me)
		local my_mp = NPC.GetMana(me) * 100 / math.max(1, NPC.GetMaxMana(me))
		local n_en = core.count_enemies(mp, 950)
		local n_al = core.team_count_allies(mp, 1200)
		local t_stun = NPC.HasState and (NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED) or NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_HEXED))
		local t_hex = NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_HEXED)
		local no_ov = ui.hex_no_overlap and ui.hex_no_overlap:Get()
		for _, id in ipairs(cfg.OFF_ITEMS) do
			local def = cfg.ITEMS[id]
			if def and core.item_enabled(id) then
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
					skip = not (NPC.IsRunning(me))
				elseif id == "refresher" then
					local ok_h, hog = core.get_action(me, "hand_of_god")
					local hcd = (ok_h and Ability.GetCooldown(ok_h)) or 0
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
					local ok, ent = core.can_cast(me, id, false)
					if ok and ent then
						local cr = core.cast_range(me, ent, def)
						if (def.target == "none" and (def.range or 0) == 0) or dist_t <= cr then
							if id == "blink" then
								local bp = core.extend2d(tp, mp, ui.blink_dist:Get())
								if core.cast_hero(me, id, nil, bp) then return end
							elseif id == "mjollnir" then
								if core.cast_hero(me, id, me, mp) then return end
							else
								if core.cast_hero(me, id, t, tp) then return end
							end
						end
					end
				end
			end
		end
		for _, id in ipairs(cfg.NEU_OFF) do
			local def = cfg.ITEMS[id]
			if def and core.item_enabled(id) then
				local ok, ent = core.can_cast(me, id, false)
				if ok and ent and ((def.target == "none" and (def.range or 0) == 0) or dist_t <= core.cast_range(me, ent, def)) then
					if core.cast_hero(me, id, t, tp) then return end
				end
			end
		end
	end
	local combo_units = {}
	local z_locked = (state.z and state.z.chain and state.z.chain.manual and state.z.chain.used) or nil
	for _, u in ipairs(state.units or {}) do
		local uid = core.idx(u)
		local um = state.unit_mode[uid]
		if (um == "follow" or (um == nil and state.mode == nil)) and not (z_locked and z_locked[uid]) then
			combo_units[#combo_units + 1] = u
		end
	end
	if #combo_units > 0 then
		core.attack_all(combo_units, t)
		core.cast_creep_spells(me, combo_units, t, now, false)
	end
	core.hitrun(me, t, now)
end

function core.guard_selection(me, now)
	if not ui.uc_guard:Get() or not next(state.busy) or now < state.guard_t then return end
	state.guard_t = now + 0.2
	local pl = Players.GetLocal()
	if not pl then return end
	local my = core.idx(me)
	local keep, drop, has_hero = {}, false, false
	for _, u in ipairs(Player.GetSelectedUnits(pl) or {}) do
		local id = core.idx(u)
		if id == my then has_hero = true end
		if state.busy[id] and id ~= my then drop = true else keep[#keep + 1] = u end
	end
	if not has_hero or not drop or #keep == 0 then return end
	Player.ClearSelectedUnits(pl)
	for _, u in ipairs(keep) do Player.AddSelectedUnit(pl, u) end
end

function core.set_all_mode(mode)
	state.mode = (mode == "follow") and nil or mode
	state.unit_mode = {}
	state.unit_camp = {}
	state.unit_lane = {}
	state.stack_st = {}
	stacker.reset(true)
	state.flee_st = {}
	state.int_chase = {}
	state.fight_active_units = {}
	state.sent = {}
	state.force_one = {}
	for _, u in ipairs(state.units or {}) do
		state.force_one[core.idx(u)] = true
	end
	state.tick_t = 0
	state.force_mode_tick = true
	state.budget = math.max(state.budget or 0, #state.units + 6)
end

function core.send_all_to_stack()
	local changed = (state.mode ~= "stack") or (next(state.unit_mode or {}) ~= nil)
	if state.mode ~= "stack" then
		core.set_all_mode("stack")
	else
		for _, u in ipairs(state.units or {}) do
			local uid = core.idx(u)
			if uid then
				local pm = state.unit_mode[uid]
				if pm ~= nil and pm ~= "stack" then
					stacker.clear_unit(uid)
					state.flee_st[uid] = nil
					state.int_chase[uid] = nil
					state.sent[uid] = nil
					state.force_one[uid] = true
				end
			end
		end
		state.unit_mode = {}
		state.tick_t = 0
		state.force_mode_tick = true
		state.budget = math.max(state.budget or 0, #(state.units or {}) + 6)
	end
	if changed and Render.CenteredNotification then
		Render.CenteredNotification(L("chn_stk_all_toast"), 2.2)
	end
	return changed
end

function core.set_one_mode(u_idx, mode)
	-- Явный follow перекрывает общий режим
	if stacker and stacker.release_blocker_unit then stacker.release_blocker_unit(u_idx) end
	state.unit_mode[u_idx] = mode
	state.unit_camp[u_idx] = nil
	if state.unit_lane then state.unit_lane[u_idx] = nil end
	state.stack_st[u_idx] = nil
	stacker.clear_unit(u_idx)
	state.flee_st[u_idx] = nil
	state.int_chase[u_idx] = nil
	state.fight_active_units[u_idx] = nil
	state.sent[u_idx] = nil
	state.force_one[u_idx] = true
	state.tick_t = 0
	state.force_mode_tick = true
	state.budget = math.max(state.budget or 0, 6)
end

function core.camp_block_pos(c)
	if not c or not c.mid then return nil end
	if c.block_pos then return c.block_pos end
	local x1 = (c.lo and c.lo.x or (c.mid.x - 200)) + 40
	local x2 = (c.hi and c.hi.x or (c.mid.x + 200)) - 40
	local y1 = (c.lo and c.lo.y or (c.mid.y - 200)) + 40
	local y2 = (c.hi and c.hi.y or (c.mid.y + 200)) - 40
	local function clamp_in(x, y)
		return Vector(core.clamp(x, math.min(x1, x2), math.max(x1, x2)), core.clamp(y, math.min(y1, y2), math.max(y1, y2)), c.mid.z or 128)
	end
	if core.is_walkable(c.mid) then
		c.block_pos = c.mid
		return c.mid
	end
	for _, r in ipairs({ 65, 130, 195, 260 }) do
		for i = 0, 7 do
			local a = i * (math.pi / 4)
			local cand = clamp_in(c.mid.x + math.cos(a) * r, c.mid.y + math.sin(a) * r)
			if core.is_walkable(cand) then
				c.block_pos = cand
				return cand
			end
		end
	end
	c.block_pos = c.mid
	return c.mid
end

function core.camp_has_creeps(c, cur_min)
	if not c or not c.mid then return false end
	local cm = cur_min or math.floor(core.dota_time() / 60)
	stacker.block_seen_creeps = stacker.block_seen_creeps or {}
	local saw_live = false
	if c.lo and c.hi then
		for _, v in ipairs(stacker.neutrals or {}) do
			if v and v.p and v.p.x >= c.lo.x - 90 and v.p.x <= c.hi.x + 90
				and v.p.y >= c.lo.y - 90 and v.p.y <= c.hi.y + 90 then
				saw_live = true
				break
			end
		end
	end
	if (not saw_live) and NPCs and NPCs.InRadius then
		for _, n in ipairs(NPCs.InRadius(c.mid, 560, state.team, Enum.TeamType.TEAM_ENEMY, false, false) or {}) do
			if core.alive_npc(n) and (NPC.IsNeutral(n)) and not (NPC.IsRoshan(n)) then
				local np = Entity.GetAbsOrigin(n)
				if np and ((not c.lo or not c.hi) or (np.x >= c.lo.x - 90 and np.x <= c.hi.x + 90 and np.y >= c.lo.y - 90 and np.y <= c.hi.y + 90)) then
					saw_live = true
					break
				end
			end
		end
	end
	if saw_live then
		stacker.block_seen_creeps[c.key] = cm
		return true
	end
	if c.clear then
		stacker.block_seen_creeps[c.key] = nil
		return false
	end
	if stacker.block_seen_creeps[c.key] == cm then
		return true
	end
	local tracked = stacker.camp_stacks and stacker.camp_stacks[c.number]
	if (tracked and tracked > 0) or (c.count and c.count > 0) then
		return true
	end
	return false
end

function core.run_block_camps(me, list, now, cur_min)
	local blocked_units = {}
	local follow_blockers = {}
	stacker.camp_mode = stacker.camp_mode or {}
	stacker.block_assign = stacker.block_assign or {}
	stacker.block_unit = stacker.block_unit or {}
	local prev_state = stacker.block_state or {}
	stacker.block_state = {}
	local cm = cur_min or math.floor(core.dota_time() / 60)
	local block_keys = {}
	local cache_camps = (stacker.cache and stacker.cache.camps) or {}
	for key, mode in pairs(stacker.camp_mode) do
		if mode == "block" and cache_camps[key] then
			block_keys[#block_keys + 1] = key
		elseif stacker.block_assign[key] then
			stacker.release_blocker(key)
		end
	end
	if #block_keys == 0 then
		for uid in pairs(stacker.block_unit) do stacker.block_unit[uid] = nil end
		return blocked_units, follow_blockers
	end
	table.sort(block_keys)
	local map = {}
	for _, u in ipairs(list) do map[core.idx(u)] = u end
	local function is_follow_unit(uid)
		return (state.unit_mode[uid] or state.mode or "follow") == "follow"
	end
	for uid, key in pairs(stacker.block_unit) do
		if (not map[uid]) or stacker.camp_mode[key] ~= "block" or (not is_follow_unit(uid)) then
			stacker.block_unit[uid] = nil
			if stacker.block_assign[key] == uid then stacker.block_assign[key] = nil end
			if map[uid] then
				state.sent[uid] = nil
				state.force_one[uid] = true
			end
		end
	end
	for key, uid in pairs(stacker.block_assign) do
		if (not map[uid]) or stacker.camp_mode[key] ~= "block" or (not is_follow_unit(uid)) then
			stacker.block_assign[key] = nil
		end
	end
	for _, key in ipairs(block_keys) do
		local c = cache_camps[key]
		if c and not stacker.block_assign[key] then
			local best_u, best_d = nil, math.huge
			for _, u in ipairs(list) do
				local uid = core.idx(u)
				if core.alive_npc(u) and not stacker.block_unit[uid] and is_follow_unit(uid) and core.hp_pct(u) > 20 then
					local d = core.dist2d(Entity.GetAbsOrigin(u), c.mid)
					if d < best_d then
						best_u, best_d = u, d
					end
				end
			end
			if best_u then
				local buid = core.idx(best_u)
				stacker.block_assign[key] = buid
				stacker.block_unit[buid] = key
				stacker.clear_unit(buid)
				state.sent[buid] = nil
				state.force_one[buid] = true
			end
		end
	end
	-- Блок только с :45 до :02, когда кемп пустой
	local sec = core.dota_time() % 60
	local in_win = (sec >= 45.0 or sec < 2.0)
	local own_f = core.fountain(state.team)
	for _, key in ipairs(block_keys) do
		local uid = stacker.block_assign[key]
		local u = uid and map[uid]
		local c = cache_camps[key]
		local old_st = prev_state[key]
		if u and c and core.alive_npc(u) then
			if not in_win then
				stacker.block_state[key] = "wait_time"
				follow_blockers[uid] = true
				if old_st == "active" then
					state.sent[uid] = nil
					state.force_one[uid] = true
				end
			elseif core.camp_has_creeps(c, cm) then
				stacker.block_state[key] = "wait_clear"
				follow_blockers[uid] = true
				if old_st == "active" then
					state.sent[uid] = nil
					state.force_one[uid] = true
				end
			else
				stacker.block_state[key] = "active"
				blocked_units[uid] = true
				state.busy[uid] = true
				local bpos = core.camp_block_pos(c)
				local up = Entity.GetAbsOrigin(u)
				if core.should_flee(u, now, 18, 42, nil) then
					if (not up) or core.dist2d(up, own_f) > 350 then
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, own_f, "blkflee", 1.2, nil, true)
					end
				elseif bpos and up then
					local in_box = c.lo and c.hi
						and up.x >= c.lo.x + 10 and up.x <= c.hi.x - 10
						and up.y >= c.lo.y + 10 and up.y <= c.hi.y - 10
					local d = core.dist2d(up, bpos)
					if (not in_box) or d > 55 then
						local fc = (state.force_one[uid] == true) or (old_st ~= "active")
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, bpos, "blkmov" .. c.number, 0.75, nil, fc)
					else
						core.order_one(u, ORDER.DOTA_UNIT_ORDER_HOLD_POSITION, Vector(0, 0, 0), "blkhold" .. c.number, 1.8, nil, false)
					end
				end
			end
		else
			stacker.block_state[key] = "no_unit"
		end
	end
	return blocked_units, follow_blockers
end

function core.bodyblock_tick(me, follow_list, target, now)
	if not (ui.uc_bodyblock and ui.uc_bodyblock:Get()) then return nil, follow_list end
	if not state.combo_held or #follow_list == 0 then
		state.bb_track = nil
		if next(state.bb_sent) then state.bb_sent = {} end
		return nil, follow_list
	end
	if not core.attackable(target) or Entity.IsSameTeam(target, me) or not (Entity.IsHero(target)) then
		return nil, follow_list
	end
	local mp = Entity.GetAbsOrigin(me)
	local tp = Entity.GetAbsOrigin(target)
	if not mp or not tp or core.dist2d(mp, tp) > 1250 then
		return nil, follow_list
	end
	local tid = core.idx(target)
	local tr = state.bb_track
	if (not tr) or tr.id ~= tid or (now - tr.t) > 0.6 or now < tr.t then
		local fx, fy = core.forward_of(target)
		tr = { id = tid, pos = Vector(tp.x, tp.y, tp.z), t = now, vx = 0, vy = 0, hx = fx, hy = fy, spd = 0 }
		state.bb_track = tr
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
					local fx, fy = core.forward_of(target)
					tr.hx, tr.hy = fx, fy
				end
			end
			tr.pos = Vector(tp.x, tp.y, tp.z)
			tr.t = now
		end
	end
	local surround = (ui.uc_bodyblock_surround and ui.uc_bodyblock_surround:Get() == true)
	local is_running = (tr.spd >= 55) or (NPC.IsRunning(target) == true)
	local ax, ay = core.norm2d(tp.x - mp.x, tp.y - mp.y)
	local away_dot = tr.hx * ax + tr.hy * ay
	if (not surround) and ((not is_running) or away_dot < -0.25) then
		return nil, follow_list
	end
	local hx, hy = tr.hx, tr.hy
	local spd = math.max(tr.spd, (is_running and (NPC.GetMoveSpeed(target) or 300) * 0.85) or 0)
	local t_rad = core.clamp((NPC.GetPaddedCollisionRadius(target)) or 24, 20, 48)
	local elig = {}
	for _, u in ipairs(follow_list) do
		local id = core.idx(u)
		if id >= 0 and core.alive_npc(u) and not core.unit_casting(u, id, now)
			and not (NPC.IsStunned(u))
			and not (NPC.IsRooted and NPC.IsRooted(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local d = core.dist2d(up, tp)
				if d <= 750 then
					local ar = (NPC.GetAttackRange(u)) or 150
					local uspd = (NPC.GetMoveSpeed(u)) or 300
					local u_rad = core.clamp((NPC.GetPaddedCollisionRadius(u)) or 24, 16, 42)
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
		dst = core.clamp_traversable(c.p, dst)
		local last = state.bb_sent[c.id]
		if last then
			local dt_s = now - last.t
			if dt_s < 0.18 then return end
			if last.pos and core.dist2d(dst, last.pos) < 22 and dt_s < 0.38 then return end
		end
		if not core.can_order() then return end
		state.busy[c.id] = true
		state.bb_sent[c.id] = { t = now, pos = Vector(dst.x, dst.y, dst.z) }
		state.sent[c.id] = { key = "bb" .. tid, t = now }
		core.issue_unit(ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dst, c.u, nil, false)
	end

	local function lead_front_pos(c)
		local block_r = core.clamp(t_rad + c.r + 14, 58, 92)
		local rx, ry = c.p.x - tp.x, c.p.y - tp.y
		local fwd = rx * hx + ry * hy
		local lat = -rx * hy + ry * hx
		if fwd > 12 and math.abs(lat) <= 68 and c.d <= (block_r + 85) then
			local lead = core.clamp(block_r + spd * 0.14, 68, 112)
			return Vector(tp.x + hx * lead, tp.y + hy * lead, tp.z)
		end
		local side = (lat >= 0) and 1 or -1
		local lead = core.clamp(block_r + spd * 0.24 + 55, 125, 205)
		local flank = (fwd < -10) and (block_r + 20) or (block_r * 0.55)
		return Vector(tp.x + hx * lead - hy * side * flank, tp.y + hy * lead + hx * side * flank, tp.z)
	end

	local blocked = {}
	if not surround then
		table.sort(elig, function(a, b) return a.score < b.score end)
		local c = elig[1]
		blocked[c.id] = true
		state.busy[c.id] = true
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
					local block_r = core.clamp(t_rad + c.r + 10, 56, 86)
					local sp = core.turned(tp, hx, hy, ang, block_r)
					local sc = core.dist2d(c.p, sp) + ((si == 1) and (c.score - c.d) or 0)
					if sc < best_sc then best_sc = sc; best_i = ei end
				end
			end
			if best_i then
				taken[best_i] = true
				local c = elig[best_i]
				blocked[c.id] = true
				state.busy[c.id] = true
				if si == 1 and is_running then
					send_block_move(c, lead_front_pos(c))
				else
					local block_r = core.clamp(t_rad + c.r + 10, 56, 86)
					local dst = core.turned(tp, hx, hy, ang, block_r)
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
		if not blocked[core.idx(u)] then attackers[#attackers + 1] = u end
	end
	return blocked, attackers
end

function core.tick_creeps(me, now)
	if (not state.force_mode_tick) and now < state.tick_t then return end
	state.force_mode_tick = false
	state.tick_t = now + 0.1
	core.refill_budget(now)
	core.update_gate()
	local list = core.collect_creeps(me, now)
	state.busy = {}
	if #list == 0 then
		state.active_target = nil
		if ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()
			and ((ui.stk_show_count and ui.stk_show_count:Get()) or (ui.stk_show_time and ui.stk_show_time:Get())
			or (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()) then
			stacker.refresh_visuals(me)
		end
		return
	end
	local dt = core.dota_time()
	local cur_min = math.floor(dt / 60)
	if cur_min ~= state.last_min then
		state.last_min = cur_min
		state.camp_cleared = {}
		state.stack_st = {}
		stacker.block_seen_creeps = {}
	end
	local used_camps = {}
	state.unit_claims = {}
	local follow_list = {}
	local auto_list = {}
	local stack_list = {}
	local stack_force = {}
	local farm_list = {}
	local blocked_units, follow_blockers = core.run_block_camps(me, list, now, cur_min)
	for _, u in ipairs(list) do
		local id = core.idx(u)
		if blocked_units[id] then
		elseif follow_blockers[id] then
			follow_list[#follow_list + 1] = u
		else
			local ic = state.int_chase[id]
			if ic and now < (ic.until_t or 0) and core.attackable(ic.target)
				and (NPC.HasModifier(ic.target, "modifier_teleporting") or NPC.IsChannellingAbility(ic.target)) then
				state.busy[id] = true
			else
				if ic then state.int_chase[id] = nil end
				local um = state.unit_mode[id]
				local fc = (state.force_one[id] == true)
				if um == "push" then
					core.push_units(me, { u }, now, nil, fc)
				elseif um == "push_max" then
					core.push_units(me, { u }, now, "max", fc)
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
	if #auto_list > 0 then
		if state.mode == "push" then
			state.active_target = core.push_units(me, auto_list, now, nil, false)
		elseif state.mode == "push_max" then
			state.active_target = core.push_units(me, auto_list, now, "max", false)
		elseif state.mode == "stack" then
			for _, u in ipairs(auto_list) do
				local aid = core.idx(u)
				stack_list[#stack_list + 1] = u
				if state.force_one[aid] == true then stack_force[aid] = true end
			end
		elseif state.mode == "farm" then
			for _, u in ipairs(auto_list) do farm_list[#farm_list + 1] = u end
		else
			for _, u in ipairs(auto_list) do follow_list[#follow_list + 1] = u end
		end
	end
	if #farm_list > 0 then
		core.run_farm_group(me, farm_list, now, cur_min)
	end
	if #stack_list > 0 then
		stacker.tick(me, stack_list, now, cur_min, stack_force)
		if (dt % 60) >= 49 then state.tick_t = now + 0.04 end
	elseif next(stacker.states) then
		stacker.tick(me, {}, now, cur_min, nil)
	elseif ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()
		and ((ui.stk_show_count and ui.stk_show_count:Get()) or (ui.stk_show_time and ui.stk_show_time:Get())
		or (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()) then
		stacker.refresh_visuals(me)
	end
	if #follow_list == 0 or not state.is_hero_active then return end
	local mp = Entity.GetAbsOrigin(me)
	local stance = core.stance_mode()
	local threats, top_diver, is_retreat, pursuer = nil, nil, false, nil
	if stance ~= 3 then
		threats, top_diver, is_retreat, pursuer = core.find_diver_threat(me, now)
	end
	local stance_ctx = (stance ~= 3) and { stance = stance, threats = threats, is_retreat = is_retreat } or nil
	local bb_target = (state.combo_held and core.attackable(state.combo_locked) and state.combo_locked)
		or (ui.uc_mytarget:Get() and core.attackable(state.hero_target) and not Entity.IsSameTeam(state.hero_target, me)
			and core.dist2d(mp, Entity.GetAbsOrigin(state.hero_target)) <= cfg.MY_TARGET_RANGE and state.hero_target)
		or nil
	if bb_target then
		state.active_target = bb_target
		local bb_used, attackers = core.bodyblock_tick(me, follow_list, bb_target, now)
		if bb_used then state.tick_t = math.min(state.tick_t, now + 0.08) end
		if #attackers > 0 then
			for _, au in ipairs(attackers) do
				local aid = core.idx(au)
				state.fight_active_units[aid] = true
				state.unit_target[aid] = bb_target
			end
			core.attack_all(attackers, bb_target)
		end
		return core.cast_creep_spells(me, follow_list, bb_target, now, false, stance_ctx)
	end
	if state.bb_track or next(state.bb_sent) then state.bb_track = nil; state.bb_sent = {} end

	if stance == 0 and (top_diver or (is_retreat and pursuer)) then
		local threat_u = top_diver or pursuer
		state.active_target = threat_u
		local _, attackers = core.def_bodyblock_units(me, follow_list, threat_u, 2, now)
		if #attackers > 0 then
			for _, au in ipairs(attackers) do
				local aid = core.idx(au)
				state.fight_active_units[aid] = true
				state.unit_target[aid] = threat_u
			end
			core.attack_all(attackers, threat_u)
		end
		return core.cast_creep_spells(me, follow_list, threat_u, now, false, stance_ctx)
	elseif stance == 2 and threats and #threats > 0 then
		if is_retreat and pursuer then
			state.active_target = pursuer
			local _, attackers = core.def_bodyblock_units(me, follow_list, pursuer, 2, now)
			for _, au in ipairs(attackers) do
				local aid = core.idx(au)
				local assign = pursuer
				if core.unit_has_ready_cc(au, aid, now) then
					for _, tr in ipairs(threats) do
						if (not tr.stunned) and (not tr.rooted) and (not core.cc_is_claimed(tr.id, aid, now)) then
							assign = tr.unit; break
						end
					end
				end
				state.fight_active_units[aid] = true
				state.unit_target[aid] = assign
				core.order_one(au, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(assign), "t" .. core.idx(assign), 1.6, assign)
			end
			return core.cast_creep_spells(me, follow_list, pursuer, now, false, stance_ctx)
		end
		local main_t = threats[1].unit
		local low_hp_t = nil
		for _, tr in ipairs(threats) do
			if (not low_hp_t) or tr.hp_pct < low_hp_t.hp_pct then low_hp_t = tr end
		end
		local focus_t = (low_hp_t and low_hp_t.hp_pct <= 45 and low_hp_t.unit) or main_t
		state.active_target = focus_t
		for _, fu in ipairs(follow_list) do
			local fid = core.idx(fu)
			local assign = focus_t
			if core.unit_has_ready_cc(fu, fid, now) then
				for _, tr in ipairs(threats) do
					if (not tr.stunned) and (not tr.rooted) and (not core.cc_is_claimed(tr.id, fid, now)) then
						assign = tr.unit; break
					end
				end
			end
			state.fight_active_units[fid] = true
			state.unit_target[fid] = assign
			core.order_one(fu, ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(assign), "t" .. core.idx(assign), 1.6, assign)
		end
		return core.cast_creep_spells(me, follow_list, focus_t, now, false, stance_ctx)
	elseif stance == 1 then
		local t_agg = (top_diver and mp and core.dist2d(mp, Entity.GetAbsOrigin(top_diver)) <= 380 and top_diver)
			or (ui.uc_fight:Get() and core.pick_fight_target(me))
			or (threats and threats[1] and threats[1].dist <= ((ui.uc_fight_rad and ui.uc_fight_rad:Get()) or 1100) and threats[1].unit)
			or nil
		if t_agg then
			state.active_target = t_agg
			for _, fu in ipairs(follow_list) do
				local fid = core.idx(fu)
				state.fight_active_units[fid] = true
				state.unit_target[fid] = t_agg
			end
			core.attack_all(follow_list, t_agg)
			return core.cast_creep_spells(me, follow_list, t_agg, now, false, stance_ctx)
		end
	end

	local t = ui.uc_fight:Get() and core.pick_fight_target(me) or nil
	state.active_target = t
	if t then
		for _, fu in ipairs(follow_list) do
			local fid = core.idx(fu)
			state.fight_active_units[fid] = true
			state.unit_target[fid] = t
		end
		core.attack_all(follow_list, t)
		return core.cast_creep_spells(me, follow_list, t, now, false, stance_ctx)
	end
	local hold_form = false
	if next(state.fight_active_units) then
		local stop_ord = ORDER.DOTA_UNIT_ORDER_STOP
		local stopped_n, more_stop = 0, false
		local in_follow = {}
		for _, fu in ipairs(follow_list) do
			local fid = core.idx(fu)
			in_follow[fid] = true
			if state.fight_active_units[fid] then
				state.unit_target[fid] = nil
				local active_now = (NPC.IsAttacking(fu) == true)
					or (NPC.GetAttackTarget and NPC.GetAttackTarget(fu) ~= nil)
					or (NPC.IsRunning(fu) == true)
				if not active_now then
					state.fight_active_units[fid] = nil
				elseif stopped_n < 2 and core.can_order() then
					state.fight_active_units[fid] = nil
					core.order_one(fu, stop_ord, Vector(0, 0, 0), "ucstop", 0.25, nil, true)
					stopped_n = stopped_n + 1
				else
					more_stop = true
				end
			end
		end
		for fid in pairs(state.fight_active_units) do
			if not in_follow[fid] then
				state.fight_active_units[fid] = nil
				state.unit_target[fid] = nil
			end
		end
		if more_stop then
			state.tick_t = math.min(state.tick_t, now + 0.05)
			hold_form = true
		end
	end
	core.cast_creep_spells(me, follow_list, nil, now, false, stance_ctx)
	if (not hold_form) and ui.uc_follow:Get() then
		core.formation(me, follow_list, ui.uc_spread:Get())
	end
end

function core.draw_unit_panel(scr, now_t)
	local h = state.hud
	local enabled = (ui.pnl_on and ui.pnl_on:Get() == true)
	if not enabled and not hud.pnl_motion then
		h.pnl_rect = nil; h.pnl_grip = nil; h.pnl_btns = {}
		if h.drag_target ~= "hog" then h.drag_target = nil end
		if not (h.pending_btn and h.pending_btn.id == "hog_ally") then h.pending_btn = nil end
		return
	end
	local clk = os.clock()
	local motion = hud.pnl_motion or {}
	hud.pnl_motion = motion
	local presence = core.hud_tween(motion, "presence", enabled and 1 or 0, clk, enabled and 0.18 or 0.14, enabled and 1 or 0)
	if presence < 1 then
		h.pnl_rect = nil; h.pnl_grip = nil; h.pnl_btns = {}
	end
	if presence <= 0 then
		if not enabled then
			hud.pnl_motion = nil
			if h.drag_target ~= "hog" then h.drag_target = nil end
			if not (h.pending_btn and h.pending_btn.id == "hog_ally") then h.pending_btn = nil end
		end
		return
	end
	core.load_hud_prefs()
	core.hud_update_drag(scr)
	core.ensure_render()
	local allow_hov = (presence >= 1 and h.drag_target == nil and not (Menu.Opened()))
	local th = core.panel_theme()
	local pal = core.clone_palette(th)
	local ac = pal.accent
	local compact = (ui.pnl_compact and ui.pnl_compact:Get() == true)
	local show_spells = (not ui.pnl_show_spells) or (ui.pnl_show_spells:Get() == true)
	local base_rh = core.clamp(math.floor((h.pnl_row_h or 40) + 0.5), 30, 56)
	local row_h = compact and math.max(show_spells and 40 or 30, base_rh - 6 + (show_spells and 10 or 0)) or (base_rh + (show_spells and 10 or 0))
	local row_gap = compact and 4 or 6
	local pad_x = 12
	local hdr_h = 34
	local all_h = core.clamp(row_h - 10, 24, 34)
	local bot_pad = 16
	local fs_btn = core.clamp(math.floor(row_h * 0.29 + 0.5), 10, 13)
	local fs_name = core.clamp(math.floor(row_h * 0.30 + 0.5), 11, 14)
	local fs_hp = core.clamp(math.floor(row_h * 0.26 + 0.5), 9, 12)
	local btn_gap = 5
	local fol_lbl = L("chn_pnl_fol")
	local pm_cache = hud.pnl_modes_cache
	if (not pm_cache) or pm_cache.key ~= fol_lbl or pm_cache.fs ~= fs_btn or pm_cache.font ~= hud.font_b then
		local list_m = {
			{ k = "follow", lbl = fol_lbl, col = Color(86, 178, 255, 255) },
			{ k = "push", lbl = L("chn_pnl_psh"), col = Color(255, 168, 66, 255) },
			{ k = "push_max", lbl = L("chn_pnl_max"), col = Color(242, 96, 98, 255) },
			{ k = "stack", lbl = L("chn_pnl_stk"), col = Color(178, 132, 255, 255) },
			{ k = "farm", lbl = L("chn_pnl_frm"), col = Color(96, 214, 138, 255) },
		}
		local mx_lw = 38
		for _, m in ipairs(list_m) do
			local lw = core.text_size(hud.font_b, fs_btn, m.lbl).x
			if lw > mx_lw then mx_lw = lw end
		end
		pm_cache = { key = fol_lbl, fs = fs_btn, font = hud.font_b, modes = list_m, max_lw = mx_lw }
		hud.pnl_modes_cache = pm_cache
	end
	local modes = pm_cache.modes
	local max_lw = pm_cache.max_lw
	local min_btn_w = math.max(54, math.ceil(max_lw + 18))
	local min_left = show_spells and 226 or 186
	local min_w = min_left + (#modes * min_btn_w) + ((#modes - 1) * btn_gap) + pad_x * 2 + 6
	h.rs_min_w = min_w
	local w = math.floor(core.clamp(h.pnl_w or 560, min_w, math.max(min_w, math.min(980, scr.x - 24))))
	local extra_w = math.max(0, w - min_w)
	local left_col = math.floor(min_left + extra_w * 0.42)
	local right_w = w - left_col - pad_x - 5
	local btn_w = math.floor((right_w - (#modes - 1) * btn_gap) / #modes)
	local btn_x0 = w - pad_x - 5 - (#modes * btn_w + (#modes - 1) * btn_gap)

	local n_rows = math.max(1, math.min(8, #state.units))
	local top_h = hdr_h + 8 + all_h + 10
	local list_h = n_rows * row_h + math.max(0, n_rows - 1) * row_gap
	local full_hh = top_h + list_h + bot_pad
	local full_w = w

	-- Сворачивание без наведения (задержка 0.25с)
	local title_txt = L("chn_pnl_title")
	local t_sz = core.text_size(hud.font_b, 12, title_txt)
	local cnt_txt = tostring(#state.units)
	local c_sz = core.text_size(hud.font_b, 10, cnt_txt)
	local pill_w = math.max(20, math.ceil(c_sz.x + 12))
	local st_idx = core.stance_mode()
	local def_lbl = L("chn_pnl_st_def")
	local st_cache = hud.pnl_st_cache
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
		hud.pnl_st_cache = st_cache
	end
	local sm = st_cache.meta[st_idx] or st_cache.meta[0]
	local sm_sz = core.text_size(hud.font_b, 10, sm.lbl)
	local sp_w = math.max(40, math.ceil(sm_sz.x + 14))
	local sp_h = 18
	local h_ic = core.img(cfg.HERO_ICON)
	local col_w = math.min(full_w, math.ceil(pad_x * 2 + (h_ic and 25 or 0) + t_sz.x + 8 + pill_w + 8 + sp_w))
	local col_h = hdr_h
	local menu_open_now = (Menu.Opened()) or false
	local auto_cmp = (not ui.pnl_auto_compact) or (ui.pnl_auto_compact:Get() == true)
	local force_exp = (not auto_cmp) or (h.drag_target ~= nil) or menu_open_now
	local px = math.floor(core.clamp(h.pnl_pos.x, 6, math.max(6, scr.x - full_w - 6)))
	local py = math.floor(core.clamp(h.pnl_pos.y, 6, math.max(6, scr.y - full_hh - 6)))
	h.pnl_pos.x, h.pnl_pos.y = px, py
	local prev_exp = (motion.expand and motion.expand.value) or 0
	local hit_w = (prev_exp > 0.08) and full_w or col_w
	local hit_h = (prev_exp > 0.08) and full_hh or col_h
	local hov_pnl = Input.IsCursorInRect(px - 4, py - 4, hit_w + 8, hit_h + 8)
	if hov_pnl or force_exp then
		motion.last_hov_at = clk
	end
	local want_exp = (force_exp or hov_pnl or ((clk - (motion.last_hov_at or -10)) < 0.25)) and 1 or 0
	local exp = core.hud_tween(motion, "expand", want_exp, clk, want_exp == 1 and 0.14 or 0.18, want_exp)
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

	local bg_col = core.panel_alpha(pal.bg, 0.90 + 0.06 * exp)
	core.panel_frame(px, py, cur_w, vis_h, th, bg_col, math.min(10, vis_h * 0.5), presence, false, true)
	local need_clip = (presence < 1 or exp < 0.995)
	if need_clip then
		Render.PushClip(Vec2(px, py), Vec2(px + cur_w, py + vis_h), false)
	end

	local hx = px + pad_x
	if h_ic then
		core.hud_image(h_ic, Vec2(hx, py + 8), Vec2(18, 18), Color(255, 255, 255, math.floor(245 * presence)), 4)
		hx = hx + 25
	end
	Render.Text(hud.font_b, 12, title_txt, Vec2(hx, math.floor(py + (hdr_h - t_sz.y) * 0.5)), core.panel_alpha(pal.text, presence))
	local pill_x = math.floor(hx + t_sz.x + 8)
	local pill_y = py + math.floor((hdr_h - 17) * 0.5)
	core.panel_fill(pill_x, pill_y, pill_w, 17, core.panel_alpha(pal.wash(ac, 0.25), presence), 9)
	Render.Rect(Vec2(pill_x, pill_y), Vec2(pill_x + pill_w, pill_y + 17), core.panel_alpha(ac, 0.62 * presence), 9, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(hud.font_b, 10, cnt_txt, Vec2(math.floor(pill_x + (pill_w - c_sz.x) * 0.5), math.floor(pill_y + (17 - c_sz.y) * 0.5)), core.panel_alpha(ac, presence))

	local cb_sz = 20
	local cx_x, cx_y = px + cur_w - pad_x - cb_sz, py + math.floor((hdr_h - cb_sz) * 0.5)
	-- Плашка тактики видна и в свёрнутом режиме, при раскрытии уезжает к кнопке закрытия
	local sp_x_col = pill_x + pill_w + 8
	local sp_x_exp = cx_x - sp_w - 8
	local sp_x = math.floor(sp_x_col + (sp_x_exp - sp_x_col) * exp + 0.5)
	local sp_y = py + math.floor((hdr_h - sp_h) * 0.5)
	local shov = allow_hov and expanded_ready and Input.IsCursorInRect(sp_x, sp_y, sp_w, sp_h)
	local s_t = core.hud_tween(motion, "hov_stance", shov and 1 or 0, clk, 0.10, 0)
	core.panel_fill(sp_x, sp_y, sp_w, sp_h, core.panel_alpha(sm.col, (0.18 + 0.16 * s_t) * presence), 9)
	Render.Rect(Vec2(sp_x, sp_y), Vec2(sp_x + sp_w, sp_y + sp_h), core.panel_alpha(sm.col, (0.68 + 0.25 * s_t) * presence), 9, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(hud.font_b, 10, sm.lbl, Vec2(math.floor(sp_x + (sp_w - sm_sz.x) * 0.5), math.floor(sp_y + (sp_h - sm_sz.y) * 0.5)), core.panel_alpha(pal.readable(sm.col), presence))
	if expanded_ready then
		h.pnl_btns[#h.pnl_btns + 1] = { id = "cycle_stance", x = sp_x, y = sp_y, w = sp_w, h = sp_h }
	end
	if exp > 0.35 then
		local xhov = allow_hov and expanded_ready and Input.IsCursorInRect(cx_x, cx_y, cb_sz, cb_sz)
		local x_t = core.hud_tween(motion, "hov_close", xhov and 1 or 0, clk, 0.11, 0)
		local xbg = core.panel_lerp_col(pal.btn_idle, Color(242, 96, 98, 72), x_t)
		local xbdr = core.panel_lerp_col(pal.btn_bdr, Color(242, 96, 98, 190), x_t)
		local xa = presence * core.clamp((exp - 0.35) / 0.65, 0, 1)
		core.panel_fill(cx_x, cx_y, cb_sz, cb_sz, core.panel_alpha(xbg, xa), 5)
		Render.Rect(Vec2(cx_x, cx_y), Vec2(cx_x + cb_sz, cx_y + cb_sz), core.panel_alpha(xbdr, xa), 5, Enum.DrawFlags.RoundCornersAll, 1)
		local ccx, ccy = cx_x + cb_sz * 0.5, cx_y + cb_sz * 0.5
		local xcol = core.panel_alpha(core.panel_lerp_col(pal.muted, Color(255, 220, 220, 255), x_t), xa)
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

	Render.FilledRect(Vec2(px + pad_x, py + hdr_h), Vec2(px + cur_w - pad_x, py + hdr_h + 1), core.panel_alpha(pal.divider, presence * exp))

	local function draw_mode_btn(key_id, bx, by, bw, bh, lbl, mc, act, hov)
		local ht = core.hud_tween(motion, "hv_" .. key_id, hov and 1 or 0, clk, 0.10, 0)
		local at = core.hud_tween(motion, "ac_" .. key_id, act and 1 or 0, clk, 0.14, act and 1 or 0)
		local m_read = pal.readable(mc)
		local idle_bg = core.panel_lerp_col(pal.btn_idle, pal.btn_hov, ht)
		local act_bg = core.panel_alpha(mc, 0.24 + 0.12 * ht)
		local fill_c = core.panel_lerp_col(idle_bg, act_bg, at)
		local bdr_idle = core.panel_lerp_col(pal.btn_bdr, core.panel_alpha(mc, 0.58), ht)
		local bdr_act = core.panel_alpha(mc, 0.85 + 0.15 * ht)
		local bdr_c = core.panel_lerp_col(bdr_idle, bdr_act, at)
		core.panel_fill(bx, by, bw, bh, core.panel_alpha(fill_c, presence), 5)
		Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), core.panel_alpha(bdr_c, presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
		local lsz = core.text_size(hud.font_b, fs_btn, lbl)
		local tc_idle = core.panel_lerp_col(pal.muted, pal.text, ht)
		local tc_act = pal.is_dark and Color(255, 255, 255, 255) or m_read
		local tc = core.panel_alpha(core.panel_lerp_col(tc_idle, tc_act, at), presence)
		Render.Text(hud.font_b, fs_btn, lbl, Vec2(math.floor(bx + (bw - lsz.x) * 0.5), math.floor(by + (bh - lsz.y) * 0.5)), tc)
	end

	local all_y = py + hdr_h + 8
	core.panel_fill(px + pad_x - 2, all_y - 3, w - pad_x * 2 + 4, all_h + 6, core.panel_alpha(pal.strip, presence), 7)
	Render.Rect(Vec2(px + pad_x - 2, all_y - 3), Vec2(px + w - pad_x + 2, all_y + all_h + 3), core.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)
	local all_txt = L("chn_pnl_all")
	local all_sz = core.text_size(hud.font_b, fs_btn, all_txt)
	Render.Text(hud.font_b, fs_btn, all_txt, Vec2(px + pad_x + 8, math.floor(all_y + (all_h - all_sz.y) * 0.5)), core.panel_alpha(pal.muted, presence))
	for i, m in ipairs(modes) do
		local bx = px + btn_x0 + (i - 1) * (btn_w + btn_gap)
		local act = (m.k == "follow" and state.mode == nil) or (state.mode == m.k)
		local hov = allow_hov and Input.IsCursorInRect(bx, all_y, btn_w, all_h)
		draw_mode_btn("all_" .. m.k, bx, all_y, btn_w, all_h, m.lbl, m.col, act, hov)
		if expanded_ready then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "all", mode = m.k, x = bx, y = all_y, w = btn_w, h = all_h }
		end
	end

	local list_y = py + top_h

	if #state.units == 0 then
		core.panel_fill(px + pad_x - 2, list_y, w - pad_x * 2 + 4, row_h, core.panel_alpha(pal.card, presence), 7)
		Render.Rect(Vec2(px + pad_x - 2, list_y), Vec2(px + w - pad_x + 2, list_y + row_h), core.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)
		local esz = core.text_size(hud.font_n, 11, L("chn_pnl_empty"))
		Render.Text(hud.font_n, 11, L("chn_pnl_empty"), Vec2(math.floor(px + (w - esz.x) * 0.5), math.floor(list_y + (row_h - esz.y) * 0.5)), core.panel_alpha(pal.muted, presence))
		if need_clip then Render.PopClip() end
		return
	end

	local dt = core.clamp(hud.hud_dt or 0.016, 0.001, 0.1)
	local hp_damp = 1 - math.exp(-22 * dt)
	local bh = core.clamp(row_h - 12, 22, 34)
	local ic_sz = core.clamp(row_h - 14, 18, 28)
	local seen_hp = {}
	for i = 1, n_rows do
		local u = state.units[i]
		if not core.alive_npc(u) then goto next_pnl_row end
		local uid = core.idx(u)
		seen_hp[uid] = true
		local ry = list_y + (i - 1) * (row_h + row_gap)
		local un = NPC.GetUnitName(u) or "unit"
		local hp_raw = core.clamp(core.hp_pct(u), 0, 100)
		local hp_key = "hp_" .. tostring(uid)
		local hp_prev = motion[hp_key]
		if hp_prev == nil then hp_prev = hp_raw end
		local hp_p = hp_prev + (hp_raw - hp_prev) * hp_damp
		if math.abs(hp_raw - hp_p) < 0.05 then hp_p = hp_raw end
		motion[hp_key] = hp_p
		local hc_raw = (hp_p > 55) and Color(96, 214, 138, 255) or ((hp_p > 28) and Color(255, 198, 72, 255) or Color(242, 96, 98, 255))
		local hc = pal.readable(hc_raw)

		local r_hov = allow_hov and Input.IsCursorInRect(px + pad_x - 2, ry, w - pad_x * 2 + 4, row_h)
		local r_t = core.hud_tween(motion, "rh_" .. tostring(uid), r_hov and 1 or 0, clk, 0.10, 0)
		local r_bg = core.panel_lerp_col(pal.card, pal.btn_idle, r_t * 0.55)
		core.panel_fill(px + pad_x - 2, ry, w - pad_x * 2 + 4, row_h, core.panel_alpha(r_bg, presence), 7)
		Render.Rect(Vec2(px + pad_x - 2, ry), Vec2(px + w - pad_x + 2, ry + row_h), core.panel_alpha(pal.card_bdr, presence), 7, Enum.DrawFlags.RoundCornersAll, 1)

		local ix = px + pad_x + 5
		local iy = ry + math.floor((row_h - ic_sz) * 0.5)
		local tx = ix + ic_sz + 8
		local tx_end = px + btn_x0 - 12
		local sel_w = math.max(1, tx_end - ix)
		local sel_hov = allow_hov and expanded_ready and Input.IsCursorInRect(ix, ry + 2, sel_w, row_h - 4)
		local pi_t = cfg.PERS_BY_UNIT[un]
		local ic_path = (pi_t and pi_t.rec and pi_t.rec.icon)
			or (un:find("zealot") and "panorama/images/spellicons/chen_zealot_png.vtex_c")
			or "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c"
		local ic_img = core.img(ic_path)
		if ic_img then
			core.hud_image(ic_img, Vec2(ix, iy), Vec2(ic_sz, ic_sz), Color(255, 255, 255, math.floor((sel_hov and 255 or 242) * presence)), 5)
			Render.Rect(Vec2(ix, iy), Vec2(ix + ic_sz, iy + ic_sz), core.panel_alpha(sel_hov and ac or hc, (sel_hov and 0.90 or 0.52) * presence), 5, Enum.DrawFlags.RoundCornersAll, 1)
		else
			core.panel_fill(ix, iy, ic_sz, ic_sz, core.panel_alpha(pal.btn_idle, presence), 5)
			Render.FilledCircle(Vec2(ix + ic_sz * 0.5, iy + ic_sz * 0.5), 3.5, core.panel_alpha(sel_hov and ac or hc, presence))
		end

		local info_w = math.max(60, tx_end - tx)
		local hp_txt = string.format("%.0f%%", hp_raw)
		local hsz = core.text_size(hud.font_b, fs_hp, hp_txt)
		local nm = core.fit_text(hud.font_b, fs_name, core.pretty_unit_name(un), info_w - hsz.x - 6)
		local nsz = core.text_size(hud.font_b, fs_name, nm)
		local bar_h = show_spells and 3 or 4
		local sub_h = show_spells and 16 or 0
		local block_h = nsz.y + 3 + bar_h + (show_spells and (3 + sub_h) or 0)
		local line_y = ry + math.floor((row_h - block_h) * 0.5)
		local nm_col = sel_hov and core.panel_lerp_col(pal.text, pal.readable(ac), 0.72) or pal.text
		Render.Text(hud.font_b, fs_name, nm, Vec2(tx, line_y), core.panel_alpha(nm_col, presence))
		Render.Text(hud.font_b, fs_hp, hp_txt, Vec2(tx_end - hsz.x, line_y + math.max(0, math.floor((nsz.y - hsz.y) * 0.5))), core.panel_alpha(hc, presence))
		if expanded_ready then
			h.pnl_btns[#h.pnl_btns + 1] = { id = "select_unit", uid = uid, x = ix, y = ry + 2, w = sel_w, h = math.max(1, row_h - 4) }
		end

		local bar_y = line_y + nsz.y + 3
		core.panel_fill(tx, bar_y, info_w, bar_h, core.panel_alpha(pal.rail, presence), 2)
		if hp_p > 0.2 then
			local fill_w = math.max(3, math.floor(info_w * (hp_p / 100) + 0.5))
			core.panel_fill(tx, bar_y, fill_w, bar_h, core.panel_alpha(hc_raw, presence), 2)
		end

		if show_spells then
			local sub_y = bar_y + bar_h + 3
			local chip_sz = 14
			local pcols = hud.pnl_cols
			if not pcols then
				pcols = {
					cc_rdy = Color(255, 198, 72, 255),
					sp_rdy = Color(96, 214, 138, 255),
					oom = Color(86, 152, 255, 220),
					cd = Color(108, 114, 128, 190),
					cd_txt = Color(255, 240, 210, 255),
					hero_tgt = Color(246, 118, 118, 255),
				}
				hud.pnl_cols = pcols
			end
			local rc_all = hud.pnl_row_cache
			if not rc_all then rc_all = {}; hud.pnl_row_cache = rc_all end
			local rc = rc_all[uid]
			local avail_end = tx_end
			if (not rc) or (not core.same(rc.u, u)) or (now_t >= (rc.exp_t or 0)) or (now_t < (rc.exp_t or 0) - 0.5) or rc.end_x ~= avail_end then
				local sp_list = core.unit_spells(u, uid, now_t)
				local u_mana = NPC.GetMana(u) or 0
				local ipaths = hud.sp_icon_paths
				if not ipaths then ipaths = {}; hud.sp_icon_paths = ipaths end
				local chips = {}
				local sx_sim = tx
				local max_chips = math.min(3, #sp_list)
				for ci = 1, max_chips do
					local sp = sp_list[ci]
					if sp and sp.ab and Entity.IsAbility(sp.ab) then
						local dk = cfg.DISABLE_KIND[sp.name]
						local is_cc = (dk == "stun" or dk == "root")
						local cd = Ability.GetCooldown(sp.ab) or 0
						local ready = (cd <= 0.05) and Ability.IsCastable(sp.ab, u_mana)
						local oom = (cd <= 0.05) and (not ready)
						local ip = ipaths[sp.name]
						if not ip then
							ip = "panorama/images/spellicons/" .. tostring(sp.name) .. "_png.vtex_c"
							ipaths[sp.name] = ip
						end
						chips[#chips + 1] = {
							sic = core.img(ip),
							ready = ready,
							bdr = ready and (is_cc and pcols.cc_rdy or pcols.sp_rdy) or (oom and pcols.oom or pcols.cd),
							cd_txt = (cd > 0.05) and ((cd >= 10) and string.format("%.0f", cd) or string.format("%.0f", math.ceil(cd))) or nil,
						}
						sx_sim = sx_sim + chip_sz + 4
					end
				end
				local atk_t = (NPC.GetAttackTarget and NPC.GetAttackTarget(u)) or nil
				if not (atk_t and core.alive_npc(atk_t)) then
					local ut = state.unit_target and state.unit_target[uid] or nil
					if ut and core.alive_npc(ut) then atk_t = ut end
				end
				local t_txt, t_is_hero, t_sz = nil, false, nil
				local tgt_nm = atk_t and core.short_target_name(atk_t) or nil
				if tgt_nm and (avail_end - sx_sim) >= 34 then
					t_is_hero = (Entity.IsHero(atk_t)) == true
					t_txt = core.fit_text(hud.font_n, 10, "→ " .. tgt_nm, avail_end - sx_sim - 2)
					t_sz = core.text_size(hud.font_n, 10, t_txt)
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
					core.hud_image(ch.sic, Vec2(sx, sub_y + 1), Vec2(chip_sz, chip_sz), Color(ready and 255 or 115, ready and 255 or 115, ready and 255 or 125, math.floor((ready and 245 or 165) * presence)), 3)
				else
					core.panel_fill(sx, sub_y + 1, chip_sz, chip_sz, core.panel_alpha(ready and ch.bdr or pal.btn_idle, 0.35 * presence), 3)
				end
				Render.Rect(Vec2(sx, sub_y + 1), Vec2(sx + chip_sz, sub_y + 1 + chip_sz), core.panel_alpha(ch.bdr, (ready and 0.92 or 0.55) * presence), 3, Enum.DrawFlags.RoundCornersAll, 1)
				if ch.cd_txt then
					local cds = core.text_size(hud.font_b, 9, ch.cd_txt)
					Render.Text(hud.font_b, 9, ch.cd_txt, Vec2(math.floor(sx + (chip_sz - cds.x) * 0.5), math.floor(sub_y + 1 + (chip_sz - cds.y) * 0.5)), core.panel_alpha(pcols.cd_txt, presence))
				end
				sx = sx + chip_sz + 4
			end
			if rc.t_txt and rc.t_sz then
				local t_col = rc.t_is_hero and pal.readable(pcols.hero_tgt) or pal.muted
				Render.Text(hud.font_n, 10, rc.t_txt, Vec2(avail_end - rc.t_sz.x, math.floor(sub_y + (sub_h - rc.t_sz.y) * 0.5)), core.panel_alpha(t_col, presence))
			end
		end

		local cur_m = state.unit_mode[uid] or state.mode or "follow"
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
	if hud.pnl_row_cache then
		for cid in pairs(hud.pnl_row_cache) do
			if not seen_hp[cid] then hud.pnl_row_cache[cid] = nil end
		end
	end
	if need_clip then Render.PopClip() end
end

function core.draw_hog_panel(scr, now_t)
	local h = state.hud
	local on = ui.hog_on and ui.hog_on:Get() and ui.hog_hud and ui.hog_hud:Get()
	local me = on and core.local_chen() or nil
	if not on or not me then
		h.hog_rect = nil
		h.hog_bounds = nil
		h.hog_btns = {}
		if h.drag_target == "hog" then h.drag_target = nil end
		if h.pending_btn and h.pending_btn.id == "hog_ally" then h.pending_btn = nil end
		return
	end
	core.load_hud_prefs()
	core.hud_update_drag(scr)
	core.ensure_render()

	-- Сортировка: Чен первым, остальные союзники стабильно по индексу
	local allies = {}
	for _, u in ipairs(Heroes.GetAll() or {}) do
		if u and Entity.IsEntity(u) and Entity.IsSameTeam(u, me) and not NPC.IsIllusion(u) then
			allies[#allies + 1] = { u = u, id = core.idx(u), name = NPC.GetUnitName(u) or "", self_u = core.same(u, me) }
		end
	end
	table.sort(allies, function(a, b)
		if a.self_u ~= b.self_u then return a.self_u end
		return (a.id or 0) < (b.id or 0)
	end)
	if #allies == 0 then
		h.hog_rect = nil
		h.hog_bounds = nil
		h.hog_btns = {}
		return
	end

	local pw, ph, pgap, prad = 50, 28, 4, 5
	local bar_h, bar_rad, gap_y = 28, 6, 4
	local total_w = math.max(150, #allies * pw + (#allies - 1) * pgap)
	local total_h = bar_h + gap_y + ph
	local px = math.floor(core.clamp(h.hog_pos.x, 6, math.max(6, scr.x - total_w - 6)) + 0.5)
	local py = math.floor(core.clamp(h.hog_pos.y, 6, math.max(6, scr.y - total_h - 6)) + 0.5)
	h.hog_pos.x, h.hog_pos.y = px, py
	h.hog_rect = { x = px, y = py, w = total_w, h = bar_h }
	h.hog_bounds = { x = px, y = py, w = total_w, h = total_h }

	-- Верхняя плашка: иконка сердца (левая половина яркая), разделитель, заголовок
	Render.FilledRect(Vec2(px, py), Vec2(px + total_w, py + bar_h), Color(36, 44, 28, 224), bar_rad, Enum.DrawFlags.RoundCornersAll)
	local ico_txt = "\u{f004}"
	local ico_sz = 13
	local isz = core.text_size(hud.font_fa, ico_sz, ico_txt)
	local iw = math.max(10, isz.x)
	local ix = px + 10
	local iy = math.floor(py + (bar_h - isz.y) * 0.5)
	local mid_x = ix + math.floor(iw * 0.5 + 0.5)
	Render.PushClip(Vec2(ix - 2, py), Vec2(mid_x, py + bar_h), false)
	Render.Text(hud.font_fa, ico_sz, ico_txt, Vec2(ix, iy), Color(188, 196, 182, 238))
	Render.PopClip()
	Render.PushClip(Vec2(mid_x, py), Vec2(ix + iw + 2, py + bar_h), false)
	Render.Text(hud.font_fa, ico_sz, ico_txt, Vec2(ix, iy), Color(188, 196, 182, 72))
	Render.PopClip()

	local div_x = ix + iw + 9
	Render.Line(Vec2(div_x, py + 6), Vec2(div_x, py + bar_h - 6), Color(255, 255, 255, 30), 1)
	local title_txt = L("chn_hog_hud_title")
	local title_sz = 14
	local tsz = core.text_size(hud.font_n, title_sz, title_txt)
	Render.Text(hud.font_n, title_sz, title_txt, Vec2(div_x + 10, math.floor(py + (bar_h - tsz.y) * 0.5)), Color(196, 202, 192, 238))

	local mx, my = Input.GetCursorPos()
	local allow_hov = (h.drag_target == nil and not (Menu.Opened()))
	local ry = py + bar_h + gap_y
	local hog_off = h.hog_disabled
	if not hog_off then hog_off = {}; h.hog_disabled = hog_off end
	local btns = {}
	for i, al in ipairs(allies) do
		local bx = px + (i - 1) * (pw + pgap)
		local disabled = (hog_off[al.name] == true)
		local tex = core.img("panorama/images/heroes/" .. al.name .. "_png.vtex_c")
		if tex then
			local tint = disabled and Color(96, 96, 96, 190) or Color(255, 255, 255, 255)
			core.hud_image(tex, Vec2(bx, ry), Vec2(pw, ph), tint, prad)
		else
			Render.FilledRect(Vec2(bx, ry), Vec2(bx + pw, ry + ph), Color(26, 30, 24, 220), prad, Enum.DrawFlags.RoundCornersAll)
		end
		local bcol = disabled and Color(96, 100, 94, 130) or Color(86, 224, 72, 240)
		local bth = disabled and 1.0 or 1.5
		if allow_hov and mx >= bx and mx <= bx + pw and my >= ry and my <= ry + ph then
			bcol = disabled and Color(170, 178, 168, 195) or Color(138, 255, 126, 255)
		end
		Render.Rect(Vec2(bx, ry), Vec2(bx + pw, ry + ph), bcol, prad, Enum.DrawFlags.RoundCornersAll, bth)
		btns[#btns + 1] = { id = "hog_ally", name = al.name, x = bx, y = ry, w = pw, h = ph }
	end
	h.hog_btns = btns
end

function core.hud_on_key(data, in_menu)
	if not data then return true end
	local h = state.hud
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local mx, my = Input.GetCursorPos()
	local is_down = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_up = (data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP)
	local function in_rect(r) return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h end
	if in_menu and is_down and not core.hud_menu_area(mx, my) then return true end
	if is_down then
		if h.drag_target or h.pending_btn then return false end
		local clk = os.clock()
		-- Перетягивание с Ctrl важнее кнопок
		if core.ctrl_held() and in_rect(h.pnl_rect) then
			h.pending_btn = nil
			h.drag_target = "pnl"
			h.drag_ox = mx - h.pnl_pos.x
			h.drag_oy = my - h.pnl_pos.y
			return false
		end
		-- Клик на отпускание ЛКМ, чтобы драг не мискликал
		if not in_menu then
			for _, b in ipairs(h.hog_btns or {}) do
				if in_rect(b) then
					if (clk - (h.click_at or 0)) < 0.08 then return false end
					h.pending_btn = b
					h.press_x0, h.press_y0 = mx, my
					h.press_ox = mx - h.hog_pos.x
					h.press_oy = my - h.hog_pos.y
					return false
				end
			end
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
		if in_rect(h.hog_rect) then
			h.pending_btn = nil
			h.drag_target = "hog"
			h.drag_ox = mx - h.hog_pos.x
			h.drag_oy = my - h.hog_pos.y
			return false
		end
		if (core.can_drag_hud() or in_menu) and in_rect(h.pnl_rect) then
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
			core.save_hud_prefs()
			return false
		end
		if h.pending_btn then
			local b = h.pending_btn
			h.pending_btn = nil
			local dx, dy = mx - (h.press_x0 or mx), my - (h.press_y0 or my)
			if (dx * dx + dy * dy) < 25 then
				h.click_at = os.clock()
				if b.id == "hog_ally" then
					if b.name and b.name ~= "" then
						if not h.hog_disabled then h.hog_disabled = {} end
						h.hog_disabled[b.name] = (not h.hog_disabled[b.name]) or nil
					end
				elseif b.id == "close_pnl" then
					if ui.pnl_on then ui.pnl_on:Set(false) end
				elseif b.id == "cycle_stance" then
					if ui.uc_stance then
						local nxt = (core.stance_mode() + 1) % 4
						ui.uc_stance:Set(nxt)
						refresh_disabled()
						state.force_mode_tick = true
					end
				elseif b.id == "all" then core.set_all_mode(b.mode)
				elseif b.id == "one" then core.set_one_mode(b.uid, b.mode)
				elseif b.id == "select_unit" then
					local pl = Players.GetLocal()
					if pl and b.uid then
						for _, su in ipairs(state.units or {}) do
							if core.alive_npc(su) and core.idx(su) == b.uid then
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

function core.hud_update_drag(scr)
	local h = state.hud
	if not h.drag_target and not h.pending_btn then return end
	if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		local was_drag = (h.drag_target ~= nil)
		h.drag_target = nil
		h.pending_btn = nil
		if was_drag then core.save_hud_prefs() end
		return
	end
	local mx, my = Input.GetCursorPos()
	if h.pending_btn then
		local is_hog_btn = (h.pending_btn.id == "hog_ally")
		if is_hog_btn or core.can_drag_hud() then
			local dx, dy = mx - (h.press_x0 or mx), my - (h.press_y0 or my)
			if (dx * dx + dy * dy) >= 25 then
				h.pending_btn = nil
				h.drag_target = is_hog_btn and "hog" or "pnl"
				local base_pos = is_hog_btn and h.hog_pos or h.pnl_pos
				h.drag_ox = h.press_ox or (mx - base_pos.x)
				h.drag_oy = h.press_oy or (my - base_pos.y)
			else
				return
			end
		else
			return
		end
	end
	if h.drag_target == "pnl" then
		local nx = mx - h.drag_ox
		local ny = my - h.drag_oy
		if scr and h.pnl_rect then
			nx = core.clamp(nx, 6, math.max(6, scr.x - h.pnl_rect.w - 6))
			ny = core.clamp(ny, 6, math.max(6, scr.y - h.pnl_rect.h - 6))
		end
		h.pnl_pos.x = nx
		h.pnl_pos.y = ny
	elseif h.drag_target == "hog" then
		local nx = mx - h.drag_ox
		local ny = my - h.drag_oy
		local br = h.hog_bounds or h.hog_rect
		if scr and br then
			nx = core.clamp(nx, 6, math.max(6, scr.x - br.w - 6))
			ny = core.clamp(ny, 6, math.max(6, scr.y - br.h - 6))
		end
		h.hog_pos.x = nx
		h.hog_pos.y = ny
	end
end

function core.hud_menu_drag(data)
	local h = state.hud
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if not (Menu.Opened()) then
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
			core.save_hud_prefs()
			return false
		end
		return true
	end
	if not is_down then return true end
	local mx, my = Input.GetCursorPos()
	if not core.hud_menu_area(mx, my) then return true end
	h.menu_press = true
	return core.hud_on_key(data, true)
end

function core.poll_panel_input(menu_open)
	local h = state.hud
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
			if was_drag then core.save_hud_prefs() end
		end
		return
	end
	local mx, my = Input.GetCursorPos()
	if not core.hud_menu_area(mx, my) then return end
	if h.drag_target then return end
	if core.hud_contains(h.hog_rect, mx, my) then
		h.drag_target = "hog"
		h.drag_ox = mx - h.hog_pos.x
		h.drag_oy = my - h.hog_pos.y
		return
	end
	if core.hud_contains(h.pnl_rect, mx, my) then
		h.drag_target = "pnl"
		h.drag_ox = mx - h.pnl_pos.x
		h.drag_oy = my - h.pnl_pos.y
	end
end

function core.draw_hud_hint(scr, clk)
	local h = state.hud
	if not (ui.hud_hints and ui.hud_hints:Get()) or h.drag_target
		or (Menu.Opened())
		or Input.IsInputCaptured() or (Input.IsPopupOpen()) then
		hud.hover_id, hud.hint_motion = nil, nil
		return
	end
	local mx, my = Input.GetCursorPos()
	local id
	if core.hud_contains(h.pnl_rect, mx, my) then
		id = (ui.ctrl_drag and ui.ctrl_drag:Get()) and "chn_hint_ctrl" or "chn_hint_drag"
		for _, b in ipairs(h.pnl_btns or {}) do
			if core.hud_contains(b, mx, my) then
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
	if hud.hover_id ~= id or (id and (not hud.hover_at or clk < hud.hover_at)) then
		hud.hover_id, hud.hover_at = id, clk
	end
	local visible = id and (clk - hud.hover_at >= 0.45)
	if not visible and not hud.hint_motion then return end
	local a = hud.hint_motion or { opacity = { from = 0, value = 0, goal = 1, start = hud.hover_at + 0.45 } }
	hud.hint_motion = a
	local fade = core.hud_tween(a, "opacity", visible and 1 or 0, clk, visible and 0.11 or 0.085, 0)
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
		hud.hint_motion = nil
		return
	end
	local line = a.text
	mx, my = a.mx, a.my
	local th = core.panel_theme()
	local pal = core.clone_palette(th)
	line = core.fit_text(hud.font_b, 11, line, scr.x - 36)
	local w = math.ceil(core.text_size(hud.font_b, 11, line).x) + 20
	local hh = 25
	local x = math.floor(core.clamp(mx + 14, 6, math.max(6, scr.x - w - 6)))
	local y = (my + hh + 22 < scr.y) and (my + 16) or math.max(6, my - hh - 10)
	y = math.floor(core.clamp(y + (1 - fade) * 3, 5, math.max(5, scr.y - hh - 5)))
	core.panel_fill(x, y, w, hh, core.panel_alpha(pal.bg, 0.98 * fade), 5)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + hh), core.panel_alpha(pal.card_bdr, fade), 5, Enum.DrawFlags.RoundCornersAll, 1)
	core.panel_fill(x + 2, y + 5, 2, hh - 10, core.panel_alpha(pal.accent, fade), 1)
	Render.Text(hud.font_b, 11, line, Vec2(x + 10, y + 5), core.panel_alpha(pal.text, fade))
end

function core.resolve_ring_fx(ov_w)
	local ov = ov_w and ov_w:Get() or 0
	if ov > 0 and ov <= 13 then return ov - 1 end
	local fx = ui.vis_ring_fx and ui.vis_ring_fx:Get() or 1
	return (fx >= 0 and fx <= 12) and fx or 1
end

function core.prune_ring_cache(frame_id)
	if not hud.ring_world then return end
	for k, rec in pairs(hud.ring_world) do
		if rec.seen ~= frame_id then hud.ring_world[k] = nil end
	end
end

function core.ring_clip(a, b, w, h)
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

function core.ring_boundary(from, to, screen, w, h)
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

function core.ring_project(rec, unit, radius, offset)
	local pts, arcs, n = hud.ring_pts, hud.ring_edges, #unit
	local w, h = hud.scr_w or 1920, hud.scr_h or 1080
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
			a, b = core.ring_clip(a, b, w, h)
		elseif (a or b) and budget > 0 then
			local p = a or b
			if p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
				budget = budget - 1
				if a then
					b = core.ring_boundary(rec[offset + i], rec[offset + j], a, w, h)
				else
					a = core.ring_boundary(rec[offset + j], rec[offset + i], b, w, h)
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

function core.ring_stroke(n, full, color, thickness)
	if full and Render.PolyLine then
		Render.PolyLine(hud.ring_pts, color, thickness)
		local p1, pn = hud.ring_pts[1], hud.ring_pts[n]
		if p1 and pn then Render.Line(pn, p1, color, thickness) end
	elseif full then
		for i = 1, n do
			local a, b = hud.ring_pts[i], hud.ring_pts[i % n + 1]
			if a and b then Render.Line(a, b, color, thickness) end
		end
	else
		local arcs = hud.ring_edges
		for i = 1, n do
			if arcs[i] then Render.Line(arcs[i], arcs[i + n], color, thickness) end
		end
	end
end

function core.ring_marks(n, full, color, th, fx, radius, rec, unit)
	local pts, arcs = hud.ring_pts, hud.ring_edges
	local w, h = hud.scr_w or 1920, hud.scr_h or 1080
	local steps = (fx == 7) and (radius > 1600 and 3 or (radius >= 800 and 2 or 1)) or 1
	local c, s, ramp
	if fx == 8 or fx == 9 then
		local phase = (fx == 9) and ((hud.panel_time or os.clock()) * 1.8) or (-math.pi * 0.5)
		c, s = math.cos(phase), math.sin(phase)
		ramp = rec.ramp
		if not ramp or ramp.fx ~= fx or ramp.r ~= color.r or ramp.g ~= color.g or ramp.b ~= color.b or ramp.a ~= color.a then
			ramp = { fx = fx, r = color.r, g = color.g, b = color.b, a = color.a }
			for k = 0, 24 do
				local t = k / 24
				if fx == 8 then
					ramp[k] = core.panel_alpha(color, 0.30 + 0.70 * t)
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
				local k = core.clamp(math.floor(12.5 + 12 * (u[1] * c + u[2] * s)), 0, 24)
				Render.Line(a, b, ramp[k], th + 0.6)
			end
		end
	end
end

function core.draw_world_ring(cx, cy, cz, radius, color, thickness, fx_mode, pkey, frame_id)
	if not (radius and radius > 0 and radius < math.huge) or not color or (color.a or 255) == 0 then return end
	local fx = fx_mode or core.resolve_ring_fx()
	if fx < 0 or fx > 12 then fx = 1 end
	local n = (radius <= 120) and 24 or ((radius <= 500) and 48 or ((radius <= 1200) and 72 or 96))
	local unit = hud.ring_steps[n]
	if not unit then
		unit = {}
		for i = 1, n do
			local a = (i - 1) * 2 * math.pi / n
			unit[i] = { math.cos(a), math.sin(a) }
		end
		hud.ring_steps[n] = unit
	end
	hud.ring_world = hud.ring_world or {}
	local rec = pkey and hud.ring_world[pkey]
	if not rec or rec.x ~= cx or rec.y ~= cy or rec.z ~= cz or rec.rad ~= radius then
		rec = { x = cx, y = cy, z = cz, rad = radius, ramp = rec and rec.ramp }
		if pkey then hud.ring_world[pkey] = rec end
	end
	rec.seen = frame_id or hud.fx_frame
	local full = core.ring_project(rec, unit, radius, 0)
	if full == nil then return end
	local th = thickness or 1.6
	if fx == 0 or fx == 5 then
		core.ring_stroke(n, full, color, (fx == 0) and 1 or (th + 1))
	elseif fx == 1 or fx == 6 or fx == 11 then
		local soft = (fx == 11)
		core.ring_stroke(n, full, core.panel_alpha(color, soft and 0.10 or 0.20), th + (soft and 13 or 5))
		core.ring_stroke(n, full, core.panel_alpha(color, soft and 0.18 or 0.42), th + (soft and 7 or 2))
		core.ring_stroke(n, full, soft and core.panel_alpha(color, 0.56) or color, soft and (th + 2) or th)
		if fx == 6 then core.ring_stroke(n, full, Color(255, 255, 255, math.floor((color.a or 255) * 0.65)), 1) end
	elseif fx == 3 then
		core.ring_stroke(n, full, color, th)
		local inner = core.ring_project(rec, unit, radius * 0.94, n)
		if inner ~= nil then core.ring_stroke(n, inner, core.panel_alpha(color, 0.65), th) end
	else
		if fx == 4 or fx == 10 then
			core.ring_stroke(n, full, core.panel_alpha(color, 0.46), 1)
		elseif fx == 12 then
			core.ring_stroke(n, full, Color(0, 0, 0, math.floor((color.a or 255) * 0.72)), th + 2)
			core.ring_stroke(n, full, color, th)
		end
		core.ring_marks(n, full, color, th, fx, radius, rec, unit)
	end
end

function core.timer_position(x, y, w, h)
	local sw, sh = hud.scr_w or 1920, hud.scr_h or 1080
	x = math.floor(core.clamp(x, 2, math.max(2, sw - w - 2)))
	y = math.floor(core.clamp(y, 2, math.max(2, sh - h - 2)))
	local boxes = hud.timer_boxes
	if not boxes then boxes = {}; hud.timer_boxes = boxes end
	local n = hud.timer_count or 0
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
	boxes[n + 1], hud.timer_count = b, n + 1
	return bx, by
end

function core.draw_world(me, scr, now)
	core.ensure_render()
	hud.fx_frame = (hud.fx_frame or 0) + 1
	hud.timer_count = 0
	local cb = hud.camp_btns
	if cb then
		for i = #cb, 1, -1 do cb[i] = nil end
	else
		hud.camp_btns = {}
	end
	local fid = hud.fx_frame
	local th = core.panel_theme()
	local pal = core.clone_palette(th)

	if ui.z_show and ui.z_show:Get() then
		local z = state.z
		if now < (z.marker_t or 0) or now >= (z.marker_t or 0) + 0.16 then
			z.marker_t = now
			z.markers = {}
			local pid = zealot.player_id(me)
			zealot.scan(me, state.team, pid, nil)
			for _, h in ipairs(Heroes.GetAll() or {}) do
				if core.alive_npc(h) and NPC.IsVisible(h) and not Entity.IsSameTeam(h, me) and not NPC.IsIllusion(h)
					and not NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME) then
					local hp = Entity.GetAbsOrigin(h)
					local sp, vis = nil, false
					if hp then sp, vis = Render.WorldToScreen(hp) end
					if hp and not vis then sp, vis = Render.WorldToScreen(hp + Vector(0, 0, 180)) end
					if vis then
						local row = zealot.plan(me, h, true, nil, true)
						local h_hp = Entity.GetHealth(h)
						row.in_range = (row.amount >= h_hp) and zealot.plan(me, h, false, nil, true).amount or 0
						z.markers[#z.markers + 1] = row
					end
				end
			end
		end
		local sc = (ui.z_scale:Get() or 100) / 100
		local fsz = math.max(10, math.floor(14 * sc + 0.5))
		local dx, dy = ui.z_ox:Get() or 0, ui.z_oy:Get() or 92
		local icon = core.img(cfg.HERO_ICON)
		local hb_cache = hud.z_hb_off
		if not hb_cache then hb_cache = {}; hud.z_hb_off = hb_cache end
		for _, row in ipairs(z.markers) do
			if core.alive_npc(row.target) and NPC.IsVisible(row.target)
				and not NPC.HasState(row.target, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME) then
				local tid = core.idx(row.target)
				local off_v = hb_cache[tid]
				if not off_v then
					local raw_off = NPC.GetHealthBarOffset and NPC.GetHealthBarOffset(row.target) or 180
					if type(raw_off) ~= "number" or raw_off <= 0 then raw_off = 180 end
					off_v = Vector(0, 0, raw_off)
					if tid >= 0 then hb_cache[tid] = off_v end
				end
				local rtp = Entity.GetAbsOrigin(row.target)
				local pos, vis = nil, false
				if rtp then pos, vis = Render.WorldToScreen(rtp + off_v) end
				if vis then
					local lethal = (row.in_range >= Entity.GetHealth(row.target)) and not NPC.HasState(row.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
					local lbl = tostring(row.amount) .. (lethal and (" • " .. L("chn_lbl_kill")) or "")
					local w = math.ceil(core.text_size(hud.font_b, fsz, lbl).x + 34 * sc)
					local bh = math.ceil(22 * sc)
					local x, y = core.timer_position(pos.x + dx - w * 0.5, pos.y - dy - 42, w, bh)
					core.panel_fill(x, y, w, bh, core.panel_alpha(pal.bg, 0.92), 5 * sc)
					core.panel_fill(x, y + 19 * sc, w, 3 * sc, lethal and Color(255, 72, 84, 255) or Color(204, 45, 59, 255), 2 * sc)
					if icon then core.hud_image(icon, Vec2(x + 2 * sc, y + 1 * sc), Vec2(19 * sc, 19 * sc), Color(255, 255, 255, 255), 4 * sc) end
					Render.Text(hud.font_b, fsz, lbl, Vec2(x + 25 * sc, y + 2 * sc), lethal and pal.danger or pal.text)
				end
			end
		end
	end

	if not (ui.vis_on and ui.vis_on:Get()) then
		core.prune_ring_cache(fid)
		return
	end
	if ui.vis_camps:Get() and not core.hide_stacker_vis() then
		local show_time = (not ui.stk_show_time) or ui.stk_show_time:Get()
		local show_count = (not ui.stk_show_count) or ui.stk_show_count:Get()
		local cap = math.min(5, (ui.stk_max_stacks and ui.stk_max_stacks:Get()) or 4)
		local drawn_camps = {}
		for _, u in ipairs(state.units) do
			local uid = core.idx(u)
			local cmp = state.unit_camp[uid]
			if core.alive_npc(u) and cmp and cmp.pos then
				local um = state.unit_mode[uid] or state.mode
				local upos = Entity.GetAbsOrigin(u)
				local p1, v1 = nil, false
				if upos then p1, v1 = Render.WorldToScreen(upos) end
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
						local st = state.stack_st[uid]
						local parts = { (st and st.text) or (L("chn_lbl_stack") .. " • " .. (st and st.phase:upper() or "WAIT")) }
						if show_time and st and st.trig_sec then
							parts[#parts + 1] = string.format(":%.1f", st.trig_sec)
						end
						local live_tr = cmp.id and stacker.camp_stacks and stacker.camp_stacks[cmp.id]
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
						local tsz = core.text_size(hud.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = core.timer_position(pc.x - lw * 0.5, pc.y - 44, lw, lh)
						core.panel_fill(lx, ly, lw, lh, core.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(hud.font_b, 11, txt, Vec2(lx + 6, ly + 3), tcol)
					end
				else
					local p2, v2 = Render.WorldToScreen(cmp.pos)
					if v1 and v2 then
						Render.Line(p1, p2, Color(135, 230, 115, 200), 1.6)
						local txt = L("chn_lbl_farm")
						local tsz = core.text_size(hud.font_b, 11, txt)
						local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
						local lx, ly = core.timer_position(p2.x - lw * 0.5, p2.y - 44, lw, lh)
						core.panel_fill(lx, ly, lw, lh, core.panel_alpha(pal.bg, 0.84), 4)
						Render.Text(hud.font_b, 11, txt, Vec2(lx + 6, ly + 3), Color(155, 245, 135, 240))
					end
				end
			end
		end
		local show_btns = (not ui.stk_camp_btns) or ui.stk_camp_btns:Get()
		local show_box_all = (not ui.stk_show_box) or ui.stk_show_box:Get()
		local mx, my = Input.GetCursorPos()
		local camp_modes, bws, tot_w = nil, nil, 0
		if show_btns then
			local stk_lbl = L("chn_cm_stack")
			local cuc = hud.camp_ui_cache
			if (not cuc) or cuc.key ~= stk_lbl or cuc.font ~= hud.font_b then
				local cm = {
					{ k = "stack", lbl = stk_lbl, col = Color(90, 215, 255, 255) },
					{ k = "skip", lbl = L("chn_cm_skip"), col = Color(255, 188, 72, 255) },
					{ k = "block", lbl = L("chn_cm_block"), col = Color(242, 96, 98, 255) },
				}
				local ws, tw = {}, 0
				for bi, bm in ipairs(cm) do
					local bw = math.max(38, math.ceil(core.text_size(hud.font_b, 10, bm.lbl).x + 12))
					ws[bi] = bw
					tw = tw + bw + ((bi > 1) and 3 or 0)
				end
				cuc = { key = stk_lbl, font = hud.font_b, modes = cm, bws = ws, tot_w = tw }
				hud.camp_ui_cache = cuc
			end
			camp_modes, bws, tot_w = cuc.modes, cuc.bws, cuc.tot_w
		end
		if stacker and stacker.camps then
			local unit_by_id = nil
			for _, c in ipairs(stacker.camps) do
				if c.mid then
					local cmode = (stacker.get_camp_mode and stacker.get_camp_mode(c.key)) or "stack"
					local pc, vc = Render.WorldToScreen(c.mid)
					if cmode == "block" then
						if not unit_by_id then
							unit_by_id = {}
							for _, u in ipairs(state.units or {}) do unit_by_id[core.idx(u)] = u end
						end
						if show_box_all and c.corners and #c.corners == 4 then
							for i = 1, 4 do
								local c1, vc1 = Render.WorldToScreen(c.corners[i])
								local c2, vc2 = Render.WorldToScreen(c.corners[i % 4 + 1])
								if vc1 and vc2 then Render.Line(c1, c2, Color(242, 96, 98, 175), 1.6) end
							end
						end
						local bpos = core.camp_block_pos(c)
						local pb, vb = nil, false
						if bpos then pb, vb = Render.WorldToScreen(bpos) end
						local buid = stacker.block_assign and stacker.block_assign[c.key]
						local bu = buid and unit_by_id[buid]
						local bstate = (stacker.block_state and stacker.block_state[c.key]) or "no_unit"
						if vb then
							Render.Circle(pb, 11, Color(242, 96, 98, (bstate == "active") and 235 or 140), 2.0)
							Render.FilledCircle(pb, 4, Color(242, 96, 98, (bstate == "active") and 245 or 140))
							if bstate == "active" and bu and core.alive_npc(bu) then
								local bup = Entity.GetAbsOrigin(bu)
								local pu, vu = nil, false
								if bup then pu, vu = Render.WorldToScreen(bup) end
								if vu then Render.Line(pu, pb, Color(242, 96, 98, 210), 1.8) end
							end
						end
					end
					if vc then
						local lbl_y = pc.y - 44
						local btn_y = pc.y + 18
						if (not drawn_camps[c.number]) and (show_count or cmode ~= "stack") then
							local tracked = stacker.camp_stacks and stacker.camp_stacks[c.number]
							local cs = (tracked ~= nil) and tracked or ((not c.clear and c.count and c.count > 0) and (c.count + 1) or 0)
							local tag = c.tag or ("#" .. tostring(c.number))
							local bstate = (cmode == "block") and ((stacker.block_state and stacker.block_state[c.key]) or "no_unit") or nil
							local rem = nil
							if bstate == "wait_time" then
								local dsec = core.dota_time() % 60
								rem = (dsec < 45.0) and math.ceil(45.0 - dsec) or 0
							end
							local clc = hud.camp_lbl_cache
							if not clc then clc = {}; hud.camp_lbl_cache = clc end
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
							local tsz = core.text_size(hud.font_b, 11, txt)
							local lw, lh = math.ceil(tsz.x + 12), math.ceil(tsz.y + 6)
							local lx, ly = core.timer_position(pc.x - lw * 0.5, lbl_y, lw, lh)
							core.panel_fill(lx, ly, lw, lh, core.panel_alpha(pal.bg, (cmode == "block" or cs > 0) and 0.84 or 0.68), 4)
							if cmode == "block" then
								Render.Rect(Vec2(lx, ly), Vec2(lx + lw, ly + lh), Color(242, 96, 98, 190), 4, Enum.DrawFlags.RoundCornersAll, 1)
							end
							Render.Text(hud.font_b, 11, txt, Vec2(lx + 6, ly + 3), tcol)
						end
						if camp_modes then
							local b_fs, b_h, b_gap = 10, 17, 3
							local row_x, row_y = core.timer_position(pc.x - tot_w * 0.5, btn_y, tot_w, b_h)
							local cx_btn = row_x
							for bi, bm in ipairs(camp_modes) do
								local bw = bws[bi]
								local act = (cmode == bm.k)
								local hov = mx >= cx_btn and mx <= cx_btn + bw and my >= row_y and my <= row_y + b_h
								local bg = act and core.panel_alpha(bm.col, hov and 0.36 or 0.26)
									or core.panel_alpha(pal.bg, hov and 0.94 or 0.72)
								local bdr = act and core.panel_alpha(bm.col, 0.92)
									or core.panel_alpha(hov and bm.col or pal.card_bdr, hov and 0.72 or 0.65)
								local tc = act and Color(255, 255, 255, 255)
									or (hov and pal.readable(bm.col) or pal.muted)
								core.panel_fill(cx_btn, row_y, bw, b_h, bg, 4)
								Render.Rect(Vec2(cx_btn, row_y), Vec2(cx_btn + bw, row_y + b_h), bdr, 4, Enum.DrawFlags.RoundCornersAll, 1)
								local bsz = core.text_size(hud.font_b, b_fs, bm.lbl)
								Render.Text(hud.font_b, b_fs, bm.lbl, Vec2(math.floor(cx_btn + (bw - bsz.x) * 0.5), math.floor(row_y + (b_h - bsz.y) * 0.5)), tc)
								hud.camp_btns[#hud.camp_btns + 1] = { key = c.key, mode = bm.k, x = cx_btn, y = row_y, w = bw, h = b_h }
								cx_btn = cx_btn + bw + b_gap
							end
						end
					end
				end
			end
		end
	end
	if ui.vis_ranges:Get() then
		local ok_p, pen = core.can_cast(me, "penitence", false)
		local rng = core.cast_range(me, pen, cfg.SPELLS.penitence)
		local mp_pos = Entity.GetAbsOrigin(me)
		if mp_pos then
			local col = ok_p and Color(90, 215, 255, 155) or Color(180, 185, 195, 95)
			core.draw_world_ring(mp_pos.x, mp_pos.y, mp_pos.z, rng, col, 1.5, nil, "pen_rng", fid)
		end
	end
	if core.attackable(state.active_target) then
		local tp = Entity.GetAbsOrigin(state.active_target)
		local mp_t = Entity.GetAbsOrigin(me)
		local p1, v1, p2, v2 = nil, false, nil, false
		if mp_t then p1, v1 = Render.WorldToScreen(mp_t) end
		if tp then p2, v2 = Render.WorldToScreen(tp) end
		local base_col = (ui.tgt_ind_color and ui.tgt_ind_color:Get()) or Color(235, 92, 86, 225)
		local al = ((ui.tgt_ind_alpha and ui.tgt_ind_alpha:Get()) or 95) / 100
		local tcol = core.panel_alpha(base_col, al)
		if v1 and v2 and ((not ui.target_tracer) or ui.target_tracer:Get()) then
			Render.Line(p1, p2, core.panel_alpha(base_col, al * 0.78), 1.6)
		end
		if tp and ui.vis_target and ui.vis_target:Get() then
			local r_ind = (ui.tgt_ind_size and ui.tgt_ind_size:Get()) or 22
			core.draw_world_ring(tp.x, tp.y, tp.z, r_ind * 2.4, tcol, 2.0, nil, "tgt_rng", fid)
			if v2 then Render.Circle(p2, r_ind, tcol, 2.0) end
		end
	end
	if ui.vis_hog:Get() and state.hog_alert and now < state.hog_alert.until_at then
		local txt = L("chn_lbl_save") .. " • " .. state.hog_alert.text
		local sz = core.text_size(hud.font_b, 16, txt)
		local bx = math.floor((scr.x - sz.x - 28) * 0.5)
		local by = math.floor(scr.y * 0.14)
		core.panel_frame(bx, by, sz.x + 28, 34, th, Color(20, 48, 28, 225), 8, 0.95, false, true)
		Render.Text(hud.font_b, 16, txt, Vec2(bx + 14, by + 7), Color(112, 248, 152, 255))
	end
	core.prune_ring_cache(fid)
end

function core.is_ctrl_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function core.is_alt_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT, true)
end

function core.is_my_hero_hud_active(me)
	if not me then return false end
	local pl = Players.GetLocal() or nil
	if not pl or not Player or type(Player.GetSelectedUnits) ~= "function" then return false end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel == 0 or not core.same(sel[1], me) then
		return false
	end
	if hud.lower_hud_panel and hud.lower_hud_panel:IsValid() and not hud.lower_hud_panel:IsVisible() then
		return false
	end
	return true
end

function core.refresh_inv_rects(scr, now)
	local has_inv = (hud.inv_rects and next(hud.inv_rects) ~= nil)
	local ttl = has_inv and 2.5 or 0.65
	if (now >= (hud.inv_rects_at or 0)) and (now - (hud.inv_rects_at or 0) < ttl) and hud.inv_rects_w == scr.x and hud.inv_rects_h == scr.y then
		return
	end
	hud.inv_rects_at = now
	hud.inv_rects_w = scr.x
	hud.inv_rects_h = scr.y
	hud.inv_rects = {}
	hud.inv_panels = {}
	if not Panorama or type(Panorama.GetPanelByPath) ~= "function" then return end
	local lower_hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	hud.lower_hud_panel = lower_hud
	local function add_slot(slot, name)
		local p = lower_hud and lower_hud:FindChildTraverse(name) or (Panorama.GetPanelByName and Panorama.GetPanelByName(name, false))
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
				hud.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
				hud.inv_panels[slot] = p
			end
		end
	end
	for slot = 0, 5 do
		add_slot(slot, "inventory_slot_" .. slot)
	end
	add_slot(16, "inventory_neutral_slot")
end

function core.draw_inv_badges(me)
	local ih = hud.inv_hits
	if ih then
		for i = #ih, 1, -1 do ih[i] = nil end
	else
		hud.inv_hits = {}
	end
	if not (ui.inv_badges and ui.inv_badges:Get()) or not core.alive_npc(me) then return end
	if not NPC.GetItemByIndex then return end
	if not (Engine.IsInGame()) then return end
	if Menu.Opened() then return end
	if not core.is_my_hero_hud_active(me) then
		hud.inv_was_hero_hud = false
		return
	end
	if not hud.inv_was_hero_hud then
		hud.inv_was_hero_hud = true
		hud.inv_rects_at = -1
		hud.inv_badge_cache_at = -1
	end
	local scr = Render.ScreenSize()
	local clk = os.clock()
	core.ensure_render()
	core.refresh_inv_rects(scr, clk)
	local th = core.panel_theme()
	local ac = th.primary
	if not hud.inv_item_map then
		local item_map = {}
		for _, grp in ipairs({
			{ "items_imp", cfg.ITEMS_IMP },
			{ "items_semi", cfg.ITEMS_SEMI },
			{ "items_other", cfg.ITEMS_OTHER },
			{ "items_add", cfg.ITEMS_ADD },
			{ "items_neu", cfg.ITEMS_NEU },
		}) do
			for _, id in ipairs(grp[2]) do
				local d = cfg.ITEMS[id]
				if d then
					local entry = { w = grp[1], item = d.menu }
					item_map[d.name] = entry
					if d.aliases then
						for _, al in ipairs(d.aliases) do item_map[al] = entry end
					end
				end
			end
		end
		hud.inv_item_map = item_map
	end
	local item_map = hud.inv_item_map
	if (not hud.inv_badge_cache_at) or (clk - hud.inv_badge_cache_at) >= 0.12 or clk < hud.inv_badge_cache_at then
		hud.inv_badge_cache_at = clk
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
		hud.inv_badge_cache = nc
	end
	if not hud.inv_badge_cache or next(hud.inv_badge_cache) == nil then return end
	local fsz = math.max(9, math.floor(scr.y / 102))
	local on_lbl = L("chn_badge_on")
	local off_lbl = L("chn_badge_off")
	local bw_fixed = math.max(30, math.floor(math.max(core.text_size(hud.font_b, fsz, on_lbl).x, core.text_size(hud.font_b, fsz, off_lbl).x) + 10))
	local ctrl_req = ui.inv_ctrl_toggle and ui.inv_ctrl_toggle:Get()
	local ctrl_down = ctrl_req and core.is_ctrl_down()
	local alt_down = (not ctrl_req) and ui.inv_hotkey_toggle and ui.inv_hotkey_toggle:Get() and core.is_alt_down()
	local mx, my = Input.GetCursorPos()
	for _, slot in ipairs({ 0, 1, 2, 3, 4, 5, 16 }) do
		local c = hud.inv_badge_cache[slot]
		local b = hud.inv_rects and hud.inv_rects[slot]
		local sp = hud.inv_panels and hud.inv_panels[slot]
		local sp_vis = (not sp) or (not sp:IsValid()) or sp:IsVisible()
		if c and b and sp_vis then
			local lbl = c.on and on_lbl or off_lbl
			local bw = bw_fixed
			local tsz = core.text_size(hud.font_b, fsz, lbl)
			local bh = math.max(15, math.floor(tsz.y + 4))
			local bx = math.floor(b.x + b.w - bw - 1)
			local by = math.floor(b.y + 1)
			local hx, hy, hw, hh = bx - 3, by - 2, bw + 6, bh + 4
			local hov = ctrl_req and (ctrl_down and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h)
				or ((not ctrl_req) and alt_down and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h)
				or ((not ctrl_req) and (not alt_down) and mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh)
			core.panel_fill(bx, by, bw, bh, core.panel_alpha(th.main_background, 0.92), 3)
			if c.on then
				core.panel_fill(bx, by, bw, bh, core.panel_alpha(ac, 0.18), 3)
			end
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), hov and ac or (c.on and core.panel_alpha(ac, 0.65) or th.outline), 3, Enum.DrawFlags.RoundCornersAll, 1.0)
			Render.Text(hud.font_b, fsz, lbl, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), c.on and ac or th.primary_widgets_text)
			if ctrl_req then
				if ctrl_down then
					hud.inv_hits[#hud.inv_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, slot = slot, info = c.info }
				end
			elseif alt_down then
				hud.inv_hits[#hud.inv_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, slot = slot, info = c.info }
			else
				hud.inv_hits[#hud.inv_hits + 1] = { x = hx, y = hy, w = hw, h = hh, slot = slot, info = c.info }
			end
		end
	end
end

function core.camp_btns_on_key(data)
	if not state.is_hero_active or not data then return true end
	if not (ui.vis_on and ui.vis_on:Get() and ui.vis_camps and ui.vis_camps:Get()) then return true end
	if ui.stk_camp_btns and not ui.stk_camp_btns:Get() then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if hud.camp_swallow_up then hud.camp_swallow_up = false; return false end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Input.IsInputCaptured() then return true end
	local mx, my = Input.GetCursorPos()
	for _, b in ipairs(hud.camp_btns or {}) do
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
			if stacker and stacker.set_camp_mode then stacker.set_camp_mode(b.key, b.mode) end
			hud.camp_swallow_up = true
			return false
		end
	end
	return true
end

function core.inv_badges_on_key(data)
	if not state.is_hero_active or not data or not (ui.inv_badges and ui.inv_badges:Get()) then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if hud.inv_swallow_up then hud.inv_swallow_up = false; return false end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Input.IsInputCaptured() then return true end
	if not core.is_my_hero_hud_active(core.local_chen()) then return true end
	local mx, my = Input.GetCursorPos()
	for _, h in ipairs(hud.inv_hits or {}) do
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
				if hud.inv_badge_cache and hud.inv_badge_cache[h.slot] then
					hud.inv_badge_cache[h.slot].on = new_on
				end
				hud.inv_badge_cache_at = -1
			end
			hud.inv_swallow_up = true
			return false
		end
	end
	return true
end

function core.draw_conflict(scr)
	if not state.builtin_conflict then return end
	local t1, t2, t3 = L("chn_warn_title"), L("chn_warn_sub"), L("chn_warn_path")
	local f1, f2, f3 = math.max(30, math.floor(scr.y * 0.044)), math.max(17, math.floor(scr.y * 0.021)), math.max(14, math.floor(scr.y * 0.017))
	local s1, s2, s3 = core.text_size(hud.font_b, f1, t1), core.text_size(hud.font_n, f2, t2), core.text_size(hud.font_n, f3, t3)
	local bw = math.min(math.floor(scr.x * 0.90), math.max(s1.x, s2.x, s3.x) + 80)
	local bh = s1.y + s2.y + s3.y + 64
	local bx, by = math.floor((scr.x - bw) * 0.5), math.floor((scr.y - bh) * 0.40)
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(28, 6, 8, 232), 12)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(255, 52, 52, 248), 12, Enum.DrawFlags.None, 3.0)
	Render.Text(hud.font_b, f1, t1, Vec2(math.floor((scr.x - s1.x) * 0.5), by + 22), Color(255, 56, 56, 255))
	Render.Text(hud.font_n, f2, t2, Vec2(math.floor((scr.x - s2.x) * 0.5), by + 30 + s1.y), Color(255, 220, 220, 250))
	Render.Text(hud.font_n, f3, t3, Vec2(math.floor((scr.x - s3.x) * 0.5), by + 38 + s1.y + s2.y), Color(255, 165, 165, 240))
end

function core.check_conflict()
	local clk = os.clock()
	if clk - state.builtin_t < 0.35 then return end
	state.builtin_t = clk
	if not ui.enable:Get() then state.builtin_conflict = false; return end
	if not state.builtin_widget then
		state.builtin_widget = Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Main", "Enable")
	end
	local act = false
	if state.builtin_widget and state.builtin_widget.Get then
		act = state.builtin_widget:Get() == true
	end
	state.builtin_conflict = act
end

function core.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then return nil end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function core.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function core.upd_read_file(path)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local data = f:read("*a")
	f:close()
	return data
end

function core.upd_write_file(path, content)
	if not path or type(content) ~= "string" or not io or type(io.open) ~= "function" then return false end
	local orig = core.upd_read_file(path)
	local bak, tmp = path .. ".backup", path .. ".tmp"
	local bak_ok = false
	if orig and #orig > 0 then
		local fb = io.open(bak, "wb")
		if fb then
			local ow, of, oc = fb:write(orig), fb:flush(), fb:close()
			if ow and of ~= false and oc ~= false and core.upd_read_file(bak) == orig then bak_ok = true end
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local ft = io.open(tmp, "wb")
	if ft then
		local ow, of, oc = ft:write(content), ft:flush(), ft:close()
		if ow and of ~= false and oc ~= false and core.upd_read_file(tmp) == content and has_rm and has_rn then
			local ok_ren = os.rename(tmp, path)
			if not ok_ren then os.remove(path); ok_ren = os.rename(tmp, path) end
			if ok_ren and core.upd_read_file(path) == content then return true end
		end
		if has_rm then os.remove(tmp) end
	end
	local fw = io.open(path, "wb")
	if fw then
		local ow, of, oc = fw:write(content), fw:flush(), fw:close()
		if ow and of ~= false and oc ~= false and core.upd_read_file(path) == content then return true end
	end
	if orig and #orig > 0 and core.upd_read_file(path) ~= orig then
		if not (bak_ok and has_rn and os.rename(bak, path) == true) then
			local fr = io.open(path, "wb")
			if fr then fr:write(orig); fr:flush(); fr:close() end
		end
	end
	return false
end

function core.upd_log(msg)
	Log.Write("[Chen Pro] " .. tostring(msg))
end

function core.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < cfg.UPD_MIN_BYTES then
		core.upd_log("Update validate failed: size=" .. tostring(type(body) == "string" and #body or 0)); return false
	end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	if body:find("^%s*<") then core.upd_log("Update validate failed: HTML response"); return false end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t, tv_t = core.upd_parse_ver(rv), core.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or core.upd_ver_cmp(rv_t, tv_t) < 0 then
		core.upd_log("Update validate failed: expected >= " .. tostring(target_ver) .. ", got " .. tostring(rv)); return false
	end
	if not body:find("return%s+script%s*$") then
		core.upd_log("Update validate failed: missing 'return script' at EOF"); return false
	end
	if type(load) == "function" then
		local chunk, lerr = load(body, "chen_pro_upd", "t")
		if not chunk then core.upd_log("Update validate failed: Lua syntax: " .. tostring(lerr)); return false end
	end
	return true
end

function core.upd_kv_get(key, def)
	if type(db) == "userdata" or type(db) == "table" then
		local v = db[cfg.DB_KEY .. "_" .. key]
		if v ~= nil and v ~= "" then return v end
	end
	if Config.ReadString then
		local cv = Config.ReadString(cfg.DB_KEY, key, "")
		if cv ~= nil and cv ~= "" then return cv end
	end
	return def
end

function core.upd_kv_set(key, val)
	if type(db) == "userdata" or type(db) == "table" then
		db[cfg.DB_KEY .. "_" .. key] = (val == nil or val == "") and nil or val
	end
	if Config.WriteString then
		Config.WriteString(cfg.DB_KEY, key, val == nil and "" or tostring(val))
	end
end

function core.upd_can_open(path)
	if not path or not io or type(io.open) ~= "function" then return false end
	local f = io.open(path, "rb")
	if not f then return false end
	f:close(); return true
end

function core.upd_scripts_dir()
	local dir = ""
	if Engine.GetCheatDirectory then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if dir ~= "" and (core.upd_can_open(dir .. "/scripts/" .. cfg.UPD_FILE) or core.upd_can_open(dir .. "/debug.log") or core.upd_can_open(dir .. "/gui.json")) then
		return dir .. "/scripts", dir
	end
	if core.upd_can_open("scripts/" .. cfg.UPD_FILE) or core.upd_can_open("debug.log") or core.upd_can_open("gui.json") then
		return "scripts", "."
	end
	if dir ~= "" then return dir .. "/scripts", dir end
	return nil, nil
end

function core.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	if low == "" or low == cfg.UPD_FILE:lower() then return false end
	if low:match("^chen%s*%(%d+%)") or low:match("^chen[_%-]%d+%.lua$") or low:match("^chen%s*%-") then return true end
	return false
end

function core.upd_inspect_file(path, fname)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local sz, head_txt, tail_txt
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < cfg.UPD_MIN_BYTES then f:close(); return nil end
			f:seek("set", 0); head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128)); tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a"); tail_txt = head_txt and head_txt:sub(-128) or ""; sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < cfg.UPD_MIN_BYTES or type(tail_txt) ~= "string" then return nil end
	if not head_txt:find("chn_group_core", 1, true) then return nil end
	if not head_txt:find('HERO_NAME%s*=%s*"npc_dota_hero_chen"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"chen_pro"') then return nil end
	if not tail_txt:find("return%s+script%s*$") then return nil end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	return { name = fname, path = path, size = sz, ver = ver or "v0.0.0", ver_t = core.upd_parse_ver(ver) or { 0, 0, 0 }, is_canon = (fname:lower() == cfg.UPD_FILE:lower()) }
end

function core.upd_scan_files()
	local sdir = core.upd_scripts_dir()
	if not sdir then return {} end
	local cands, seen = {}, {}
	local function add(nm)
		local low = nm:lower()
		if not seen[low] then seen[low] = true; cands[#cands + 1] = nm end
	end
	add(cfg.UPD_FILE)
	for i = 1, 15 do
		add("chen (" .. i .. ").lua"); add("chen_" .. i .. ".lua"); add("chen-" .. i .. ".lua")
	end
	add("chen - Copy.lua")
	local found = {}
	for _, nm in ipairs(cands) do
		local rec = core.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then found[#found + 1] = rec end
	end
	return found
end

function core.upd_consolidate_files()
	local sdir = core.upd_scripts_dir()
	if not sdir then return 0, 0, false end
	local files = core.upd_scan_files()
	if #files <= 1 then return 0, 0, false end
	local best, canon = nil, nil
	for _, f in ipairs(files) do
		if f.is_canon then canon = f end
		if not best then best = f
		else
			local c = core.upd_ver_cmp(f.ver_t, best.ver_t)
			if c > 0 or (c == 0 and f.is_canon and not best.is_canon) then best = f end
		end
	end
	local canon_path = sdir .. "/" .. cfg.UPD_FILE
	if (not canon) or core.upd_ver_cmp(canon.ver_t, best.ver_t) ~= 0 then
		local b = core.upd_read_file(best.path)
		if not (b and core.upd_validate_script(b, best.ver) and core.upd_write_file(canon_path, b)) then return 0, #files - 1, false end
	end
	local removed, locked = 0, 0
	for _, f in ipairs(files) do
		if not f.is_canon then
			if os and type(os.remove) == "function" then os.remove(f.path) end
			if core.upd_read_file(f.path) == nil then removed = removed + 1 else locked = locked + 1 end
		end
	end
	local my_v = core.upd_parse_ver(cfg.VERSION)
	return removed, locked, (my_v ~= nil and core.upd_ver_cmp(best.ver_t, my_v) > 0)
end

function core.upd_script_path()
	local sdir = core.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not core.upd_is_browser_dup_name(base) and core.upd_read_file(cand) ~= nil then
				return cand
			end
		end
	end
	return sdir and (sdir .. "/" .. cfg.UPD_FILE) or nil
end

function core.upd_refresh_ui()
	if not ui.upd_status then return end
	local u = state.upd
	local st, cur, lat = u.st, cfg.VERSION, u.latest or cfg.VERSION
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

function core.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		state.upd.http_seq = (state.upd.http_seq or 0) + 1
		url = url .. "?t=" .. tostring(math.floor(os.time())) .. "_" .. tostring(state.upd.http_seq)
	end
	return url
end

function core.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then on_done(false, "no_http"); return end
	local url = urls[idx]
	if not url then on_done(false, "no_url"); return end
	local u = state.upd
	u.http_seq = (u.http_seq or 0) + 1
	local tag = "chn_upd_" .. tostring(u.http_seq) .. "_" .. tostring(idx)
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-ChenPro", ["Cache-Control"] = "no-cache", ["Pragma"] = "no-cache" } }, function(res)
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local code = res and tonumber(res.code) or 0
		local ok = (code == 200) and type(body) == "string" and #body > 0
		if ok and validate_fn then ok = (validate_fn(body) == true) end
		if ok then on_done(true, body); return end
		if idx < #urls then core.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else on_done(false, (res and (res.error_message or tostring(code))) or "err") end
	end, tag)
	if sent == false then
		if idx < #urls then core.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else on_done(false, "send_fail") end
	end
end

function core.upd_parse_changelog_all(body)
	if type(body) ~= "string" or #body == 0 then return nil end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	local sections, cur_sec, cur_lang = {}, nil, nil
	local function ensure(v)
		local s = { ver = v or cfg.VERSION, ru = {}, en = {} }
		sections[#sections + 1] = s; cur_sec = s; cur_lang = nil
	end
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = core.upd_parse_ver(hdr)
			ensure(hv and string.format("v%d.%d.%d", hv[1], hv[2], hv[3]) or hdr)
		elseif line ~= "" then
			local low = line:lower()
			if low == "ru:" then if not cur_sec then ensure(cfg.VERSION) end; cur_lang = "ru"
			elseif low == "en:" then if not cur_sec then ensure(cfg.VERSION) end; cur_lang = "en"
			elseif line:sub(1, 1) == "-" or line:sub(1, 1) == "*" then
				if not cur_sec then ensure(cfg.VERSION) end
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

function core.upd_parse_changelog(body, target_ver)
	local all = core.upd_parse_changelog_all(body)
	if not all then return nil end
	local tv = core.upd_parse_ver(target_ver)
	if tv then
		for _, s in ipairs(all) do
			local hv = core.upd_parse_ver(s.ver)
			if hv and core.upd_ver_cmp(hv, tv) == 0 then return { ru = s.ru, en = s.en } end
		end
	end
	return { ru = all[1].ru, en = all[1].en }
end

function core.upd_extract_sha(body)
	if type(body) ~= "string" then return nil end
	local sha = body:match('Grit::Commit/([0-9a-fA-F]+)')
	if sha and #sha == 40 then return sha end
	sha = body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"')
	if sha and #sha == 40 then return sha end
	return nil
end

function core.upd_resolve_head_ref(on_done, is_stale_fn)
	local srcs = {}
	if cfg.UPD_HEAD_ATOM and cfg.UPD_HEAD_ATOM ~= "" then
		local cb = (os and type(os.time) == "function") and ("?t=" .. tostring(math.floor(os.time()))) or ""
		srcs[#srcs + 1] = cfg.UPD_HEAD_ATOM .. cb
	end
	if cfg.UPD_HEAD_API and cfg.UPD_HEAD_API ~= "" then srcs[#srcs + 1] = cfg.UPD_HEAD_API end
	if #srcs == 0 then on_done("main"); return end
	core.upd_fetch(srcs, 1, 6, function(body)
		return core.upd_extract_sha(body) ~= nil
	end, function(ok, body)
		if is_stale_fn and is_stale_fn() then return end
		local sha = ok and core.upd_extract_sha(body) or nil
		if sha and #sha == 40 then state.upd.head_sha = sha; on_done(sha) else on_done("main") end
	end, is_stale_fn)
end

function core.upd_fetch_changelog(target_ver, on_done, pref_ref)
	local function do_fetch(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, ref, "changelog.txt") end
		end
		for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, "main", "changelog.txt") end
		core.upd_fetch(urls, 1, 6, function(body) return type(body) == "string" and #body > 0 and not body:find("^%s*<") end, function(ok, body)
			if ok then
				local hist = core.upd_parse_changelog_all(body)
				if hist then state.upd.remote_history = hist; state.upd.layout_cache = nil end
				if on_done then on_done(core.upd_parse_changelog(body, target_ver), hist) end
			elseif on_done then on_done(nil, nil) end
		end)
	end
	if pref_ref then do_fetch(pref_ref) else core.upd_resolve_head_ref(do_fetch) end
end

function core.upd_fetch_remote_history(on_done, pref_ref)
	core.upd_fetch_changelog(nil, function(_, hist) if on_done then on_done(hist) end end, pref_ref)
end

function core.upd_open_card(mode)
	local u = state.upd
	u.card_open, u.card_mode, u.card_opened_at = true, mode or "whatsnew", os.clock()
	u.mouse_down, u.scroll, u.max_scroll, u.sb_rect, u.sb_drag = false, 0, 0, nil, nil
end

function core.upd_wrap_lines(font, fsz, text, max_w)
	local lines, cur = {}, ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and core.text_size(font, fsz, cand).x > max_w then lines[#lines + 1] = cur; cur = word else cur = cand end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function core.upd_notes_for_card()
	local u, is_ru = state.upd, (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("chn_upd_card_fallback") }
	end
	return (is_ru and cfg.CHANGELOG.ru or cfg.CHANGELOG.en) or { L("chn_upd_card_fallback") }
end

function core.upd_sections_for_card()
	local u, is_ru = state.upd, (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or cfg.VERSION), items = core.upd_notes_for_card() } }
	end
	local hist = (type(u.remote_history) == "table" and #u.remote_history > 0) and u.remote_history or cfg.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for _, e in ipairs(hist) do
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then out[#out + 1] = { ver = e.ver, items = list } end
		end
		if #out > 0 then return out end
	end
	return { { ver = cfg.VERSION, items = core.upd_notes_for_card() } }
end

function core.upd_get_layout(text_w)
	local u, lang = state.upd, localization.GetLanguage()
	local c = u.layout_cache
	if c and c.mode == u.card_mode and c.latest == u.latest and c.notes == u.remote_notes and c.history == u.remote_history and c.lang == lang and c.text_w == text_w then
		return c
	end
	local secs = core.upd_sections_for_card()
	local multi = (#secs > 1)
	local w_secs, y = {}, 0
	for si, sec in ipairs(secs) do
		local sy0 = y
		local vpw = multi and (core.text_size(hud.font_b, 11, tostring(sec.ver or "")).x + 12) or 0
		if multi then y = y + 24 end
		local wb = {}
		for _, txt in ipairs(sec.items or {}) do
			local lines = core.upd_wrap_lines(hud.font_n, 13, txt, text_w)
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

function core.upd_install(target_ver, manual)
	local u = state.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st, u.busy_since, u.latest = "downloading", os.clock(), target_ver
	if manual then
		if not u.card_open then core.upd_open_card("downloading") else u.card_mode = "downloading" end
	end
	core.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	local function dl(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, ref, cfg.UPD_FILE) end
		end
		for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, "main", cfg.UPD_FILE) end
		core.upd_fetch(urls, 1, 15, function(body) return core.upd_validate_script(body, target_ver) end, function(ok, body)
			if is_stale() then return end
			if not ok then u.st, u.err = "err", tostring(body or "dl"); core.upd_refresh_ui(); return end
			if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
			local path = core.upd_script_path()
			local wrote = path ~= nil and core.upd_write_file(path, body) and core.upd_read_file(path) == body
			if not wrote then
				local rp = "scripts/" .. cfg.UPD_FILE
				if core.upd_write_file(rp, body) and core.upd_read_file(rp) == body then path, wrote = rp, true end
			end
			if not wrote then u.st, u.err = "nowrite", "write"; core.upd_refresh_ui(); return end
			core.upd_kv_set("upd_post_ver", target_ver)
			u.st, u.pending_reload = "ready", true
			u.force_reload = (manual and not (Engine.IsInGame())) and true or false
			u.reload_at = os.clock() + 1.2
			if u.card_open then u.card_mode = "ready" end
			core.upd_refresh_ui()
			if Render.CenteredNotification then
				Render.CenteredNotification(string.format(L("chn_upd_toast_ready"), target_ver), 5.0)
			end
		end, is_stale)
	end
	if manual then core.upd_resolve_head_ref(dl, is_stale)
	elseif u.head_sha and #u.head_sha == 40 then dl(u.head_sha)
	else core.upd_resolve_head_ref(dl, is_stale) end
end

function core.upd_check(manual)
	local u, clk = state.upd, os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= (manual and 4 or 30) then return end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st, u.busy_since = "checking", clk
	core.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	core.upd_resolve_head_ref(function(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, ref, "version.txt") end
		end
		for _, m in ipairs(cfg.UPD_MIRRORS) do urls[#urls + 1] = core.upd_mirror_url(m, "main", "version.txt") end
		core.upd_fetch(urls, 1, 6, function(body) return core.upd_parse_ver(body) ~= nil and not body:find("<") end, function(ok, body)
			if is_stale() then return end
			if not ok then u.st, u.err = "err", tostring(body or "ver"); core.upd_refresh_ui(); return end
			local rv_t, cv_t = core.upd_parse_ver(body), core.upd_parse_ver(cfg.VERSION)
			if not rv_t or not cv_t then u.st = "err"; core.upd_refresh_ui(); return end
			local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
			if core.upd_ver_cmp(rv_t, cv_t) <= 0 then
				u.checked_latest = true
				u.st = u.pending_reload and "ready" or "idle"
				core.upd_refresh_ui()
				core.upd_fetch_remote_history(nil, ref)
				if manual and not u.pending_reload then
					Render.CenteredNotification(string.format(L("chn_upd_toast_latest"), cfg.VERSION), 4.0)
				end
				return
			end
			u.latest = rv
			if (ui.upd_mode and ui.upd_mode:Get() or 0) == 1 then core.upd_install(rv, manual); return end
			u.st = "avail"; core.upd_refresh_ui()
			if manual then u.auto_shown = rv; core.upd_open_card("avail") end
			core.upd_fetch_changelog(rv, function(notes)
				if is_stale() then return end
				u.remote_notes, u.layout_cache = notes, nil
				local skip_ver = tostring(core.upd_kv_get("upd_skip_ver", "") or "")
				local in_game = Engine.IsInGame()
				if manual then if not u.card_open then core.upd_open_card("avail") end
				elseif (not in_game) and rv ~= skip_ver and u.auto_shown ~= rv then u.auto_shown = rv; core.upd_open_card("avail")
				elseif u.notified ~= rv then
					u.notified = rv
					Render.CenteredNotification(string.format(L("chn_upd_toast_avail"), rv), 6.0)
				end
			end, ref)
		end, is_stale)
	end, is_stale)
end

function core.upd_dedup_on_load()
	local u = state.upd
	local removed, locked, need_reload = core.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 then
		Render.CenteredNotification(string.format(L("chn_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 and need_reload then
		u.dup_reload_at, u.pending_reload = os.clock() + 1.0, true
	elseif removed > 0 then
		Render.CenteredNotification(string.format(L("chn_upd_toast_dedup"), removed), 7.0)
	end
end

function core.upd_stack_clear()
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" then reg[cfg.DB_KEY] = nil end
	if type(db) == "userdata" or type(db) == "table" then db["__better_uc_" .. cfg.DB_KEY] = nil end
	state.upd._stack_db_at, state.upd._stack_db_h, state.upd._stack_op_ep = 0, 0, 0
end

function core.upd_stack_pos(w, h, scr, clk)
	local now_ep = (os and os.time and os.time()) or math.floor(clk)
	if (state.upd._stack_op_ep or 0) <= 0 then state.upd._stack_op_ep = now_ep end
	if _G then
		if type(_G.__better_upd_cards) ~= "table" then _G.__better_upd_cards = {} end
		_G.__better_upd_cards[cfg.DB_KEY] = { id = cfg.DB_KEY, w = w, h = h, opened_at = state.upd._stack_op_ep, ts = clk }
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
		if it.id == cfg.DB_KEY then
			if yc > 64 and yc + h > scr.y - 24 then col, yc = col + 1, 64 end
			break
		end
		if yc > 64 and yc + (it.h or 260) > scr.y - 24 then col, yc = col + 1, 64 end
		yc = yc + (it.h or 260) + 12
	end
	return math.max(12, math.floor(scr.x - w - 20 - col * (w + 14))), yc
end

function core.upd_tick()
	local u, clk = state.upd, os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= mode then core.upd_refresh_ui() end
	local in_game = Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		if tostring(core.upd_kv_get("upd_post_ver", "") or "") == cfg.VERSION then
			core.upd_kv_set("upd_post_ver", nil)
			core.upd_open_card("done"); core.upd_fetch_remote_history()
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		u.dup_reload_at = nil
		Engine.ReloadScriptSystem()
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at and ((not in_game) or u.force_reload) then
		u.reload_at = nil
		Engine.ReloadScriptSystem()
		return
	end
	if mode == 2 then return end
	if u.first then
		if clk - u.start_clock >= 2.0 then u.first = false; u.next_tick = clk + cfg.UPD_CHECK_SEC; core.upd_check(false) end
	elseif clk >= u.next_tick then
		u.next_tick = clk + cfg.UPD_CHECK_SEC; core.upd_check(false)
	end
end

function core.upd_draw_btn(id, bx, by, bw, bh, label, fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	state.upd.btns[#state.upd.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if fill == "primary" then
		bg = Color(math.min(255, ac.r + (hov and 18 or 0)), math.min(255, ac.g + (hov and 18 or 0)), math.min(255, ac.b + (hov and 18 or 0)), math.floor((hov and 245 or 220) * e))
		bdr = core.panel_alpha(ac, e); txt = Color(255, 255, 255, math.floor(255 * e))
	elseif fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e)); txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e)); txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	local sz = core.text_size(hud.font_b, 12, label)
	Render.Text(hud.font_b, 12, label, Vec2(bx + (bw - sz.x) * 0.5, by + (bh - sz.y) * 0.5), txt)
end

function core.upd_draw_card()
	local u = state.upd
	if not u.card_open then core.upd_stack_clear(); u.card_rect = nil; u.btns = {}; return end
	if Engine.IsInGame() and u.card_mode == "done" then
		u.card_open = false; core.upd_stack_clear(); u.card_rect = nil; return
	end
	core.ensure_render()
	local scr = Render.ScreenSize()
	local theme = core.panel_theme()
	local ac, clk = theme.primary, os.clock()
	hud.panel_time = clk
	local t = core.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local e = 1 - (1 - t) * (1 - t) * (1 - t)

	local w, pad = 368, 16
	local text_w = w - pad * 2 - 26
	local layout = core.upd_get_layout(text_w)
	local view_h = math.min(layout.content_h, math.max(150, math.min(310, math.floor(scr.y * 0.42))))
	u.max_scroll = math.max(0, layout.content_h - view_h)
	u.scroll = core.clamp(u.scroll or 0, 0, u.max_scroll)
	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local h = pad + 46 + 10 + view_h + ((is_dl or is_ready) and 28 or 0) + 10 + 30 + pad
	local px, py_s = core.upd_stack_pos(w, h, scr, clk)
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	core.panel_frame(px, py, w, h, theme, theme.main_background, 10, e * 0.96, false)
	local ih = core.img(cfg.HERO_ICON)
	if ih then Render.Image(ih, Vec2(px + pad, py + pad + 2), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0) end
	Render.Text(hud.font_b, 14, L("chn_upd_card_title"), Vec2(px + pad + 34, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
	local sub_k = (u.card_mode == "done" or is_ready) and "chn_upd_card_sub_done" or (is_avail and "chn_upd_card_sub_avail" or "chn_upd_card_sub_cur")
	Render.Text(hud.font_n, 12, L(sub_k), Vec2(px + pad + 34, py + pad + 17), Color(158, 165, 178, math.floor(230 * e)))

	local pill_t = (is_avail or is_dl) and (cfg.VERSION .. " -> " .. tostring(u.latest or cfg.VERSION)) or ((is_ready or u.card_mode == "done") and tostring(u.latest or cfg.VERSION) or cfg.VERSION)
	local psz = core.text_size(hud.font_b, 11, pill_t)
	local cx, cy = px + w - pad - 20, py + pad + 1
	local pbx = cx - (psz.x + 14) - 8
	Render.FilledRect(Vec2(pbx, cy + 1), Vec2(pbx + psz.x + 14, cy + 21), core.panel_alpha((is_ready or u.card_mode == "done") and Color(94, 224, 140) or ac, 0.16 * e), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(hud.font_b, 11, pill_t, Vec2(pbx + 7, cy + 4), core.panel_alpha((is_ready or u.card_mode == "done") and Color(94, 224, 140) or ac, e))
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), Color(255, 255, 255, math.floor(16 * e)), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(hud.font_b, 11, "X", Vec2(cx + 6, cy + 3), Color(220, 225, 232, math.floor(220 * e)))

	local body_top = py + pad + 56
	local body_bot = body_top + view_h
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	local base_y = body_top - math.floor(u.scroll or 0)
	local a245 = math.floor(245 * e)
	local col_line = Color(224, 228, 236, a245)
	local col_dot = core.panel_alpha(ac, 0.9 * e)
	local col_ver_bg_first = core.panel_alpha(ac, 0.18)
	local col_ver_bg_rest = Color(255, 255, 255, math.floor(255 * 0.08))
	local col_ver_fg_first = core.panel_alpha(ac, e)
	local col_ver_fg_rest = Color(190, 196, 208, math.floor(255 * e))
	for si, sec in ipairs(layout.sections) do
		local sy = base_y + sec.y0
		local sy_end = base_y + sec.y1
		if sy > body_bot then break end
		if sy_end >= body_top then
			if layout.multi_ver and (sy + 18) >= body_top then
				Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + sec.vpw, sy + 18), (si == 1) and col_ver_bg_first or col_ver_bg_rest, 4, Enum.DrawFlags.RoundCornersAll)
				Render.Text(hud.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), (si == 1) and col_ver_fg_first or col_ver_fg_rest)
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
							Render.Text(hud.font_n, 13, ln, Vec2(px + pad + 14, ly), col_line)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if is_dl then
		Render.Text(hud.font_n, 12, L("chn_upd_card_dl"), Vec2(px + pad, body_bot), Color(180, 186, 198, math.floor(240 * e)))
		local bw = w - pad * 2
		Render.FilledRect(Vec2(px + pad, body_bot + 17), Vec2(px + pad + bw, body_bot + 21), Color(255, 255, 255, math.floor(20 * e)), 2)
		local sw = math.floor(bw * 0.35)
		local sx = px + pad + math.floor((bw - sw) * ((clk * 1.4) % 1))
		Render.FilledRect(Vec2(sx, body_bot + 17), Vec2(sx + sw, body_bot + 21), core.panel_alpha(ac, 0.95 * e), 2)
	elseif is_ready then
		Render.Text(hud.font_n, 12, L("chn_upd_card_ready"), Vec2(px + pad, body_bot + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy, iw = py + h - pad - 30, w - pad * 2
	if is_ready then
		local b1 = math.floor((iw - 8) * 0.6)
		core.upd_draw_btn("reload", px + pad, fy, b1, 30, L("chn_upd_btn_reload"), "primary", e, ac)
		core.upd_draw_btn("later", px + pad + b1 + 8, fy, iw - 8 - b1, 30, L("chn_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local b3 = math.floor((iw - 12) * 0.30)
		local b2 = math.floor((iw - 12) * 0.28)
		local b1 = iw - 12 - b2 - b3
		core.upd_draw_btn("update", px + pad, fy, b1, 30, L("chn_upd_btn_update"), "primary", e, ac)
		core.upd_draw_btn("later", px + pad + b1 + 6, fy, b2, 30, L("chn_upd_btn_later"), "soft", e, ac)
		core.upd_draw_btn("skip", px + pad + b1 + 6 + b2 + 6, fy, b3, 30, L("chn_upd_btn_skip"), "ghost", e, ac)
	else
		core.upd_draw_btn("ok", px + pad, fy, iw, 30, L("chn_upd_btn_ok"), "soft", e, ac)
	end
end

function core.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then u.card_open = false; return false end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP) or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local dn = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN) or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (up or dn) and inside and (u.max_scroll or 0) > 0 then
		u.scroll = core.clamp((u.scroll or 0) + (up and -42 or 42), 0, u.max_scroll); return false
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and inside then u.mouse_down = true; return false end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and (u.mouse_down or inside) then
		u.mouse_down = false
		if inside then
			for _, b in ipairs(u.btns) do
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then u.card_open = false
					elseif b.id == "skip" then if u.latest then core.upd_kv_set("upd_skip_ver", u.latest) end; u.card_open = false
					elseif b.id == "update" then if u.latest then core.upd_install(u.latest, true) end
					elseif b.id == "reload" then Engine.ReloadScriptSystem() end
					break
				end
			end
			return false
		end
	end
	return true
end

ui.upd_check:SetCallback(function() core.upd_check(true) end)
ui.upd_changelog:SetCallback(function()
	local u = state.upd
	if u.card_open then u.card_open = false; return end
	local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
	core.upd_open_card(mode)
	if mode == "avail" or mode == "ready" then
		core.upd_fetch_changelog(u.latest, function(notes) if notes then u.remote_notes, u.layout_cache = notes, nil end end)
	else
		core.upd_fetch_remote_history()
	end
end)
ui.upd_reload:SetCallback(function() Engine.ReloadScriptSystem() end)

local script = {}

function script.OnScriptsLoaded()
	core.upd_dedup_on_load()
	core.upd_refresh_ui()
	refresh_disabled()
end

function script.OnUpdateEx()
	core.upd_tick()
end

function script.OnFrame()
	local clk = os.clock()
	hud.hud_dt = core.clamp(clk - (hud.hud_last_clk or clk), 0.001, 0.1)
	hud.hud_last_clk = clk
	hud.panel_time = clk
	core.upd_tick()
	core.upd_draw_card()
end

function script.OnThemeUpdate()
	hud.panel_theme = nil
	hud.panel_theme_at = 0
	hud.clone_colors = nil
end

function script.OnUnitInventoryUpdated()
	hud.inv_badge_cache_at = -1
end

function script.OnProjectile(proj)
	if not proj then return end
	stacker.on_projectile(proj)
	local now = core.now()
	-- Учёт вылета атак для кайта и подтверждения агра стака
	local me = core.local_chen()
	local is_atk = (proj.isAttack == true or (proj.isAttack == nil and proj.ability == nil))
	if me and proj.source and is_atk then
		if core.same(proj.source, me) then
			state.last_atk_launch_at = now
			if proj.target and core.attackable(proj.target) and not Entity.IsSameTeam(proj.target, me) then
				state.hero_proj_target = proj.target
				state.hero_proj_at = now
				state.hero_stop_until = 0
				state.tick_t = 0
			end
		else
			local sid = core.idx(proj.source)
			if state.units_map[sid] then
				state.stack_hits[sid] = { target_idx = proj.target and core.idx(proj.target) or -1, at = now }
			end
		end
	end
	if not proj.target then return end
	local tid = core.idx(proj.target)
	if tid >= 0 and state.allies[tid] then
		local src = proj.source
		local dmg = (src and core.alive_npc(src) and NPC.GetTrueMaximumDamage(src)) or 60
		local sp = proj.moveSpeed or 900
		local d = (proj.origin and state.allies[tid].pos) and core.dist2d(proj.origin, state.allies[tid].pos) or 400
		state.projs[tostring(tid) .. ":" .. tostring(math.floor(now * 100))] = {
			tgt_idx = tid, dmg = core.mitigate(proj.target, dmg, "phys"), impact_at = now + d / math.max(200, sp),
		}
	end
end

function script.OnPrepareUnitOrders(data)
	if not data or not ui.enable:Get() then return true end
	local me = core.local_chen()
	if not me then return true end
	local now = core.now()
	if ui.protect_scepter:Get() and core.hog_channel(me) then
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
	local my = core.idx(me)
	local mine, others = 0, 0
	for _, u in ipairs(units) do
		local id = core.idx(u)
		if id == my then
			others = others + 1
			if data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target and not Entity.IsSameTeam(data.target, me) then
				state.hero_target = data.target
				state.hero_stop_until = 0
				state.tick_t = 0
			elseif data.order == ORDER.DOTA_UNIT_ORDER_MOVE_TO_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_STOP or data.order == ORDER.DOTA_UNIT_ORDER_HOLD_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
				local had_tgt = (state.hero_target ~= nil) or (state.hero_proj_target ~= nil) or (next(state.fight_active_units) ~= nil)
				state.hero_target = nil
				state.hero_proj_target = nil
				state.hero_proj_at = 0
				state.last_atk_target = nil
				state.last_atk_launch_at = 0
				if data.order ~= ORDER.DOTA_UNIT_ORDER_ATTACK_MOVE then
					state.hero_stop_until = now + 0.35
				end
				if had_tgt then state.tick_t = 0 end
			end
			if data.order == ORDER.DOTA_UNIT_ORDER_CAST_TARGET or data.order == ORDER.DOTA_UNIT_ORDER_CAST_POSITION or data.order == ORDER.DOTA_UNIT_ORDER_CAST_NO_TARGET then
				state.manual_pause_until = now + (ui.manual_pause:Get() or 0.4)
			end
		elseif state.units_map[id] then
			mine = mine + 1
		else
			others = others + 1
		end
	end
	if ui.uc_block_clicks:Get() and mine > 0 and others == 0 then return false end
	return true
end

function script.OnKeyEvent(data)
	if not core.upd_on_key(data) then return false end
	if not state.is_chen_in_game and not state.is_hero_active then return true end
	if Menu.Opened() then
		if not (ui.hide_menu and ui.hide_menu:Get()) then
			if not core.hud_menu_drag(data) then return false end
		end
		return true
	end
	if state.hud.menu_press then
		state.hud.menu_press = nil
		if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			if state.hud.drag_target then state.hud.drag_target = nil; state.hud.pending_btn = nil; core.save_hud_prefs() end
			return false
		end
	end
	if (state.hud.drag_target or state.hud.pending_btn) and not core.hud_on_key(data, false) then return false end
	if state.is_hero_active then
		if not core.camp_btns_on_key(data) then return false end
		if not core.inv_badges_on_key(data) then return false end
	end
	if not core.hud_on_key(data, false) then return false end
	return true
end

function script.OnUpdate()
	local in_game = Engine.IsInGame()
	local me_raw = in_game and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me_raw) or (NPC.GetUnitName(me_raw) == cfg.HERO_NAME)
	if state.last_binds_hero_ok ~= hero_ok then
		state.last_binds_hero_ok = hero_ok
		refresh_disabled()
	end
	local is_chen_game = (in_game and me_raw ~= nil and NPC.GetUnitName(me_raw) == cfg.HERO_NAME and ui.enable:Get())
	state.is_chen_in_game = is_chen_game
	state.is_hero_active = (is_chen_game and Entity.IsAlive(me_raw))
	core.check_conflict()
	if not is_chen_game then return end
	if GameRules.IsPaused() then return end

	local me = me_raw
	local now = core.now()
	if state.last_game_time and (now + 5.0) < state.last_game_time then script.OnGameEnd() end
	state.last_game_time = now
	state.team = Entity.GetTeamNum(me)
	state.pid = Hero.GetPlayerID(me) or 0

	core.hud_update_drag(Render.ScreenSize())
	core.tick_pending_vec(now)
	core.tick_active_casts(now)
	core.update_trackers(me, now)

	if not Input.IsInputCaptured() then
		local stk_dn = (ui.stk_all_key and ui.stk_all_key.IsDown and ui.stk_all_key:IsDown()) or false
		if stk_dn and not state.stk_all_key_was then
			core.send_all_to_stack()
		end
		state.stk_all_key_was = stk_dn
		local st_dn = (ui.stance_cycle_key and ui.stance_cycle_key.IsDown and ui.stance_cycle_key:IsDown()) or false
		if st_dn and not state.stance_key_was then
			if ui.uc_stance then
				ui.uc_stance:Set((core.stance_mode() + 1) % 4)
				refresh_disabled()
				state.force_mode_tick = true
			end
		end
		state.stance_key_was = st_dn
	else
		state.stk_all_key_was = false
		state.stance_key_was = false
	end

	if not state.is_hero_active then
		core.tick_creeps(me, now)
		return
	end

	zealot.tick(me, now)

	if not core.synergy_yield(now) and now >= (state.manual_pause_until or 0) then
		if core.run_hog_save(me, now) then return end
		if core.run_wand(me, now) then return end
		if core.run_interrupt(me, now) then return end
		if core.run_killsteal(me, now) then return end
		if not core.stealth(me) then
			if core.run_divine_favor(me, now, false) then return end
			if core.run_support_items(me, now) then return end
			if core.run_recall_742a(me, now) then return end
			core.run_persuade(me, now, false)
		end
	end

	if not Input.IsInputCaptured() then
		local combo_dn = ui.combo_key:IsDown()
		local harass_dn = ui.harass_key:IsDown()
		local z_burst_dn = (ui.z_burst_key and ui.z_burst_key.IsDown and ui.z_burst_key:IsDown()) or false
		local z_manual_t = (state.z and state.z.chain and state.z.chain.manual and core.attackable(state.z.chain.target)) and state.z.chain.target or nil
		state.combo_held = (combo_dn == true)
		if combo_dn or harass_dn then
			local t = core.combo_target(me)
			if t then
				core.run_combo(me, t, now, harass_dn and not combo_dn)
				if combo_dn then core.control_combo_units(me, t, now) end
			elseif combo_dn and not core.synergy_yield(now) and now >= (state.manual_pause_until or 0) then
				core.move_chen_to_cursor(me, now)
			end
		elseif z_burst_dn or z_manual_t then
			local t = z_manual_t
			if not t then
				local prev_lock = state.combo_locked
				t = core.combo_target(me)
				state.combo_locked = prev_lock
			end
			if t then
				core.run_combo(me, t, now, false)
				core.control_combo_units(me, t, now)
			end
		else
			state.combo_locked = nil
			state.last_atk_target = nil
		end
	else
		state.combo_held = false
	end

	core.tick_creeps(me, now)
	core.guard_selection(me, now)
end

function script.OnDraw()
	if not state.is_chen_in_game then
		if not (ui.enable and ui.enable:Get()) then
			hud.pnl_motion, hud.hint_motion = nil, nil
		end
		return
	end
	local menu_open = (Menu.Opened()) or false
	local hide_menu = (ui.hide_menu and ui.hide_menu:Get() == true)
	if menu_open and hide_menu then
		core.poll_panel_input(false)
		return
	end
	local scr = Render.ScreenSize()
	hud.scr_w, hud.scr_h = scr.x, scr.y
	local now = core.now()
	core.poll_panel_input(menu_open)
	if state.is_hero_active and not menu_open then
		local me = core.local_chen()
		if me then
			core.draw_world(me, scr, now)
			core.draw_inv_badges(me)
			core.draw_conflict(scr)
		end
	end
	core.draw_unit_panel(scr, now)
	core.draw_hog_panel(scr, now)
	core.draw_hud_hint(scr, os.clock())
end

function script.OnEntityHurt(e)
	stacker.on_entity_hurt(e)
end

function script.OnUnitAnimation(e)
	stacker.on_unit_animation(e)
end

function script.OnJungleCampStackSuccess(camp)
	stacker.on_stack_success(camp)
end

function script.OnEntityKilled(e)
	stacker.on_entity_killed(e)
end

function script.OnEntityDestroy(u)
	stacker.on_entity_destroy(u)
end

function script.OnGameEnd()
	state.goal_cache, state.wave_cache, state.wave_cache_t, state.wave_team, state.trackers_t = {}, {}, 0, nil, 0
	state.units, state.units_map, state.scan, state.busy, state.sent, state.slot, state.spells = {}, {}, {}, {}, {}, {}, {}
	state.unit_mode, state.unit_camp, state.unit_lane, state.camp_cleared, state.stack_st, state.int_chase = {}, {}, {}, {}, {}, {}
	state.farm_skip, state.farm_skip_min = {}, nil
	state.stack_hits, state.flee_st, state.enemy_mem, state.tp_arrivals, state.unit_claims, state.force_one = {}, {}, {}, {}, {}, {}
	state.cast_lock, state.active_casts, state.vel, state.cast_cd, state.pers_cd = {}, {}, {}, {}, {}
	state.allies, state.enemies, state.vis_alive, state.last_min = {}, {}, 0, -1
	state.last_cast_t, state.last_hog_t, state.last_df_t, state.last_pers_t = 0, 0, 0, 0
	state.last_zealot_t, state.last_int_t, state.last_ks_t, state.last_wand_t, state.last_sup_t = 0, 0, 0, 0, 0
	stacker.on_game_end()
	state.mode, state.active_target, state.hero_target, state.combo_locked = nil, nil, nil, nil
	state.hero_stop_until, state.fight_active_units = 0, {}
	state.cc_claim, state.unit_target, state.def_block_sent = {}, {}, {}
	state.chen_prev_pos, state.chen_vel_x, state.chen_vel_y, state.chen_vel_t = nil, 0, 0, 0
	state.hero_proj_target, state.hero_proj_at = nil, 0
	state.combo_held, state.bb_track, state.bb_sent = false, nil, {}
	state.stk_all_key_was = false
	state.stance_key_was = false
	state.last_atk_at, state.last_atk_launch_at, state.last_atk_target = 0, 0, nil
	state.last_move_at, state.last_move_pos = 0, nil
	state.last_unit_order_at = 0
	state.mm_next_t, state.mm_last_t, state.mm_last_pos, state.mm_unit_dst = 0, 0, nil, {}
	state.combo_unit_sent, state.combo_last_tid = {}, nil
	state.force_mode_tick = false
	state.pending_vec, state.hog_alert, state.projs = nil, nil, {}
	state.z = { creeps = {}, chain = nil, preview = nil, armed = nil, automatic = nil, held = false, burst_was = false, scan_at = 0, markers = {}, marker_t = 0, in_flight = {} }
	state.last_game_time = nil
	state.hud.menu_lmb, state.hud.menu_press, state.hud.drag_target, state.hud.pending_btn = nil, nil, nil, nil
	state.hud.hog_rect, state.hud.hog_bounds, state.hud.hog_btns, state.hud.hog_disabled = nil, nil, {}, {}
	hud.pnl_motion, hud.hint_motion, hud.ring_world = nil, nil, {}
	hud.hover_id, hud.timer_count = nil, 0
	hud.camp_btns, hud.camp_swallow_up = {}, false
	hud.pnl_row_cache, hud.z_hb_off, hud.fit_cache, hud.fit_count = {}, {}, {}, 0
	hud.inv_rects, hud.inv_panels, hud.inv_hits, hud.camp_lbl_cache = {}, {}, {}, {}
end

return script
