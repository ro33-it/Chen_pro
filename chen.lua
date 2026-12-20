-- Chen Pro v1.0.0 for Umbrella API v2.0
-- Menu path: Heroes -> Hero List -> Chen Pro
-- Global Hand of God Save Predictor, Chain-CC Neutral Creep Micro (Zero Overlap),
-- Auto Persuade & Creep Rescue/Recall, Auto Jungle Camp Stacker, Harpy/Satyr/Ghost Harass,
-- Wave Push / Bodyblock, Full Support & Control Items, World Visuals & GitHub Auto-Updater

local qLocalization = (function()
	local lib = {}

	local state = {
		lang = (Menu and type(Menu.Find) == "function") and Menu.Find("SettingsHidden", "", "", "", "Main", "Language") or nil,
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
		-- Groups
		chp_group_combo = "Core & Keybinds",
		chp_group_creeps = "Creep Micro & Abuses",
		chp_group_items = "Items & Aura Priority",
		chp_group_neutrals = "Neutral Items",
		chp_group_update = "Auto Update",
		chp_group_hog = "Hand of God Predictor",
		chp_group_support = "Divine Favor & Ally Saves",
		chp_group_persuasion = "Holy Persuasion & Stacking",
		chp_group_auto = "Auto Killsteal & Interrupt",
		chp_group_visuals = "World Visuals & HUD",
		chp_group_target = "Target Selection",
		chp_group_escape = "Escape Settings",
		chp_group_hitrun = "Hit and Run",
		chp_group_hud_ind = "Item Indicators",

		-- Auto Update
		chp_upd_mode = "Mode",
		chp_upd_mode_tip = "Ask: shows update card. Auto: installs silently in main menu. Off: manual check only.",
		chp_upd_m_ask = "Ask me",
		chp_upd_m_auto = "Auto",
		chp_upd_m_off = "Off",
		chp_upd_status_lbl = "v1.0.0",
		chp_upd_check = "Check / Update",
		chp_upd_check_tip = "Check GitHub for a newer version.",
		chp_upd_changelog = "What's New",
		chp_upd_changelog_tip = "Show changelog for the current or new version.",
		chp_upd_reload = "Reload Scripts",
		chp_upd_reload_tip = "Reload scripts to apply the downloaded update.",
		chp_upd_st_idle = "%s (latest)",
		chp_upd_st_checking = "%s (checking...)",
		chp_upd_st_downloading = "Downloading %s...",
		chp_upd_st_avail = "Available: %s",
		chp_upd_st_ready = "Installed %s (reload)",
		chp_upd_st_err = "%s (no response)",
		chp_upd_st_nowrite = "%s (write error)",
		chp_upd_st_off = "%s (auto off)",
		chp_upd_st_dup = "%s (duplicates: %d)",
		chp_upd_card_title = "Chen Pro",
		chp_upd_card_sub_avail = "Update available",
		chp_upd_card_sub_done = "Updated",
		chp_upd_card_sub_cur = "What's new",
		chp_upd_card_dl = "Downloading update...",
		chp_upd_card_ready = "Update installed. Reload scripts to apply.",
		chp_upd_card_fallback = "Stability fixes and improvements.",
		chp_upd_btn_update = "Update",
		chp_upd_btn_later = "Later",
		chp_upd_btn_skip = "Skip",
		chp_upd_btn_reload = "Reload now",
		chp_upd_btn_ok = "Got it",
		chp_upd_toast_ready = "[Chen Pro] Updated to %s! Reloading...",
		chp_upd_toast_avail = "[Chen Pro] New version %s is available",
		chp_upd_toast_latest = "[Chen Pro] Already on the latest version (%s)",
		chp_upd_toast_dedup = "[Chen Pro] Removed %d duplicate file(s), kept chen.lua.",
		chp_upd_toast_dedup_lock = "[Chen Pro] Found %d duplicate script file(s). Delete extra chen*.lua manually.",

		-- Main / Combo
		chp_enable = "Enable",
		chp_enable_tip = "Master switch for Chen Pro.",
		chp_gear_core = "Timing & Safety",
		chp_debug = "Debug Log",
		chp_debug_tip = "Write diagnostic logs for hero, creeps, and saves.",
		chp_manual_pause = "Manual Cast Auto-Pause",
		chp_manual_pause_tip = "Pause passive automations briefly after a manual ability cast.",
		chp_fog_combo_time = "Fog Target Memory",
		chp_fog_combo_time_tip = "Keep tracking a combo target that recently entered Fog of War.",
		chp_protect_scepter_ult = "Protect Scepter Hand of God",
		chp_protect_scepter_ult_tip = "Prevent movement and attacks from cancelling Scepter Hand of God channel.",
		chp_shield_smart = "Smart Shield / Lotus / BKB",
		chp_shield_smart_tip = "Skip targeted spells/items into active Lotus Orb, Mirror Shield, Counterspell, or Debuff Immunity.",
		chp_umbrella_synergy = "Humanizer Queue Synergy",
		chp_umbrella_synergy_tip = "Throttle order queue depth so hero and creep micro stay smooth.",

		chp_combo_key = "Combo Key",
		chp_combo_key_tip = "Hold for full Chen & creep teamfight combo: Penitence, items, chain-CC creeps, and right-click focus.",
		chp_bind_combo = "Full Combo",
		chp_gear_combo = "Combo Behavior",
		chp_combo_penitence_first = "Penitence Priority",
		chp_combo_penitence_first_tip = "Lead combo with Penitence for pure damage, slow, and bonus attack speed.",
		chp_combo_divine_favor_self = "Divine Favor Self / Focus Ally",
		chp_combo_divine_favor_self_tip = "Cast Divine Favor on yourself or lowest-HP nearby ally during combo.",
		chp_combo_zealot = "Summon Zealot in Combo",
		chp_combo_zealot_tip = "Cast innate Zealot summon when engaging.",
		chp_combo_creep_focus = "Focus Creeps on Target",
		chp_combo_creep_focus_tip = "Direct all combat creeps to attack and cast spells on the combo target.",
		chp_combo_bodyblock = "Creep Bodyblock Enemy",
		chp_combo_bodyblock_tip = "Move melee/aura creeps ahead of a fleeing target to bodyblock their path.",
		chp_harass_key = "Harass / Orb Key",
		chp_harass_key_tip = "Hold to harass with Penitence, right-clicks, Harpy Lightning, Satyr Shockwave/Purge, and Ghost slow.",
		chp_bind_harass = "Harass",
		chp_wave_push_key = "Wave Push Key",
		chp_wave_push_key_tip = "Hold to push the nearest lane with persuaded creeps, summons, and aura buffs.",
		chp_bind_push = "Wave Push",
		chp_combo_abilities = "Combo Abilities",
		chp_combo_abilities_tip = "Select Chen hero abilities allowed in Combo.",

		-- Creep Micro & Abuses
		chp_creep_chain_cc = "Chain Creep Disables (No Overlap)",
		chp_creep_chain_cc_tip = "Stagger Centaur Stomp, Dark Troll Ensnare, Mud Boulder, Frog Stun, and Ogre Smash without overlapping.",
		chp_creep_chain_gap = "Chain CC Window",
		chp_creep_chain_gap_tip = "Cast next creep disable when remaining stun/root drops below this time.",
		chp_creep_auto_buffs = "Auto Creep Buffs & Heals",
		chp_creep_auto_buffs_tip = "Auto-cast Ogre Frost Armor, Thunderhide Frenzy, Troll Priest Heal, and Frog Water Bubble.",
		chp_creep_harpy_vision = "Harpy Flying Vision & Harass",
		chp_creep_harpy_vision_tip = "Keep Harpy Scout Take Off active for flying vision and harass with Harpy Chain Lightning.",
		chp_creep_satyr_purge = "Smart Satyr Purge (Enemy & Ally)",
		chp_creep_satyr_purge_tip = "Purge enemy buffs/illusions or dispel silences and roots from allies.",
		chp_creep_wildwing_hurricane = "Wildwing Hurricane Peel / Catch",
		chp_creep_wildwing_hurricane_tip = "Use Wildwing Hurricane to push fleeing enemies back or peel enemies off injured allies.",
		chp_auto_persuade = "Auto Persuade Creeps",
		chp_auto_persuade_tip = "Automatically persuade high-priority nearby neutral creeps when slots are open or upgradeable.",
		chp_persuade_key = "Manual Persuade Best Key",
		chp_persuade_key_tip = "Press/hold to immediately persuade the highest-priority neutral creep near cursor or hero.",
		chp_bind_persuade = "Persuade Best",
		chp_auto_creep_recall = "Auto Creep Rescue & Recall",
		chp_auto_creep_recall_tip = "Retreat critically injured creeps and optionally recall far endangered creeps with Holy Persuasion.",
		chp_auto_stack = "Auto Jungle Camp Stacker",
		chp_auto_stack_tip = "Assign an idle creep to pull and stack the nearest neutral camp at the configured minute mark.",
		chp_stack_key = "Stack Camp Key",
		chp_stack_key_tip = "Hold or toggle via menu to command the stack creep to stack nearby camps.",
		chp_bind_stack = "Stack Camp",

		-- Items
		chp_items_enable = "Use Items",
		chp_items_enable_tip = "Master switch for offensive, support/aura, and Linken-breaker items.",
		chp_gear_items = "Item Conditions",
		chp_support_heal_hp = "Mekansm / Greaves Ally HP %",
		chp_support_heal_hp_tip = "Trigger Mekansm or Guardian Greaves when an ally within 1200u drops below this HP %.",
		chp_pipe_crimson_enemies = "Pipe / Crimson Min Enemies",
		chp_pipe_crimson_enemies_tip = "Minimum nearby enemies before triggering Pipe of Insight or Crimson Guard.",
		chp_solar_pavise_hp = "Solar / Pavise / Glimmer HP %",
		chp_solar_pavise_hp_tip = "Use defensive target items on an endangered ally below this HP %.",
		chp_self_items_outside = "Support & Saves Outside Combo",
		chp_self_items_outside_tip = "Allow support saves (Greaves, Mek, Glimmer, Lotus, Solar, Force) outside Combo.",
		chp_auto_wand_faerie = "Auto Magic Wand / Stick / Faerie",
		chp_auto_wand_faerie_tip = "Automatically use Magic Wand, Magic Stick, Holy Locket, or Faerie Fire on low HP.",
		chp_wand_hp_pct = "Wand / Locket HP %",
		chp_hex_no_overlap = "Avoid Disables Overlap",
		chp_hex_no_overlap_tip = "Do not stack Hex, Atos, or Gleipnir while the target is already disabled.",
		chp_refresher_min_cd = "Refresher Min Cooldowns",
		chp_refresher_min_cd_tip = "Minimum key spells/items on cooldown before using Refresher Orb.",
		chp_off_items = "Offensive & Control Items",
		chp_off_items_tip = "Drag to reorder priority. Uncheck to disable.",
		chp_support_items = "Support, Aura & Save Items",
		chp_support_items_tip = "Drag to reorder priority for heals, auras, and ally saves.",
		chp_linkens = "Linken's Breakers",
		chp_linkens_tip = "Priority order for breaking Linken's Sphere.",
		chp_neutrals_enable = "Use Neutral Items",
		chp_neutrals_enable_tip = "Enable offensive and defensive neutral items.",
		chp_gear_neutrals = "Neutral Thresholds",
		chp_neutral_save_hp = "Neutral Save HP %",
		chp_neutral_off = "Offensive Neutrals",
		chp_neutral_def = "Defensive Neutrals",

		-- Abuses & Saves Tab
		chp_hog_enable = "Global Hand of God Save Predictor",
		chp_hog_enable_tip = "Automatically cast Hand of God globally when an ally or Chen faces lethal damage.",
		chp_hog_hp_pct = "Ally Emergency HP %",
		chp_hog_hp_pct_tip = "Cast Hand of God when a threatened allied hero drops below this HP %.",
		chp_hog_self_hp_pct = "Self Emergency HP %",
		chp_hog_self_hp_pct_tip = "Cast Hand of God when Chen is in danger below this HP %.",
		chp_hog_proj_predict = "Predict Lethal Projectiles",
		chp_hog_proj_predict_tip = "Calculate incoming enemy spell and attack projectiles globally to save allies before impact.",
		chp_hog_min_allies = "Teamfight Multi-Heal Allies",
		chp_hog_min_allies_tip = "Cast Hand of God when at least this many allied heroes are injured below 55% in combat.",
		chp_hog_purge_debuffs = "Cleanse Stuns/Silences (Lvl 25 Talent)",
		chp_hog_purge_debuffs_tip = "With the Hand of God strong dispel talent, cleanse hard disables from endangered allies.",
		chp_hog_save_creeps = "Include High-Tier Creeps in Save",
		chp_hog_save_creeps_tip = "Also consider endangered Ancient/Scepter creeps for emergency Hand of God.",

		chp_df_auto_ally = "Auto Divine Favor on Allies",
		chp_df_auto_ally_tip = "Automatically cast Divine Favor on injured or attacked allied heroes.",
		chp_df_hp_pct = "Divine Favor Ally HP %",
		chp_df_creep_boost = "Buff Creeps with Divine Favor",
		chp_df_creep_boost_tip = "Cast Divine Favor on key pushing/siege creeps when allies are healthy.",
		chp_support_save_allies = "Auto Save Allies with Items",
		chp_support_save_allies_tip = "Automatically use Glimmer Cape, Lotus Orb, Solar Crest, Pavise, Force Staff, and Mekansm/Greaves on allies in danger.",

		chp_persuade_mode = "Auto Persuade Mode",
		chp_persuade_mode_tip = "Best Priority Only: fills empty slots with top creeps. Fill Any + Upgrade: fills any slot and replaces weak creeps.",
		chp_pers_off = "Off",
		chp_pers_prio_only = "Best Priority Only",
		chp_pers_fill_upg = "Fill Any + Upgrade",
		chp_persuade_prio = "Neutral Creep Priority",
		chp_persuade_prio_tip = "Drag to set persuasion and upgrade priority.",
		chp_persuade_recall_hp = "Creep Rescue HP %",
		chp_persuade_recall_hp_tip = "Retreat or recall persuaded creeps when their HP drops below this %.",
		chp_stack_sec = "Jungle Stack Pull Second",
		chp_stack_sec_tip = "Game-clock second within each minute when the stack creep attacks the camp.",

		chp_auto_ks = "Auto Killsteal",
		chp_auto_ks_tip = "Finish low-HP enemy heroes with Penitence, creep nukes, or enabled items.",
		chp_ks_tools = "Killsteal Tools",
		chp_auto_interrupt = "Auto Interrupt",
		chp_auto_interrupt_tip = "Interrupt enemy TP scrolls and channeled abilities using creep CC or items.",
		chp_interrupt_tp = "Interrupt TP Scrolls",
		chp_interrupt_channels = "Interrupt Abilities",
		chp_interrupt_tools = "Interrupt Tools",

		-- Visuals
		chp_vis_enable = "Enable World Visuals",
		chp_vis_enable_tip = "Master switch for world rings, Creep HUD, and alerts.",
		chp_vis_penitence_range = "Penitence & Persuasion Rings",
		chp_vis_penitence_range_tip = "Show Penitence and Holy Persuasion range rings while active.",
		chp_vis_creep_hud = "Compact Creep Status HUD",
		chp_vis_creep_hud_tip = "Compact panel near hero showing persuaded creeps, HP bars, spell readiness, and mode.",
		chp_vis_hog_alert = "Hand of God Save Alert",
		chp_vis_hog_alert_tip = "Show a banner alert when an ally is in lethal danger or saved by Hand of God.",
		chp_vis_stack_info = "Jungle Stack Indicator",
		chp_vis_stack_info_tip = "Draw stack target camp line and countdown timer.",
		chp_vis_killable = "Killable Badge",
		chp_vis_killable_tip = "Show KILLABLE badge above enemies lethal to your burst.",
		chp_hud_killable = "KILLABLE",
		chp_hud_mode_combo = "COMBO",
		chp_hud_mode_harass = "HARASS",
		chp_hud_mode_push = "PUSH",
		chp_hud_mode_stack = "STACK",
		chp_hud_mode_scepter = "SCEPTER ULT",
		chp_hud_creeps = "CREEPS",
		chp_hud_ready = "RDY",
		chp_hud_stack_lbl = "STACK",
		chp_hud_save_lbl = "SAVE!",
		chp_badge_on = "ON",
		chp_badge_off = "OFF",
		chp_builtin_warn_title = "DISABLE BUILT-IN SCRIPT!",
		chp_builtin_warn_sub = "Built-in Chen script is ON and conflicts with Chen Pro.",
		chp_builtin_warn_path = "Disable: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- Target, Escape, HitRun & HUD
		chp_target_style = "Target Lock Style",
		chp_target_style_tip = "Locked keeps your initial combo target; Free switches dynamically.",
		chp_target_locked = "Locked",
		chp_target_free = "Free",
		chp_target_radius = "Search Radius",
		chp_target_radius_tip = "Maximum cursor search radius for target selection.",
		chp_target_indicator = "Target Circle",
		chp_gear_target_ind = "Circle Style",
		chp_target_ind_size = "Size",
		chp_target_ind_alpha = "Opacity",
		chp_target_ind_color = "Color",
		chp_target_tracer = "Target Line",
		chp_target_tracer_tip = "Draw a line from Chen to the current target.",
		chp_target_works_on = "Valid Targets",
		chp_target_works_on_tip = "Include Illusions, Clones, or Lone Druid Spirit Bear.",
		chp_target_unsafe = "Ignore Cursor Radius",
		chp_target_unsafe_tip = "Pick the nearest valid enemy even outside cursor search radius.",

		chp_escape_key = "Escape Key",
		chp_escape_key_tip = "Hold to use defensive items, Glimmer, Force Staff, Ghost, and flee with creep peel.",
		chp_bind_escape = "Escape",
		chp_escape_dir = "Escape Direction",
		chp_escape_dir_tip = "Where Escape moves and aims Force Staff / Blink.",
		chp_dir_fountain = "Toward Fountain",
		chp_dir_cursor = "Toward Cursor",
		chp_dir_away = "Away from Enemies",
		chp_escape_items = "Escape Items & Neutrals",
		chp_escape_items_tip = "Items and neutrals allowed during Escape (drag to prioritize).",

		chp_hitrun = "Hit and Run",
		chp_hitrun_tip = "Orb-walk smoothly between Chen ranged attacks.",
		chp_attack_in_combo = "Attack in Combo",
		chp_attack_in_combo_tip = "Issue ranged auto-attacks between casts.",
		chp_move_style = "Movement Style",
		chp_move_style_tip = "How Combo moves when not casting.",
		chp_move_enemy = "To Target",
		chp_move_cursor = "To Cursor",
		chp_move_none = "Stand Still",
		chp_no_target_mode = "No Target Action",
		chp_no_target_mode_tip = "Action when Combo is held without a target.",
		chp_no_target_move = "Move to Cursor",
		chp_no_target_idle = "Stand Still",
		chp_keep_distance = "Keep Distance %",
		chp_keep_distance_tip = "Preferred attack spacing % of Chen's attack range.",

		chp_inv_item_badges = "Inventory On/Off Badges",
		chp_inv_item_badges_tip = "Show clickable ON/OFF badges directly on inventory slots.",
		chp_inv_hotkey_toggle = "Alt + Click Whole Slot",
		chp_inv_hotkey_toggle_tip = "Toggle item by Alt+Clicking anywhere on its slot.",
		chp_inv_ctrl_toggle = "Ctrl + Click Whole Slot",
		chp_inv_ctrl_toggle_tip = "Require Ctrl+Click on slot instead of clicking the badge.",
	},

	ru = {
		-- Groups
		chp_group_combo = "Основные и клавиши",
		chp_group_creeps = "Микро крипов и абузы",
		chp_group_items = "Предметы и ауры",
		chp_group_neutrals = "Нейтральные предметы",
		chp_group_update = "Автообновление",
		chp_group_hog = "Предиктор Hand of God",
		chp_group_support = "Divine Favor и сейвы",
		chp_group_persuasion = "Приручение и стаки",
		chp_group_auto = "Авто-киллстил и сбив",
		chp_group_visuals = "Визуалы в мире и HUD",
		chp_group_target = "Выбор цели",
		chp_group_escape = "Настройки побега",
		chp_group_hitrun = "Хит-энд-ран",
		chp_group_hud_ind = "Индикаторы слотов",

		-- Auto Update
		chp_upd_mode = "Режим",
		chp_upd_mode_tip = "Спросить: показывает карточку обновления. Авто: ставит тихо в главном меню. Выкл: только ручная проверка.",
		chp_upd_m_ask = "Спросить",
		chp_upd_m_auto = "Авто",
		chp_upd_m_off = "Выкл",
		chp_upd_status_lbl = "v1.0.0",
		chp_upd_check = "Проверить / Обновить",
		chp_upd_check_tip = "Проверить новую версию на GitHub.",
		chp_upd_changelog = "Что нового",
		chp_upd_changelog_tip = "Показать список изменений версии.",
		chp_upd_reload = "Перезагрузить скрипты",
		chp_upd_reload_tip = "Перезагрузить скрипты для применения обновления.",
		chp_upd_st_idle = "%s (актуальная)",
		chp_upd_st_checking = "%s (проверка...)",
		chp_upd_st_downloading = "Скачивание %s...",
		chp_upd_st_avail = "Доступна: %s",
		chp_upd_st_ready = "Установлено %s (перезагрузка)",
		chp_upd_st_err = "%s (нет ответа)",
		chp_upd_st_nowrite = "%s (ошибка записи)",
		chp_upd_st_off = "%s (авто выкл)",
		chp_upd_st_dup = "%s (дубликаты: %d)",
		chp_upd_card_title = "Chen Pro",
		chp_upd_card_sub_avail = "Доступно обновление",
		chp_upd_card_sub_done = "Обновлено",
		chp_upd_card_sub_cur = "Что нового",
		chp_upd_card_dl = "Скачивание обновления...",
		chp_upd_card_ready = "Обновление установлено. Перезагрузите скрипты.",
		chp_upd_card_fallback = "Исправления стабильности и улучшения.",
		chp_upd_btn_update = "Обновить",
		chp_upd_btn_later = "Позже",
		chp_upd_btn_skip = "Пропустить",
		chp_upd_btn_reload = "Перезагрузить",
		chp_upd_btn_ok = "Понятно",
		chp_upd_toast_ready = "[Chen Pro] Обновлён до %s! Перезагрузка...",
		chp_upd_toast_avail = "[Chen Pro] Доступна новая версия %s",
		chp_upd_toast_latest = "[Chen Pro] У вас уже последняя версия (%s)",
		chp_upd_toast_dedup = "[Chen Pro] Удалено дубликатов: %d, оставлен chen.lua.",
		chp_upd_toast_dedup_lock = "[Chen Pro] Найдено дубликатов: %d. Удалите лишние chen*.lua вручную.",

		-- Main / Combo
		chp_enable = "Включено",
		chp_enable_tip = "Главный переключатель Chen Pro.",
		chp_gear_core = "Тайминги и защита",
		chp_debug = "Debug Log",
		chp_debug_tip = "Записывать подробные логи работы героя, крипов и сейвов.",
		chp_manual_pause = "Пауза после ручного каста",
		chp_manual_pause_tip = "Кратковременная пауза пассивных функций после вашего ручного нажатия скилла.",
		chp_fog_combo_time = "Память цели в тумане",
		chp_fog_combo_time_tip = "Вести цель комбо, недавно зашедшую в туман войны.",
		chp_protect_scepter_ult = "Защита ульта с Аганимом",
		chp_protect_scepter_ult_tip = "Не даёт движению и атакам случайно сбить 6-секундный канал Hand of God с Аганимом.",
		chp_shield_smart = "Умный обход Lotus / BKB",
		chp_shield_smart_tip = "Не тратить направленные скиллы и предметы в Lotus Orb, Mirror Shield, Counterspell и BKB.",
		chp_umbrella_synergy = "Синергия очереди приказов",
		chp_umbrella_synergy_tip = "Регулирует частоту приказов, чтобы микро героя и крипов шло плавно.",

		chp_combo_key = "Клавиша комбо",
		chp_combo_key_tip = "Удерживайте для полного тимфайт-комбо: Penitence, предметы, чейн-контроль крипами и фокус атаками.",
		chp_bind_combo = "Полное комбо",
		chp_gear_combo = "Логика комбо",
		chp_combo_penitence_first = "Приоритет Penitence",
		chp_combo_penitence_first_tip = "Начинать комбо с Penitence для чистого урона, замедления и скорости атаки.",
		chp_combo_divine_favor_self = "Divine Favor в бою",
		chp_combo_divine_favor_self_tip = "Накладывать Divine Favor на себя или союзника под фокусом в комбо.",
		chp_combo_zealot = "Призывать Zealot в комбо",
		chp_combo_zealot_tip = "Призывать врождённого Zealot при начале боя.",
		chp_combo_creep_focus = "Фокус крипов на цель",
		chp_combo_creep_focus_tip = "Направлять всех боевых крипов атаковать и кастовать скиллы в цель комбо.",
		chp_combo_bodyblock = "Бодиблок крипами",
		chp_combo_bodyblock_tip = "Выводить свободных крипов вперёд убегающей цели, чтобы перекрывать ей путь.",
		chp_harass_key = "Клавиша харасса",
		chp_harass_key_tip = "Удерживайте для харасса: Penitence, орб-волк, молнии Гарпии, шоквейв/пурж Сатира и замедление Госта.",
		chp_bind_harass = "Харасс",
		chp_wave_push_key = "Клавиша пуша линии",
		chp_wave_push_key_tip = "Удерживайте для пуша ближайшей линии прирученными крипами с бафами и скиллами.",
		chp_bind_push = "Пуш линии",
		chp_combo_abilities = "Способности в комбо",
		chp_combo_abilities_tip = "Выберите способности Chen, разрешённые в комбо.",

		-- Creep Micro & Abuses
		chp_creep_chain_cc = "Чейн-контроль крипами (без наложения)",
		chp_creep_chain_cc_tip = "Поочерёдно даёт стан Кентавра, сетку Тролля, камень Голема, стан Лягушки и Огра без перекрытия.",
		chp_creep_chain_gap = "Окно перехвата контроля",
		chp_creep_chain_gap_tip = "Давать следующий контроль крипа, когда остаток текущего стана/рута ниже порога.",
		chp_creep_auto_buffs = "Авто-бафы и хил крипов",
		chp_creep_auto_buffs_tip = "Автоматически вешает броню Огра, Frenzy Ящера, хил Жреца и пузырь Лягушки-мага.",
		chp_creep_harpy_vision = "Вижн и харасс Гарпиями",
		chp_creep_harpy_vision_tip = "Держать взлёт Гарпии-разведчика включённым и бить молнией Гарпии по врагам.",
		chp_creep_satyr_purge = "Умный пурж Сатира (враги и союзники)",
		chp_creep_satyr_purge_tip = "Снимает бафы/замедляет врагов, убивает иллюзии или диспелит союзников.",
		chp_creep_wildwing_hurricane = "Ураган Совуха (сейв / закид)",
		chp_creep_wildwing_hurricane_tip = "Толкает убегающего врага назад к команде или отталкивает угрозу от раненого союзника.",
		chp_auto_persuade = "Авто-приручение крипов",
		chp_auto_persuade_tip = "Автоматически приручает лучших нейтралов рядом при свободных слотах или замене слабых.",
		chp_persuade_key = "Клавиша приручения лучшего",
		chp_persuade_key_tip = "Нажмите для немедленного приручения лучшего нейтрального крипа у курсора или героя.",
		chp_bind_persuade = "Приручить лучшего",
		chp_auto_creep_recall = "Авто-сейв и отзыв крипов",
		chp_auto_creep_recall_tip = "Отводит лоу-HP крипов к фонтану и при необходимости отзывает их к Chen через Holy Persuasion.",
		chp_auto_stack = "Авто-стак лесных лагерей",
		chp_auto_stack_tip = "Отправляет свободного крипа стакать ближайший лесной лагерь на нужной секунде.",
		chp_stack_key = "Клавиша стака лагеря",
		chp_stack_key_tip = "Удерживайте для принудительного стака ближайшего лагеря свободным крипом.",
		chp_bind_stack = "Стак лагеря",

		-- Items
		chp_items_enable = "Использовать предметы",
		chp_items_enable_tip = "Главный переключатель атакующих, саппортских предметов и сбива Linken's.",
		chp_gear_items = "Условия предметов",
		chp_support_heal_hp = "HP % союзников для Mek / Greaves",
		chp_support_heal_hp_tip = "Прожимать Mekansm или Guardian Greaves, если союзник в радиусе 1200 упал ниже этого % HP.",
		chp_pipe_crimson_enemies = "Мин. врагов для Pipe / Crimson",
		chp_pipe_crimson_enemies_tip = "Минимум врагов рядом для активации Pipe of Insight или Crimson Guard.",
		chp_solar_pavise_hp = "HP % для Solar / Pavise / Glimmer",
		chp_solar_pavise_hp_tip = "Кидать защитные предметы на союзника в опасности ниже этого % HP.",
		chp_self_items_outside = "Саппорт-сейвы вне комбо",
		chp_self_items_outside_tip = "Разрешить авто-сейв союзников (Greaves, Mek, Glimmer, Lotus, Solar, Force) вне клавиши комбо.",
		chp_auto_wand_faerie = "Авто Magic Wand / Stick / Faerie",
		chp_auto_wand_faerie_tip = "Автоматически прожимать стики, Holy Locket или Faerie Fire при низком HP.",
		chp_wand_hp_pct = "Порог HP для стиков",
		chp_hex_no_overlap = "Без наложения контроля",
		chp_hex_no_overlap_tip = "Не накладывать Hex, Atos или Gleipnir, пока цель уже в контроле.",
		chp_refresher_min_cd = "Мин. КД для Refresher",
		chp_refresher_min_cd_tip = "Сколько ключевых скиллов и предметов должно быть в КД перед Refresher Orb.",
		chp_off_items = "Атакующие и контроль-предметы",
		chp_off_items_tip = "Перетаскивайте для смены приоритета. Снимите галочку для отключения.",
		chp_support_items = "Саппортские, ауры и сейв-предметы",
		chp_support_items_tip = "Перетаскивайте для смены приоритета хила, аур и сейва союзников.",
		chp_linkens = "Сбив Linken's Sphere",
		chp_linkens_tip = "Приоритет предметов для снятия Linken's Sphere.",
		chp_neutrals_enable = "Использовать нейтралки",
		chp_neutrals_enable_tip = "Включить атакующие и защитные нейтральные предметы.",
		chp_gear_neutrals = "Пороги нейтралок",
		chp_neutral_save_hp = "HP % для сейв-нейтралок",
		chp_neutral_off = "Атакующие нейтралки",
		chp_neutral_def = "Защитные нейтралки",

		-- Abuses & Saves Tab
		chp_hog_enable = "Глобальный предиктор Hand of God",
		chp_hog_enable_tip = "Автоматически прожимает Hand of God по всей карте, когда союзнику или Chen грозит смерть.",
		chp_hog_hp_pct = "Экстренный порог HP % союзника",
		chp_hog_hp_pct_tip = "Прожимать Hand of God, если союзный герой в опасности упал ниже этого % HP.",
		chp_hog_self_hp_pct = "Экстренный порог HP % Chen",
		chp_hog_self_hp_pct_tip = "Прожимать Hand of God, если сам Chen в опасности упал ниже этого % HP.",
		chp_hog_proj_predict = "Предикт летальных снарядов",
		chp_hog_proj_predict_tip = "Просчитывает летящие в союзников тычки и скиллы по всей карте для ульта до попадания.",
		chp_hog_min_allies = "Мин. союзников для тимфайт-хила",
		chp_hog_min_allies_tip = "Нажимать ульт, если столько союзников в бою просели ниже 55% HP.",
		chp_hog_purge_debuffs = "Снимать стан/сайленс (талант 25)",
		chp_hog_purge_debuffs_tip = "При взятом таланте на сильное развеивание спасать союзников из стана или сайленса.",
		chp_hog_save_creeps = "Учитывать древних крипов в сейве",
		chp_hog_save_creeps_tip = "Спасать ультом ценных древних крипов при угрозе их смерти.",

		chp_df_auto_ally = "Авто Divine Favor на союзников",
		chp_df_auto_ally_tip = "Автоматически вешать Divine Favor на раненых или атакуемых союзников.",
		chp_df_hp_pct = "HP % союзника для Divine Favor",
		chp_df_creep_boost = "Бафать крипов Divine Favor",
		chp_df_creep_boost_tip = "Вешать Divine Favor на пушащих крипов, если союзники здоровы.",
		chp_support_save_allies = "Авто-сейв союзников предметами",
		chp_support_save_allies_tip = "Автоматически спасать союзников через Glimmer, Lotus, Solar, Pavise, Force Staff и Mek/Greaves.",

		chp_persuade_mode = "Режим авто-приручения",
		chp_persuade_mode_tip = "Только топ: берёт лучших по списку. Любой + апгрейд: заполняет слоты и заменяет слабых крипов.",
		chp_pers_off = "Выкл",
		chp_pers_prio_only = "Только приоритетные",
		chp_pers_fill_upg = "Любой + апгрейд",
		chp_persuade_prio = "Приоритет нейтральных крипов",
		chp_persuade_prio_tip = "Перетаскивайте для настройки приоритета приручения и замены.",
		chp_persuade_recall_hp = "HP % для спасения крипа",
		chp_persuade_recall_hp_tip = "Отводить или отзывать крипа, если его здоровье упало ниже этого %.",
		chp_stack_sec = "Секунда отвода для стака",
		chp_stack_sec_tip = "Секунда игровой минуты, на которой крип агрит нейтральный лагерь.",

		chp_auto_ks = "Авто-киллстил",
		chp_auto_ks_tip = "Добивает врагов с низким HP через Penitence, скиллы крипов и выбранные предметы.",
		chp_ks_tools = "Инструменты добивания",
		chp_auto_interrupt = "Авто-сбив кастов и TP",
		chp_auto_interrupt_tip = "Сбивает телепорты и ченнелинг-способности врагов контролем крипов и предметами.",
		chp_interrupt_tp = "Сбивать TP",
		chp_interrupt_channels = "Сбивать способности",
		chp_interrupt_tools = "Инструменты сбива",

		-- Visuals
		chp_vis_enable = "Включить визуалы",
		chp_vis_enable_tip = "Главный переключатель радиусов, HUD крипов и оповещений.",
		chp_vis_penitence_range = "Радиусы Penitence и Persuasion",
		chp_vis_penitence_range_tip = "Показывать радиус Penitence и приручения.",
		chp_vis_creep_hud = "Компактный HUD крипов",
		chp_vis_creep_hud_tip = "Компактная плашка у героя со списком крипов, HP, КД скиллов и активным режимом.",
		chp_vis_hog_alert = "Оповещение сейва Hand of God",
		chp_vis_hog_alert_tip = "Показывать баннер при угрозе союзнику и срабатывании глобального сейва.",
		chp_vis_stack_info = "Индикатор стака леса",
		chp_vis_stack_info_tip = "Рисовать линию к стакаемому лагерю и таймер отвода.",
		chp_vis_killable = "Индикатор «УБИВАЮ»",
		chp_vis_killable_tip = "Показывать бейдж над врагами, которых хватает урона добить.",
		chp_hud_killable = "УБИВАЮ",
		chp_hud_mode_combo = "КОМБО",
		chp_hud_mode_harass = "ХАРАСС",
		chp_hud_mode_push = "ПУШ",
		chp_hud_mode_stack = "СТАК",
		chp_hud_mode_scepter = "АГАНИМ УЛЬТ",
		chp_hud_creeps = "КРИПЫ",
		chp_hud_ready = "ГОТ",
		chp_hud_stack_lbl = "СТАК",
		chp_hud_save_lbl = "СЕЙВ!",
		chp_badge_on = "ВКЛ",
		chp_badge_off = "ВЫКЛ",
		chp_builtin_warn_title = "ВЫКЛЮЧИ ОСНОВНОЙ СКРИПТ!",
		chp_builtin_warn_sub = "Включён основной скрипт на Chen — он конфликтует с Chen Pro.",
		chp_builtin_warn_path = "Отключи: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",

		-- Target, Escape, HitRun & HUD
		chp_target_style = "Фиксация цели",
		chp_target_style_tip = "Фиксированная держит цель до отпускания клавиши; Свободная переключается динамически.",
		chp_target_locked = "Фиксированная",
		chp_target_free = "Свободная",
		chp_target_radius = "Радиус поиска у курсора",
		chp_target_radius_tip = "Максимальный радиус от курсора при выборе цели.",
		chp_target_indicator = "Кольцо под целью",
		chp_gear_target_ind = "Вид кольца",
		chp_target_ind_size = "Размер",
		chp_target_ind_alpha = "Прозрачность",
		chp_target_ind_color = "Цвет",
		chp_target_tracer = "Линия к цели",
		chp_target_tracer_tip = "Рисовать линию от Chen к текущей цели.",
		chp_target_works_on = "Допустимые цели",
		chp_target_works_on_tip = "Включить иллюзии, клонов или медведя Lone Druid.",
		chp_target_unsafe = "Игнорировать радиус курсора",
		chp_target_unsafe_tip = "Выбирать ближайшего врага, даже если курсор далеко.",

		chp_escape_key = "Клавиша побега (Escape)",
		chp_escape_key_tip = "Удерживайте для прожима защитных предметов, Glimmer, Force Staff, Ghost и отхода.",
		chp_bind_escape = "Побег",
		chp_escape_dir = "Направление побега",
		chp_escape_dir_tip = "Куда двигаться и направлять Force Staff / Blink при побеге.",
		chp_dir_fountain = "На фонтан",
		chp_dir_cursor = "К курсору",
		chp_dir_away = "От врагов",
		chp_escape_items = "Предметы и нейтралки для побега",
		chp_escape_items_tip = "Предметы и нейтральные артефакты для побега (перетаскивайте для приоритета).",

		chp_hitrun = "Хит-энд-ран",
		chp_hitrun_tip = "Плавный орб-волк между дальними атаками Chen.",
		chp_attack_in_combo = "Бить с руки в комбо",
		chp_attack_in_combo_tip = "Наносить автоатаки в окнах между кастами.",
		chp_move_style = "Стиль движения",
		chp_move_style_tip = "Куда двигаться в комбо между атаками.",
		chp_move_enemy = "К цели",
		chp_move_cursor = "К курсору",
		chp_move_none = "Стоять на месте",
		chp_no_target_mode = "Без цели в комбо",
		chp_no_target_mode_tip = "Действие, если рядом нет целей при удержании комбо.",
		chp_no_target_move = "Идти к курсору",
		chp_no_target_idle = "Стоять на месте",
		chp_keep_distance = "Дистанция атаки %",
		chp_keep_distance_tip = "Желаемая дистанция атаки в процентах от дальности атаки Chen.",

		chp_inv_item_badges = "Кнопки Вкл/Выкл на слотах",
		chp_inv_item_badges_tip = "Показывать кликабельные бейджи прямо на слотах инвентаря.",
		chp_inv_hotkey_toggle = "Alt + клик по слоту",
		chp_inv_hotkey_toggle_tip = "Переключать предмет по Alt+клику в любую часть слота.",
		chp_inv_ctrl_toggle = "Ctrl + клик по слоту",
		chp_inv_ctrl_toggle_tip = "Требовать Ctrl+клик по слоту вместо клика по угловому бейджу.",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

-- ============================================================================
-- Constants & Verified Chen KVs, Neutral Creeps + Item Catalog
-- ============================================================================
local K = {
	HERO_NAME = "npc_dota_hero_chen",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_chen_png.vtex_c",
	ORDER_ID = "chp_cast",
	DB_KEY = "chen_pro",
	VERSION = "v1.0.0",
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/Chen_pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/Chen_pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
	},
	UPD_FILE = "chen.lua",
	DUP_GUARD_MIN_VER = { 1, 0, 0 },
	UPD_MIN_BYTES = 35000,
	UPD_CHECK_SEC = 300,
	CHANGELOG = {
		ru = {
			"Релиз Chen Pro v1.0.0 для Umbrella v2.0 (Heroes -> Hero List -> Chen Pro)",
			"Глобальный предиктор спасения Hand of God: расчёт летальных снарядов, пороги HP союзников и Chen, защита от Ice Blast, учёт таланта на развеивание и защита 6с канала Аганима",
			"Чейн-контроль прирученных крипов без наложения (Centaur Stomp -> Dark Troll Ensnare -> Mud Boulder -> Frog Stun -> Ogre Smash), Wildwing Hurricane, Satyr Purge, Harpy вижн/харасс, бафы Огра/Ящера/Жреца и бодиблок",
			"Авто-приручение приоритетных крипов (учёт уровня Persuasion, Shard и лимита древних с Аганимом), авто-сейв/отзыв раненых крипов, авто-стак лесных лагерей и пуш линии",
			"Полная синергия саппорт/контроль предметов (Mekansm/Greaves, Drums/Bearing, Pipe, Crimson, Solar/Pavise, Glimmer, Force/Pike, Lotus, Hex, Atos/Gleipnir, Orchid/Bloodthorn, Holy Locket), компактный HUD крипов и автообновление (ro33-it/Chen_pro)",
		},
		en = {
			"Initial release of Chen Pro v1.0.0 for Umbrella v2.0 (Heroes -> Hero List -> Chen Pro)",
			"Global Hand of God save predictor: lethal projectile impact math, ally & self HP thresholds, Ice Blast guard, Lvl 25 purge talent awareness, and 6s Scepter channel protection",
			"Zero-overlap neutral creep chain-CC (Centaur Stomp -> Dark Troll Ensnare -> Mud Boulder -> Frog Stun -> Ogre Smash), Wildwing Hurricane, Satyr Purge, Harpy flying vision/harass, auto buffs/heals, and creep bodyblock",
			"Auto Persuade priority engine (Persuasion level cap, Shard upgrade, Scepter ancient limits), auto creep rescue/recall, auto jungle camp stacker, and lane wave push",
			"Full support & offensive item synergy (Mekansm/Greaves, Drums/Bearing, Pipe, Crimson, Solar/Pavise, Glimmer, Force/Pike, Lotus, Hex, Atos/Gleipnir, Orchid/Bloodthorn, Holy Locket), compact Creep Status HUD, and GitHub auto-updater (ro33-it/Chen_pro)",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.0.0",
			ru = {
				"Релиз Chen Pro v1.0.0 для Umbrella v2.0 (Heroes -> Hero List -> Chen Pro)",
				"Глобальный предиктор спасения Hand of God: расчёт летальных снарядов, пороги HP союзников и Chen, защита от Ice Blast, учёт таланта на развеивание и защита 6с канала Аганима",
				"Чейн-контроль прирученных крипов без наложения (Centaur Stomp -> Dark Troll Ensnare -> Mud Boulder -> Frog Stun -> Ogre Smash), Wildwing Hurricane, Satyr Purge, Harpy вижн/харасс, бафы Огра/Ящера/Жреца и бодиблок",
				"Авто-приручение приоритетных крипов (учёт уровня Persuasion, Shard и лимита древних с Аганимом), авто-сейв/отзыв раненых крипов, авто-стак лесных лагерей и пуш линии",
				"Полная синергия саппорт/контроль предметов (Mekansm/Greaves, Drums/Bearing, Pipe, Crimson, Solar/Pavise, Glimmer, Force/Pike, Lotus, Hex, Atos/Gleipnir, Orchid/Bloodthorn, Holy Locket), компактный HUD крипов и автообновление (ro33-it/Chen_pro)",
			},
			en = {
				"Initial release of Chen Pro v1.0.0 for Umbrella v2.0 (Heroes -> Hero List -> Chen Pro)",
				"Global Hand of God save predictor: lethal projectile impact math, ally & self HP thresholds, Ice Blast guard, Lvl 25 purge talent awareness, and 6s Scepter channel protection",
				"Zero-overlap neutral creep chain-CC (Centaur Stomp -> Dark Troll Ensnare -> Mud Boulder -> Frog Stun -> Ogre Smash), Wildwing Hurricane, Satyr Purge, Harpy flying vision/harass, auto buffs/heals, and creep bodyblock",
				"Auto Persuade priority engine (Persuasion level cap, Shard upgrade, Scepter ancient limits), auto creep rescue/recall, auto jungle camp stacker, and lane wave push",
				"Full support & offensive item synergy (Mekansm/Greaves, Drums/Bearing, Pipe, Crimson, Solar/Pavise, Glimmer, Force/Pike, Lotus, Hex, Atos/Gleipnir, Orchid/Bloodthorn, Holy Locket), compact Creep Status HUD, and GitHub auto-updater (ro33-it/Chen_pro)",
			},
		},
	},

	SPELLS = {
		penitence = {
			ability = "chen_penitence",
			menu = "Penitence",
			target = "enemy",
			range = 800,
			speed = 1400,
			delay = 0.30,
			icon = "panorama/images/spellicons/chen_penitence_png.vtex_c",
		},
		persuasion = {
			ability = "chen_holy_persuasion",
			menu = "Holy Persuasion",
			target = "unit",
			range = 600,
			delay = 0.30,
			icon = "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c",
		},
		divine_favor = {
			ability = "chen_divine_favor",
			menu = "Divine Favor",
			target = "ally",
			range = 1200,
			delay = 0.20,
			icon = "panorama/images/spellicons/chen_divine_favor_png.vtex_c",
		},
		zealot = {
			ability = "chen_zealot",
			menu = "Zealot",
			target = "none",
			range = 0,
			delay = 0.30,
			icon = "panorama/images/spellicons/chen_zealot_png.vtex_c",
		},
		hand_of_god = {
			ability = "chen_hand_of_god",
			menu = "Hand of God",
			target = "none",
			range = 0,
			delay = 0.30,
			icon = "panorama/images/spellicons/chen_hand_of_god_png.vtex_c",
		},
		martyrdom = {
			ability = "chen_martyrdom",
			menu = "Martyrdom",
			target = "unit",
			range = 500,
			delay = 0.30,
			icon = "panorama/images/spellicons/chen_martyrdom_png.vtex_c",
		},
	},

	-- Verified neutral creep active/passive ability definitions
	CREEP_SPELLS = {
		centaur_khan_war_stomp = { target = "none", role = "cc", cc_dur = 1.6, radius = 250, cp = 0.40, cd = 12, mana = 50, tag = "STOMP" },
		dark_troll_warlord_ensnare = { target = "enemy", role = "cc", cc_dur = 1.75, range = 550, speed = 1500, cp = 0.30, cd = 15, mana = 75, tag = "ROOT" },
		dark_troll_warlord_raise_dead = { target = "none", role = "summon", range = 0, cp = 0.30, cd = 20, mana = 50, tag = "SKELE" },
		mud_golem_hurl_big_boulder = { target = "point", role = "cc", cc_dur = 2.0, range = 800, radius = 175, speed = 900, cp = 1.00, cd = 15, mana = 0, tag = "BOULD" },
		mud_golem_hurl_boulder = { target = "enemy", role = "cc", cc_dur = 0.5, range = 800, speed = 800, cp = 0.30, cd = 30, mana = 0, tag = "ROCK" },
		ogre_bruiser_ogre_smash = { target = "point", role = "cc", cc_dur = 2.4, range = 215, radius = 215, cp = 1.40, cd = 12, mana = 0, tag = "SMASH" },
		frogmen_congregation_of_the_deep = { target = "none", role = "cc", cc_dur = 1.4, radius = 290, cp = 0.30, cd = 20, mana = 70, tag = "FSTUN" },
		frogmen_tendrils_of_the_deep = { target = "point", role = "cc", cc_dur = 1.2, range = 300, radius = 220, cp = 0.30, cd = 18, mana = 50, tag = "TENDR" },
		frogmen_arm_of_the_deep = { target = "point", role = "cc", cc_dur = 0.8, range = 275, radius = 180, cp = 0.30, cd = 16, mana = 40, tag = "FARM" },
		enraged_wildkin_hurricane = { target = "vector_unit", role = "displace", range = 500, cp = 0.0, cd = 28, mana = 100, tag = "HURR" },
		enraged_wildkin_tornado = { target = "point", role = "zone", range = 500, cp = 0.40, cd = 36, mana = 100, tag = "TORN" },
		kobold_disarm = { target = "point", role = "disarm", range = 500, radius = 200, cp = 1.00, cd = 9, mana = 0, tag = "DISRM" },
		polar_furbolg_ursa_warrior_thunder_clap = { target = "none", role = "nuke", radius = 290, cp = 0.40, cd = 12, mana = 50, tag = "CLAP" },
		satyr_hellcaller_shockwave = { target = "point", role = "nuke", range = 700, speed = 900, cp = 0.50, cd = 8, mana = 100, dmg = 160, tag = "WAVE" },
		satyr_soulstealer_mana_burn = { target = "enemy", role = "nuke", range = 600, cp = 0.30, cd = 18, mana = 50, tag = "MBURN" },
		satyr_trickster_purge = { target = "both", role = "purge", range = 450, cp = 0.20, cd = 8, mana = 115, tag = "PURGE" },
		harpy_storm_chain_lightning = { target = "enemy", role = "nuke", range = 900, cp = 0.30, cd = 4, mana = 60, dmg = 170, tag = "LIGHT" },
		harpy_scout_take_off = { target = "toggle", role = "vision", range = 0, cp = 0.0, cd = 10, mana = 20, tag = "FLY" },
		ogre_magi_frost_armor = { target = "ally", role = "buff", mod = "modifier_ogre_magi_frost_armor", range = 800, cp = 0.56, cd = 5, mana = 40, tag = "ARMOR" },
		forest_troll_high_priest_heal = { target = "ally", role = "heal", range = 380, cp = 0.50, cd = 8, mana = 60, tag = "HEAL" },
		frogmen_water_bubble_large = { target = "ally", role = "shield", range = 550, cp = 0.30, cd = 16, mana = 110, tag = "BUBBL" },
		frogmen_water_bubble_medium = { target = "ally", role = "shield", range = 550, cp = 0.30, cd = 16, mana = 100, tag = "BUBBL" },
		frogmen_water_bubble_small = { target = "ally", role = "shield", range = 550, cp = 0.30, cd = 16, mana = 90, tag = "BUBBL" },
		giant_wolf_intimidate = { target = "none", role = "debuff", radius = 350, cp = 0.20, cd = 16, mana = 50, tag = "INTIM" },
		warpine_raider_seed_shot = { target = "enemy", role = "nuke", range = 575, cp = 0.20, cd = 15, mana = 100, dmg = 150, tag = "SEED" },
		fel_beast_haunt = { target = "enemy", role = "nuke", range = 600, cp = 0.30, cd = 13, mana = 75, tag = "HAUNT" },
		eimermole_miners_slam = { target = "point", role = "nuke", range = 280, radius = 300, cp = 1.00, cd = 12, mana = 50, tag = "SLAM" },
		radigull_eggstremism = { target = "point", role = "nuke", range = 400, cp = 0.40, cd = 15, mana = 75, tag = "EGG" },
		spawnlord_master_stomp = { target = "none", role = "nuke", radius = 290, cp = 0.40, cd = 12, mana = 100, tag = "PSTMP" },
		spawnlord_master_freeze = { target = "autocast", role = "cc_atk", range = 150, cp = 0.0, cd = 15, mana = 0, pierce = true, tag = "FREZE" },
		big_thunder_lizard_frenzy = { target = "ally", role = "buff", mod = "modifier_big_thunder_lizard_frenzy", range = 900, cp = 0.0, cd = 8, mana = 75, tag = "FRNZ" },
		big_thunder_lizard_slam = { target = "none", role = "nuke", radius = 520, cp = 0.30, cd = 15, mana = 50, tag = "TSLAM" },
		black_dragon_fireball = { target = "point", role = "nuke", range = 1000, radius = 150, cp = 0.30, cd = 15, mana = 200, tag = "FIRE" },
		ice_shaman_incendiary_bomb = { target = "enemy", role = "nuke", range = 700, cp = 0.35, cd = 30, mana = 90, tag = "BOMB" },
		ogre_seal_flop = { target = "none", role = "nuke", radius = 280, cp = 0.30, cd = 25, mana = 25, tag = "FLOP" },
	},

	-- Verified neutral units for Persuasion Priority & HUD labels
	PERSUADE_CATALOG = {
		{ id = "centaur", menu = "Centaur Conqueror", unit = "npc_dota_neutral_centaur_khan", lvl = 5, ancient = false, icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", def_on = true },
		{ id = "dark_troll", menu = "Dark Troll Summoner", unit = "npc_dota_neutral_dark_troll_warlord", lvl = 6, ancient = false, icon = "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c", def_on = true },
		{ id = "dark_troll_ensnare", menu = "Dark Troll (Ensnare)", unit = "npc_dota_neutral_dark_troll", lvl = 3, ancient = false, icon = "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c", def_on = true },
		{ id = "hellbear", menu = "Hellbear Smasher", unit = "npc_dota_neutral_polar_furbolg_ursa_warrior", lvl = 5, ancient = false, icon = "panorama/images/spellicons/polar_furbolg_ursa_warrior_thunder_clap_png.vtex_c", def_on = true },
		{ id = "satyr_tormenter", menu = "Satyr Tormenter", unit = "npc_dota_neutral_satyr_hellcaller", lvl = 6, ancient = false, icon = "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", def_on = true },
		{ id = "wildwing", menu = "Wildwing Ripper", unit = "npc_dota_neutral_enraged_wildkin", lvl = 5, ancient = false, icon = "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c", def_on = true },
		{ id = "mud_golem", menu = "Mud Golem", unit = "npc_dota_neutral_mud_golem", lvl = 4, ancient = false, icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", def_on = true },
		{ id = "satyr_banisher", menu = "Satyr Banisher", unit = "npc_dota_neutral_satyr_trickster", lvl = 2, ancient = false, icon = "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c", def_on = true },
		{ id = "harpy_storm", menu = "Harpy Stormcrafter", unit = "npc_dota_neutral_harpy_storm", lvl = 3, ancient = false, icon = "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", def_on = true },
		{ id = "ogre_frostmage", menu = "Ogre Frostmage", unit = "npc_dota_neutral_ogre_magi", lvl = 3, ancient = false, icon = "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c", def_on = true },
		{ id = "alpha_wolf", menu = "Alpha Wolf", unit = "npc_dota_neutral_alpha_wolf", lvl = 5, ancient = false, icon = "panorama/images/spellicons/alpha_wolf_command_aura_png.vtex_c", def_on = true },
		{ id = "ghost", menu = "Ghost", unit = "npc_dota_neutral_ghost", lvl = 3, ancient = false, icon = "panorama/images/spellicons/ghost_frost_attack_png.vtex_c", def_on = true },
		{ id = "troll_priest", menu = "Hill Troll Priest", unit = "npc_dota_neutral_forest_troll_high_priest", lvl = 2, ancient = false, icon = "panorama/images/spellicons/forest_troll_high_priest_heal_png.vtex_c", def_on = true },
		{ id = "kobold_foreman", menu = "Kobold Foreman", unit = "npc_dota_neutral_kobold_taskmaster", lvl = 2, ancient = false, icon = "panorama/images/spellicons/kobold_taskmaster_speed_aura_png.vtex_c", def_on = true },
		{ id = "satyr_mindstealer", menu = "Satyr Mindstealer", unit = "npc_dota_neutral_satyr_soulstealer", lvl = 4, ancient = false, icon = "panorama/images/spellicons/satyr_soulstealer_mana_burn_png.vtex_c", def_on = false },
		{ id = "warpine", menu = "Warpine Raider", unit = "npc_dota_neutral_warpine_raider", lvl = 5, ancient = false, icon = "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c", def_on = true },
		{ id = "prowler_shaman", menu = "Ancient Prowler Shaman", unit = "npc_dota_neutral_prowler_shaman", lvl = 6, ancient = true, icon = "panorama/images/spellicons/spawnlord_master_stomp_png.vtex_c", def_on = true },
		{ id = "thunderhide", menu = "Ancient Thunderhide", unit = "npc_dota_neutral_big_thunder_lizard", lvl = 6, ancient = true, icon = "panorama/images/spellicons/big_thunder_lizard_frenzy_png.vtex_c", def_on = true },
		{ id = "black_dragon", menu = "Ancient Black Dragon", unit = "npc_dota_neutral_black_dragon", lvl = 6, ancient = true, icon = "panorama/images/spellicons/black_dragon_fireball_png.vtex_c", def_on = true },
		{ id = "granite_golem", menu = "Ancient Granite Golem", unit = "npc_dota_neutral_granite_golem", lvl = 6, ancient = true, icon = "panorama/images/spellicons/granite_golem_hp_aura_png.vtex_c", def_on = true },
		{ id = "ancient_frog", menu = "Ancient Frog", unit = "npc_dota_neutral_ancient_frog", lvl = 5, ancient = false, icon = "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", def_on = true },
	},

	EXTRA_CREEP_INFO = {
		npc_dota_neutral_mud_golem_split = { short = "Shard Golem", lvl = 2, ancient = false },
		npc_dota_neutral_ogre_mauler = { short = "Ogre Bruiser", lvl = 2, ancient = false },
		npc_dota_neutral_harpy_scout = { short = "Harpy Scout", lvl = 2, ancient = false },
		npc_dota_neutral_kobold_tunneler = { short = "Kobold", lvl = 1, ancient = false },
		npc_dota_neutral_giant_wolf = { short = "Giant Wolf", lvl = 3, ancient = false },
		npc_dota_neutral_polar_furbolg_champion = { short = "Hellbear", lvl = 4, ancient = false },
		npc_dota_neutral_odobenus_frostmage = { short = "Frostmage", lvl = 5, ancient = false },
		npc_dota_neutral_fel_beast = { short = "Fel Beast", lvl = 2, ancient = false },
		npc_dota_neutral_wildkin = { short = "Wildwing", lvl = 1, ancient = false },
		npc_dota_neutral_grown_frog = { short = "Grown Frog", lvl = 4, ancient = false },
		npc_dota_neutral_froglet = { short = "Froglet", lvl = 4, ancient = false },
		npc_dota_neutral_ancient_frog_mage = { short = "Frog Mage", lvl = 5, ancient = false },
		npc_dota_neutral_grown_frog_mage = { short = "Frog Mage", lvl = 4, ancient = false },
		npc_dota_neutral_froglet_mage = { short = "Frog Mage", lvl = 4, ancient = false },
		npc_dota_neutral_prowler_acolyte = { short = "Prowler", lvl = 3, ancient = true },
		npc_dota_neutral_small_thunder_lizard = { short = "Thunder", lvl = 5, ancient = true },
		npc_dota_neutral_black_drake = { short = "Drake", lvl = 3, ancient = true },
		npc_dota_neutral_frostbitten_golem = { short = "Frost Golem", lvl = 5, ancient = true },
		npc_dota_neutral_rock_golem = { short = "Rock Golem", lvl = 5, ancient = true },
		npc_dota_neutral_ice_shaman = { short = "Ice Shaman", lvl = 6, ancient = true },
		npc_dota_neutral_ogre_seal = { short = "Ogre Seal", lvl = 6, ancient = true },
		npc_dota_chen_zealot = { short = "Zealot", lvl = 1, ancient = false },
		npc_dota_dark_troll_warlord_skeleton_warrior = { short = "Skeleton", lvl = 1, ancient = false },
	},

	-- Verified Item Catalog (items.json & neutral_items.json)
	ITEMS = {
		-- Offensive & Control
		hex = { menu = "Hex", names = { "item_sheepstick" }, target = "enemy", range = 800, delay = 0.02, icon = "panorama/images/items/sheepstick_png.vtex_c" },
		gleipnir = { menu = "Gleipnir", names = { "item_gungir" }, target = "point", range = 1100, aoe_edge = 240, delay = 0.20, icon = "panorama/images/items/gungir_png.vtex_c" },
		atos = { menu = "Rod of Atos", names = { "item_rod_of_atos" }, target = "enemy", range = 1100, delay = 0.20, icon = "panorama/images/items/rod_of_atos_png.vtex_c" },
		bloodthorn = { menu = "Bloodthorn", names = { "item_bloodthorn" }, target = "enemy", range = 900, delay = 0.02, icon = "panorama/images/items/bloodthorn_png.vtex_c" },
		orchid = { menu = "Orchid", names = { "item_orchid" }, target = "enemy", range = 900, delay = 0.02, icon = "panorama/images/items/orchid_png.vtex_c" },
		nullifier = { menu = "Nullifier", names = { "item_nullifier" }, target = "enemy", range = 900, delay = 0.15, pierce = true, icon = "panorama/images/items/nullifier_png.vtex_c" },
		diffusal = { menu = "Diffusal Blade", names = { "item_diffusal_blade" }, target = "enemy", range = 600, delay = 0.02, icon = "panorama/images/items/diffusal_blade_png.vtex_c" },
		disperser = { menu = "Disperser", names = { "item_disperser" }, target = "enemy", range = 600, delay = 0.02, icon = "panorama/images/items/disperser_png.vtex_c" },
		halberd = { menu = "Heaven's Halberd", names = { "item_heavens_halberd" }, target = "enemy", range = 500, delay = 0.02, icon = "panorama/images/items/heavens_halberd_png.vtex_c" },
		ethereal = { menu = "Ethereal Blade", names = { "item_ethereal_blade" }, target = "enemy", range = 800, delay = 0.12, icon = "panorama/images/items/ethereal_blade_png.vtex_c" },
		vessel = { menu = "Spirit Vessel", names = { "item_spirit_vessel" }, target = "enemy", range = 750, delay = 0.02, icon = "panorama/images/items/spirit_vessel_png.vtex_c" },
		urn = { menu = "Urn of Shadows", names = { "item_urn_of_shadows" }, target = "enemy", range = 750, delay = 0.02, icon = "panorama/images/items/urn_of_shadows_png.vtex_c" },
		veil = { menu = "Veil of Discord", names = { "item_veil_of_discord" }, target = "none", range = 900, delay = 0.02, icon = "panorama/images/items/veil_of_discord_png.vtex_c" },
		shiva = { menu = "Shiva's Guard", names = { "item_shivas_guard" }, target = "none", range = 840, delay = 0.02, ignore_channel = true, icon = "panorama/images/items/shivas_guard_png.vtex_c" },
		eul = { menu = "Eul's Scepter", names = { "item_cyclone" }, target = "enemy", range = 550, delay = 0.02, icon = "panorama/images/items/cyclone_png.vtex_c" },
		wind_waker = { menu = "Wind Waker", names = { "item_wind_waker" }, target = "enemy", range = 550, delay = 0.02, icon = "panorama/images/items/wind_waker_png.vtex_c" },
		refresher = { menu = "Refresher Orb", names = { "item_refresher", "item_refresher_shard" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/refresher_png.vtex_c" },
		blood_grenade = { menu = "Blood Grenade", names = { "item_blood_grenade" }, target = "point", range = 900, aoe_edge = 240, delay = 0.10, icon = "panorama/images/items/blood_grenade_png.vtex_c" },

		-- Support, Auras & Saves
		greaves = { menu = "Guardian Greaves", names = { "item_guardian_greaves" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/guardian_greaves_png.vtex_c" },
		mekansm = { menu = "Mekansm", names = { "item_mekansm" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/mekansm_png.vtex_c" },
		bearing = { menu = "Boots of Bearing", names = { "item_boots_of_bearing" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/boots_of_bearing_png.vtex_c" },
		drums = { menu = "Drum of Endurance", names = { "item_ancient_janggo" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/ancient_janggo_png.vtex_c" },
		pipe = { menu = "Pipe of Insight", names = { "item_pipe" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/pipe_png.vtex_c" },
		crimson = { menu = "Crimson Guard", names = { "item_crimson_guard" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/crimson_guard_png.vtex_c" },
		solar = { menu = "Solar Crest", names = { "item_solar_crest" }, target = "ally", range = 1000, delay = 0.02, icon = "panorama/images/items/solar_crest_png.vtex_c" },
		pavise = { menu = "Pavise", names = { "item_pavise" }, target = "ally", range = 1000, delay = 0.02, icon = "panorama/images/items/pavise_png.vtex_c" },
		glimmer = { menu = "Glimmer Cape", names = { "item_glimmer_cape" }, target = "ally", range = 600, delay = 0.02, icon = "panorama/images/items/glimmer_cape_png.vtex_c" },
		lotus = { menu = "Lotus Orb", names = { "item_lotus_orb" }, target = "ally", range = 900, delay = 0.02, icon = "panorama/images/items/lotus_orb_png.vtex_c" },
		force_staff = { menu = "Force Staff", names = { "item_force_staff" }, target = "ally", range = 550, delay = 0.02, icon = "panorama/images/items/force_staff_png.vtex_c" },
		hurricane_pike = { menu = "Hurricane Pike", names = { "item_hurricane_pike" }, target = "ally", range = 650, delay = 0.02, icon = "panorama/images/items/hurricane_pike_png.vtex_c" },
		holy_locket = { menu = "Holy Locket", names = { "item_holy_locket" }, target = "ally", range = 600, delay = 0.02, icon = "panorama/images/items/holy_locket_png.vtex_c" },
		arcane_boots = { menu = "Arcane Boots", names = { "item_arcane_boots" }, target = "none", range = 1200, delay = 0.02, icon = "panorama/images/items/arcane_boots_png.vtex_c" },
		ghost = { menu = "Ghost Scepter", names = { "item_ghost" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/ghost_png.vtex_c" },
		bkb = { menu = "Black King Bar", names = { "item_black_king_bar" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/black_king_bar_png.vtex_c" },
		dominator = { menu = "Helm of the Dominator", names = { "item_helm_of_the_overlord", "item_helm_of_the_dominator" }, target = "unit", range = 700, delay = 0.02, icon = "panorama/images/items/helm_of_the_dominator_png.vtex_c" },
		blink = { menu = "Blink Dagger", names = { "item_overwhelming_blink", "item_arcane_blink", "item_swift_blink", "item_blink" }, target = "point", range = 1200, delay = 0.02, icon = "panorama/images/items/blink_png.vtex_c" },

		-- Neutrals
		fallen_sky = { menu = "Fallen Sky", names = { "item_fallen_sky" }, target = "point", range = 1200, aoe_edge = 260, delay = 1.00, neutral = true, icon = "panorama/images/items/fallen_sky_png.vtex_c" },
		jidi_pollen_bag = { menu = "Jidi Pollen Bag", names = { "item_jidi_pollen_bag" }, target = "none", range = 850, delay = 0.02, neutral = true, icon = "panorama/images/items/jidi_pollen_bag_png.vtex_c" },
		crippling_crossbow = { menu = "Crippling Crossbow", names = { "item_crippling_crossbow" }, target = "enemy", range = 700, delay = 0.15, neutral = true, icon = "panorama/images/items/crippling_crossbow_png.vtex_c" },
		brick = { menu = "Brick", names = { "item_brick" }, target = "enemy", range = 600, delay = 0.15, neutral = true, icon = "panorama/images/items/brick_png.vtex_c" },
		heavy_blade = { menu = "Heavy Blade", names = { "item_heavy_blade" }, target = "point", range = 700, aoe_edge = 200, delay = 0.15, neutral = true, icon = "panorama/images/items/heavy_blade_png.vtex_c" },
		demonicon = { menu = "Book of the Dead", names = { "item_demonicon" }, target = "none", range = 900, delay = 0.02, neutral = true, icon = "panorama/images/items/demonicon_png.vtex_c" },
		riftshadow_prism = { menu = "Riftshadow Prism", names = { "item_riftshadow_prism" }, target = "none", range = 900, delay = 0.02, neutral = true, icon = "panorama/images/items/riftshadow_prism_png.vtex_c" },
		kobold_cup = { menu = "Kobold Cup", names = { "item_kobold_cup" }, target = "none", range = 1000, delay = 0.02, neutral = true, icon = "panorama/images/items/kobold_cup_png.vtex_c" },
		minotaur_horn = { menu = "Minotaur Horn", names = { "item_minotaur_horn" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/minotaur_horn_png.vtex_c" },
		psychic_headband = { menu = "Psychic Headband", names = { "item_psychic_headband" }, target = "enemy", range = 650, delay = 0.02, neutral = true, icon = "panorama/images/items/psychic_headband_png.vtex_c" },
		idol_of_screeauk = { menu = "Idol of Scree'Auk", names = { "item_idol_of_screeauk" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/idol_of_screeauk_png.vtex_c" },
		ash_legion_shield = { menu = "Ash Legion Shield", names = { "item_ash_legion_shield" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/ash_legion_shield_png.vtex_c" },
		metamorphic_mandible = { menu = "Metamorphic Mandible", names = { "item_metamorphic_mandible" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/metamorphic_mandible_png.vtex_c" },
		seeds_of_serenity = { menu = "Seeds of Serenity", names = { "item_seeds_of_serenity" }, target = "point", range = 350, delay = 0.02, neutral = true, icon = "panorama/images/items/seeds_of_serenity_png.vtex_c" },
		polliwog_charm = { menu = "Polliwog Charm", names = { "item_polliwog_charm" }, target = "self", range = 1000, delay = 0.02, neutral = true, icon = "panorama/images/items/polliwog_charm_png.vtex_c" },
		mana_draught = { menu = "Mana Draught", names = { "item_mana_draught" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/mana_draught_png.vtex_c" },
		flicker = { menu = "Flicker", names = { "item_flicker" }, target = "none", range = 0, delay = 0.02, neutral = true, icon = "panorama/images/items/flicker_png.vtex_c" },
	},

	OFF_ORDER = {
		"hex", "gleipnir", "atos", "bloodthorn", "orchid", "nullifier", "diffusal", "disperser",
		"halberd", "ethereal", "vessel", "urn", "veil", "shiva", "eul", "wind_waker", "refresher", "blood_grenade",
	},
	SUPPORT_ORDER = {
		"greaves", "mekansm", "bearing", "drums", "pipe", "crimson", "solar", "pavise",
		"glimmer", "lotus", "force_staff", "hurricane_pike", "holy_locket", "arcane_boots", "ghost", "bkb",
	},
	NEUTRAL_OFF_ORDER = { "jidi_pollen_bag", "crippling_crossbow", "brick", "heavy_blade", "demonicon", "riftshadow_prism", "kobold_cup", "fallen_sky" },
	NEUTRAL_DEF_ORDER = { "minotaur_horn", "psychic_headband", "idol_of_screeauk", "ash_legion_shield", "metamorphic_mandible", "seeds_of_serenity", "polliwog_charm", "mana_draught", "flicker" },
	ESCAPE_ITEMS_ORDER = {
		"blink", "flicker", "wind_waker", "eul", "force_staff", "hurricane_pike", "glimmer",
		"ghost", "lotus", "solar", "pavise", "bearing", "drums", "greaves", "mekansm",
		"bkb", "minotaur_horn", "idol_of_screeauk", "psychic_headband", "disperser",
	},
	LINK_ORDER = {
		"force_staff", "hurricane_pike", "atos", "eul", "wind_waker", "nullifier",
		"diffusal", "disperser", "halberd", "orchid", "bloodthorn", "ethereal", "hex",
	},

	INSTANT_SELF_ITEMS = {
		greaves = true,
		mekansm = true,
		bearing = true,
		drums = true,
		pipe = true,
		crimson = true,
		arcane_boots = true,
		ghost = true,
		bkb = true,
		shiva = true,
		veil = true,
		refresher = true,
		jidi_pollen_bag = true,
		demonicon = true,
		riftshadow_prism = true,
		kobold_cup = true,
		minotaur_horn = true,
		idol_of_screeauk = true,
		ash_legion_shield = true,
		metamorphic_mandible = true,
		mana_draught = true,
		flicker = true,
	},

	CYCLONE_MODS = {
		modifier_invoker_tornado = true,
		modifier_invoker_tornado_cyclone = true,
		modifier_eul_cyclone = true,
		modifier_wind_waker = true,
		modifier_windwaker = true,
		modifier_windwaker_cyclone = true,
		modifier_eul_wind_waker_thinker = true,
		modifier_brewmaster_storm_cyclone = true,
	},

	REFLECT_MODS = {
		modifier_item_lotus_orb_active = true,
		modifier_antimage_counterspell = true,
		modifier_item_mirror_shield_delay = true,
	},

	NO_KS_MODS = {
		modifier_dazzle_shallow_grave = true,
		modifier_oracle_false_promise_timer = true,
		modifier_abaddon_borrowed_time = true,
		modifier_skeleton_king_reincarnation_scepter_active = true,
		modifier_troll_warlord_battle_trance = true,
		modifier_item_aeon_disk_buff = true,
		modifier_winter_wyvern_winters_curse = true,
		modifier_winter_wyvern_winters_curse_aura = true,
	},

	DMG_REDUCE_MODS = {
		modifier_ursa_enrage = true,
		modifier_nyx_assassin_burrow = true,
		modifier_medusa_mana_shield = true,
	},

	DOT_DANGER_MODS = {
		modifier_item_spirit_vessel_damage = 38,
		modifier_item_urn_damage = 24,
		modifier_venomancer_venomous_gale = 30,
		modifier_venomancer_poison_nova = 60,
		modifier_queenofpain_shadow_strike = 28,
		modifier_doom_bringer_doom = 55,
		modifier_viper_viper_strike = 55,
		modifier_huskar_burning_spear_debuff = 20,
		modifier_jakiro_liquid_fire_burn = 22,
		modifier_ancient_apparition_cold_feet = 45,
	},

	ALLY_PURGE_DEBUFFS = {
		modifier_item_spirit_vessel_damage = true,
		modifier_item_urn_damage = true,
		modifier_venomancer_venomous_gale = true,
		modifier_queenofpain_shadow_strike = true,
		modifier_crystal_maiden_frostbite = true,
		modifier_rod_of_atos_debuff = true,
		modifier_item_gungir_debuff = true,
		modifier_treant_overgrowth = true,
		modifier_skywrath_mage_concussive_shot_slow = true,
		modifier_orchid_malevolence_debuff = true,
		modifier_bloodthorn_debuff = true,
		modifier_silence = true,
	},

	TP_CHANNEL_ABILITIES = {
		item_tpscroll = true,
		item_travel_boots = true,
		item_travel_boots_2 = true,
		tinker_keen_teleport = true,
		furion_teleportation = true,
	},

	IMMUNE_STATE_MAP = {
		[Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE] = true,
		[Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE] = true,
	},

	LINKEN_PROJ_SPEED = {
		atos = 1500,
		nullifier = 1100,
		ethereal = 1275,
	},

	FOUNTAIN_RADIANT = Vector(-7150, -6650, 384),
	FOUNTAIN_DIRE = Vector(7000, 6500, 384),

	LANE_GOALS_DIRE = {
		top = Vector(-6200, 5600, 128),
		mid = Vector(-400, -400, 128),
		bot = Vector(5800, -6000, 128),
		core = Vector(-5800, -5400, 256),
	},
	LANE_GOALS_RADIANT = {
		top = Vector(-6200, 5600, 128),
		mid = Vector(400, 400, 128),
		bot = Vector(5800, -6000, 128),
		core = Vector(5800, 5400, 256),
	},
}

K.ITEM_BY_MENU = {}
for id, def in pairs(K.ITEMS) do
	K.ITEM_BY_MENU[def.menu] = id
end

K.PERSUADE_BY_MENU = {}
K.PERSUADE_BY_UNIT = {}
for idx, rec in ipairs(K.PERSUADE_CATALOG) do
	K.PERSUADE_BY_MENU[rec.menu] = rec
	K.PERSUADE_BY_UNIT[rec.unit] = { rec = rec, default_rank = idx }
end

K.HUD_ITEM_MAP = {}
for _, id in ipairs(K.OFF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "off" }
	end
end
for _, id in ipairs(K.SUPPORT_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "sup" }
	end
end
for _, nm in ipairs(K.ITEMS.blink.names) do
	K.HUD_ITEM_MAP[nm] = { id = "blink", def = K.ITEMS.blink, kind = "blink" }
end
for _, id in ipairs(K.NEUTRAL_OFF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "neu_off" }
	end
end
for _, id in ipairs(K.NEUTRAL_DEF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "neu_def" }
	end
end

-- ============================================================================
-- Menu Setup (Heroes -> Hero List -> Chen Pro)
-- ============================================================================
local ui = {}

do
	local tab = UI.Create("Heroes", "Hero List", "Chen Pro")
	tab:Image(K.HERO_ICON)

	-- 1. Main Settings
	local p_main = tab:Create("Main Settings")
	local g_combo = p_main:Create("chp_group_combo", Enum.GroupSide.Left)
	local g_creeps = p_main:Create("chp_group_creeps", Enum.GroupSide.Left)
	local g_items = p_main:Create("chp_group_items", Enum.GroupSide.Right)
	local g_neutrals = p_main:Create("chp_group_neutrals", Enum.GroupSide.Right)
	local g_upd = p_main:Create("chp_group_update", Enum.GroupSide.Right)

	ui.enable = g_combo:Switch("chp_enable", true, "\u{f011}")
	ui.enable:ToolTip("chp_enable_tip")
	local g_core = ui.enable:Gear("chp_gear_core")
	ui.debug = g_core:Switch("chp_debug", false, "\u{f188}")
	ui.debug:ToolTip("chp_debug_tip")
	ui.manual_pause = g_core:Slider("chp_manual_pause", 0.0, 5.0, 0.8, "%.1f s")
	ui.manual_pause:Icon("\u{f017}")
	ui.manual_pause:ToolTip("chp_manual_pause_tip")
	ui.fog_combo_time = g_core:Slider("chp_fog_combo_time", 0.0, 2.5, 1.2, "%.1f s")
	ui.fog_combo_time:Icon("\u{f06e}")
	ui.fog_combo_time:ToolTip("chp_fog_combo_time_tip")
	ui.protect_scepter_ult = g_core:Switch("chp_protect_scepter_ult", true, K.SPELLS.hand_of_god.icon)
	ui.protect_scepter_ult:ToolTip("chp_protect_scepter_ult_tip")
	ui.shield_smart = g_core:Switch("chp_shield_smart", true, "\u{f3ed}")
	ui.shield_smart:ToolTip("chp_shield_smart_tip")
	ui.umbrella_synergy = g_core:Switch("chp_umbrella_synergy", true, "\u{f0e8}")
	ui.umbrella_synergy:ToolTip("chp_umbrella_synergy_tip")

	ui.combo_key = g_combo:Bind("chp_combo_key", Enum.ButtonCode.KEY_MOUSE5, "\u{f11c}")
	ui.combo_key:ToolTip("chp_combo_key_tip")
	ui.combo_key:Properties(L("chp_bind_combo"))
	local g_combo_cfg = ui.combo_key:Gear("chp_gear_combo")
	ui.combo_penitence_first = g_combo_cfg:Switch("chp_combo_penitence_first", true, K.SPELLS.penitence.icon)
	ui.combo_penitence_first:ToolTip("chp_combo_penitence_first_tip")
	ui.combo_divine_favor_self = g_combo_cfg:Switch("chp_combo_divine_favor_self", true, K.SPELLS.divine_favor.icon)
	ui.combo_divine_favor_self:ToolTip("chp_combo_divine_favor_self_tip")
	ui.combo_zealot = g_combo_cfg:Switch("chp_combo_zealot", true, K.SPELLS.zealot.icon)
	ui.combo_zealot:ToolTip("chp_combo_zealot_tip")
	ui.combo_creep_focus = g_combo_cfg:Switch("chp_combo_creep_focus", true, "\u{f0c0}")
	ui.combo_creep_focus:ToolTip("chp_combo_creep_focus_tip")
	ui.combo_bodyblock = g_combo_cfg:Switch("chp_combo_bodyblock", true, "\u{f70c}")
	ui.combo_bodyblock:ToolTip("chp_combo_bodyblock_tip")

	ui.harass_key = g_combo:Bind("chp_harass_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.penitence.icon)
	ui.harass_key:ToolTip("chp_harass_key_tip")
	ui.harass_key:Properties(L("chp_bind_harass"))

	ui.wave_push_key = g_combo:Bind("chp_wave_push_key", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
	ui.wave_push_key:ToolTip("chp_wave_push_key_tip")
	ui.wave_push_key:Properties(L("chp_bind_push"))

	ui.combo_abilities = g_combo:MultiSelect("chp_combo_abilities", {
		{ K.SPELLS.penitence.menu, K.SPELLS.penitence.icon, true },
		{ K.SPELLS.divine_favor.menu, K.SPELLS.divine_favor.icon, true },
		{ K.SPELLS.zealot.menu, K.SPELLS.zealot.icon, true },
		{ K.SPELLS.martyrdom.menu, K.SPELLS.martyrdom.icon, true },
	}, true)
	ui.combo_abilities:Icon("\u{f0d0}")
	ui.combo_abilities:ToolTip("chp_combo_abilities_tip")

	-- Creep Micro & Abuses Group (Left bottom)
	ui.creep_chain_cc = g_creeps:Switch("chp_creep_chain_cc", true, "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c")
	ui.creep_chain_cc:ToolTip("chp_creep_chain_cc_tip")
	ui.creep_chain_gap = g_creeps:Slider("chp_creep_chain_gap", 0.00, 0.45, 0.15, "%.2f s")
	ui.creep_chain_gap:Icon("\u{f017}")
	ui.creep_chain_gap:ToolTip("chp_creep_chain_gap_tip")
	ui.creep_auto_buffs = g_creeps:Switch("chp_creep_auto_buffs", true, "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c")
	ui.creep_auto_buffs:ToolTip("chp_creep_auto_buffs_tip")
	ui.creep_harpy_vision = g_creeps:Switch("chp_creep_harpy_vision", true, "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c")
	ui.creep_harpy_vision:ToolTip("chp_creep_harpy_vision_tip")
	ui.creep_satyr_purge = g_creeps:Switch("chp_creep_satyr_purge", true, "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c")
	ui.creep_satyr_purge:ToolTip("chp_creep_satyr_purge_tip")
	ui.creep_wildwing_hurricane = g_creeps:Switch("chp_creep_wildwing_hurricane", true, "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c")
	ui.creep_wildwing_hurricane:ToolTip("chp_creep_wildwing_hurricane_tip")
	ui.auto_persuade = g_creeps:Switch("chp_auto_persuade", true, K.SPELLS.persuasion.icon)
	ui.auto_persuade:ToolTip("chp_auto_persuade_tip")
	ui.persuade_key = g_creeps:Bind("chp_persuade_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.persuasion.icon)
	ui.persuade_key:ToolTip("chp_persuade_key_tip")
	ui.persuade_key:Properties(L("chp_bind_persuade"))
	ui.auto_creep_recall = g_creeps:Switch("chp_auto_creep_recall", true, "\u{f3ed}")
	ui.auto_creep_recall:ToolTip("chp_auto_creep_recall_tip")
	ui.auto_stack = g_creeps:Switch("chp_auto_stack", false, "\u{f017}")
	ui.auto_stack:ToolTip("chp_auto_stack_tip")
	ui.stack_key = g_creeps:Bind("chp_stack_key", Enum.ButtonCode.KEY_NONE, "\u{f017}")
	ui.stack_key:ToolTip("chp_stack_key_tip")
	ui.stack_key:Properties(L("chp_bind_stack"))

	-- Items Group (Right Top)
	ui.items_enable = g_items:Switch("chp_items_enable", true, "\u{f1de}")
	ui.items_enable:ToolTip("chp_items_enable_tip")
	local g_cond = ui.items_enable:Gear("chp_gear_items")
	ui.support_heal_hp = g_cond:Slider("chp_support_heal_hp", 25, 90, 68, "%d%%")
	ui.support_heal_hp:Icon("\u{f004}")
	ui.support_heal_hp:ToolTip("chp_support_heal_hp_tip")
	ui.pipe_crimson_enemies = g_cond:Slider("chp_pipe_crimson_enemies", 1, 5, 2, "%d")
	ui.pipe_crimson_enemies:Icon("\u{f0c0}")
	ui.pipe_crimson_enemies:ToolTip("chp_pipe_crimson_enemies_tip")
	ui.solar_pavise_hp = g_cond:Slider("chp_solar_pavise_hp", 20, 90, 65, "%d%%")
	ui.solar_pavise_hp:Icon("\u{f3ed}")
	ui.solar_pavise_hp:ToolTip("chp_solar_pavise_hp_tip")
	ui.self_items_outside = g_cond:Switch("chp_self_items_outside", true, "\u{f3ed}")
	ui.self_items_outside:ToolTip("chp_self_items_outside_tip")
	ui.auto_wand_faerie = g_cond:Switch("chp_auto_wand_faerie", true, "panorama/images/items/magic_wand_png.vtex_c")
	ui.auto_wand_faerie:ToolTip("chp_auto_wand_faerie_tip")
	ui.wand_hp_pct = g_cond:Slider("chp_wand_hp_pct", 5, 55, 25, "%d%%")
	ui.wand_hp_pct:Icon("\u{f004}")
	ui.hex_no_overlap = g_cond:Switch("chp_hex_no_overlap", true, "\u{f017}")
	ui.hex_no_overlap:ToolTip("chp_hex_no_overlap_tip")
	ui.refresher_min_cd = g_cond:Slider("chp_refresher_min_cd", 1, 4, 2, "%d")
	ui.refresher_min_cd:Icon("\u{f021}")
	ui.refresher_min_cd:ToolTip("chp_refresher_min_cd_tip")

	local off_list = {}
	for _, id in ipairs(K.OFF_ORDER) do
		local d = K.ITEMS[id]
		off_list[#off_list + 1] = { d.menu, d.icon, id ~= "eul" and id ~= "wind_waker" and id ~= "ethereal" }
	end
	ui.items = g_items:MultiSelect("chp_off_items", off_list, false)
	ui.items:Icon("\u{f009}")
	ui.items:ToolTip("chp_off_items_tip")
	ui.items:DragAllowed(true)

	local sup_list = {}
	for _, id in ipairs(K.SUPPORT_ORDER) do
		local d = K.ITEMS[id]
		sup_list[#sup_list + 1] = { d.menu, d.icon, id ~= "bkb" and id ~= "ghost" }
	end
	ui.support_items = g_items:MultiSelect("chp_support_items", sup_list, false)
	ui.support_items:Icon("\u{f3ed}")
	ui.support_items:ToolTip("chp_support_items_tip")
	ui.support_items:DragAllowed(true)

	local link_list = {}
	for _, id in ipairs(K.LINK_ORDER) do
		local d = K.ITEMS[id]
		link_list[#link_list + 1] = { d.menu, d.icon, id ~= "hex" }
	end
	ui.linkens = g_items:MultiSelect("chp_linkens", link_list, false)
	ui.linkens:Image("panorama/images/items/sphere_png.vtex_c")
	ui.linkens:ToolTip("chp_linkens_tip")
	ui.linkens:DragAllowed(true)

	-- Neutrals Group
	ui.neutrals_enable = g_neutrals:Switch("chp_neutrals_enable", true, "\u{f005}")
	ui.neutrals_enable:ToolTip("chp_neutrals_enable_tip")
	local g_neu = ui.neutrals_enable:Gear("chp_gear_neutrals")
	ui.neutral_save_hp = g_neu:Slider("chp_neutral_save_hp", 10, 85, 45, "%d%%")
	ui.neutral_save_hp:Icon("\u{f004}")

	local noff_list = {}
	for _, id in ipairs(K.NEUTRAL_OFF_ORDER) do
		local d = K.ITEMS[id]
		noff_list[#noff_list + 1] = { d.menu, d.icon, id ~= "fallen_sky" }
	end
	ui.neutral_off = g_neutrals:MultiSelect("chp_neutral_off", noff_list, false)
	ui.neutral_off:Icon("\u{f0e7}")
	ui.neutral_off:DragAllowed(true)

	local ndef_list = {}
	for _, id in ipairs(K.NEUTRAL_DEF_ORDER) do
		local d = K.ITEMS[id]
		ndef_list[#ndef_list + 1] = { d.menu, d.icon, id ~= "flicker" }
	end
	ui.neutral_def = g_neutrals:MultiSelect("chp_neutral_def", ndef_list, false)
	ui.neutral_def:Icon("\u{f3ed}")
	ui.neutral_def:DragAllowed(true)

	-- Auto Update Group
	ui.upd_mode = g_upd:Combo("chp_upd_mode", { "chp_upd_m_ask", "chp_upd_m_auto", "chp_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("chp_upd_mode_tip")
	ui.upd_status = g_upd:Label("chp_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("chp_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("chp_upd_check_tip")
	ui.upd_changelog = g_upd:Button("chp_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("chp_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("chp_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("chp_upd_reload_tip")
	ui.upd_reload:Visible(false)

	-- 2. Abuses & Saves
	local p_abuses = tab:Create("Abuses & Saves")
	local g_hog = p_abuses:Create("chp_group_hog", Enum.GroupSide.Left)
	local g_sup = p_abuses:Create("chp_group_support", Enum.GroupSide.Left)
	local g_pers = p_abuses:Create("chp_group_persuasion", Enum.GroupSide.Right)
	local g_auto = p_abuses:Create("chp_group_auto", Enum.GroupSide.Right)

	ui.hog_enable = g_hog:Switch("chp_hog_enable", true, K.SPELLS.hand_of_god.icon)
	ui.hog_enable:ToolTip("chp_hog_enable_tip")
	ui.hog_hp_pct = g_hog:Slider("chp_hog_hp_pct", 10, 65, 28, "%d%%")
	ui.hog_hp_pct:Icon("\u{f004}")
	ui.hog_hp_pct:ToolTip("chp_hog_hp_pct_tip")
	ui.hog_self_hp_pct = g_hog:Slider("chp_hog_self_hp_pct", 10, 65, 26, "%d%%")
	ui.hog_self_hp_pct:Icon("\u{f004}")
	ui.hog_self_hp_pct:ToolTip("chp_hog_self_hp_pct_tip")
	ui.hog_proj_predict = g_hog:Switch("chp_hog_proj_predict", true, "\u{f0e7}")
	ui.hog_proj_predict:ToolTip("chp_hog_proj_predict_tip")
	ui.hog_min_allies = g_hog:Slider("chp_hog_min_allies", 2, 5, 3, "%d")
	ui.hog_min_allies:Icon("\u{f0c0}")
	ui.hog_min_allies:ToolTip("chp_hog_min_allies_tip")
	ui.hog_purge_debuffs = g_hog:Switch("chp_hog_purge_debuffs", true, "\u{f021}")
	ui.hog_purge_debuffs:ToolTip("chp_hog_purge_debuffs_tip")
	ui.hog_save_creeps = g_hog:Switch("chp_hog_save_creeps", false, K.SPELLS.persuasion.icon)
	ui.hog_save_creeps:ToolTip("chp_hog_save_creeps_tip")

	ui.df_auto_ally = g_sup:Switch("chp_df_auto_ally", true, K.SPELLS.divine_favor.icon)
	ui.df_auto_ally:ToolTip("chp_df_auto_ally_tip")
	ui.df_hp_pct = g_sup:Slider("chp_df_hp_pct", 25, 95, 65, "%d%%")
	ui.df_hp_pct:Icon("\u{f004}")
	ui.df_creep_boost = g_sup:Switch("chp_df_creep_boost", true, "\u{f0e7}")
	ui.df_creep_boost:ToolTip("chp_df_creep_boost_tip")
	ui.support_save_allies = g_sup:Switch("chp_support_save_allies", true, "\u{f3ed}")
	ui.support_save_allies:ToolTip("chp_support_save_allies_tip")

	ui.persuade_mode = g_pers:Combo("chp_persuade_mode", { "chp_pers_off", "chp_pers_prio_only", "chp_pers_fill_upg" }, 2)
	ui.persuade_mode:Image(K.SPELLS.persuasion.icon)
	ui.persuade_mode:ToolTip("chp_persuade_mode_tip")

	local pers_list = {}
	for _, rec in ipairs(K.PERSUADE_CATALOG) do
		pers_list[#pers_list + 1] = { rec.menu, rec.icon, rec.def_on }
	end
	ui.persuade_prio = g_pers:MultiSelect("chp_persuade_prio", pers_list, true)
	ui.persuade_prio:Icon("\u{f0c0}")
	ui.persuade_prio:ToolTip("chp_persuade_prio_tip")
	ui.persuade_prio:DragAllowed(true)

	ui.persuade_recall_hp = g_pers:Slider("chp_persuade_recall_hp", 10, 60, 25, "%d%%")
	ui.persuade_recall_hp:Icon("\u{f004}")
	ui.persuade_recall_hp:ToolTip("chp_persuade_recall_hp_tip")
	ui.stack_sec = g_pers:Slider("chp_stack_sec", 51.0, 55.5, 53.2, "%.1f s")
	ui.stack_sec:Icon("\u{f017}")
	ui.stack_sec:ToolTip("chp_stack_sec_tip")

	ui.auto_ks = g_auto:Switch("chp_auto_ks", true, "\u{f54c}")
	ui.auto_ks:ToolTip("chp_auto_ks_tip")
	ui.ks_tools = g_auto:MultiSelect("chp_ks_tools", {
		{ K.SPELLS.penitence.menu, K.SPELLS.penitence.icon, true },
		{ "Harpy Chain Lightning", "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", true },
		{ "Satyr Shockwave", "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ K.ITEMS.shiva.menu, K.ITEMS.shiva.icon, true },
		{ K.ITEMS.ethereal.menu, K.ITEMS.ethereal.icon, false },
	}, true)
	ui.ks_tools:Icon("\u{f0e7}")
	ui.ks_tools:DragAllowed(true)

	ui.auto_interrupt = g_auto:Switch("chp_auto_interrupt", true, "\u{f0e7}")
	ui.auto_interrupt:ToolTip("chp_auto_interrupt_tip")
	ui.interrupt_tp = g_auto:Switch("chp_interrupt_tp", true, "\u{f3c5}")
	ui.interrupt_channels = g_auto:Switch("chp_interrupt_channels", true, "\u{f05e}")
	ui.interrupt_tools = g_auto:MultiSelect("chp_interrupt_tools", {
		{ "Centaur War Stomp", "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", true },
		{ "Dark Troll Ensnare", "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ "Wildwing Hurricane", "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c", true },
		{ "Frog Stun", "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", true },
		{ K.ITEMS.hex.menu, K.ITEMS.hex.icon, true },
		{ K.ITEMS.eul.menu, K.ITEMS.eul.icon, true },
	}, true)
	ui.interrupt_tools:Icon("\u{f0d0}")
	ui.interrupt_tools:DragAllowed(true)

	-- 3. Panel Settings
	local p_panels = tab:Create("Panel Settings")
	local g_vis = p_panels:Create("chp_group_visuals", Enum.GroupSide.Left)

	ui.vis_enable = g_vis:Switch("chp_vis_enable", true, "\u{f06e}")
	ui.vis_enable:ToolTip("chp_vis_enable_tip")
	ui.vis_penitence_range = g_vis:Switch("chp_vis_penitence_range", true, K.SPELLS.penitence.icon)
	ui.vis_penitence_range:ToolTip("chp_vis_penitence_range_tip")
	ui.vis_creep_hud = g_vis:Switch("chp_vis_creep_hud", true, K.SPELLS.persuasion.icon)
	ui.vis_creep_hud:ToolTip("chp_vis_creep_hud_tip")
	ui.vis_hog_alert = g_vis:Switch("chp_vis_hog_alert", true, K.SPELLS.hand_of_god.icon)
	ui.vis_hog_alert:ToolTip("chp_vis_hog_alert_tip")
	ui.vis_stack_info = g_vis:Switch("chp_vis_stack_info", true, "\u{f017}")
	ui.vis_stack_info:ToolTip("chp_vis_stack_info_tip")
	ui.vis_killable = g_vis:Switch("chp_vis_killable", true, "\u{f54c}")
	ui.vis_killable:ToolTip("chp_vis_killable_tip")

	-- 4. Additional Settings
	local p_extra = tab:Create("Additional Settings")
	local g_tgt = p_extra:Create("chp_group_target", Enum.GroupSide.Left)
	local g_esc = p_extra:Create("chp_group_escape", Enum.GroupSide.Left)
	local g_hr = p_extra:Create("chp_group_hitrun", Enum.GroupSide.Right)
	local g_hud = p_extra:Create("chp_group_hud_ind", Enum.GroupSide.Right)

	ui.target_style = g_tgt:Combo("chp_target_style", { "chp_target_locked", "chp_target_free" }, 0)
	ui.target_style:Icon("\u{f05b}")
	ui.target_style:ToolTip("chp_target_style_tip")
	ui.target_radius = g_tgt:Slider("chp_target_radius", 500, 2200, 1400, "%d")
	ui.target_radius:Icon("\u{f1ce}")
	ui.target_radius:ToolTip("chp_target_radius_tip")

	ui.target_indicator = g_tgt:Switch("chp_target_indicator", true, "\u{f06e}")
	local g_tind = ui.target_indicator:Gear("chp_gear_target_ind")
	ui.target_ind_size = g_tind:Slider("chp_target_ind_size", 12, 44, 22, "%d")
	ui.target_ind_size:Icon("\u{f065}")
	ui.target_ind_alpha = g_tind:Slider("chp_target_ind_alpha", 25, 100, 100, "%d%%")
	ui.target_ind_alpha:Icon("\u{f042}")
	ui.target_ind_color = g_tind:ColorPicker("chp_target_ind_color", Color(110, 228, 175, 225), "\u{f53f}")

	ui.target_tracer = g_tgt:Switch("chp_target_tracer", true, "\u{f124}")
	ui.target_tracer:ToolTip("chp_target_tracer_tip")
	ui.target_works_on = g_tgt:MultiSelect("chp_target_works_on", {
		{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", false },
		{ "Clones", "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c", true },
		{ "Spirit Bear", "panorama/images/spellicons/lone_druid_spirit_bear_png.vtex_c", true },
	}, true)
	ui.target_works_on:Icon("\u{f0c0}")
	ui.target_works_on:ToolTip("chp_target_works_on_tip")
	ui.target_unsafe = g_tgt:Switch("chp_target_unsafe", false, "\u{f071}")
	ui.target_unsafe:ToolTip("chp_target_unsafe_tip")

	ui.escape_key = g_esc:Bind("chp_escape_key", Enum.ButtonCode.KEY_NONE, "\u{f70c}")
	ui.escape_key:ToolTip("chp_escape_key_tip")
	ui.escape_key:Properties(L("chp_bind_escape"))
	ui.escape_dir = g_esc:Combo("chp_escape_dir", { "chp_dir_fountain", "chp_dir_cursor", "chp_dir_away" }, 0)
	ui.escape_dir:Icon("\u{f124}")
	ui.escape_dir:ToolTip("chp_escape_dir_tip")

	local esc_list = {}
	for _, id in ipairs(K.ESCAPE_ITEMS_ORDER) do
		local d = K.ITEMS[id]
		esc_list[#esc_list + 1] = { d.menu, d.icon, true }
	end
	ui.escape_items = g_esc:MultiSelect("chp_escape_items", esc_list, false)
	ui.escape_items:Icon("\u{f3ed}")
	ui.escape_items:ToolTip("chp_escape_items_tip")
	ui.escape_items:DragAllowed(true)

	ui.hitrun = g_hr:Switch("chp_hitrun", true, "\u{f70c}")
	ui.hitrun:ToolTip("chp_hitrun_tip")
	ui.attack_in_combo = g_hr:Switch("chp_attack_in_combo", true, "\u{f0e7}")
	ui.attack_in_combo:ToolTip("chp_attack_in_combo_tip")
	ui.move_style = g_hr:Combo("chp_move_style", { "chp_move_enemy", "chp_move_cursor", "chp_move_none" }, 0)
	ui.move_style:Icon("\u{f4d7}")
	ui.move_style:ToolTip("chp_move_style_tip")
	ui.no_target_mode = g_hr:Combo("chp_no_target_mode", { "chp_no_target_move", "chp_no_target_idle" }, 0)
	ui.no_target_mode:Icon("\u{f245}")
	ui.no_target_mode:ToolTip("chp_no_target_mode_tip")
	ui.keep_distance = g_hr:Slider("chp_keep_distance", 0, 100, 65, "%d%%")
	ui.keep_distance:Icon("\u{f337}")
	ui.keep_distance:ToolTip("chp_keep_distance_tip")

	ui.inv_item_badges = g_hud:Switch("chp_inv_item_badges", true, "\u{f06e}")
	ui.inv_item_badges:ToolTip("chp_inv_item_badges_tip")
	ui.inv_hotkey_toggle = g_hud:Switch("chp_inv_hotkey_toggle", false, "\u{f11c}")
	ui.inv_hotkey_toggle:ToolTip("chp_inv_hotkey_toggle_tip")
	ui.inv_ctrl_toggle = g_hud:Switch("chp_inv_ctrl_toggle", false, "\u{f023}")
	ui.inv_ctrl_toggle:ToolTip("chp_inv_ctrl_toggle_tip")

	local function refresh_disabled()
		local on = ui.enable:Get()
		local items_on = on and ui.items_enable:Get()
		local neu_on = on and ui.neutrals_enable:Get()
		local hog_on = on and ui.hog_enable:Get()
		local df_on = on and ui.df_auto_ally:Get()
		local cc_on = on and ui.creep_chain_cc:Get()
		local pers_on = on and ui.auto_persuade:Get() and (ui.persuade_mode:Get() > 0)
		local ks_on = on and ui.auto_ks:Get()
		local int_on = on and ui.auto_interrupt:Get()
		local vis_on = on and ui.vis_enable:Get()
		local inv_on = on and ui.inv_item_badges:Get()
		local hr_on = on and ui.hitrun:Get()

		ui.debug:Disabled(not on)
		ui.manual_pause:Disabled(not on)
		ui.fog_combo_time:Disabled(not on)
		ui.protect_scepter_ult:Disabled(not on)
		ui.shield_smart:Disabled(not on)
		ui.umbrella_synergy:Disabled(not on)

		ui.combo_key:Disabled(not on)
		ui.combo_penitence_first:Disabled(not on)
		ui.combo_divine_favor_self:Disabled(not on)
		ui.combo_zealot:Disabled(not on)
		ui.combo_creep_focus:Disabled(not on)
		ui.combo_bodyblock:Disabled(not on)
		ui.harass_key:Disabled(not on)
		ui.wave_push_key:Disabled(not on)
		ui.combo_abilities:Disabled(not on)

		ui.creep_chain_cc:Disabled(not on)
		ui.creep_chain_gap:Disabled(not cc_on)
		ui.creep_auto_buffs:Disabled(not on)
		ui.creep_harpy_vision:Disabled(not on)
		ui.creep_satyr_purge:Disabled(not on)
		ui.creep_wildwing_hurricane:Disabled(not on)
		ui.auto_persuade:Disabled(not on)
		ui.persuade_key:Disabled(not on)
		ui.auto_creep_recall:Disabled(not on)
		ui.auto_stack:Disabled(not on)
		ui.stack_key:Disabled(not on)

		ui.items_enable:Disabled(not on)
		ui.support_heal_hp:Disabled(not items_on)
		ui.pipe_crimson_enemies:Disabled(not items_on)
		ui.solar_pavise_hp:Disabled(not items_on)
		ui.self_items_outside:Disabled(not items_on)
		ui.auto_wand_faerie:Disabled(not on)
		ui.wand_hp_pct:Disabled(not on or not ui.auto_wand_faerie:Get())
		ui.hex_no_overlap:Disabled(not items_on)
		ui.refresher_min_cd:Disabled(not items_on)
		ui.items:Disabled(not items_on)
		ui.support_items:Disabled(not items_on)
		ui.linkens:Disabled(not items_on)

		ui.neutrals_enable:Disabled(not on)
		ui.neutral_save_hp:Disabled(not neu_on)
		ui.neutral_off:Disabled(not neu_on)
		ui.neutral_def:Disabled(not neu_on)

		ui.hog_enable:Disabled(not on)
		ui.hog_hp_pct:Disabled(not hog_on)
		ui.hog_self_hp_pct:Disabled(not hog_on)
		ui.hog_proj_predict:Disabled(not hog_on)
		ui.hog_min_allies:Disabled(not hog_on)
		ui.hog_purge_debuffs:Disabled(not hog_on)
		ui.hog_save_creeps:Disabled(not hog_on)

		ui.df_auto_ally:Disabled(not on)
		ui.df_hp_pct:Disabled(not df_on)
		ui.df_creep_boost:Disabled(not on)
		ui.support_save_allies:Disabled(not items_on)

		ui.persuade_mode:Disabled(not on)
		ui.persuade_prio:Disabled(not on)
		ui.persuade_recall_hp:Disabled(not on or not ui.auto_creep_recall:Get())
		ui.stack_sec:Disabled(not on)

		ui.auto_ks:Disabled(not on)
		ui.ks_tools:Disabled(not ks_on)
		ui.auto_interrupt:Disabled(not on)
		ui.interrupt_tp:Disabled(not int_on)
		ui.interrupt_channels:Disabled(not int_on)
		ui.interrupt_tools:Disabled(not int_on)

		ui.vis_enable:Disabled(not on)
		ui.vis_penitence_range:Disabled(not vis_on)
		ui.vis_creep_hud:Disabled(not vis_on)
		ui.vis_hog_alert:Disabled(not vis_on)
		ui.vis_stack_info:Disabled(not vis_on)
		ui.vis_killable:Disabled(not vis_on)

		ui.target_style:Disabled(not on)
		ui.target_radius:Disabled(not on)
		ui.target_indicator:Disabled(not on)
		ui.target_tracer:Disabled(not on)
		local tgt_ind_on = on and ui.target_indicator:Get()
		local tgt_vis_on = on and (ui.target_indicator:Get() or ui.target_tracer:Get())
		ui.target_ind_size:Disabled(not tgt_ind_on)
		ui.target_ind_alpha:Disabled(not tgt_vis_on)
		ui.target_ind_color:Disabled(not tgt_vis_on)
		ui.target_works_on:Disabled(not on)
		ui.target_unsafe:Disabled(not on)

		ui.escape_key:Disabled(not on)
		ui.escape_dir:Disabled(not on)
		ui.escape_items:Disabled(not on)

		ui.hitrun:Disabled(not on)
		ui.attack_in_combo:Disabled(not on)
		ui.move_style:Disabled(not on)
		ui.no_target_mode:Disabled(not on)
		ui.keep_distance:Disabled(not hr_on)

		ui.inv_item_badges:Disabled(not on)
		ui.inv_hotkey_toggle:Disabled(not inv_on)
		ui.inv_ctrl_toggle:Disabled(not inv_on)
	end

	ui.refresh_disabled = refresh_disabled
	ui.enable:SetCallback(refresh_disabled)
	ui.items_enable:SetCallback(refresh_disabled)
	ui.auto_wand_faerie:SetCallback(refresh_disabled)
	ui.neutrals_enable:SetCallback(refresh_disabled)
	ui.hog_enable:SetCallback(refresh_disabled)
	ui.df_auto_ally:SetCallback(refresh_disabled)
	ui.creep_chain_cc:SetCallback(refresh_disabled)
	ui.auto_persuade:SetCallback(refresh_disabled)
	ui.persuade_mode:SetCallback(refresh_disabled)
	ui.auto_creep_recall:SetCallback(refresh_disabled)
	ui.auto_ks:SetCallback(refresh_disabled)
	ui.auto_interrupt:SetCallback(refresh_disabled)
	ui.vis_enable:SetCallback(refresh_disabled)
	ui.target_indicator:SetCallback(refresh_disabled)
	ui.target_tracer:SetCallback(refresh_disabled)
	ui.hitrun:SetCallback(refresh_disabled)
	ui.inv_item_badges:SetCallback(refresh_disabled)
	refresh_disabled()
end

-- ============================================================================
-- Runtime State & Render Cache
-- ============================================================================
local state = {
	enemies = {},
	allies = {},
	incoming_projs = {},
	locked_target = nil,
	preview_target = nil,
	was_in_combo = false,
	was_in_escape = false,
	last_game_time = nil,
	cached_extra_units = {},
	cached_extra_at = 0,
	pending_cast = nil,
	pending_linken = nil,
	item_cast_cd = {},
	last_manual_t = 0,
	last_auto_tick = -1,
	last_move_at = 0,
	last_move_pos = nil,
	last_attack_at = 0,
	last_atk_launch_at = 0,
	last_atk_target = nil,
	last_self_item_at = 0,
	last_support_save_at = 0,
	last_neutral_save_at = 0,
	last_wand_at = 0,
	grenade_target_cd = {},
	hex_flight = nil,
	eul_flight = nil,
	atos_flight = nil,
	-- Chen specific state
	my_creeps = {},
	my_creeps_at = -1,
	creep_order_cd = {},
	creep_spell_cd = {},
	pending_vec_hurricanes = {},
	target_cc_flight = {},
	last_hog_cast_at = 0,
	hog_alert = nil,
	last_df_cast_at = 0,
	last_persuade_at = 0,
	persuade_cd_until = {},
	camps_cache = nil,
	camps_loaded = false,
	stack_plan = nil,
	stack_creep = nil,
	stack_camp_pos = nil,
	stack_pull_pos = nil,
	stack_aggro_sent_min = -1,
	stack_pull_sent_min = -1,
	escape_invis_at = 0,
	killable_cache = {},
	killable_cache_at = 0,
	fountain_cache = nil,
	builtin_chen_widget = nil,
	builtin_chen_conflict = false,
	builtin_chen_checked_at = -1,
	dbg_cd = {},
	upd = {
		st = "idle",
		latest = nil,
		err = nil,
		remote_notes = nil,
		remote_history = nil,
		head_sha = nil,
		http_seq = 0,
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
		layout_cache = nil,
		pending_reload = false,
		force_reload = false,
		reload_at = nil,
		dup_reload_at = nil,
		dup_warn = nil,
		req_id = 0,
		busy_since = 0,
		checked_latest = false,
		auto_shown = nil,
		notified = nil,
		post_checked = false,
		first = true,
		start_clock = os.clock(),
		next_tick = 0,
		last_tick = 0,
		last_lang = nil,
		last_mode = nil,
	},
}

local R = {
	fonts_loaded = false,
	font_n = nil,
	font_b = nil,
	font_panel = nil,
	font_icon = nil,
	hero_img = nil,
	penitence_img = nil,
	persuasion_img = nil,
	df_img = nil,
	hog_img = nil,
	creep_imgs = {},
	minimap_rect = nil,
	minimap_rect_at = 0,
	minimap_rect_w = 0,
	text_sz_cache = {},
	text_sz_count = 0,
	ring_lut = {},
	theme = nil,
	theme_at = 0,
	inv_rects = {},
	inv_panels = {},
	inv_rects_at = 0,
	inv_rects_w = 0,
	lower_hud_panel = nil,
	inv_badge_cache = {},
	inv_badge_cache_at = -1,
	badge_hits = {},
	team_player_buf = {},
}

-- ============================================================================
-- Helpers: Math, Queue, Safety & Entity Resolution
-- ============================================================================
local H = {}

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dbg(msg)
	if ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function" then
		Log.Write("[chen_pro] " .. tostring(msg))
	end
end

function H.dbg_throttled(key, interval, msg)
	if not (ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function") then return end
	local t = H.now()
	if (t - (state.dbg_cd[key] or -999)) >= (interval or 0.5) then
		state.dbg_cd[key] = t
		Log.Write("[chen_pro] " .. tostring(msg))
	end
end

function H.now()
	if GameRules and type(GameRules.GetGameTime) == "function" then
		return GameRules.GetGameTime()
	end
	return os.clock()
end

function H.dota_time()
	if GameRules and type(GameRules.GetDOTATime) == "function" then
		local t = GameRules.GetDOTATime(false, false)
		if type(t) == "number" then return t end
	end
	return H.now()
end

function H.ping()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		return NetChannel.GetAvgLatency(Enum.Flow.FLOW_OUTGOING) or 0
	end
	return 0
end

function H.copy_vec(v)
	if not v then return nil end
	return Vector(v.x, v.y, v.z)
end

function H.dist2d(a, b)
	local dx = a.x - b.x
	local dy = a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.norm2d(x, y)
	local l = math.sqrt(x * x + y * y)
	if l < 0.0001 then return 0, 0, 0 end
	return x / l, y / l, l
end

function H.ground_z(x, y, fallback)
	if World and type(World.GetGroundZ) == "function" then
		return World.GetGroundZ(x, y)
	end
	return fallback or 128
end

function H.extend2d(from_pos, to_pos, dist, fallback_dir)
	local dx, dy, len = H.norm2d(to_pos.x - from_pos.x, to_pos.y - from_pos.y)
	if len < 0.001 then
		if fallback_dir then
			local fx, fy, fl = H.norm2d(fallback_dir.x or 0, fallback_dir.y or 0)
			if fl >= 0.001 then dx, dy = fx, fy else dx, dy = 1, 0 end
		else
			dx, dy = 1, 0
		end
	end
	local x = from_pos.x + dx * dist
	local y = from_pos.y + dy * dist
	return Vector(x, y, H.ground_z(x, y, from_pos.z))
end

function H.clamp_traversable(from_pos, to_pos)
	if not from_pos or not to_pos then return to_pos end
	if not GridNav or type(GridNav.IsTraversable) ~= "function" then return to_pos end
	if GridNav.IsTraversable(to_pos) then return to_pos end
	for frac = 0.85, 0.25, -0.20 do
		local cx = from_pos.x + (to_pos.x - from_pos.x) * frac
		local cy = from_pos.y + (to_pos.y - from_pos.y) * frac
		local pt = Vector(cx, cy, H.ground_z(cx, cy, from_pos.z))
		if GridNav.IsTraversable(pt) then
			return pt
		end
	end
	return to_pos
end

function H.find_traversable_near(from_pos, desired_pos, max_r)
	if not from_pos or not desired_pos then return desired_pos end
	if not GridNav or type(GridNav.IsTraversable) ~= "function" then return desired_pos end
	if GridNav.IsTraversable(desired_pos) then return desired_pos end
	local best, best_d = nil, math.huge
	local radii = { 75, 140 }
	local step = math.pi * 0.25
	for ri = 1, #radii do
		local rad = radii[ri]
		for ai = 0, 7 do
			local ang = ai * step
			local cx = desired_pos.x + math.cos(ang) * rad
			local cy = desired_pos.y + math.sin(ang) * rad
			local pt = Vector(cx, cy, H.ground_z(cx, cy, from_pos.z))
			if (not max_r or H.dist2d(from_pos, pt) <= max_r) and GridNav.IsTraversable(pt) then
				local d = H.dist2d(desired_pos, pt)
				if d < best_d then
					best_d = d
					best = pt
				end
			end
		end
		if best then return best end
	end
	return H.clamp_traversable(from_pos, desired_pos)
end

function H.is_ctrl_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function H.queue_len()
	if not Humanizer or type(Humanizer.GetOrderQueue) ~= "function" then return 0 end
	local q = Humanizer.GetOrderQueue()
	return type(q) == "table" and #q or 0
end

function H.humanizer_ready()
	if not ui.umbrella_synergy:Get() then return true end
	return H.queue_len() < 3
end

function H.can_issue_auto_order()
	if not H.humanizer_ready() then return false end
	if ui.umbrella_synergy:Get() and GlobalVars and type(GlobalVars.GetServerTick) == "function" then
		if GlobalVars.GetServerTick() == state.last_auto_tick then
			return false
		end
	end
	return true
end

function H.mark_auto_order_tick()
	if GlobalVars and type(GlobalVars.GetServerTick) == "function" then
		state.last_auto_tick = GlobalVars.GetServerTick()
	end
end

function H.same_entity(a, b)
	if not a or not b then return false end
	if a == b then return true end
	return Entity.IsEntity(a) and Entity.IsEntity(b) and Entity.GetIndex(a) == Entity.GetIndex(b)
end

function H.has_behavior(ent, flag)
	if not ent or not flag then return false end
	local ok, raw = pcall(Ability.GetBehavior, ent)
	if not ok or type(raw) ~= "number" then return false end
	if bit and type(bit.band) == "function" then
		local ok_b, res_b = pcall(bit.band, raw, flag)
		if ok_b and type(res_b) == "number" then return res_b ~= 0 end
	end
	local ok2, res = pcall(function() return (raw & flag) ~= 0 end)
	return ok2 and res == true
end

function H.is_order_for_me(me, data)
	if not me or not data then return false end
	if data.npc then
		return H.same_entity(data.npc, me)
	end
	if data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_HERO_ONLY then
		return true
	end
	if data.ability and Entity.IsAbility(data.ability) then
		local an = Ability.GetName(data.ability)
		if an and an ~= "" then
			local my_ab = NPC.GetAbility(me, an)
			if my_ab and H.same_entity(my_ab, data.ability) then return true end
			local my_it = NPC.GetItem(me, an, true)
			if my_it and H.same_entity(my_it, data.ability) then return true end
		end
	end
	if data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_SELECTED_UNITS then
		local pl = data.player or Players.GetLocal()
		local sel = pl and Player.GetSelectedUnits(pl) or nil
		if type(sel) == "table" then
			for i = 1, #sel do
				if H.same_entity(sel[i], me) then return true end
			end
		end
	end
	return false
end

function H.is_chen(hero)
	if not hero or not Entity.IsEntity(hero) then return false end
	return NPC.GetUnitName(hero) == K.HERO_NAME
end

function H.get_me()
	if not Engine.IsInGame() then return nil end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return nil end
	if not H.is_chen(me) then return nil end
	return me
end

function H.hp_pct(unit)
	local m = Entity.GetMaxHealth(unit)
	if not m or m <= 0 then return 100 end
	return (Entity.GetHealth(unit) / m) * 100
end

function H.mp_pct(unit)
	local m = NPC.GetMaxMana(unit)
	if not m or m <= 0 then return 100 end
	return (NPC.GetMana(unit) / m) * 100
end

function H.get_forward(unit)
	if not unit or not Entity.GetRotation then return nil end
	local rot = Entity.GetRotation(unit)
	if not rot then return nil end
	return rot:GetForward():Normalized()
end

function H.is_self_cycloned(me)
	return NPC.HasModifier(me, "modifier_eul_cyclone")
		or NPC.HasModifier(me, "modifier_windwaker")
		or NPC.HasModifier(me, "modifier_wind_waker")
		or NPC.HasModifier(me, "modifier_windwaker_cyclone")
end

function H.is_leashed(unit)
	if not unit then return false end
	local ms = Enum.ModifierState
	return ms.MODIFIER_STATE_TETHERED ~= nil and NPC.HasState(unit, ms.MODIFIER_STATE_TETHERED)
end

function H.is_rooted_or_leashed(unit)
	if not unit then return false end
	return NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_ROOTED) or H.is_leashed(unit)
end

function H.is_hard_disabled(unit, allow_out_of_game)
	if not unit then return true end
	local ms = Enum.ModifierState
	if NPC.IsStunned(unit)
		or NPC.HasState(unit, ms.MODIFIER_STATE_HEXED)
		or NPC.HasState(unit, ms.MODIFIER_STATE_NIGHTMARED) then
		return true
	end
	if (ms.MODIFIER_STATE_TAUNTED and NPC.HasState(unit, ms.MODIFIER_STATE_TAUNTED))
		or (ms.MODIFIER_STATE_FEARED and NPC.HasState(unit, ms.MODIFIER_STATE_FEARED))
		or (ms.MODIFIER_STATE_COMMAND_RESTRICTED and NPC.HasState(unit, ms.MODIFIER_STATE_COMMAND_RESTRICTED)) then
		return true
	end
	if (not allow_out_of_game) and NPC.HasState(unit, ms.MODIFIER_STATE_OUT_OF_GAME) then
		return true
	end
	return false
end

function H.has_any_mod(unit, set)
	local mods = NPC.GetModifiers(unit)
	if not mods then return false end
	for i = 1, #mods do
		local name = Modifier.GetName(mods[i])
		if name and set[name] then
			return true
		end
	end
	return false
end

function H.is_stealth_protected(me, now)
	if not me then return false end
	local inv_st = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
	local recent_esc_inv = ((now - (state.escape_invis_at or 0)) <= 0.55)
	if not inv_st and not recent_esc_inv then return false end
	return (not NPC.HasModifier(me, "modifier_item_dustofappearance"))
		and (not NPC.HasModifier(me, "modifier_truesight"))
		and (not NPC.HasModifier(me, "modifier_gem_active"))
end

function H.is_manual_paused(now)
	local pause = ui.manual_pause:Get() or 0
	if pause <= 0 then return false end
	return (now - state.last_manual_t) < pause
end

function H.get_fountain_pos(me)
	local my_team = Entity.GetTeamNum(me)
	local fc = state.fountain_cache
	if fc and fc.team == my_team and fc.pos then
		return fc.pos
	end
	local now = H.now()
	if not fc or fc.team ~= my_team or (now - (fc.at or 0)) >= 2.0 then
		local found = nil
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if u and Entity.IsAlive(u) and Entity.GetTeamNum(u) == my_team then
				local un = NPC.GetUnitName(u)
				if un and (un == "dota_fountain" or un:find("fountain", 1, true)) then
					local up = Entity.GetAbsOrigin(u)
					if up then
						found = H.copy_vec(up)
						break
					end
				end
			end
		end
		state.fountain_cache = { team = my_team, pos = found, at = now }
		if found then return found end
	end
	if my_team == Enum.TeamNum.TEAM_RADIANT then
		return K.FOUNTAIN_RADIANT
	end
	return K.FOUNTAIN_DIRE
end

-- ============================================================================
-- Chen Ability, Scepter, Talent & Damage Inspection
-- ============================================================================
function H.has_scepter(me)
	return (NPC.HasScepter and NPC.HasScepter(me))
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter")
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed")
		or (NPC.GetItem(me, "item_ultimate_scepter", true) ~= nil)
end

function H.has_shard(me)
	if NPC.HasShard and NPC.HasShard(me) then return true end
	return NPC.HasModifier(me, "modifier_item_aghanims_shard")
end

function H.has_hog_purge_talent(me)
	local tal = NPC.GetAbility(me, "special_bonus_unique_chen_12")
	if tal and (Ability.GetLevel(tal) or 0) > 0 then return true end
	local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
	return hog ~= nil and (Ability.GetLevelSpecialValueFor(hog, "does_purge") or 0) > 0
end

function H.has_hog_full_heal_talent(me)
	local tal = NPC.GetAbility(me, "special_bonus_unique_chen_2")
	if tal and (Ability.GetLevel(tal) or 0) > 0 then return true end
	local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
	return hog ~= nil and (Ability.GetLevelSpecialValueFor(hog, "full_heal_on_chen_and_creeps") or 0) > 0
end

function H.is_hog_channelling(me)
	if not me then return false end
	if NPC.IsChannellingAbility and NPC.IsChannellingAbility(me) then
		local ca = NPC.GetChannellingAbility and NPC.GetChannellingAbility(me) or nil
		if ca and Ability.GetName(ca) == K.SPELLS.hand_of_god.ability then
			return true
		end
	end
	if state.pending_cast and state.pending_cast.id == "hand_of_god" and H.now() < state.pending_cast.until_at then
		return true
	end
	return false
end

function H.get_persuasion_limits(me)
	local ab = NPC.GetAbility(me, K.SPELLS.persuasion.ability)
	if not ab or Ability.GetLevel(ab) <= 0 then
		return 0, 0, 0
	end
	local lvl = Ability.GetLevel(ab)
	local max_units = Ability.GetLevelSpecialValueFor(ab, "max_units") or lvl
	if max_units <= 0 then max_units = lvl end
	local level_req = Ability.GetLevelSpecialValueFor(ab, "level_req") or (lvl + 2)
	if level_req <= 0 then level_req = lvl + 2 end
	local max_ancients = 0
	if H.has_scepter(me) then
		local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
		local ulvl = hog and (Ability.GetLevel(hog) or 0) or 0
		if ulvl > 0 then
			max_ancients = Ability.GetLevelSpecialValueFor(ab, "ancient_creeps_scepter") or ulvl
			if max_ancients <= 0 then max_ancients = ulvl end
		end
	end
	return max_units, level_req, max_ancients
end

function H.get_hog_heal(me)
	local ab = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0 end
	local lvl = Ability.GetLevel(ab)
	local heal = Ability.GetLevelSpecialValueFor(ab, "heal_amount") or 0
	if heal <= 0 then heal = 100 + lvl * 100 end
	local amp = 1.0
	if NPC.GetItem(me, "item_holy_locket", true) then amp = amp + 0.30 end
	return heal * amp
end

function H.get_penitence_damage(me)
	local ab = NPC.GetAbility(me, K.SPELLS.penitence.ability)
	if not ab or Ability.GetLevel(ab) <= 0 then return 0 end
	local lvl = Ability.GetLevel(ab)
	local raw = Ability.GetLevelSpecialValueFor(ab, "damage") or (lvl * 60)
	if raw <= 0 then raw = lvl * 60 end
	local tal = NPC.GetAbility(me, "special_bonus_unique_chen_11")
	if tal and (Ability.GetLevel(tal) or 0) > 0 then
		raw = raw + 75
	end
	return raw
end

function H.spell_amp(me)
	local base = (NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(me)) or 0
	if base > 1.0 then base = base / 100.0 end
	local mod_amp = 0
	if NPC.GetModifierProperty and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE then
		mod_amp = mod_amp + (NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE) or 0)
	end
	if NPC.GetModifierPropertyHighest and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE then
		mod_amp = mod_amp + (NPC.GetModifierPropertyHighest(me, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE) or 0)
	end
	local pct = (mod_amp ~= 0) and (mod_amp / 100.0) or base
	return H.clamp(pct, 0, 2.5)
end

function H.mitigate_damage(target, raw_dmg, kind)
	if raw_dmg <= 0 then return 0 end
	local dmg = raw_dmg
	if kind == "magic" then
		local mult = (NPC.GetMagicalArmorDamageMultiplier and NPC.GetMagicalArmorDamageMultiplier(target)) or 0.75
		dmg = dmg * mult
		if NPC.HasModifier(target, "modifier_item_ethereal_blade_ethereal") or NPC.HasModifier(target, "modifier_ghost_state") then
			dmg = dmg * 1.30
		end
	elseif kind == "phys" then
		local mult = (NPC.GetArmorDamageMultiplier and NPC.GetArmorDamageMultiplier(target)) or 0.70
		dmg = dmg * mult
	end
	local barriers = NPC.GetBarriers and NPC.GetBarriers(target) or nil
	if type(barriers) == "table" then
		local absorb = 0
		if kind == "magic" and barriers.magic and barriers.magic.current then absorb = absorb + barriers.magic.current end
		if kind == "phys" and barriers.physical and barriers.physical.current then absorb = absorb + barriers.physical.current end
		if barriers.all and barriers.all.current then absorb = absorb + barriers.all.current end
		dmg = math.max(0, dmg - absorb)
	end
	return dmg
end

function H.magic_damage_to(me, target, raw_dmg)
	if raw_dmg <= 0 then return 0 end
	local amp = H.spell_amp(me)
	return H.mitigate_damage(target, raw_dmg * (1.0 + amp), "magic")
end

function H.pure_damage_to(me, target, raw_dmg)
	if raw_dmg <= 0 then return 0 end
	local amp = H.spell_amp(me)
	return H.mitigate_damage(target, raw_dmg * (1.0 + amp), "pure")
end

-- ============================================================================
-- Item & Hero Cast Engine
-- ============================================================================
function H.find_item_by_menu(menu_name)
	local id = K.ITEM_BY_MENU[menu_name]
	if id then return id, K.ITEMS[id] end
	return nil, nil
end

function H.is_hud_item_enabled(id, kind)
	local def = K.ITEMS[id]
	if not def then return false end
	if kind == "blink" or id == "blink" then
		return ui.items_enable:Get() and ui.escape_items:Get(def.menu)
	elseif kind == "neu_off" then
		return ui.neutrals_enable:Get() and ui.neutral_off:Get(def.menu)
	elseif kind == "neu_def" then
		return ui.neutrals_enable:Get() and ui.neutral_def:Get(def.menu)
	elseif def.neutral then
		return ui.neutrals_enable:Get() and (ui.neutral_off:Get(def.menu) or ui.neutral_def:Get(def.menu))
	elseif kind == "sup" then
		return ui.items_enable:Get() and ui.support_items:Get(def.menu)
	end
	return ui.items_enable:Get() and ui.items:Get(def.menu)
end

function H.toggle_hud_item(id, kind)
	local def = K.ITEMS[id]
	if not def then return end
	if kind == "blink" or id == "blink" then
		if not ui.items_enable:Get() then ui.items_enable:Set(true) end
		ui.escape_items:Set(def.menu, not ui.escape_items:Get(def.menu))
	elseif kind == "neu_off" then
		if not ui.neutrals_enable:Get() then
			ui.neutrals_enable:Set(true)
			ui.neutral_off:Set(def.menu, true)
		else
			ui.neutral_off:Set(def.menu, not ui.neutral_off:Get(def.menu))
		end
	elseif kind == "neu_def" then
		if not ui.neutrals_enable:Get() then
			ui.neutrals_enable:Set(true)
			ui.neutral_def:Set(def.menu, true)
		else
			ui.neutral_def:Set(def.menu, not ui.neutral_def:Get(def.menu))
		end
	elseif kind == "sup" then
		if not ui.items_enable:Get() then
			ui.items_enable:Set(true)
			ui.support_items:Set(def.menu, true)
		else
			ui.support_items:Set(def.menu, not ui.support_items:Get(def.menu))
		end
	else
		if not ui.items_enable:Get() then
			ui.items_enable:Set(true)
			ui.items:Set(def.menu, true)
		else
			ui.items:Set(def.menu, not ui.items:Get(def.menu))
		end
	end
	R.inv_badge_cache_at = -1
	if ui.refresh_disabled then ui.refresh_disabled() end
	H.dbg("Toggled HUD item: " .. tostring(id))
end

function H.get_action_entity(me, id)
	if K.SPELLS[id] then
		local def = K.SPELLS[id]
		return NPC.GetAbility(me, def.ability), def, id
	elseif K.ITEMS[id] then
		local def = K.ITEMS[id]
		for i = 1, #def.names do
			local it = NPC.GetItem(me, def.names[i], true)
			if it and Item.IsItemEnabled(it) then
				return it, def, id
			end
		end
		if def.neutral then
			local neu = NPC.GetItemByIndex(me, 16)
			if neu and Item.IsItemEnabled(neu) then
				local nn = Ability.GetName(neu)
				for i = 1, #def.names do
					if nn == def.names[i] then
						return neu, def, id
					end
				end
			end
		end
		return nil, def, id
	end
	return nil, nil, id
end

function H.can_cast_action(me, id, allow_during_hog)
	local ent, def = H.get_action_entity(me, id)
	if not ent or not def then return false, nil, def end
	local now = H.now()
	if state.item_cast_cd and (state.item_cast_cd[ent] or 0) > now then
		return false, ent, def
	end
	local mana = NPC.GetMana(me)
	local cycloned = H.is_self_cycloned(me)
	if H.is_hard_disabled(me, cycloned) or cycloned then
		return false, ent, def
	end
	if H.is_hog_channelling(me) and not allow_during_hog then
		return false, ent, def
	end

	if K.SPELLS[id] then
		if Ability.GetLevel(ent) <= 0 then return false, ent, def end
		if Ability.IsHidden(ent) or not Ability.IsActivated(ent) then return false, ent, def end
		if Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(ent) then return false, ent, def end
		if Ability.GetCooldown(ent) > 0.05 then return false, ent, def end
		if mana < Ability.GetManaCost(ent) then return false, ent, def end
		if NPC.IsSilenced(me) then return false, ent, def end
		return true, ent, def
	else
		if Item.RequiresCharges(ent) and Item.GetCurrentCharges(ent) <= 0 then
			return false, ent, def
		end
		if Ability.GetCooldown(ent) > 0.05 then return false, ent, def end
		if mana < Ability.GetManaCost(ent) then return false, ent, def end
		if (id == "blink" or id == "fallen_sky" or id == "flicker") and H.is_rooted_or_leashed(me) then
			return false, ent, def
		end
		if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
			return false, ent, def
		end
		if not Ability.IsCastable(ent, mana) then return false, ent, def end
		return true, ent, def
	end
end

function H.spell_cast_range(me, ent, def, id)
	local bonus = (me and NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	if id == "blink" then
		local br = (ent and Ability.GetLevelSpecialValueFor(ent, "blink_range")) or 0
		if br > 0 then return br + bonus end
		return 1200 + bonus
	end
	local r = (ent and Ability.GetCastRange(ent)) or 0
	if r <= 0 then r = (def and def.range) or 0 end
	if def and def.target ~= "none" and r > 0 then
		return r + bonus
	end
	return r
end

function H.cast_order(me, id, target, pos, fast)
	local ef = (fast == true)
	local max_q = ef and 7 or 5
	if H.queue_len() >= max_q then return false end
	local ent, def = H.get_action_entity(me, id)
	if not ent or not def then return false end
	local now = H.now()
	local fwd = H.get_forward(me)

	if def.target == "self" then
		Ability.CastTarget(ent, me, false, false, ef, K.ORDER_ID)
		state.item_cast_cd[ent] = now + 0.16
		return true, ent, Entity.GetAbsOrigin(me)
	elseif def.target == "none" then
		Ability.CastNoTarget(ent, false, false, ef, K.ORDER_ID)
		if id == "refresher" then
			state.item_cast_cd = {}
		elseif id == "hand_of_god" then
			state.last_hog_cast_at = now
			state.item_cast_cd[ent] = now + 0.50
		else
			state.item_cast_cd[ent] = now + 0.18
		end
		return true, ent, Entity.GetAbsOrigin(me)
	elseif def.target == "enemy" or def.target == "ally" or def.target == "unit" then
		if not target or not Entity.IsEntity(target) then return false end
		Ability.CastTarget(ent, target, false, false, ef, K.ORDER_ID)
		if id == "persuasion" then
			state.last_persuade_at = now
			state.item_cast_cd[ent] = now + 0.45
		elseif id == "divine_favor" then
			state.last_df_cast_at = now
			state.item_cast_cd[ent] = now + 0.30
		else
			state.item_cast_cd[ent] = now + 0.22
		end
		return true, ent, Entity.GetAbsOrigin(target)
	elseif pos then
		if K.ITEMS[id] and H.has_behavior(ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
			Ability.CastNoTarget(ent, false, false, ef, K.ORDER_ID)
			state.item_cast_cd[ent] = now + 0.16
			return true, ent, Entity.GetAbsOrigin(me)
		end
		local cast_pos = H.copy_vec(pos)
		local mp = Entity.GetAbsOrigin(me)
		local cr = H.spell_cast_range(me, ent, def, id)
		local max_d = math.max(150, cr - 15)
		if mp and cr > 0 and H.dist2d(mp, cast_pos) > max_d then
			cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
		end
		Ability.CastPosition(ent, cast_pos, false, false, ef, K.ORDER_ID, false)
		state.item_cast_cd[ent] = now + 0.18
		if id == "blood_grenade" and target then
			state.grenade_target_cd[target] = now + 1.4
		end
		return true, ent, cast_pos
	end
	return false
end

function H.begin_pending_cast(me, id, ent, target, pos, now)
	if K.INSTANT_SELF_ITEMS[id] then return end
	local valid_ent = ent ~= nil and Entity.IsAbility(ent)
	local cd = valid_ent and Ability.GetCooldown(ent) or 0
	local cp = (valid_ent and Ability.GetCastPoint(ent)) or (K.SPELLS[id] and K.SPELLS[id].delay) or 0.05
	local turn_t = (pos and NPC.GetTimeToFacePosition) and (NPC.GetTimeToFacePosition(me, pos) or 0) or 0
	local wait_cap = math.min(0.65, math.max(0.16, cp + turn_t + H.ping() + 0.14))

	if id == "hex" and target then
		state.hex_flight = { target = target, hex_end = now + 2.8, expire_at = now + 0.35 }
	elseif (id == "eul" or id == "wind_waker") and target and not H.same_entity(target, me) then
		state.eul_flight = { target = target, lift_end = now + 2.5, expire_at = now + 0.35 }
	elseif (id == "atos" or id == "gleipnir") and target then
		state.atos_flight = { target = target, until_at = now + 0.45 }
	end

	state.last_attack_at = 0
	state.last_atk_target = nil
	state.pending_cast = {
		id = id,
		ent = ent,
		cd = cd,
		started_at = now,
		until_at = now + wait_cap,
		target = target,
		pos = pos and H.copy_vec(pos) or nil,
		start_pos = H.copy_vec(Entity.GetAbsOrigin(me)),
	}
end

function H.tick_pending_cast(me, now)
	if state.pending_linken then
		local pl = state.pending_linken
		local valid_l = pl.ent ~= nil and Entity.IsAbility(pl.ent)
		local sec_l = (valid_l and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(pl.ent) or -1) or -1
		local popped = (not valid_l) or (Ability.GetCooldown(pl.ent) > pl.cd + 0.01) or (sec_l >= 0 and sec_l <= 0.30)
		local tgt_linken = false
		if pl.target and Entity.IsEntity(pl.target) and Entity.IsAlive(pl.target) and not Entity.IsDormant(pl.target) then
			tgt_linken = NPC.IsLinkensProtected(pl.target) or NPC.HasModifier(pl.target, "modifier_item_sphere_target")
		end
		if now >= pl.until_at or (not tgt_linken) or (popped and now >= (pl.started_at + H.ping() + 0.06)) then
			state.pending_linken = nil
		else
			return true
		end
	end

	local pc = state.pending_cast
	if not pc then return false end
	if now < pc.started_at - 0.1 or now >= pc.until_at then
		state.pending_cast = nil
		return false
	end

	local ent = pc.ent
	local valid_ent = ent ~= nil and Entity.IsAbility(ent)
	local blink_moved = (pc.id == "blink") and pc.start_pos and Entity.GetAbsOrigin(me)
		and H.dist2d(Entity.GetAbsOrigin(me), pc.start_pos) > 120
	local sec_used = (valid_ent and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(ent) or -1) or -1
	local fired = (not valid_ent)
		or (Ability.GetCooldown(ent) > pc.cd + 0.01)
		or (sec_used >= 0 and sec_used <= 0.25 and (now - pc.started_at) >= 0.03)
		or blink_moved
		or ((pc.id == "eul" or pc.id == "wind_waker") and H.same_entity(pc.target, me) and H.is_self_cycloned(me))
	if fired then
		state.pending_cast = nil
		return false
	end
	return true
end

-- ============================================================================
-- Enemy & Ally Trackers + Global Projectile Predictor
-- ============================================================================
function H.is_real_enemy_hero(unit)
	if not unit or not Entity.IsEntity(unit) or not Entity.IsNPC(unit) then return false end
	if NPC.IsIllusion(unit) then return false end
	if Entity.IsHero(unit) then return true end
	local uname = NPC.GetUnitName(unit) or ""
	return uname:find("target_dummy", 1, true) ~= nil
end

function H.is_target_type_allowed(unit)
	if not unit or not Entity.IsEntity(unit) or not Entity.IsNPC(unit) then return false end
	local is_hero = NPC.IsHero(unit)
	local is_illu = NPC.IsIllusion(unit)
	local is_meepo = NPC.IsMeepoClone(unit)
	local uname = NPC.GetUnitName(unit) or ""
	local is_bear = uname:find("lone_druid_bear", 1, true) ~= nil or uname:find("spirit_bear", 1, true) ~= nil
	local is_dummy = uname:find("target_dummy", 1, true) ~= nil
	local is_tempest = NPC.HasModifier(unit, "modifier_arc_warden_tempest_double")

	if is_dummy then return true end
	if is_illu and not is_tempest then return ui.target_works_on:Get("Illusions") end
	if is_meepo or is_tempest then return ui.target_works_on:Get("Clones") end
	if is_bear then return ui.target_works_on:Get("Spirit Bear") end
	return is_hero
end

local function decode_cc_bits(raw_es)
	local n = math.floor(raw_es)
	if bit and type(bit.band) == "function" and type(bit.rshift) == "function" then
		return bit.band(bit.rshift(n, Enum.ModifierState.MODIFIER_STATE_STUNNED), 1) ~= 0,
			bit.band(bit.rshift(n, Enum.ModifierState.MODIFIER_STATE_HEXED), 1) ~= 0,
			bit.band(bit.rshift(n, Enum.ModifierState.MODIFIER_STATE_ROOTED), 1) ~= 0
	end
	return ((n >> Enum.ModifierState.MODIFIER_STATE_STUNNED) & 1) ~= 0,
		((n >> Enum.ModifierState.MODIFIER_STATE_HEXED) & 1) ~= 0,
		((n >> Enum.ModifierState.MODIFIER_STATE_ROOTED) & 1) ~= 0
end

function H.target_pos(unit, tr)
	if unit and Entity.IsEntity(unit) and Entity.IsAlive(unit) and not Entity.IsDormant(unit) then
		local p = Entity.GetAbsOrigin(unit)
		if p then return p end
	end
	return tr and tr.pos or nil
end

function H.update_units_tracker(me, now)
	local my_team = Entity.GetTeamNum(me)
	local seen_e, seen_a = {}, {}
	local units = {}
	local unit_seen = {}

	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and Entity.IsEntity(h) then
			if Entity.GetTeamNum(h) ~= my_team then
				units[#units + 1] = h
				unit_seen[h] = true
			elseif (not NPC.IsIllusion(h)) or NPC.HasModifier(h, "modifier_arc_warden_tempest_double") then
				seen_a[h] = true
				local atr = state.allies[h]
				if not atr then atr = {}; state.allies[h] = atr end
				atr.alive = Entity.IsAlive(h)
				atr.dormant = Entity.IsDormant(h)
				if atr.alive and not atr.dormant then
					atr.pos = H.copy_vec(Entity.GetAbsOrigin(h))
					atr.hp = Entity.GetHealth(h) or 0
					atr.max_hp = math.max(1, Entity.GetMaxHealth(h) or 1)
					atr.hp_pct = (atr.hp / atr.max_hp) * 100
					atr.ice_blast = NPC.HasModifier(h, "modifier_ice_blast")
					atr.invuln = NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
						or NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
					atr.stunned = NPC.IsStunned(h)
					atr.silenced = NPC.IsSilenced(h)
					atr.rooted = H.is_rooted_or_leashed(h)
					atr.has_df = NPC.HasModifier(h, "modifier_chen_divine_favor")
					atr.has_glimmer = NPC.HasModifier(h, "modifier_item_glimmer_cape_fade")
					atr.has_lotus = NPC.HasModifier(h, "modifier_item_lotus_orb_active")
					atr.has_solar = NPC.HasModifier(h, "modifier_item_solar_crest_armor_addition")
					atr.has_pavise = NPC.HasModifier(h, "modifier_item_pavise_shield")
					atr.has_grave = H.has_any_mod(h, K.NO_KS_MODS)
					local dot_dps = 0
					local has_purge_debuff = false
					local mods = NPC.GetModifiers(h)
					if mods then
						for mi = 1, #mods do
							local mn = Modifier.GetName(mods[mi]) or ""
							if K.DOT_DANGER_MODS[mn] then
								dot_dps = dot_dps + K.DOT_DANGER_MODS[mn]
							end
							if K.ALLY_PURGE_DEBUFFS[mn] then
								has_purge_debuff = true
							end
						end
					end
					atr.dot_dps = dot_dps
					atr.has_purge_debuff = has_purge_debuff
				end
			end
		end
	end

	for a in pairs(state.allies) do
		if not seen_a[a] then state.allies[a] = nil end
	end

	if (now - (state.cached_extra_at or 0)) >= 0.25 or now < (state.cached_extra_at or 0) then
		state.cached_extra_at = now
		local extras = {}
		local want_bear = ui.target_works_on:Get("Spirit Bear")
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if u and not unit_seen[u] and not H.same_entity(u, me) and Entity.GetTeamNum(u) ~= my_team and Entity.IsAlive(u) then
				local un = NPC.GetUnitName(u) or ""
				if un:find("target_dummy", 1, true)
					or (want_bear and (un:find("lone_druid_bear", 1, true) or un:find("spirit_bear", 1, true))) then
					extras[#extras + 1] = u
				end
			end
		end
		state.cached_extra_units = extras
	end
	for i = 1, #(state.cached_extra_units or {}) do
		local eu = state.cached_extra_units[i]
		if eu and Entity.IsEntity(eu) and not unit_seen[eu] then
			units[#units + 1] = eu
			unit_seen[eu] = true
		end
	end

	for i = 1, #units do
		local u = units[i]
		if u and Entity.IsEntity(u) and not H.same_entity(u, me) and Entity.GetTeamNum(u) ~= my_team
			and not (NPC.IsWaitingToSpawn and NPC.IsWaitingToSpawn(u))
			and H.is_target_type_allowed(u) then
			seen_e[u] = true
			local tr = state.enemies[u]
			if not tr then
				tr = { vx = 0, vy = 0, last_t = now }
				state.enemies[u] = tr
			end

			tr.alive = Entity.IsAlive(u)
			tr.dormant = Entity.IsDormant(u)

			if tr.alive and not tr.dormant then
				local pos = Entity.GetAbsOrigin(u)
				if pos then
					local dt = now - (tr.last_t or now)
					if tr.pos and dt >= 0.02 and dt <= 0.35 then
						local nvx = (pos.x - tr.pos.x) / dt
						local nvy = (pos.y - tr.pos.y) / dt
						local speed = math.sqrt(nvx * nvx + nvy * nvy)
						if speed > 1400 then
							tr.vx, tr.vy = 0, 0
						else
							tr.vx = (tr.vx or 0) * 0.35 + nvx * 0.65
							tr.vy = (tr.vy or 0) * 0.35 + nvy * 0.65
						end
					elseif not NPC.IsRunning(u) then
						tr.vx, tr.vy = 0, 0
					end
					tr.pos = H.copy_vec(pos)
					tr.last_seen = now
					tr.last_t = now
				end

				tr.ms = NPC.GetMoveSpeed(u) or 300
				tr.invuln = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
				tr.out_of_game = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
				tr.untargetable = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_UNTARGETABLE)
					or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_UNTARGETABLE_ENEMY)
				tr.immune = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
					or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
				tr.linken = NPC.IsLinkensProtected(u) or NPC.HasModifier(u, "modifier_item_sphere_target")
				tr.silenced = NPC.IsSilenced(u)
				tr.rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
				tr.stunned = NPC.IsStunned(u)
				tr.nightmared = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_NIGHTMARED)
				tr.disarmed = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
				tr.has_penitence = NPC.HasModifier(u, "modifier_chen_penitence")

				local cyclone_end, hard_end, cc_end, reflect_end, bkb_end, tp_rem = 0, 0, 0, 0, 0, 0
				local is_hex, lotus, channel_tp, channel_spell, has_purge_buff = false, false, false, false, false
				local mods = NPC.GetModifiers(u)
				if mods then
					for m_i = 1, #mods do
						local m = mods[m_i]
						local mname = Modifier.GetName(m) or ""
						local die_t = Modifier.GetDieTime(m) or 0
						if mname == "modifier_teleporting" then
							channel_tp = true
							if die_t > now then tp_rem = math.max(tp_rem, die_t - now) end
						end
						if K.CYCLONE_MODS[mname] and die_t > cyclone_end then cyclone_end = die_t end
						if K.REFLECT_MODS[mname] then
							lotus = true
							if die_t > reflect_end then reflect_end = die_t end
						end
						if mname == "modifier_black_king_bar_immune" and die_t > bkb_end then
							bkb_end = die_t
						end
						if mname == "modifier_item_glimmer_cape_fade" or mname == "modifier_item_solar_crest_armor_addition"
							or mname == "modifier_windrunner_windrun" or mname == "modifier_eul_cyclone"
							or mname == "modifier_ghost_state" or mname == "modifier_dark_seer_surge"
							or mname == "modifier_omniknight_martyr" or mname == "modifier_rune_haste"
							or mname == "modifier_rune_doubledamage" or mname == "modifier_ursa_overpower" then
							has_purge_buff = true
						end
						local raw_es = Modifier.GetState(m)
						if type(raw_es) == "number" and raw_es ~= 0 then
							local ok_st, m_stun, m_hex, m_root = pcall(decode_cc_bits, raw_es)
							if ok_st then
								if m_hex then is_hex = true end
								if (m_stun or m_hex) and die_t > hard_end then hard_end = die_t end
								if (m_stun or m_hex or m_root) and die_t > cc_end then cc_end = die_t end
							end
						end
					end
				end

				if NPC.IsChannellingAbility(u) then
					local ch_ab = NPC.GetChannellingAbility and NPC.GetChannellingAbility(u) or nil
					local ch_nm = ch_ab and Ability.GetName(ch_ab) or ""
					if K.TP_CHANNEL_ABILITIES[ch_nm] then
						channel_tp = true
					else
						channel_spell = true
					end
				end
				if NPC.IsMirrorProtected and NPC.IsMirrorProtected(u) then
					lotus = true
					reflect_end = math.max(reflect_end, now + 0.5)
				end
				if tr.immune and bkb_end <= now and NPC.GetStatesDuration then
					local ok_sd, st_d = pcall(NPC.GetStatesDuration, u, K.IMMUNE_STATE_MAP)
					if ok_sd and type(st_d) == "table" then
						local d1 = st_d[Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE] or 0
						local d2 = st_d[Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE] or 0
						local max_imm = math.max(type(d1) == "number" and d1 or 0, type(d2) == "number" and d2 or 0)
						if max_imm > 0 then bkb_end = now + max_imm end
					end
				end
				if (tr.stunned or is_hex or tr.nightmared) and not tr.invuln and not tr.out_of_game and hard_end <= now then
					hard_end = now + 0.45
					if cc_end < hard_end then cc_end = hard_end end
				elseif tr.rooted and not tr.invuln and not tr.out_of_game and cc_end <= now then
					cc_end = now + 0.45
				end

				tr.cyclone_end = cyclone_end
				tr.hard_disable_end = hard_end
				tr.cc_end = cc_end
				tr.reflect_end = reflect_end
				tr.bkb_end = bkb_end
				tr.is_hex = is_hex
				tr.lotus = lotus
				tr.channel_tp = channel_tp
				tr.channel_spell = channel_spell
				tr.tp_rem = tp_rem
				tr.has_purge_buff = has_purge_buff
			else
				tr.channel_tp = false
				tr.channel_spell = false
			end
		end
	end
	for h in pairs(state.enemies) do
		if not seen_e[h] then state.enemies[h] = nil end
	end

	-- Cleanup stale incoming projectiles
	for key, pr in pairs(state.incoming_projs) do
		if not pr or now > (pr.impact_at + 0.35) or not pr.target or not Entity.IsAlive(pr.target) then
			state.incoming_projs[key] = nil
		end
	end
end

function H.is_target_valid_for_combo(me, unit, now)
	if not unit or not Entity.IsEntity(unit) or not Entity.IsAlive(unit) then return false end
	local tr = state.enemies[unit]
	if not tr then return false end
	if not tr.dormant then
		return not tr.untargetable
	end
	local fog_t = ui.fog_combo_time:Get() or 0
	return fog_t > 0 and tr.pos ~= nil and ((now - (tr.last_seen or 0)) <= fog_t)
end

function H.predict_enemy_pos(target, dt, now)
	local tr = state.enemies[target]
	local pos = H.target_pos(target, tr)
	if not pos or dt <= 0 then return pos end
	if tr and (tr.stunned or tr.rooted or tr.invuln or tr.out_of_game or (tr.cyclone_end or 0) > now) then
		return pos
	end
	local vx, vy = tr and (tr.vx or 0) or 0, tr and (tr.vy or 0) or 0
	local spd = math.sqrt(vx * vx + vy * vy)
	if spd < 25 then
		local fwd = (not (tr and tr.dormant) and Entity.IsNPC(target) and NPC.IsRunning(target))
			and H.get_forward(target) or nil
		if fwd then
			local ms = NPC.GetMoveSpeed(target) or 300
			vx, vy = fwd.x * ms, fwd.y * ms
		else
			return pos
		end
	end
	local pred = Vector(pos.x + vx * dt, pos.y + vy * dt, pos.z)
	pred.z = H.ground_z(pred.x, pred.y, pos.z)
	return H.clamp_traversable(pos, pred)
end

function H.select_target(me, combo_active, now)
	local style = ui.target_style:Get()
	local radius = ui.target_radius:Get() or 1400
	local mp = Entity.GetAbsOrigin(me)
	local eff_rad = math.max(radius, 1550)

	if combo_active and style == 0 and state.locked_target then
		local l_tr = state.enemies[state.locked_target]
		local lpos = l_tr and H.target_pos(state.locked_target, l_tr) or nil
		local l_max = math.max(eff_rad + 450, 2100)
		if H.is_target_valid_for_combo(me, state.locked_target, now) and mp and lpos and H.dist2d(mp, lpos) <= l_max then
			state.preview_target = state.locked_target
			return state.locked_target
		end
		state.locked_target = nil
	end

	local cursor = Input.GetWorldCursorPos()
	local unsafe_tgt = ui.target_unsafe:Get()
	local best, best_score = nil, math.huge
	for h, tr in pairs(state.enemies) do
		if H.is_target_valid_for_combo(me, h, now) then
			local hp = H.target_pos(h, tr)
			if hp and mp then
				local d_hero = H.dist2d(mp, hp)
				if d_hero <= eff_rad then
					local d_cur = cursor and H.dist2d(cursor, hp) or d_hero
					if unsafe_tgt or d_cur <= radius then
						local score = (unsafe_tgt or not cursor) and d_hero or d_cur
						if not NPC.IsIllusion(h) then score = score * 0.85 end
						if tr.dormant then score = score + 220 end
						if score < best_score then
							best_score = score
							best = h
						end
					end
				end
			end
		end
	end

	state.preview_target = best
	if combo_active then
		state.locked_target = best
	else
		state.locked_target = nil
	end
	return best
end

-- ============================================================================
-- Chen Persuaded Creep Registry & Unit Order Helpers
-- ============================================================================
function H.issue_creep_order(pl, creep, order_type, target_ent, pos, ab)
	if not pl or not creep or not Entity.IsAlive(creep) then return false end
	local now = H.now()
	if (state.creep_order_cd[creep] or 0) > now then return false end
	local issuer = Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
		or Enum.PlayerOrderIssuer.PLAYER_ORDER_ISSUER_PASSED_UNIT_ONLY
	local vec = pos or Vector(0, 0, 0)
	Player.PrepareUnitOrders(pl, order_type, target_ent, vec, ab, issuer, creep, false, false, false, true, K.ORDER_ID, false)
	state.creep_order_cd[creep] = now + 0.14
	return true
end

function H.get_creep_priority_rank(unit_name)
	if ui.persuade_prio then
		local enabled = ui.persuade_prio:ListEnabled() or {}
		for idx = 1, #enabled do
			local rec = K.PERSUADE_BY_MENU[enabled[idx]]
			if rec and rec.unit == unit_name then
				return idx, true
			end
		end
	end
	local info = K.PERSUADE_BY_UNIT[unit_name]
	if info then
		return 100 + info.default_rank, false
	end
	return 999, false
end

function H.get_creep_display_name(unit_name)
	local info = K.PERSUADE_BY_UNIT[unit_name]
	if info then return info.rec.menu end
	local extra = K.EXTRA_CREEP_INFO[unit_name]
	if extra then return extra.short end
	return tostring(unit_name or "Creep"):gsub("^npc_dota_neutral_", ""):gsub("_", " ")
end

function H.is_ancient_unit(u, unit_name)
	local info = K.PERSUADE_BY_UNIT[unit_name]
	if info then return info.rec.ancient == true end
	local extra = K.EXTRA_CREEP_INFO[unit_name]
	if extra then return extra.ancient == true end
	return (NPC.IsAncient and NPC.IsAncient(u)) == true
end

function H.get_unit_level(u, unit_name)
	local info = K.PERSUADE_BY_UNIT[unit_name]
	if info then return info.rec.lvl end
	local extra = K.EXTRA_CREEP_INFO[unit_name]
	if extra then return extra.lvl end
	return (NPC.GetLevel and NPC.GetLevel(u)) or 3
end

function H.get_my_creeps(me, now)
	if state.my_creeps_at >= 0 and now >= state.my_creeps_at and (now - state.my_creeps_at) < 0.12 then
		return state.my_creeps
	end
	state.my_creeps_at = now
	local pl = Players.GetLocal()
	local my_team = Entity.GetTeamNum(me)
	local list = {}
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if u and Entity.IsEntity(u) and not H.same_entity(u, me) and Entity.IsAlive(u) and not Entity.IsDormant(u)
			and Entity.GetTeamNum(u) == my_team and not NPC.IsStructure(u) and not NPC.IsCourier(u)
			and not Entity.IsHero(u) then
			local owner = Entity.GetOwner(u) or (Entity.RecursiveGetOwner and Entity.RecursiveGetOwner(u))
			if H.same_entity(owner, me) or (pl and H.same_entity(owner, pl)) then
				local un = NPC.GetUnitName(u) or ""
				local is_pers = NPC.HasModifier(u, "modifier_chen_holy_persuasion")
					or NPC.HasModifier(u, "modifier_dominated")
					or (un:find("chen_zealot", 1, true) ~= nil)
					or (un:find("skeleton_warrior", 1, true) ~= nil)
					or (K.PERSUADE_BY_UNIT[un] ~= nil)
					or (K.EXTRA_CREEP_INFO[un] ~= nil)
				if is_pers then
					local spells = {}
					for i = 0, 5 do
						local ab = NPC.GetAbilityByIndex(u, i)
						if ab and (Ability.GetLevel(ab) or 0) > 0 and Ability.IsActivated(ab) and not Ability.IsHidden(ab) then
							local an = Ability.GetName(ab)
							local sdef = an and K.CREEP_SPELLS[an] or nil
							if sdef then
								spells[#spells + 1] = { ab = ab, name = an, def = sdef }
							end
						end
					end
					local rank = H.get_creep_priority_rank(un)
					list[#list + 1] = {
						u = u,
						name = un,
						label = H.get_creep_display_name(un),
						pos = Entity.GetAbsOrigin(u),
						hp_pct = H.hp_pct(u),
						mana = NPC.GetMana(u) or 0,
						rank = rank,
						ancient = H.is_ancient_unit(u, un),
						is_persuaded = NPC.HasModifier(u, "modifier_chen_holy_persuasion"),
						spells = spells,
					}
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.rank < b.rank end)
	state.my_creeps = list
	return list
end

function H.can_creep_cast(c, sp, now)
	if not c or not sp or not sp.ab then return false end
	if H.is_hard_disabled(c.u, false) or NPC.IsSilenced(c.u) then return false end
	if (state.creep_spell_cd[sp.ab] or 0) > now then return false end
	if Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(sp.ab) then return false end
	if (Ability.GetCooldown(sp.ab) or 0) > 0.05 then return false end
	if (c.mana or 0) < (Ability.GetManaCost(sp.ab) or 0) then return false end
	return true
end

function H.tick_pending_vec_hurricanes(now)
	local pl = Players.GetLocal()
	if not pl then return end
	for creep, pv in pairs(state.pending_vec_hurricanes) do
		if (not pv) or now >= pv.expire_at or not creep or not Entity.IsAlive(creep) then
			state.pending_vec_hurricanes[creep] = nil
		elseif now >= pv.send_at then
			if pv.target and Entity.IsEntity(pv.target) and Entity.IsAlive(pv.target) then
				Player.PrepareUnitOrders(
					pl,
					Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET,
					pv.target,
					pv.pos or Entity.GetAbsOrigin(pv.target),
					pv.ab,
					Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
					creep,
					false, false, false, true, K.ORDER_ID, false
				)
				state.creep_spell_cd[pv.ab] = now + 0.45
			end
			state.pending_vec_hurricanes[creep] = nil
		end
	end
end

-- ============================================================================
-- Global Hand of God Save Predictor (Projectiles + Low HP + Teamfight + Purge)
-- ============================================================================
function H.get_ally_incoming_damage(ally, now, window)
	local total = 0
	local atr = state.allies[ally]
	if atr and (atr.dot_dps or 0) > 0 then
		total = total + atr.dot_dps * window
	end
	for _, pr in pairs(state.incoming_projs) do
		if pr and pr.target and H.same_entity(pr.target, ally) and pr.impact_at <= (now + window) and pr.impact_at >= (now - 0.08) then
			total = total + (pr.dmg or 0)
		end
	end
	return total
end

function H.count_enemies_near_pos(pos, rad, now)
	if not pos then return 0, math.huge end
	local cnt, min_d = 0, math.huge
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.invuln and not tr.out_of_game and tr.pos and H.is_real_enemy_hero(h) then
			local vis_ok = (not tr.dormant) or ((now - (tr.last_seen or 0)) <= 1.2)
			if vis_ok then
				local d = H.dist2d(pos, tr.pos)
				if d <= rad then
					cnt = cnt + 1
					if d < min_d then min_d = d end
				end
			end
		end
	end
	return cnt, min_d
end

function H.run_hand_of_god_save(me, now)
	if not ui.hog_enable:Get() then
		state.hog_alert = nil
		return false
	end
	local ok_hog, hog = H.can_cast_action(me, "hand_of_god", false)
	if not ok_hog or not hog then return false end
	if (now - (state.last_hog_cast_at or 0)) < 1.0 then return false end

	local mp = Entity.GetAbsOrigin(me)
	local ping = H.ping()
	local cp = (Ability.GetCastPoint(hog) or 0.30) + ping + 0.12
	local ally_thr = ui.hog_hp_pct:Get() or 28
	local self_thr = ui.hog_self_hp_pct:Get() or 26
	local min_allies = ui.hog_min_allies:Get() or 3
	local use_proj = ui.hog_proj_predict:Get()
	local has_purge = ui.hog_purge_debuffs:Get() and H.has_hog_purge_talent(me)

	local urgent_target, urgent_reason = nil, nil
	local injured_combat = 0

	for ally, atr in pairs(state.allies) do
		if atr.alive and not atr.dormant and atr.pos and not atr.invuln and not atr.has_grave and not atr.ice_blast then
			local is_me = H.same_entity(ally, me)
			local thr = is_me and self_thr or ally_thr
			local n_en, min_ed = H.count_enemies_near_pos(atr.pos, 950, now)
			local inc_dmg = use_proj and H.get_ally_incoming_damage(ally, now, cp + 0.25) or 0
			local proj_lethal = inc_dmg > 0 and (atr.hp - inc_dmg) <= math.max(85, atr.max_hp * 0.12)
			local in_danger = (n_en > 0) or (inc_dmg > 0) or ((atr.dot_dps or 0) > 0)

			if in_danger and atr.hp_pct <= 55 then
				injured_combat = injured_combat + 1
			end

			local should_save = false
			local reason = nil
			if proj_lethal then
				should_save = true
				reason = "LETHAL PROJ"
			elseif in_danger and atr.hp_pct <= thr then
				should_save = true
				reason = string.format("LOW HP %.0f%%", atr.hp_pct)
			elseif has_purge and in_danger and (atr.stunned or atr.silenced) and atr.hp_pct <= (thr + 22) and min_ed <= 750 then
				should_save = true
				reason = "PURGE SAVE"
			end

			if should_save then
				-- Check if nearby Mekansm / Greaves alone can save Chen or local ally before burning global ult
				if mp and H.dist2d(mp, atr.pos) <= 1150 and not proj_lethal and atr.hp_pct > 15 then
					for _, mid in ipairs({ "greaves", "mekansm" }) do
						if H.is_hud_item_enabled(mid, "sup") then
							local ok_m, m_ent = H.can_cast_action(me, mid, false)
							if ok_m and m_ent then
								if H.cast_order(me, mid, nil, nil, true) then
									H.mark_auto_order_tick()
									H.dbg("Saved local ally with " .. mid .. " before Hand of God")
									return true
								end
							end
						end
					end
				end
				urgent_target = ally
				urgent_reason = reason
				break
			end
		end
	end

	if (not urgent_target) and injured_combat >= min_allies then
		urgent_target = me
		urgent_reason = string.format("TEAM HEAL x%d", injured_combat)
	end

	if (not urgent_target) and ui.hog_save_creeps:Get() then
		local creeps = H.get_my_creeps(me, now)
		for i = 1, #creeps do
			local c = creeps[i]
			if c.ancient and c.hp_pct <= ally_thr and H.count_enemies_near_pos(c.pos, 850, now) > 0 then
				urgent_target = c.u
				urgent_reason = "ANCIENT SAVE"
				break
			end
		end
	end

	if urgent_target then
		local sent, sent_ent = H.cast_order(me, "hand_of_god", nil, nil, true)
		if sent then
			H.mark_auto_order_tick()
			H.begin_pending_cast(me, "hand_of_god", sent_ent, me, mp, now)
			state.hog_alert = {
				text = (NPC.GetUnitName(urgent_target) or "Ally"):gsub("^npc_dota_hero_", ""):gsub("_", " "):upper() .. " • " .. tostring(urgent_reason),
				until_at = now + 3.0,
			}
			H.dbg("Hand of God Save: " .. tostring(urgent_reason))
			return true
		end
	end
	return false
end

-- ============================================================================
-- Divine Favor, Support Items, Neutrals & Wand/Faerie Savers
-- ============================================================================
function H.run_divine_favor(me, now, in_combo)
	local ok_df, df_ent = H.can_cast_action(me, "divine_favor", false)
	if not ok_df or not df_ent then return false end
	if (now - (state.last_df_cast_at or 0)) < 0.35 then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local cr = H.spell_cast_range(me, df_ent, K.SPELLS.divine_favor, "divine_favor")

	-- 1. Endangered or low-HP ally hero within 1200u
	if ui.df_auto_ally:Get() or (in_combo and ui.combo_divine_favor_self:Get()) then
		local thr = ui.df_hp_pct:Get() or 65
		local best_a, best_score = nil, math.huge
		for ally, atr in pairs(state.allies) do
			if atr.alive and not atr.dormant and atr.pos and not atr.invuln and not atr.has_df
				and not NPC.HasState(ally, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
				and H.dist2d(mp, atr.pos) <= cr then
				local n_en = H.count_enemies_near_pos(atr.pos, 900, now)
				local want = (atr.hp_pct <= thr) or (in_combo and n_en > 0 and atr.hp_pct <= 92)
				if want and atr.hp_pct < best_score then
					best_score = atr.hp_pct
					best_a = ally
				end
			end
		end
		if best_a then
			local sent, sent_ent = H.cast_order(me, "divine_favor", best_a, Entity.GetAbsOrigin(best_a), true)
			if sent then
				H.begin_pending_cast(me, "divine_favor", sent_ent, best_a, Entity.GetAbsOrigin(best_a), now)
				H.dbg("Divine Favor cast on ally/self")
				return true
			end
		end
	end

	-- 2. Buff top combat/pushing creep when pushing or in combo
	if ui.df_creep_boost:Get() and (in_combo or ui.wave_push_key:IsDown()) then
		local creeps = H.get_my_creeps(me, now)
		for i = 1, #creeps do
			local c = creeps[i]
			if c.pos and H.dist2d(mp, c.pos) <= cr and not NPC.HasModifier(c.u, "modifier_chen_divine_favor")
				and not NPC.HasState(c.u, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE) then
				local sent, sent_ent = H.cast_order(me, "divine_favor", c.u, c.pos, true)
				if sent then
					H.begin_pending_cast(me, "divine_favor", sent_ent, c.u, c.pos, now)
					return true
				end
			end
		end
	end
	return false
end

function H.run_support_savers(me, now, in_combo)
	if not ui.items_enable:Get() then return false end
	if (not in_combo) and not ui.self_items_outside:Get() and not ui.support_save_allies:Get() then return false end
	if (now - (state.last_support_save_at or 0)) < 0.16 then return false end
	if H.queue_len() >= 4 or H.is_hog_channelling(me) or H.is_self_cycloned(me) then return false end
	if (not in_combo) and H.is_stealth_protected(me, now) then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local my_hp = H.hp_pct(me)
	local heal_thr = ui.support_heal_hp:Get() or 68
	local pipe_min = ui.pipe_crimson_enemies:Get() or 2
	local save_thr = ui.solar_pavise_hp:Get() or 65
	local save_allies = ui.support_save_allies:Get()

	local nearby_enemies = H.count_enemies_near_pos(mp, 1050, now)
	local lowest_ally, lowest_hp = nil, 101
	local best_dispel_ally, best_invis_ally, best_force_ally = nil, nil, nil
	local injured_near_count = 0

	for ally, atr in pairs(state.allies) do
		if atr.alive and not atr.dormant and atr.pos and not atr.invuln then
			local d = H.dist2d(mp, atr.pos)
			if d <= 1200 then
				local n_en = H.count_enemies_near_pos(atr.pos, 900, now)
				if (n_en > 0 or (atr.dot_dps or 0) > 0) and atr.hp_pct <= heal_thr then
					injured_near_count = injured_near_count + 1
				end
				if (save_allies or H.same_entity(ally, me)) and (n_en > 0 or (atr.dot_dps or 0) > 0 or atr.stunned or atr.silenced) then
					if atr.hp_pct < lowest_hp then
						lowest_hp = atr.hp_pct
						lowest_ally = ally
					end
					if (atr.silenced or atr.rooted or atr.stunned or atr.has_purge_debuff) and not atr.has_lotus and d <= 900 then
						best_dispel_ally = ally
					end
					if not atr.has_glimmer and not NPC.HasState(ally, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
						and atr.hp_pct <= save_thr and d <= 600 then
						best_invis_ally = ally
					end
					if atr.hp_pct <= math.min(40, save_thr) and n_en > 0 and d <= 550 then
						best_force_ally = ally
					end
				end
			end
		end
	end

	for _, menu_name in ipairs(ui.support_items:ListEnabled() or {}) do
		local id, def = H.find_item_by_menu(menu_name)
		if id and def and H.is_hud_item_enabled(id, "sup") then
			local ok, ent = H.can_cast_action(me, id, false)
			if ok and ent then
				local fire, tgt, pos = false, nil, mp
				local cr = H.spell_cast_range(me, ent, def, id)
				if id == "greaves" then
					local silenced_or_rooted = NPC.IsSilenced(me) or H.is_rooted_or_leashed(me)
					fire = injured_near_count >= 1 or (nearby_enemies > 0 and silenced_or_rooted) or (my_hp <= heal_thr and nearby_enemies > 0)
				elseif id == "mekansm" then
					fire = (injured_near_count >= 1 or (my_hp <= heal_thr and nearby_enemies > 0))
						and not NPC.HasModifier(me, "modifier_item_mekansm_noheal")
				elseif id == "bearing" or id == "drums" then
					fire = (in_combo or ui.wave_push_key:IsDown()) and (nearby_enemies > 0 or #H.get_my_creeps(me, now) >= 2)
				elseif id == "pipe" then
					fire = not NPC.HasModifier(me, "modifier_item_pipe_barrier") and nearby_enemies >= pipe_min
				elseif id == "crimson" then
					fire = not NPC.HasModifier(me, "modifier_item_crimson_guard_extra") and nearby_enemies >= pipe_min
				elseif id == "arcane_boots" then
					fire = H.mp_pct(me) <= 70
				elseif id == "holy_locket" then
					if lowest_ally and lowest_hp <= heal_thr and H.dist2d(mp, state.allies[lowest_ally].pos) <= cr
						and (Item.GetCurrentCharges(ent) or 0) >= 8 then
						fire, tgt, pos = true, lowest_ally, state.allies[lowest_ally].pos
					end
				elseif id == "solar" then
					if lowest_ally and not state.allies[lowest_ally].has_solar
						and (lowest_hp <= save_thr or (in_combo and lowest_hp <= 95))
						and H.dist2d(mp, state.allies[lowest_ally].pos) <= cr then
						fire, tgt, pos = true, lowest_ally, state.allies[lowest_ally].pos
					end
				elseif id == "pavise" then
					if lowest_ally and not state.allies[lowest_ally].has_pavise and lowest_hp <= save_thr
						and H.dist2d(mp, state.allies[lowest_ally].pos) <= cr then
						fire, tgt, pos = true, lowest_ally, state.allies[lowest_ally].pos
					end
				elseif id == "glimmer" and best_invis_ally then
					fire, tgt, pos = true, best_invis_ally, state.allies[best_invis_ally].pos
				elseif id == "lotus" and best_dispel_ally then
					fire, tgt, pos = true, best_dispel_ally, state.allies[best_dispel_ally].pos
				elseif (id == "force_staff" or id == "hurricane_pike") and best_force_ally then
					local f_pos = state.allies[best_force_ally].pos
					local fnt = H.get_fountain_pos(me)
					local fwd = H.get_forward(best_force_ally)
					if f_pos and fnt and fwd then
						local dx, dy = H.norm2d(fnt.x - f_pos.x, fnt.y - f_pos.y)
						if (fwd.x * dx + fwd.y * dy) >= 0.45 then
							fire, tgt, pos = true, best_force_ally, f_pos
						end
					end
				elseif id == "ghost" then
					fire = nearby_enemies > 0 and my_hp <= math.min(45, save_thr)
						and not NPC.HasModifier(me, "modifier_ghost_state")
				elseif id == "bkb" then
					fire = in_combo and nearby_enemies >= 2 and my_hp <= math.min(50, save_thr)
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
				end

				if fire then
					local sent, sent_ent = H.cast_order(me, id, tgt, pos, true)
					if sent then
						H.mark_auto_order_tick()
						state.last_support_save_at = now
						H.begin_pending_cast(me, id, sent_ent, tgt, pos, now)
						H.dbg("Support item: " .. id)
						return true
					end
				end
			end
		end
	end
	return false
end

function H.try_neutral_saves(me, in_combo, now)
	if not ui.neutrals_enable:Get() then return false end
	if (now - (state.last_neutral_save_at or 0)) < 0.35 then return false end
	if H.queue_len() >= 3 or H.is_hog_channelling(me) or H.is_self_cycloned(me) or H.is_hard_disabled(me, false)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	if (not in_combo) and H.is_stealth_protected(me, now) then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local hp_pct = H.hp_pct(me)
	local mana_pct = H.mp_pct(me)
	local save_hp = ui.neutral_save_hp:Get() or 45
	local nearby, closest_enemy, closest_d = 0, nil, math.huge
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos then
			local hd = H.dist2d(mp, tr.pos)
			if hd <= 850 then
				nearby = nearby + 1
				if hd < closest_d then closest_d = hd; closest_enemy = h end
			end
		end
	end

	for _, menu_name in ipairs(ui.neutral_def:ListEnabled() or {}) do
		local id = H.find_item_by_menu(menu_name)
		if id and H.is_hud_item_enabled(id, "neu_def") then
			local ok, ent = H.can_cast_action(me, id, false)
			if ok and ent then
				local fire, tgt, pos = false, me, mp
				if id == "minotaur_horn" then
					fire = nearby > 0 and hp_pct <= save_hp and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
				elseif id == "psychic_headband" and closest_enemy and closest_d <= 360 then
					local ctr = state.enemies[closest_enemy]
					if ctr and not ctr.immune and not ctr.invuln and not ctr.lotus and not ctr.linken and hp_pct <= save_hp then
						fire, tgt, pos = true, closest_enemy, ctr.pos
					end
				elseif id == "idol_of_screeauk" or id == "ash_legion_shield" or id == "metamorphic_mandible" then
					fire = nearby > 0 and hp_pct <= save_hp + 15
				elseif id == "seeds_of_serenity" then
					fire = (nearby > 0 and hp_pct <= save_hp + 15) or hp_pct <= math.min(50, save_hp)
					tgt = nil
				elseif id == "polliwog_charm" then
					fire = (nearby > 0 and hp_pct <= save_hp + 20) or hp_pct <= math.min(55, save_hp)
				elseif id == "mana_draught" then
					fire = (not in_combo) and (not NPC.IsAttacking(me)) and mana_pct <= 55
				elseif id == "flicker" then
					fire = (NPC.IsSilenced(me) or (nearby > 0 and closest_d <= 450 and hp_pct <= save_hp))
						and not H.is_rooted_or_leashed(me)
				end
				if fire then
					local sent, sent_ent = H.cast_order(me, id, tgt, pos, true)
					if sent then
						H.mark_auto_order_tick()
						state.last_neutral_save_at = now
						H.begin_pending_cast(me, id, sent_ent, tgt, pos, now)
						return true
					end
				end
			end
		end
	end
	return false
end

function H.run_auto_wand_faerie(me, now)
	if not ui.auto_wand_faerie or not ui.auto_wand_faerie:Get() then return false end
	if (now - (state.last_wand_at or 0)) < 0.30 then return false end
	if H.is_hard_disabled(me, false) or H.is_self_cycloned(me) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	local hp_pct = H.hp_pct(me)
	local thr = ui.wand_hp_pct and ui.wand_hp_pct:Get() or 25
	if hp_pct > thr then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp or H.count_enemies_near_pos(mp, 950, now) == 0 then return false end

	local wand_names = { "item_holy_locket", "item_magic_wand", "item_magic_stick", "item_faerie_fire" }
	for i = 1, #wand_names do
		local it = NPC.GetItem(me, wand_names[i], true)
		if it and Item.IsItemEnabled(it) and (Ability.GetCooldown(it) or 0) <= 0.05 then
			local ch = Item.RequiresCharges(it) and (Item.GetCurrentCharges(it) or 0) or 1
			if ch > 0 then
				Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
				state.last_wand_at = now
				return true
			end
		end
	end
	return false
end

-- ============================================================================
-- Creep Abuses: Chain-CC, Buffs, Harpy Vision, Satyr Purge, Rescue, Stacker
-- ============================================================================
function H.get_target_cc_remaining(target, tr, now)
	local cc_rem = math.max(0, (tr and tr.cc_end or 0) - now)
	local hard_rem = math.max(0, (tr and tr.hard_disable_end or 0) - now)
	if state.hex_flight and state.hex_flight.target == target and now < state.hex_flight.expire_at then
		local r = math.max(0, state.hex_flight.hex_end - now)
		cc_rem = math.max(cc_rem, r)
		hard_rem = math.max(hard_rem, r)
	end
	if state.atos_flight and state.atos_flight.target == target and now < state.atos_flight.until_at then
		cc_rem = math.max(cc_rem, (state.atos_flight.until_at - now) + 1.5)
	end
	local cf = state.target_cc_flight[target]
	if cf and now < cf.until_at then
		local r = math.max(0, cf.cc_end - now)
		cc_rem = math.max(cc_rem, r)
		hard_rem = math.max(hard_rem, r)
	end
	return cc_rem, hard_rem
end

function H.run_creep_passive_abuses(me, now, in_combo)
	local pl = Players.GetLocal()
	if not pl then return false end
	local mp = Entity.GetAbsOrigin(me)
	local creeps = H.get_my_creeps(me, now)
	if #creeps == 0 then return false end

	for i = 1, #creeps do
		local c = creeps[i]
		if c.pos then
			for j = 1, #c.spells do
				local sp = c.spells[j]
				local def = sp.def
				if H.can_creep_cast(c, sp, now) then
					-- 1. Harpy Scout Flying Vision Toggle
					if sp.name == "harpy_scout_take_off" and ui.creep_harpy_vision:Get() then
						local is_on = Ability.GetToggleState and Ability.GetToggleState(sp.ab)
						local mana_pct = (NPC.GetMaxMana(c.u) or 1) > 0 and ((c.mana / math.max(1, NPC.GetMaxMana(c.u))) * 100) or 100
						if (not is_on) and mana_pct >= 40 then
							H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE, nil, nil, sp.ab)
							state.creep_spell_cd[sp.ab] = now + 1.0
							return true
						end

					-- 2. Prowler Shaman Auto-Cast Freeze
					elseif sp.name == "spawnlord_master_freeze" then
						if Ability.GetAutoCastState and not Ability.GetAutoCastState(sp.ab) then
							H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO, nil, nil, sp.ab)
							state.creep_spell_cd[sp.ab] = now + 1.0
							return true
						end

					-- 3. Friendly Buffs, Heals & Water Bubbles
					elseif ui.creep_auto_buffs:Get() and (def.role == "buff" or def.role == "heal" or def.role == "shield") then
						local cr = Ability.GetCastRange(sp.ab) or def.range or 600
						local best_ally, best_score = nil, math.huge
						for ally, atr in pairs(state.allies) do
							if atr.alive and not atr.dormant and atr.pos and not atr.invuln
								and not NPC.HasState(ally, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
								and H.dist2d(c.pos, atr.pos) <= cr then
								if def.role == "buff" then
									if (not def.mod or not NPC.HasModifier(ally, def.mod)) then
										local sc = H.same_entity(ally, me) and 50 or atr.hp_pct
										if sp.name == "big_thunder_lizard_frenzy" and not H.same_entity(ally, me) then
											sc = sc - 40
										end
										if sc < best_score then best_score = sc; best_ally = ally end
									end
								elseif def.role == "heal" and atr.hp_pct <= 82 and not atr.ice_blast then
									if atr.hp_pct < best_score then best_score = atr.hp_pct; best_ally = ally end
								elseif def.role == "shield" and atr.hp_pct <= 78 and H.count_enemies_near_pos(atr.pos, 900, now) > 0 then
									if atr.hp_pct < best_score then best_score = atr.hp_pct; best_ally = ally end
								end
							end
						end
						-- Also heal injured persuaded creeps with Troll Priest if heroes are full
						if (not best_ally) and def.role == "heal" then
							for k = 1, #creeps do
								local oc = creeps[k]
								if oc.pos and oc.hp_pct <= 75 and H.dist2d(c.pos, oc.pos) <= cr then
									best_ally = oc.u
									break
								end
							end
						end
						if best_ally then
							if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, best_ally, Entity.GetAbsOrigin(best_ally), sp.ab) then
								state.creep_spell_cd[sp.ab] = now + 0.50
								return true
							end
						end

					-- 4. Satyr Trickster Purge on Debuffed Allies
					elseif sp.name == "satyr_trickster_purge" and ui.creep_satyr_purge:Get() then
						local cr = Ability.GetCastRange(sp.ab) or def.range or 450
						for ally, atr in pairs(state.allies) do
							if atr.alive and not atr.dormant and atr.pos and (atr.silenced or atr.rooted or atr.has_purge_debuff)
								and H.dist2d(c.pos, atr.pos) <= cr then
								if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, ally, atr.pos, sp.ab) then
									state.creep_spell_cd[sp.ab] = now + 0.45
									return true
								end
							end
						end
					end
				end
			end
		end
	end

	-- 5. Wildwing Hurricane Peel for endangered Chen/ally outside combo
	if ui.creep_wildwing_hurricane:Get() and not in_combo and mp then
		for i = 1, #creeps do
			local c = creeps[i]
			if c.pos then
				for j = 1, #c.spells do
					local sp = c.spells[j]
					if sp.name == "enraged_wildkin_hurricane" and H.can_creep_cast(c, sp, now) then
						local cr = Ability.GetCastRange(sp.ab) or sp.def.range or 500
						for h, tr in pairs(state.enemies) do
							if tr.alive and not tr.dormant and tr.pos and not tr.immune and not tr.invuln
								and H.dist2d(mp, tr.pos) <= 320 and H.hp_pct(me) <= 45 and H.dist2d(c.pos, tr.pos) <= cr then
								local push_to = H.extend2d(mp, tr.pos, 450)
								Player.PrepareUnitOrders(
									pl,
									Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION,
									nil,
									push_to,
									sp.ab,
									Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
									c.u,
									false, false, false, true, K.ORDER_ID, false
								)
								state.pending_vec_hurricanes[c.u] = {
									ab = sp.ab,
									target = h,
									pos = H.copy_vec(tr.pos),
									send_at = now + 0.06,
									expire_at = now + 0.45,
								}
								state.creep_spell_cd[sp.ab] = now + 0.50
								return true
							end
						end
					end
				end
			end
		end
	end
	return false
end

function H.run_creep_rescue(me, now)
	if not ui.auto_creep_recall:Get() then return false end
	local creeps = H.get_my_creeps(me, now)
	if #creeps == 0 then return false end
	local pl = Players.GetLocal()
	local mp = Entity.GetAbsOrigin(me)
	local fnt = H.get_fountain_pos(me)
	if not pl or not mp then return false end

	local thr = ui.persuade_recall_hp:Get() or 25
	local far_endangered = false
	for i = 1, #creeps do
		local c = creeps[i]
		if c.pos and c.hp_pct <= thr and H.count_enemies_near_pos(c.pos, 850, now) > 0 then
			if H.dist2d(mp, c.pos) > 950 and c.is_persuaded then
				far_endangered = true
			end
			local retreat_pt = H.extend2d(c.pos, fnt, 700)
			H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, retreat_pt, nil)
		end
	end

	-- Self-cast Holy Persuasion to teleport far endangered creeps to Chen
	if far_endangered and not H.is_hog_channelling(me) then
		local ok_p, p_ent = H.can_cast_action(me, "persuasion", false)
		if ok_p and p_ent then
			if H.cast_order(me, "persuasion", me, mp, true) then
				H.dbg("Auto Creep Recall: self-cast Holy Persuasion")
				return true
			end
		end
	end
	return false
end

function H.run_creep_combo_ai(me, target, tr, now, harass_only)
	if not target or not tr then return false end
	local tp = H.target_pos(target, tr)
	if not tp then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	local mp = Entity.GetAbsOrigin(me)
	local creeps = H.get_my_creeps(me, now)
	if #creeps == 0 then return false end

	local gap = ui.creep_chain_gap:Get() or 0.15
	local chain_cc = (not harass_only) and ui.creep_chain_cc:Get()
	local cc_rem, hard_rem = H.get_target_cc_remaining(target, tr, now)
	local air_rem = math.max(0, (tr.cyclone_end or 0) - now)

	for i = 1, #creeps do
		local c = creeps[i]
		if c.pos and c.u ~= state.stack_creep then
			local d = H.dist2d(c.pos, tp)
			local acted = false

			if air_rem <= 0.25 and not tr.invuln and not tr.out_of_game then
				for j = 1, #c.spells do
					local sp = c.spells[j]
					local def = sp.def
					if H.can_creep_cast(c, sp, now) then
						local allow_spell = true
						if harass_only then
							allow_spell = (sp.name == "harpy_storm_chain_lightning" or sp.name == "satyr_hellcaller_shockwave"
								or sp.name == "satyr_trickster_purge" or sp.name == "satyr_soulstealer_mana_burn"
								or sp.name == "warpine_raider_seed_shot")
						end

						if allow_spell then
							-- Chain CC Check (Zero Overlap!)
							if def.role == "cc" then
								if not chain_cc or tr.immune or (tr.linken and def.target == "enemy") then
									allow_spell = false
								elseif cc_rem > gap or hard_rem > gap then
									allow_spell = false
								end
							elseif def.role == "purge" then
								if (not ui.creep_satyr_purge:Get()) or tr.immune or tr.dormant then
									allow_spell = false
								elseif (not tr.has_purge_buff) and (not NPC.IsIllusion(target)) and cc_rem > 0.2 then
									allow_spell = false
								end
							elseif def.role == "displace" then
								if (not ui.creep_wildwing_hurricane:Get()) or tr.immune or tr.dormant or not mp then
									allow_spell = false
								elseif H.dist2d(mp, tp) <= 450 then
									allow_spell = false
								end
							elseif def.role == "nuke" or def.role == "debuff" or def.role == "disarm" then
								if tr.immune and def.role ~= "summon" then
									allow_spell = false
								end
								if def.role == "disarm" and tr.disarmed then
									allow_spell = false
								end
							elseif def.role == "buff" or def.role == "heal" or def.role == "shield" or def.role == "vision" or def.role == "zone" then
								allow_spell = false
							end
						end

						if allow_spell then
							if def.target == "none" then
								local eff_r = (def.radius or 250) - 35
								if d <= eff_r then
									if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab) then
										state.creep_spell_cd[sp.ab] = now + 0.50
										if def.role == "cc" then
											local dur = def.cc_dur or 1.4
											local flight_end = now + (def.cp or 0.35) + 0.12
											state.target_cc_flight[target] = { until_at = flight_end, cc_end = flight_end + dur }
											cc_rem = dur
											hard_rem = dur
										end
										acted = true
										break
									end
								elseif def.role == "cc" and not harass_only and d <= (eff_r + 420) then
									local pred = H.predict_enemy_pos(target, def.cp or 0.35, now) or tp
									H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, pred, nil)
									acted = true
									break
								end
							elseif def.target == "enemy" or def.target == "both" then
								local cr = (Ability.GetCastRange(sp.ab) or def.range or 600) + 15
								if not tr.dormant and d <= cr then
									if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, target, tp, sp.ab) then
										state.creep_spell_cd[sp.ab] = now + 0.45
										if def.role == "cc" then
											local travel = def.speed and (d / def.speed) or 0.20
											local flight_end = now + (def.cp or 0.3) + travel + 0.10
											state.target_cc_flight[target] = { until_at = flight_end, cc_end = flight_end + (def.cc_dur or 1.4) }
											cc_rem = def.cc_dur or 1.4
											hard_rem = cc_rem
										end
										acted = true
										break
									end
								end
							elseif def.target == "point" then
								local cr = (Ability.GetCastRange(sp.ab) or def.range or 600) + 15
								local lead = (def.cp or 0.35) + (def.speed and (d / def.speed) or 0.45)
								local pred = H.predict_enemy_pos(target, math.min(1.3, lead), now) or tp
								if H.dist2d(c.pos, pred) <= cr then
									if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, sp.ab) then
										state.creep_spell_cd[sp.ab] = now + 0.55
										if def.role == "cc" then
											local flight_end = now + math.min(1.5, lead) + 0.12
											state.target_cc_flight[target] = { until_at = flight_end, cc_end = flight_end + (def.cc_dur or 1.5) }
											cc_rem = def.cc_dur or 1.5
											hard_rem = cc_rem
										end
										acted = true
										break
									end
								end
							elseif def.target == "vector_unit" and mp then
								local cr = (Ability.GetCastRange(sp.ab) or def.range or 500) + 15
								if not tr.dormant and d <= cr then
									local pull_to = H.extend2d(tp, mp, 420)
									Player.PrepareUnitOrders(
										pl,
										Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION,
										nil,
										pull_to,
										sp.ab,
										Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
										c.u,
										false, false, false, true, K.ORDER_ID, false
									)
									state.pending_vec_hurricanes[c.u] = {
										ab = sp.ab,
										target = target,
										pos = H.copy_vec(tp),
										send_at = now + 0.06,
										expire_at = now + 0.45,
									}
									state.creep_spell_cd[sp.ab] = now + 0.55
									acted = true
									break
								end
							end
						end
					end
				end
			end

			-- Bodyblock or Attack Target if no spell was cast this tick
			if (not acted) and (ui.combo_creep_focus:Get() or harass_only) then
				local speed_sq = (tr.vx or 0) * (tr.vx or 0) + (tr.vy or 0) * (tr.vy or 0)
				local is_fleeing = speed_sq > (180 * 180) and not tr.stunned and not tr.rooted
				local atk_r = (NPC.GetAttackRange and NPC.GetAttackRange(c.u)) or 150
				if (not harass_only) and ui.combo_bodyblock:Get() and is_fleeing and atk_r <= 250 and (i % 2 == 0) and d <= 420 then
					local block_pt = H.predict_enemy_pos(target, 0.35, now) or tp
					H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, block_pt, nil)
				elseif not tr.dormant and not tr.invuln and not tr.out_of_game then
					H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, target, tp, nil)
				else
					H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, tp, nil)
				end
			end
		end
	end
	return true
end

-- ============================================================================
-- Auto Persuade (Best Priority, Level Req, Shard & Scepter Ancient Limits)
-- ============================================================================
function H.run_auto_persuade(me, now, force_manual)
	local mode = ui.persuade_mode:Get() -- 0=Off, 1=Best Priority Only, 2=Fill Any + Upgrade
	if (not force_manual) and (not ui.auto_persuade:Get() or mode == 0) then return false end
	if (now - (state.last_persuade_at or 0)) < 0.45 then return false end

	local ok_p, p_ent = H.can_cast_action(me, "persuasion", false)
	if not ok_p or not p_ent then return false end

	local max_units, level_req, max_ancients = H.get_persuasion_limits(me)
	if max_units <= 0 then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local cr = H.spell_cast_range(me, p_ent, K.SPELLS.persuasion, "persuasion")
	local search_r = force_manual and (cr + 350) or (cr + 60)

	local creeps = H.get_my_creeps(me, now)
	local pers_count, anc_count = 0, 0
	local worst_rank = -1
	for i = 1, #creeps do
		if creeps[i].is_persuaded then
			pers_count = pers_count + 1
			if creeps[i].ancient then anc_count = anc_count + 1 end
			if creeps[i].rank > worst_rank then worst_rank = creeps[i].rank end
		end
	end

	local cursor = force_manual and Input.GetWorldCursorPos() or nil
	local my_team = Entity.GetTeamNum(me)
	local best_u, best_score = nil, math.huge

	for _, u in ipairs(NPCs.GetAll() or {}) do
		if u and Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u)
			and Entity.GetTeamNum(u) ~= my_team
			and (NPC.IsNeutral and NPC.IsNeutral(u))
			and not (NPC.IsRoshan and NPC.IsRoshan(u))
			and not (NPC.IsAncient and NPC.IsAncient(u) and max_ancients <= 0)
			and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
			local un = NPC.GetUnitName(u) or ""
			local is_anc = H.is_ancient_unit(u, un)
			local ulvl = H.get_unit_level(u, un)
			local up = Entity.GetAbsOrigin(u)
			if up and ulvl <= level_req and ((not is_anc) or anc_count < max_ancients) then
				local d = H.dist2d(mp, up)
				if d <= search_r then
					local rank, in_enabled = H.get_creep_priority_rank(un)
					local allow = false
					if pers_count < max_units then
						allow = force_manual or (mode == 2) or in_enabled
					elseif (mode == 2 or force_manual) and in_enabled and rank < worst_rank then
						allow = true
					end
					if allow then
						local sc = rank * 1000 + (cursor and H.dist2d(cursor, up) or d)
						if sc < best_score then
							best_score = sc
							best_u = u
						end
					end
				end
			end
		end
	end

	if best_u then
		local bp = Entity.GetAbsOrigin(best_u)
		local sent, sent_ent = H.cast_order(me, "persuasion", best_u, bp, true)
		if sent then
			H.mark_auto_order_tick()
			H.begin_pending_cast(me, "persuasion", sent_ent, best_u, bp, now)
			H.dbg("Auto Persuade: " .. tostring(NPC.GetUnitName(best_u)))
			return true
		end
	end
	return false
end

-- ============================================================================
-- Auto Jungle Camp Stacker
-- ============================================================================
function H.load_camps()
	if state.camps_loaded then return state.camps_cache or {} end
	state.camps_loaded = true
	local camps = {}
	if Camps and type(Camps.GetAll) == "function" then
		for _, camp in ipairs(Camps.GetAll() or {}) do
			local box = Camp and Camp.GetCampBox and Camp.GetCampBox(camp) or nil
			local orig = Entity.GetAbsOrigin(camp)
			local cx, cy, cz = nil, nil, 128
			if orig and (math.abs(orig.x) > 1 or math.abs(orig.y) > 1) then
				cx, cy, cz = orig.x, orig.y, orig.z or 128
			elseif box and box.min and box.max then
				cx = (box.min.x + box.max.x) * 0.5
				cy = (box.min.y + box.max.y) * 0.5
				cz = box.min.z or 128
			end
			if cx and cy then
				camps[#camps + 1] = { pos = Vector(cx, cy, cz), box = box }
			end
		end
	end
	state.camps_cache = camps
	return camps
end

function H.run_auto_stacker(me, now, force_key)
	local active = force_key or ui.auto_stack:Get()
	if not active then
		state.stack_plan = nil
		state.stack_creep = nil
		return false
	end
	local pl = Players.GetLocal()
	local mp = Entity.GetAbsOrigin(me)
	if not pl or not mp then return false end

	local camps = H.load_camps()
	if #camps == 0 then return false end

	local creeps = H.get_my_creeps(me, now)
	if #creeps == 0 then
		state.stack_plan = nil
		state.stack_creep = nil
		return false
	end

	-- Pick lowest-priority / non-critical persuaded creep to stack
	local stack_c = creeps[#creeps]
	state.stack_creep = stack_c.u
	if not stack_c.pos then return false end

	-- Find nearest camp within 2600u of creep (or Chen)
	local best_camp, best_d = nil, math.huge
	for i = 1, #camps do
		local c = camps[i]
		local d = H.dist2d(stack_c.pos, c.pos)
		if d <= 2800 and d < best_d then
			best_d = d
			best_camp = c
		end
	end
	if not best_camp then
		state.stack_plan = nil
		return false
	end

	local fnt = H.get_fountain_pos(me)
	local wait_pt = H.find_traversable_near(stack_c.pos, H.extend2d(best_camp.pos, fnt, 520), 650)
	local pull_pt = H.find_traversable_near(best_camp.pos, H.extend2d(best_camp.pos, fnt, 1250), 1400)
	local dota_t = H.dota_time()
	local cur_min = math.floor(dota_t / 60)
	local sec = dota_t % 60
	local pull_sec = ui.stack_sec:Get() or 53.2

	state.stack_camp_pos = best_camp.pos
	state.stack_pull_pos = pull_pt
	state.stack_plan = {
		creep = stack_c.label,
		sec = sec,
		pull_sec = pull_sec,
		phase = (sec >= pull_sec and sec < 59.5) and "PULLING" or "WAITING",
	}

	if sec < (pull_sec - 0.6) then
		if H.dist2d(stack_c.pos, wait_pt) > 95 then
			H.issue_creep_order(pl, stack_c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, wait_pt, nil)
		end
	elseif sec >= pull_sec and sec < 55.2 then
		if state.stack_aggro_sent_min ~= cur_min then
			-- Attack nearest neutral inside camp or attack-move center
			local target_n = nil
			local best_nd = 450
			for _, u in ipairs(NPCs.GetAll() or {}) do
				if u and Entity.IsAlive(u) and not Entity.IsDormant(u) and (NPC.IsNeutral and NPC.IsNeutral(u)) then
					local up = Entity.GetAbsOrigin(u)
					if up and H.dist2d(up, best_camp.pos) < best_nd then
						best_nd = H.dist2d(up, best_camp.pos)
						target_n = u
					end
				end
			end
			if target_n then
				H.issue_creep_order(pl, stack_c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, target_n, Entity.GetAbsOrigin(target_n), nil)
			else
				H.issue_creep_order(pl, stack_c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, best_camp.pos, nil)
			end
			state.stack_aggro_sent_min = cur_min
		elseif sec >= (pull_sec + 0.8) and state.stack_pull_sent_min ~= cur_min then
			H.issue_creep_order(pl, stack_c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, pull_pt, nil)
			state.stack_pull_sent_min = cur_min
		end
	elseif sec >= 55.2 and sec < 59.8 then
		if H.dist2d(stack_c.pos, pull_pt) > 120 then
			H.issue_creep_order(pl, stack_c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, pull_pt, nil)
		end
	end
	return true
end

-- ============================================================================
-- Offensive Items, Linken Breaker, Hit & Run, Combo, Harass, Push, Escape
-- ============================================================================
function H.shield_blocks_action(me, id, ent, def, target, tr, now)
	if not target or not tr or not def then return false end
	if def.target == "enemy" then
		if ui.shield_smart:Get() then
			local cp = (ent and Ability.GetCastPoint(ent)) or 0.05
			local turn_t = (not tr.dormant and NPC.GetTimeToFace) and (NPC.GetTimeToFace(me, target) or 0) or 0
			if (tr.reflect_end or 0) > now + math.max(0, cp + turn_t - 0.05) then
				return true
			end
		elseif tr.lotus then
			return true
		end
	end
	if not def.pierce and tr.immune then
		if ui.shield_smart:Get() and (tr.bkb_end or 0) > now then
			local ttl = (def.delay or 0.05) + H.ping()
			if (tr.bkb_end - now) <= ttl - 0.06 then
				return false
			end
		end
		return true
	end
	return false
end

function H.is_protected_from_linken(id)
	return id == "penitence" or id == "hex" or id == "bloodthorn" or id == "orchid"
		or id == "nullifier" or id == "ethereal" or id == "eul" or id == "wind_waker"
end

function H.pick_linken_breaker(me, target, tr, now)
	if not ui.items_enable:Get() or not target or not tr or tr.dormant then return nil end
	local mp = Entity.GetAbsOrigin(me)
	local tp = H.target_pos(target, tr)
	if not mp or not tp then return nil end
	local dist = H.dist2d(mp, tp)
	for _, menu_name in ipairs(ui.linkens:ListEnabled() or {}) do
		local id, def = H.find_item_by_menu(menu_name)
		if id and def then
			local ok, ent = H.can_cast_action(me, id, false)
			if ok and ent and not H.shield_blocks_action(me, id, ent, def, target, tr, now) then
				if dist <= H.spell_cast_range(me, ent, def, id) + 10 then
					return id
				end
			end
		end
	end
	return nil
end

function H.try_linken_break(me, target, tr, now)
	if not target or not tr or not tr.linken or tr.dormant then return false end
	local bid = H.pick_linken_breaker(me, target, tr, now)
	if not bid then return false end
	local sent, sent_ent = H.cast_order(me, bid, target, tr.pos, true)
	if sent then
		local spd = K.LINKEN_PROJ_SPEED[bid]
		local mp = Entity.GetAbsOrigin(me)
		local d = (mp and tr.pos) and H.dist2d(mp, tr.pos) or 400
		local wait_t = spd and math.min(0.75, (d / spd) + 0.14 + H.ping()) or (0.14 + H.ping())
		state.pending_linken = {
			ent = sent_ent,
			cd = sent_ent and Ability.GetCooldown(sent_ent) or 0,
			target = target,
			started_at = now,
			until_at = now + wait_t,
		}
		return true
	end
	return false
end

function H.pick_smart_item(me, target, dist, tr, now)
	if (not ui.items_enable:Get() and not ui.neutrals_enable:Get()) or not target or not tr then return nil end
	if tr.invuln or tr.out_of_game then return nil end
	local cc_rem, hard_rem = H.get_target_cc_remaining(target, tr, now)
	local air_rem = math.max(0, (tr.cyclone_end or 0) - now)
	if air_rem > 0.25 then return nil end
	local has_breaker = (not tr.linken) or (H.pick_linken_breaker(me, target, tr, now) ~= nil)

	if ui.items_enable:Get() then
		for _, menu_name in ipairs(ui.items:ListEnabled() or {}) do
			local id, def = H.find_item_by_menu(menu_name)
			if id and def and H.is_hud_item_enabled(id, "off") and id ~= "refresher" then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent and not H.shield_blocks_action(me, id, ent, def, target, tr, now)
					and not (def.target == "enemy" and tr.dormant) then
					local r = H.spell_cast_range(me, ent, def, id)
					local max_r = (def.target == "point") and (r + (def.aoe_edge or 0)) or ((def.target == "none") and r or (r + 15))
					if dist <= max_r then
						local item_ok = true
						if id == "hex" and ui.hex_no_overlap:Get() and hard_rem > 0.35 then
							item_ok = false
						elseif (id == "eul" or id == "wind_waker") and not tr.channel_spell and not tr.channel_tp then
							item_ok = false
						elseif (id == "atos" or id == "gleipnir") and ui.hex_no_overlap:Get() and cc_rem > 0.35 then
							item_ok = false
						elseif (id == "orchid" or id == "bloodthorn") and not tr.dormant
							and (NPC.HasModifier(target, "modifier_bloodthorn_debuff") or NPC.HasModifier(target, "modifier_orchid_malevolence_debuff")) then
							item_ok = false
						elseif id == "nullifier" and not tr.dormant and NPC.HasModifier(target, "modifier_item_nullifier_mute") then
							item_ok = false
						elseif (id == "vessel" or id == "urn") and not tr.dormant
							and (NPC.HasModifier(target, "modifier_item_spirit_vessel_damage") or NPC.HasModifier(target, "modifier_item_urn_damage")) then
							item_ok = false
						elseif id == "halberd" and not tr.dormant and NPC.HasModifier(target, "modifier_heavens_halberd_debuff") then
							item_ok = false
						elseif id == "veil" and not tr.dormant and NPC.HasModifier(target, "modifier_item_veil_of_discord_debuff") then
							item_ok = false
						elseif id == "blood_grenade" and ((state.grenade_target_cd[target] or 0) > now or (not tr.dormant and NPC.HasModifier(target, "modifier_item_blood_grenade_debuff"))) then
							item_ok = false
						end
						if item_ok and tr.linken and def.target == "enemy" and not has_breaker
							and H.is_protected_from_linken(id) and not ui.linkens:Get(def.menu) then
							item_ok = false
						end
						if item_ok then
							return id, ent, def
						end
					end
				end
			end
		end
	end

	if ui.neutrals_enable:Get() then
		for _, menu_name in ipairs(ui.neutral_off:ListEnabled() or {}) do
			local id, def = H.find_item_by_menu(menu_name)
			if id and def and H.is_hud_item_enabled(id, "neu_off") then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent and not H.shield_blocks_action(me, id, ent, def, target, tr, now)
					and not (def.target == "enemy" and tr.dormant) then
					local r = H.spell_cast_range(me, ent, def, id)
					local max_r = (def.target == "point") and (r + (def.aoe_edge or 0)) or ((def.target == "none") and r or (r + 15))
					if dist <= max_r then
						return id, ent, def
					end
				end
			end
		end
	end
	return nil
end

function H.try_attack_or_move(me, target, tr, now)
	if H.is_hog_channelling(me) or state.pending_cast then return end
	if H.queue_len() >= 2 then return end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end

	if not target or not tr or not H.target_pos(target, tr) then
		if ui.no_target_mode:Get() == 0 and (now - state.last_move_at) >= 0.14 then
			local cp = Input.GetWorldCursorPos()
			if cp and (not state.last_move_pos or H.dist2d(cp, state.last_move_pos) > 30 or (now - state.last_move_at) >= 0.40) then
				NPC.MoveTo(me, cp, false, false, false, false, K.ORDER_ID, false)
				state.last_move_at = now
				state.last_move_pos = H.copy_vec(cp)
			end
		end
		return
	end

	local tp = H.target_pos(target, tr)
	local d = H.dist2d(mp, tp)
	local atk_r = (NPC.GetAttackRange(me) or 650) + (NPC.GetAttackRangeBonus(me) or 0)
	local ms = ui.move_style:Get() -- 0=To Target, 1=To Cursor, 2=Stand Still

	if ui.attack_in_combo:Get() and not tr.dormant and not tr.invuln and not tr.out_of_game and not tr.nightmared
		and not NPC.HasState(target, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED) then
		local chase_r = (ms == 0) and (atk_r + 170) or (atk_r + 40)
		if d <= chase_r then
			local pl = Players.GetLocal()
			local atk_cd = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 1.2
			local since_cmd = now - (state.last_attack_at or 0)
			local since_launch = now - (state.last_atk_launch_at or 0)
			local attacking_now = (NPC.IsAttacking(me) == true)
			local target_changed = (state.last_atk_target ~= target)

			if ui.hitrun:Get() then
				local atk_pt = H.clamp(atk_cd * 0.35, 0.25, 0.50)
				local ready = since_launch >= math.max(0.25, atk_cd - atk_pt)
				local atk_pending = (state.last_attack_at or 0) > (state.last_atk_launch_at or 0)
				if atk_pending and not target_changed and (attacking_now or since_cmd < atk_cd * 0.75) then
					return
				end
				if ready and pl and (not attacking_now or target_changed or since_cmd >= 0.65) and since_cmd >= 0.18 then
					Player.AttackTarget(pl, me, target, false, false, false, K.ORDER_ID, false)
					state.last_attack_at = now
					state.last_atk_target = target
					return
				end
				if (not ready) and (not atk_pending) and since_launch >= 0.03 and (now - state.last_move_at) >= 0.10 then
					local dst = (ms == 1 and Input.GetWorldCursorPos()) or H.predict_enemy_pos(target, 0.15, now) or tp
					if ms ~= 2 and dst then
						local keep_pct = ui.keep_distance:Get() or 65
						local stop_r = math.max(120, atk_r * (keep_pct / 100.0))
						if ms == 0 and d <= stop_r then
							dst = H.extend2d(tp, mp, stop_r)
						end
						NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
						state.last_move_at = now
					end
					return
				end
			else
				if pl and (not attacking_now or target_changed) and since_cmd >= 0.22 then
					Player.AttackTarget(pl, me, target, false, false, false, K.ORDER_ID, false)
					state.last_attack_at = now
					state.last_atk_target = target
					return
				end
			end
		end
	end

	if ms == 2 or (now - state.last_move_at) < 0.12 then return end
	local dst = (ms == 1) and Input.GetWorldCursorPos() or (H.predict_enemy_pos(target, 0.15, now) or tp)
	if dst then
		local keep_pct = (ui.hitrun:Get() and ui.keep_distance:Get()) or 65
		if ms == 0 and keep_pct > 0 then
			local stop_r = math.max(120, atk_r * (keep_pct / 100.0))
			if d <= stop_r then return end
		end
		NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
		state.last_move_at = now
		state.last_move_pos = H.copy_vec(dst)
	end
end

function H.run_combo(me, target, now, harass_only)
	if H.tick_pending_cast(me, now) then return end
	if H.is_hog_channelling(me) and ui.protect_scepter_ult:Get() then
		if target then
			H.run_creep_combo_ai(me, target, state.enemies[target], now, harass_only)
		end
		return
	end

	local tr = target and state.enemies[target] or nil
	if not target or not tr then
		H.try_attack_or_move(me, nil, nil, now)
		return
	end

	-- Always direct creep micro & chain-CC immediately on target
	H.run_creep_combo_ai(me, target, tr, now, harass_only)

	local mp = Entity.GetAbsOrigin(me)
	local tp = H.target_pos(target, tr)
	if not mp or not tp then return end
	local dist = H.dist2d(mp, tp)

	-- Support & Defensive items / Divine Favor in fight
	if not harass_only then
		H.run_support_savers(me, now, true)
		H.try_neutral_saves(me, true, now)
	end

	if tr.invuln or tr.out_of_game then
		H.try_attack_or_move(me, target, tr, now)
		return
	end

	-- Linken breaker before Penitence / Hex
	if not harass_only and tr.linken and not tr.dormant and dist <= 900 then
		if H.try_linken_break(me, target, tr, now) then
			return
		end
	end

	-- 1. Penitence (Pure Damage + Slow + Bonus Attack Speed for Chen & All Creeps!)
	if ui.combo_abilities:Get(K.SPELLS.penitence.menu) and (harass_only or ui.combo_penitence_first:Get()) then
		local ok_pen, pen_ent = H.can_cast_action(me, "penitence", false)
		if ok_pen and pen_ent and not tr.dormant and not tr.linken
			and not H.shield_blocks_action(me, "penitence", pen_ent, K.SPELLS.penitence, target, tr, now) then
			local pr = H.spell_cast_range(me, pen_ent, K.SPELLS.penitence, "penitence")
			if dist <= pr + 15 then
				local sent, sent_ent = H.cast_order(me, "penitence", target, tp, true)
				if sent then
					H.begin_pending_cast(me, "penitence", sent_ent, target, tp, now)
					H.dbg("Combo Penitence cast")
					return
				end
			end
		end
	end

	if harass_only then
		H.try_attack_or_move(me, target, tr, now)
		return
	end

	-- 2. Zealot Innate Summon
	if ui.combo_zealot:Get() and ui.combo_abilities:Get(K.SPELLS.zealot.menu) and dist <= 900 then
		local ok_z, z_ent = H.can_cast_action(me, "zealot", false)
		if ok_z and z_ent then
			local sent, sent_ent = H.cast_order(me, "zealot", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "zealot", sent_ent, nil, mp, now)
				return
			end
		end
	end

	-- 3. Divine Favor (Self / Endangered Ally)
	if ui.combo_divine_favor_self:Get() and ui.combo_abilities:Get(K.SPELLS.divine_favor.menu) then
		if H.run_divine_favor(me, now, true) then return end
	end

	-- 4. Offensive / Control Items (Hex, Gleipnir, Atos, Bloodthorn, Orchid, Nullifier, Vessel, Shiva, etc.)
	local picked_id = H.pick_smart_item(me, target, dist, tr, now)
	if picked_id then
		local tgt_arg = (K.ITEMS[picked_id].target == "enemy") and target or nil
		local pos_arg = (K.ITEMS[picked_id].target == "point") and (H.predict_enemy_pos(target, 0.18, now) or tp) or tp
		local sent, sent_ent, used_pos = H.cast_order(me, picked_id, tgt_arg, pos_arg, true)
		if sent then
			H.begin_pending_cast(me, picked_id, sent_ent, target, used_pos, now)
			H.dbg("Combo Item: " .. picked_id)
			if not K.INSTANT_SELF_ITEMS[picked_id] then return end
		end
	end

	-- 5. Martyrdom (if present on hero)
	if ui.combo_abilities:Get(K.SPELLS.martyrdom.menu) and not tr.dormant and not tr.immune and not tr.linken then
		local ok_m, m_ent = H.can_cast_action(me, "martyrdom", false)
		if ok_m and m_ent and dist <= H.spell_cast_range(me, m_ent, K.SPELLS.martyrdom, "martyrdom") and H.hp_pct(me) > 45 then
			local sent, sent_ent = H.cast_order(me, "martyrdom", target, tp, true)
			if sent then
				H.begin_pending_cast(me, "martyrdom", sent_ent, target, tp, now)
				return
			end
		end
	end

	H.try_attack_or_move(me, target, tr, now)
end

function H.run_wave_push(me, now)
	local pl = Players.GetLocal()
	local mp = Entity.GetAbsOrigin(me)
	if not pl or not mp then return true end

	local creeps = H.get_my_creeps(me, now)
	if #creeps > 0 then
		local my_team = Entity.GetTeamNum(me)
		local goals = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.LANE_GOALS_RADIANT or K.LANE_GOALS_DIRE
		local goal = goals.mid
		local best_d = math.huge
		for _, k in ipairs({ "top", "mid", "bot", "core" }) do
			local d = H.dist2d(mp, goals[k])
			if d < best_d then best_d = d; goal = goals[k] end
		end

		-- Cast Raise Dead / Fireball / Shockwave on enemy wave/tower & attack-move
		for i = 1, #creeps do
			local c = creeps[i]
			if c.pos and c.u ~= state.stack_creep then
				local cast_done = false
				for j = 1, #c.spells do
					local sp = c.spells[j]
					if sp.name == "dark_troll_warlord_raise_dead" and H.can_creep_cast(c, sp, now) then
						if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab) then
							state.creep_spell_cd[sp.ab] = now + 0.50
							cast_done = true
							break
						end
					elseif (sp.name == "big_thunder_lizard_frenzy" or sp.name == "ogre_magi_frost_armor") and H.can_creep_cast(c, sp, now) then
						if not NPC.HasModifier(c.u, sp.def.mod or "") then
							if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, c.u, c.pos, sp.ab) then
								state.creep_spell_cd[sp.ab] = now + 0.50
								cast_done = true
								break
							end
						end
					end
				end
				if not cast_done then
					H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, goal, nil)
				end
			end
		end
	end

	-- Buff push with Drums / Bearing / Divine Favor
	if ui.items_enable:Get() then
		for _, id in ipairs({ "bearing", "drums" }) do
			if H.is_hud_item_enabled(id, "sup") then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent then
					H.cast_order(me, id, nil, nil, true)
					break
				end
			end
		end
	end
	if (now - state.last_move_at) >= 0.14 and H.queue_len() < 2 and not H.is_hog_channelling(me) then
		local cp = Input.GetWorldCursorPos()
		if cp then
			NPC.MoveTo(me, cp, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
	end
	return true
end

function H.get_escape_pos(me, mp)
	local dir_mode = ui.escape_dir:Get() -- 0=Fountain, 1=Cursor, 2=Away from Enemies
	if dir_mode == 1 then
		local cp = Input.GetWorldCursorPos()
		if cp and H.dist2d(mp, cp) > 60 then return cp end
	elseif dir_mode == 2 then
		local sx, sy, cnt = 0, 0, 0
		for _, tr in pairs(state.enemies) do
			if tr.alive and not tr.dormant and tr.pos then
				local d = H.dist2d(mp, tr.pos)
				if d <= 1300 then
					local w = 1300 - d
					local dx, dy = H.norm2d(mp.x - tr.pos.x, mp.y - tr.pos.y)
					sx = sx + dx * w
					sy = sy + dy * w
					cnt = cnt + 1
				end
			end
		end
		if cnt > 0 then
			local nx, ny, nl = H.norm2d(sx, sy)
			if nl > 0.01 then
				return Vector(mp.x + nx * 1100, mp.y + ny * 1100, H.ground_z(mp.x + nx * 1100, mp.y + ny * 1100, mp.z))
			end
		end
	end
	return H.get_fountain_pos(me)
end

function H.run_escape(me, now)
	if H.tick_pending_cast(me, now) then return true end
	if H.is_hog_channelling(me) and ui.protect_scepter_ult:Get() then return true end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return true end
	local esc_pos = H.get_escape_pos(me, mp)
	local fwd = H.get_forward(me) or Vector(1, 0, 0)
	local hp_pct = H.hp_pct(me)
	local invis = H.is_stealth_protected(me, now)
	local n_en, closest_d = H.count_enemies_near_pos(mp, 1100, now)
	local near_danger = n_en > 0
	local closest_enemy = nil
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and H.dist2d(mp, tr.pos) <= (closest_d + 10) then
			closest_enemy = h
			break
		end
	end

	-- Blink toward safety first if enabled & not rooted
	if ui.escape_items:Get(K.ITEMS.blink.menu) and not H.is_rooted_or_leashed(me) and not invis then
		local ok_b, b_ent = H.can_cast_action(me, "blink", false)
		if ok_b and b_ent then
			local br = H.spell_cast_range(me, b_ent, K.ITEMS.blink, "blink")
			local aim = H.find_traversable_near(mp, H.extend2d(mp, esc_pos, math.min(br - 20, H.dist2d(mp, esc_pos)), fwd), br - 15)
			if aim and H.cast_order(me, "blink", nil, aim, true) then
				H.begin_pending_cast(me, "blink", b_ent, nil, aim, now)
				return true
			end
		end
	end

	for _, menu_name in ipairs(ui.escape_items:ListEnabled() or {}) do
		local id = H.find_item_by_menu(menu_name)
		if id and id ~= "blink" then
			local is_invis = (id == "glimmer")
			if (not is_invis or (near_danger and not invis)) and not invis then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent then
					local need, tgt, pos = false, nil, mp
					if id == "force_staff" or id == "hurricane_pike" then
						local dx, dy = H.norm2d(esc_pos.x - mp.x, esc_pos.y - mp.y)
						if (fwd.x * dx + fwd.y * dy) >= 0.25 then
							need, tgt = true, me
						end
					elseif id == "wind_waker" or id == "eul" then
						need = near_danger and (closest_d <= 650 or hp_pct <= 60)
						tgt = me
					elseif id == "psychic_headband" and closest_enemy and closest_d <= 630 then
						local ctr = state.enemies[closest_enemy]
						if ctr and not ctr.immune and not ctr.invuln and not ctr.lotus and not ctr.linken then
							need, tgt, pos = true, closest_enemy, ctr.pos
						end
					elseif id == "ghost" or id == "glimmer" or id == "lotus" or id == "solar" or id == "pavise"
						or id == "bearing" or id == "drums" or id == "greaves" or id == "mekansm"
						or id == "bkb" or id == "minotaur_horn" or id == "idol_of_screeauk" or id == "disperser" or id == "flicker" then
						need = near_danger or hp_pct <= 75 or NPC.IsSilenced(me) or H.is_rooted_or_leashed(me)
						tgt = (K.ITEMS[id].target == "ally" or K.ITEMS[id].target == "self") and me or nil
					end
					if need then
						local sent, sent_ent = H.cast_order(me, id, tgt, pos, true)
						if sent then
							if is_invis then state.escape_invis_at = now end
							H.begin_pending_cast(me, id, sent_ent, tgt, pos, now)
							return true
						end
					end
				end
			end
		end
	end

	-- Also peel pursuers with Wildwing Hurricane / Satyr Purge / Centaur Stomp
	H.run_creep_passive_abuses(me, now, false)

	if (now - state.last_move_at) >= 0.08 and H.queue_len() < 3 then
		NPC.MoveTo(me, esc_pos, false, false, false, false, K.ORDER_ID, false)
		state.last_move_at = now
	end
	return true
end

-- ============================================================================
-- Passive Automations: Auto Interrupt & Auto Killsteal
-- ============================================================================
function H.run_auto_interrupt(me, now)
	if not ui.auto_interrupt:Get() then return false end
	if H.is_hog_channelling(me) or H.tick_pending_cast(me, now) or not H.can_issue_auto_order() then return false end
	local mp = Entity.GetAbsOrigin(me)
	local pl = Players.GetLocal()
	if not mp or not pl then return false end

	local tools = ui.interrupt_tools:ListEnabled() or {}
	if #tools == 0 then return false end
	local want_tp = ui.interrupt_tp:Get()
	local want_chan = ui.interrupt_channels:Get()
	local creeps = H.get_my_creeps(me, now)

	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and not tr.invuln and not tr.out_of_game and tr.pos then
			local is_tp = want_tp and (tr.channel_tp or NPC.HasModifier(h, "modifier_teleporting"))
			local is_chan = want_chan and (tr.channel_spell or (NPC.IsChannellingAbility(h) and not NPC.HasModifier(h, "modifier_teleporting")))
			if is_tp or is_chan then
				for ti = 1, #tools do
					local mname = tools[ti]
					if (mname == K.ITEMS.hex.menu or mname == K.ITEMS.eul.menu) and not tr.immune and not tr.linken and not tr.lotus then
						local id = (mname == K.ITEMS.hex.menu) and "hex"
							or (H.can_cast_action(me, "wind_waker", false) and "wind_waker" or "eul")
						local ok, it = H.can_cast_action(me, id, false)
						if ok and it and H.dist2d(mp, tr.pos) <= H.spell_cast_range(me, it, K.ITEMS[id], id) + 20 then
							local sent, sent_ent = H.cast_order(me, id, h, tr.pos, true)
							if sent then
								H.mark_auto_order_tick()
								H.begin_pending_cast(me, id, sent_ent, h, tr.pos, now)
								return true
							end
						end
					elseif not tr.immune then
						local wanted_spell = nil
						if mname == "Centaur War Stomp" then wanted_spell = "centaur_khan_war_stomp"
						elseif mname == "Dark Troll Ensnare" then wanted_spell = "dark_troll_warlord_ensnare"
						elseif mname == "Mud Golem Boulder" then wanted_spell = "mud_golem_hurl_boulder"
						elseif mname == "Wildwing Hurricane" then wanted_spell = "enraged_wildkin_hurricane"
						elseif mname == "Frog Stun" then wanted_spell = "frogmen_congregation_of_the_deep" end

						for ci = 1, #creeps do
							local c = creeps[ci]
							if c.pos then
								for si = 1, #c.spells do
									local sp = c.spells[si]
									local match = (sp.name == wanted_spell)
										or (mname == "Mud Golem Boulder" and sp.name == "mud_golem_hurl_big_boulder")
										or (mname == "Frog Stun" and (sp.name == "frogmen_tendrils_of_the_deep" or sp.name == "frogmen_arm_of_the_deep"))
									if match and H.can_creep_cast(c, sp, now) then
										local d = H.dist2d(c.pos, tr.pos)
										if sp.def.target == "none" and d <= (sp.def.radius or 250) then
											if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab) then
												state.creep_spell_cd[sp.ab] = now + 0.50
												return true
											end
										elseif sp.def.target == "enemy" and d <= (Ability.GetCastRange(sp.ab) or sp.def.range or 600) then
											if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, h, tr.pos, sp.ab) then
												state.creep_spell_cd[sp.ab] = now + 0.50
												return true
											end
										elseif sp.def.target == "point" and d <= (Ability.GetCastRange(sp.ab) or sp.def.range or 700) then
											if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, tr.pos, sp.ab) then
												state.creep_spell_cd[sp.ab] = now + 0.50
												return true
											end
										elseif sp.def.target == "vector_unit" and d <= (Ability.GetCastRange(sp.ab) or 500) then
											local push_to = H.extend2d(c.pos, tr.pos, 400)
											Player.PrepareUnitOrders(
												pl,
												Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION,
												nil,
												push_to,
												sp.ab,
												Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
												c.u,
												false, false, false, true, K.ORDER_ID, false
											)
											state.pending_vec_hurricanes[c.u] = {
												ab = sp.ab, target = h, pos = H.copy_vec(tr.pos),
												send_at = now + 0.06, expire_at = now + 0.45,
											}
											state.creep_spell_cd[sp.ab] = now + 0.50
											return true
										end
									end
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

function H.can_burst_kill_now(me, target, tr)
	if not target or not tr or tr.dormant or tr.invuln or tr.out_of_game then return false end
	if H.has_any_mod(target, K.NO_KS_MODS) or H.has_any_mod(target, K.DMG_REDUCE_MODS) then return false end
	local hp = Entity.GetHealth(target)
	if hp <= 0 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local tp = H.target_pos(target, tr)
	if not mp or not tp then return false end
	local dist = H.dist2d(mp, tp)
	local total = 0

	if not tr.immune then
		local ok_p, pen = H.can_cast_action(me, "penitence", false)
		if ok_p and pen and dist <= H.spell_cast_range(me, pen, K.SPELLS.penitence, "penitence") then
			total = total + H.pure_damage_to(me, target, H.get_penitence_damage(me))
		end
		if H.is_hud_item_enabled("shiva", "off") then
			local ok_sh, sh = H.can_cast_action(me, "shiva", true)
			if ok_sh and sh and dist <= 800 then
				local raw = Ability.GetLevelSpecialValueFor(sh, "blast_damage") or 225
				if raw <= 0 then raw = 225 end
				total = total + H.magic_damage_to(me, target, raw)
			end
		end
	end
	local creeps = H.get_my_creeps(me, H.now())
	for i = 1, #creeps do
		local c = creeps[i]
		if c.pos then
			for j = 1, #c.spells do
				local sp = c.spells[j]
				if sp.def.dmg and H.can_creep_cast(c, sp, H.now()) and not tr.immune then
					if H.dist2d(c.pos, tp) <= (Ability.GetCastRange(sp.ab) or sp.def.range or 700) then
						total = total + H.mitigate_damage(target, sp.def.dmg, "magic")
					end
				end
			end
		end
	end
	return total >= (hp * 1.04)
end

function H.run_auto_ks(me, now)
	if not ui.auto_ks:Get() then return false end
	if H.is_hog_channelling(me) or H.tick_pending_cast(me, now) or not H.can_issue_auto_order() then return false end
	local mp = Entity.GetAbsOrigin(me)
	local pl = Players.GetLocal()
	if not mp or not pl then return false end
	local tools = ui.ks_tools:ListEnabled() or {}
	if #tools == 0 then return false end
	local creeps = H.get_my_creeps(me, now)

	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and not tr.invuln and not tr.out_of_game and not tr.immune
			and tr.pos and H.is_real_enemy_hero(h)
			and not NPC.HasAegis(h) and not H.has_any_mod(h, K.NO_KS_MODS) and not H.has_any_mod(h, K.DMG_REDUCE_MODS) then
			local hp = Entity.GetHealth(h)
			local dist = H.dist2d(mp, tr.pos)
			for i = 1, #tools do
				local mname = tools[i]
				if mname == K.SPELLS.penitence.menu and not tr.linken and not tr.lotus then
					local ok, pen = H.can_cast_action(me, "penitence", false)
					if ok and pen and dist <= H.spell_cast_range(me, pen, K.SPELLS.penitence, "penitence") then
						if H.pure_damage_to(me, h, H.get_penitence_damage(me)) >= (hp + 10) then
							local sent, sent_ent = H.cast_order(me, "penitence", h, tr.pos, true)
							if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "penitence", sent_ent, h, tr.pos, now); return true end
						end
					end
				elseif mname == K.ITEMS.shiva.menu then
					local ok, sh = H.can_cast_action(me, "shiva", true)
					if ok and sh and dist <= 780 then
						local raw = Ability.GetLevelSpecialValueFor(sh, "blast_damage") or 225
						if raw <= 0 then raw = 225 end
						if H.magic_damage_to(me, h, raw) >= (hp + 10) then
							local sent, sent_ent = H.cast_order(me, "shiva", nil, nil, true)
							if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "shiva", sent_ent, h, mp, now); return true end
						end
					end
				elseif mname == K.ITEMS.ethereal.menu and not tr.linken and not tr.lotus then
					local ok, eb = H.can_cast_action(me, "ethereal", false)
					if ok and eb and dist <= H.spell_cast_range(me, eb, K.ITEMS.ethereal, "ethereal") then
						local raw = 125 + ((Hero and Hero.GetIntellectTotal and Hero.GetIntellectTotal(h)) or 50) * 1.5
						if H.magic_damage_to(me, h, raw) >= (hp + 12) then
							local sent, sent_ent = H.cast_order(me, "ethereal", h, tr.pos, true)
							if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "ethereal", sent_ent, h, tr.pos, now); return true end
						end
					end
				else
					local wanted = nil
					if mname == "Harpy Chain Lightning" then wanted = "harpy_storm_chain_lightning"
					elseif mname == "Satyr Shockwave" then wanted = "satyr_hellcaller_shockwave"
					elseif mname == "Mud Golem Boulder" then wanted = "mud_golem_hurl_boulder" end
					if wanted then
						for ci = 1, #creeps do
							local c = creeps[ci]
							if c.pos then
								for si = 1, #c.spells do
									local sp = c.spells[si]
									local match = (sp.name == wanted) or (wanted == "mud_golem_hurl_boulder" and sp.name == "mud_golem_hurl_big_boulder")
									if match and H.can_creep_cast(c, sp, now) then
										local cr = Ability.GetCastRange(sp.ab) or sp.def.range or 700
										if H.dist2d(c.pos, tr.pos) <= cr then
											local raw = (Ability.GetLevelSpecialValueFor(sp.ab, "damage") or Ability.GetLevelSpecialValueFor(sp.ab, "initial_damage") or sp.def.dmg or 150)
											if H.mitigate_damage(h, raw, "magic") >= (hp + 10) then
												if sp.def.target == "point" then
													local pred = H.predict_enemy_pos(h, 0.55, now) or tr.pos
													if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, sp.ab) then
														state.creep_spell_cd[sp.ab] = now + 0.55
														return true
													end
												else
													if H.issue_creep_order(pl, c.u, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, h, tr.pos, sp.ab) then
														state.creep_spell_cd[sp.ab] = now + 0.45
														return true
													end
												end
											end
										end
									end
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

-- ============================================================================
-- Rendering, World Visuals, Compact Creep Status HUD & Inventory Badges
-- ============================================================================
function H.check_builtin_conflict()
	local clk = os and type(os.clock) == "function" and os.clock() or 0
	if state.builtin_chen_checked_at and (clk - state.builtin_chen_checked_at) < 0.25 and (clk >= state.builtin_chen_checked_at) then
		return state.builtin_chen_conflict == true
	end
	state.builtin_chen_checked_at = clk
	if not ui.enable or not ui.enable:Get() then
		state.builtin_chen_conflict = false
		return false
	end
	if (not state.builtin_chen_widget) and Menu and type(Menu.Find) == "function" then
		state.builtin_chen_widget = Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Main", "Enable")
	end
	local active = false
	if state.builtin_chen_widget and type(state.builtin_chen_widget.Get) == "function" then
		local ok_g, val = pcall(state.builtin_chen_widget.Get, state.builtin_chen_widget)
		if ok_g and val == true then
			active = true
		end
	end
	state.builtin_chen_conflict = active
	return active
end

function R.draw_builtin_warning(scr)
	if state.builtin_chen_conflict ~= true then return end
	local f = R.font_b or R.font_n
	if not f then return end

	local main_txt = L("chp_builtin_warn_title")
	local sub_txt = L("chp_builtin_warn_sub")
	local path_txt = L("chp_builtin_warn_path")

	local fs1 = math.max(36, math.min(64, math.floor(scr.y * 0.052)))
	local fs2 = math.max(19, math.min(30, math.floor(scr.y * 0.023)))
	local fs3 = math.max(16, math.min(24, math.floor(scr.y * 0.018)))

	local s1 = Render.TextSize(f, fs1, main_txt)
	local s2 = Render.TextSize(f, fs2, sub_txt)
	local s3 = Render.TextSize(f, fs3, path_txt)

	local max_tw = math.max(s1.x, s2.x, s3.x)
	local box_w = math.max(math.floor(scr.x * 0.50), max_tw + 84)
	box_w = math.min(box_w, math.floor(scr.x * 0.90))
	local total_th = s1.y + s2.y + s3.y + 22
	local box_h = math.max(math.floor(scr.y * 0.24), total_th + 56)

	local bx = math.floor((scr.x - box_w) * 0.5)
	local by = math.floor((scr.y - box_h) * 0.42)

	Render.FilledRect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(26, 6, 8, 232), 14)
	Render.Rect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(255, 48, 48, 250), 14, Enum.DrawFlags.None, 3.0)
	Render.Rect(Vec2(bx + 4, by + 4), Vec2(bx + box_w - 4, by + box_h - 4), Color(255, 90, 90, 95), 11, Enum.DrawFlags.None, 1.0)

	local y1 = by + math.floor((box_h - total_th) * 0.5)
	local x1 = math.floor((scr.x - s1.x) * 0.5)
	Render.Text(f, fs1, main_txt, Vec2(x1 + 3, y1 + 3), Color(0, 0, 0, 230))
	Render.Text(f, fs1, main_txt, Vec2(x1, y1), Color(255, 52, 52, 255))

	local y2 = y1 + s1.y + 12
	local x2 = math.floor((scr.x - s2.x) * 0.5)
	Render.Text(f, fs2, sub_txt, Vec2(x2 + 2, y2 + 2), Color(0, 0, 0, 210))
	Render.Text(f, fs2, sub_txt, Vec2(x2, y2), Color(255, 215, 215, 250))

	local y3 = y2 + s2.y + 10
	local x3 = math.floor((scr.x - s3.x) * 0.5)
	Render.Text(f, fs3, path_txt, Vec2(x3 + 1, y3 + 1), Color(0, 0, 0, 200))
	Render.Text(f, fs3, path_txt, Vec2(x3, y3), Color(255, 165, 165, 240))
end

function R.ensure_fonts()
	if R.fonts_loaded then return end
	R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	R.font_panel = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	if not R.font_n or R.font_n == 0 then R.font_n = R.font_b end
	if not R.font_panel or R.font_panel == 0 then R.font_panel = R.font_b end
	R.font_icon = Render.LoadFont("FontAwesome", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not R.font_icon or R.font_icon == 0 then R.font_icon = R.font_b end
	if Render.LoadImage then
		R.hero_img = Render.LoadImage(K.HERO_ICON)
		R.penitence_img = Render.LoadImage(K.SPELLS.penitence.icon)
		R.persuasion_img = Render.LoadImage(K.SPELLS.persuasion.icon)
		R.df_img = Render.LoadImage(K.SPELLS.divine_favor.icon)
		R.hog_img = Render.LoadImage(K.SPELLS.hand_of_god.icon)
	end
	R.fonts_loaded = true
end

function R.get_theme()
	local clk = os.clock()
	if not R.theme or clk >= R.theme_at then
		local s = (Menu and type(Menu.Style) == "function" and Menu.Style()) or {}
		R.theme = {
			bg = s.main_background or Color(15, 18, 26, 232),
			card = s.group_background or Color(22, 26, 36, 218),
			btn_bg = s.button_background or Color(34, 40, 56, 220),
			outline = s.outline or Color(255, 255, 255, 36),
			primary = s.primary or Color(98, 220, 175, 255),
			text = s.active_widgets_text or Color(242, 246, 252, 255),
			subtext = s.primary_widgets_text or Color(168, 178, 196, 230),
			active = s.indication_active or Color(98, 228, 148, 240),
		}
		R.theme_at = clk + 0.25
	end
	return R.theme
end

function R.is_my_hero_hud_active(me)
	local pl = Players.GetLocal()
	if not pl then return false end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel == 0 or not H.same_entity(sel[1], me) then return false end
	if Player.GetTeamPlayer then
		local tp = Player.GetTeamPlayer(pl, R.team_player_buf)
		if tp and tp.override_selection_entity and Entity.IsNPC(tp.override_selection_entity) and not H.same_entity(tp.override_selection_entity, me) then
			return false
		end
	end
	if R.lower_hud_panel and R.lower_hud_panel:IsValid() and not R.lower_hud_panel:IsVisible() then
		return false
	end
	return true
end

function R.refresh_inv_rects(scr, now)
	local ttl = (next(R.inv_rects) ~= nil) and 2.5 or 0.65
	if now >= R.inv_rects_at and (now - R.inv_rects_at) < ttl and R.inv_rects_w == scr.x then return end
	R.inv_rects_at = now
	R.inv_rects_w = scr.x
	R.inv_rects = {}
	R.inv_panels = {}
	if not Panorama then return end
	local hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	R.lower_hud_panel = hud
	for slot = 0, 5 do
		local name = "inventory_slot_" .. slot
		local p = (hud and hud:FindChildTraverse(name)) or Panorama.GetPanelByName(name, false)
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
				R.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
				R.inv_panels[slot] = p
			end
		end
	end
end

function R.text_size(font, size, text)
	local key = tostring(font) .. ":" .. tostring(size) .. ":" .. tostring(text)
	local cached = R.text_sz_cache[key]
	if cached then return cached end
	if R.text_sz_count >= 256 then
		R.text_sz_cache = {}
		R.text_sz_count = 0
	end
	local sz = Render.TextSize(font, size, text)
	R.text_sz_cache[key] = sz
	R.text_sz_count = R.text_sz_count + 1
	return sz
end

function R.draw_inventory_badges(me, scr, now)
	R.badge_hits = {}
	if not ui.inv_item_badges:Get() or Menu.Opened() then return end
	if not R.is_my_hero_hud_active(me) then return end
	R.refresh_inv_rects(scr, now)

	if R.inv_badge_cache_at < 0 or (now - R.inv_badge_cache_at) >= 0.08 or now < R.inv_badge_cache_at then
		R.inv_badge_cache_at = now
		local nc = {}
		for slot = 0, 5 do
			local it = NPC.GetItemByIndex(me, slot)
			if it then
				local iname = Ability.GetName(it) or ""
				local info = K.HUD_ITEM_MAP[iname]
				if info then
					nc[slot] = { info = info, on = H.is_hud_item_enabled(info.id, info.kind) }
				end
			end
		end
		R.inv_badge_cache = nc
	end
	if next(R.inv_badge_cache) == nil then return end

	local th = R.get_theme()
	local accent = th.primary
	local fsz = math.max(10, math.floor(scr.y / 96))
	local on_lbl = L("chp_badge_on")
	local off_lbl = L("chp_badge_off")
	local on_sz = R.text_size(R.font_panel, fsz, on_lbl)
	local off_sz = R.text_size(R.font_panel, fsz, off_lbl)
	local bw = math.max(28, math.floor(math.max(on_sz.x, off_sz.x) + 8))
	local bh = math.max(14, math.floor(math.max(on_sz.y, off_sz.y) + 3))

	local ctrl_req = ui.inv_ctrl_toggle:Get()
	local ctrl_down = ctrl_req and H.is_ctrl_down()
	local alt_down = (not ctrl_req) and ui.inv_hotkey_toggle:Get() and Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true)

	for slot = 0, 5 do
		local b = R.inv_rects[slot]
		local entry = R.inv_badge_cache[slot]
		local sp = R.inv_panels[slot]
		local sp_vis = (not sp) or (not sp:IsValid()) or sp:IsVisible()
		if b and entry and sp_vis then
			local info = entry.info
			local on = entry.on
			local lbl = on and on_lbl or off_lbl
			local bx = math.floor(b.x + b.w - bw - 1)
			local by = math.floor(b.y + 1)
			local hov = ctrl_req and (ctrl_down and Input.IsCursorInRect(b.x, b.y, b.w, b.h))
				or ((not ctrl_req) and Input.IsCursorInRect(bx - 2, by - 2, bw + 4, bh + 4))

			Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(th.bg.r, th.bg.g, th.bg.b, 235), 3, Enum.DrawFlags.RoundCornersAll)
			if on then
				Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(accent.r, accent.g, accent.b, 42), 3, Enum.DrawFlags.RoundCornersAll)
			end
			local bcol = hov and accent or (on and Color(accent.r, accent.g, accent.b, 145) or th.outline)
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bcol, 3, Enum.DrawFlags.RoundCornersAll, 1.0)

			local lsz = on and on_sz or off_sz
			local tc = on and accent or th.subtext
			Render.Text(R.font_panel, fsz, lbl, Vec2(bx + (bw - lsz.x) * 0.5, by + (bh - lsz.y) * 0.5), tc)

			if ctrl_req then
				if ctrl_down then R.badge_hits[#R.badge_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, id = info.id, kind = info.kind } end
			elseif alt_down then
				R.badge_hits[#R.badge_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, id = info.id, kind = info.kind }
			else
				R.badge_hits[#R.badge_hits + 1] = { x = bx - 2, y = by - 2, w = bw + 4, h = bh + 4, id = info.id, kind = info.kind }
			end
		end
	end
end

function R.refresh_minimap_rect(scr, now)
	if R.minimap_rect and R.minimap_rect_w == scr.x and now >= R.minimap_rect_at and (now - R.minimap_rect_at) < 3.0 then
		return R.minimap_rect
	end
	R.minimap_rect_at = now
	R.minimap_rect_w = scr.x
	local rect = nil
	if Panorama then
		local p = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "minimap_container" })
			or Panorama.GetPanelByName("minimap_container", false)
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 60 and b.h and b.h > 60 then
				rect = { x0 = b.x - 4, y0 = b.y - 4, x1 = b.x + b.w + 4, y1 = b.y + b.h + 4 }
			end
		end
	end
	if not rect then
		local mw = math.floor(scr.y * 0.27)
		rect = { x0 = 0, y0 = scr.y - mw, x1 = mw, y1 = scr.y }
	end
	R.minimap_rect = rect
	return rect
end

function R.is_in_minimap(sp, scr, now)
	if not sp or not scr then return false end
	if sp.x < -8 or sp.x > (scr.x + 8) or sp.y < -8 or sp.y > (scr.y + 8) then return true end
	local mr = R.refresh_minimap_rect(scr, now or H.now())
	return mr ~= nil and sp.x >= mr.x0 and sp.x <= mr.x1 and sp.y >= mr.y0 and sp.y <= mr.y1
end

function R.get_ring_lut(segments)
	local lut = R.ring_lut[segments]
	if lut then return lut end
	lut = {}
	local step = (math.pi * 2) / segments
	for i = 0, segments do
		local a = i * step
		lut[i] = { c = math.cos(a), s = math.sin(a) }
	end
	R.ring_lut[segments] = lut
	return lut
end

function R.draw_world_ring(center, radius, color, thickness, segments, z_off, scr, now)
	if not center then return end
	segments = segments or 32
	z_off = z_off or 10
	local z = center.z + z_off
	if scr then
		local csp, cvis = Render.WorldToScreen(Vector(center.x, center.y, z))
		if (not cvis) and csp and (csp.x < -scr.x * 0.65 or csp.x > scr.x * 1.65 or csp.y < -scr.y * 0.65 or csp.y > scr.y * 1.65) then
			return
		end
	end
	local mr = scr and R.refresh_minimap_rect(scr, now or H.now()) or nil
	local sx_max = scr and (scr.x + 8) or 1e9
	local sy_max = scr and (scr.y + 8) or 1e9
	local lut = R.get_ring_lut(segments)
	local run = {}
	local n_run = 0
	local function flush()
		if n_run >= 2 then Render.PolyLine(run, color, thickness or 2.0) end
		if n_run > 0 then run = {}; n_run = 0 end
	end
	local cx, cy = center.x, center.y
	for i = 0, segments do
		local pt = lut[i]
		local sp, vis = Render.WorldToScreen(Vector(cx + pt.c * radius, cy + pt.s * radius, z))
		if vis and sp.x >= -8 and sp.x <= sx_max and sp.y >= -8 and sp.y <= sy_max
			and not (mr and sp.x >= mr.x0 and sp.x <= mr.x1 and sp.y >= mr.y0 and sp.y <= mr.y1) then
			n_run = n_run + 1
			run[n_run] = sp
		else
			flush()
		end
	end
	flush()
end

function R.draw_world_pill(cx, cy, text, accent, icon_img, sub_text, sub_col)
	local th = R.get_theme()
	local fsz = 12
	local tsz = R.text_size(R.font_panel, fsz, text)
	local ssz = sub_text and R.text_size(R.font_panel, 11, sub_text) or nil
	local icon_w = icon_img and 16 or 0
	local pad_x = 8
	local gap = icon_img and 6 or 0
	local sub_gap = ssz and 7 or 0
	local pw = math.floor(pad_x * 2 + icon_w + gap + tsz.x + (ssz and (sub_gap + ssz.x) or 0))
	local ph = 22
	local bx = math.floor(cx - pw * 0.5)
	local by = math.floor(cy - ph * 0.5)

	Render.FilledRect(Vec2(bx - 1, by + 2), Vec2(bx + pw + 1, by + ph + 2), Color(0, 0, 0, 115), 6, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(bx, by), Vec2(bx + pw, by + ph), Color(th.bg.r, th.bg.g, th.bg.b, 228), 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + pw, by + ph), Color(accent.r, accent.g, accent.b, 175), 6, Enum.DrawFlags.RoundCornersAll, 1.1)

	local x = bx + pad_x
	if icon_img then
		Render.Image(icon_img, Vec2(x, by + 3), Vec2(16, 16), Color(255, 255, 255, 255), 3, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
		x = x + icon_w + gap
	end
	Render.Text(R.font_panel, fsz, text, Vec2(x, by + (ph - tsz.y) * 0.5), Color(245, 248, 255, 250))
	if ssz then
		x = x + tsz.x + sub_gap
		local sc = sub_col or accent
		Render.Text(R.font_panel, 11, sub_text, Vec2(x, by + (ph - ssz.y) * 0.5), sc)
	end
end

function R.draw_creep_hud(me, scr, now)
	if not ui.vis_creep_hud:Get() or Menu.Opened() then return end
	local creeps = H.get_my_creeps(me, now)
	local max_units = H.get_persuasion_limits(me)
	if #creeps == 0 and max_units == 0 then return end

	local th = R.get_theme()
	local ac = th.primary
	local w = 228
	local pad = 10
	local row_h = 22
	local max_rows = math.min(#creeps, 6)
	local h = 34 + (max_rows > 0 and (max_rows * row_h + 6) or 18)
	local px = math.max(12, math.floor(scr.x * 0.015))
	local py = math.floor(scr.y * 0.24)

	Render.FilledRect(Vec2(px - 1, py + 2), Vec2(px + w + 1, py + h + 3), Color(0, 0, 0, 105), 8, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), Color(th.bg.r, th.bg.g, th.bg.b, 224), 8, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), th.outline, 8, Enum.DrawFlags.RoundCornersAll, 1.0)
	Render.FilledRect(Vec2(px + 8, py), Vec2(px + w - 8, py + 2), Color(ac.r, ac.g, ac.b, 220), 1, Enum.DrawFlags.RoundCornersAll)

	if R.persuasion_img then
		Render.Image(R.persuasion_img, Vec2(px + pad, py + 7), Vec2(18, 18), Color(255, 255, 255, 255), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end
	local mode_txt = L("chp_hud_creeps") .. string.format(" %d/%d", #creeps, math.max(max_units, #creeps))
	Render.Text(R.font_panel, 12, mode_txt, Vec2(px + pad + 24, py + 9), th.text)

	local mode_badge = nil
	if H.is_hog_channelling(me) then mode_badge = L("chp_hud_mode_scepter")
	elseif ui.combo_key:IsDown() then mode_badge = L("chp_hud_mode_combo")
	elseif ui.harass_key:IsDown() then mode_badge = L("chp_hud_mode_harass")
	elseif ui.wave_push_key:IsDown() then mode_badge = L("chp_hud_mode_push")
	elseif ui.auto_stack:Get() or ui.stack_key:IsDown() then mode_badge = L("chp_hud_mode_stack") end

	if mode_badge then
		local msz = R.text_size(R.font_b, 10, mode_badge)
		local mbx = px + w - pad - msz.x - 10
		Render.FilledRect(Vec2(mbx, py + 8), Vec2(px + w - pad, py + 24), Color(ac.r, ac.g, ac.b, 42), 4, Enum.DrawFlags.RoundCornersAll)
		Render.Text(R.font_b, 10, mode_badge, Vec2(mbx + 5, py + 10), ac)
	end

	local y = py + 30
	if max_rows == 0 then
		Render.Text(R.font_n, 11, "—", Vec2(px + pad, y), th.subtext)
		return
	end

	for i = 1, max_rows do
		local c = creeps[i]
		local hp_col = c.hp_pct > 55 and Color(96, 224, 148, 235) or (c.hp_pct > 28 and Color(255, 198, 72, 235) or Color(255, 86, 98, 245))
		local lbl = c.label
		if #lbl > 15 then lbl = lbl:sub(1, 14) .. "." end
		Render.Text(R.font_n, 11, lbl, Vec2(px + pad, y + 1), th.text)

		local tag_txt = nil
		local tag_col = th.subtext
		for si = 1, #c.spells do
			local sp = c.spells[si]
			if sp.def.tag then
				if H.can_creep_cast(c, sp, now) then
					tag_txt = sp.def.tag .. " " .. L("chp_hud_ready")
					tag_col = ac
				else
					local cd = Ability.GetCooldown(sp.ab) or 0
					if cd > 0.1 then
						tag_txt = string.format("%s %.0fs", sp.def.tag, cd)
					end
				end
				break
			end
		end
		if tag_txt then
			local tsz = R.text_size(R.font_n, 10, tag_txt)
			Render.Text(R.font_n, 10, tag_txt, Vec2(px + w - pad - tsz.x, y + 1), tag_col)
		end

		local bar_y = y + 15
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 3), Color(255, 255, 255, 22), 2, Enum.DrawFlags.RoundCornersAll)
		local fill_w = math.max(2, math.floor(bar_w * H.clamp(c.hp_pct / 100.0, 0, 1)))
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + fill_w, bar_y + 3), hp_col, 2, Enum.DrawFlags.RoundCornersAll)
		y = y + row_h
	end
end

function R.draw_world_visuals(me, scr, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end

	if ui.vis_enable and ui.vis_enable:Get() then
		-- 1. Penitence & Persuasion Range Rings
		if ui.vis_penitence_range:Get() and (ui.combo_key:IsDown() or ui.harass_key:IsDown() or ui.persuade_key:IsDown()) then
			local ok_pen, pen = H.can_cast_action(me, "penitence", false)
			if ok_pen and pen then
				R.draw_world_ring(mp, H.spell_cast_range(me, pen, K.SPELLS.penitence, "penitence"), Color(110, 228, 175, 110), 1.6, 36, 8, scr, now)
			end
			local ok_per, per = H.can_cast_action(me, "persuasion", false)
			if ok_per and per and ui.persuade_key:IsDown() then
				R.draw_world_ring(mp, H.spell_cast_range(me, per, K.SPELLS.persuasion, "persuasion"), Color(255, 212, 92, 130), 1.6, 32, 8, scr, now)
			end
		end

		-- 2. Jungle Camp Stacker Indicator
		if ui.vis_stack_info:Get() and state.stack_plan and state.stack_camp_pos then
			local sp_c, v_c = Render.WorldToScreen(Vector(state.stack_camp_pos.x, state.stack_camp_pos.y, state.stack_camp_pos.z + 45))
			if v_c and not R.is_in_minimap(sp_c, scr, now) then
				local sub = string.format("%.1fs / %.1fs", state.stack_plan.sec or 0, state.stack_plan.pull_sec or 53.2)
				R.draw_world_pill(sp_c.x, sp_c.y, L("chp_hud_stack_lbl"), Color(115, 225, 255, 235), nil, sub, Color(255, 230, 140, 245))
			end
			if state.stack_pull_pos then
				local sp_p, v_p = Render.WorldToScreen(Vector(state.stack_pull_pos.x, state.stack_pull_pos.y, state.stack_pull_pos.z + 20))
				if v_c and v_p and not R.is_in_minimap(sp_c, scr, now) and not R.is_in_minimap(sp_p, scr, now) then
					Render.Line(sp_c, sp_p, Color(115, 225, 255, 165), 2.0)
				end
			end
		end

		-- 3. Hand of God Save Alert Pill
		if ui.vis_hog_alert:Get() and state.hog_alert and now <= (state.hog_alert.until_at or 0) then
			R.draw_world_pill(math.floor(scr.x * 0.5), math.floor(scr.y * 0.14), L("chp_hud_save_lbl"), Color(98, 240, 156, 250), R.hog_img, state.hog_alert.text, Color(245, 248, 255, 245))
		end

		-- 4. Killable Badge
		if ui.vis_killable:Get() then
			if now >= (state.killable_cache_at or 0) or now < (state.killable_cache_at or 0) - 1.0 then
				state.killable_cache_at = now + 0.16
				local kc = {}
				for h, tr in pairs(state.enemies) do
					if tr.alive and not tr.dormant and tr.pos and H.is_real_enemy_hero(h)
						and H.dist2d(mp, tr.pos) <= 1850 and H.can_burst_kill_now(me, h, tr) then
						kc[h] = true
					end
				end
				state.killable_cache = kc
			end
			local kill_col = Color(255, 86, 108, 245)
			local k_lbl = L("chp_hud_killable")
			for h in pairs(state.killable_cache or {}) do
				local tr = state.enemies[h]
				if tr and tr.alive and not tr.dormant and tr.pos then
					local k_sp, k_vis = Render.WorldToScreen(Vector(tr.pos.x, tr.pos.y, tr.pos.z + 195))
					if k_vis and not R.is_in_minimap(k_sp, scr, now) then
						R.draw_world_pill(k_sp.x, k_sp.y, k_lbl, kill_col, nil, nil, nil)
					end
				end
			end
		end

		-- 5. Compact Creep Status HUD
		R.draw_creep_hud(me, scr, now)
	end

	-- 6. Target Circle & Tracer
	if ui.target_indicator:Get() or ui.target_tracer:Get() then
		local vis_tgt = state.locked_target or state.preview_target
		if vis_tgt then
			local tr = state.enemies[vis_tgt]
			if tr and tr.alive and not tr.dormant and tr.pos then
				local col = ui.target_ind_color:Get() or Color(110, 228, 175, 225)
				local alpha = math.floor(255 * ((ui.target_ind_alpha:Get() or 100) / 100.0))
				local c = Color(col.r, col.g, col.b, alpha)
				local locked = (state.locked_target == vis_tgt)
				if ui.target_indicator:Get() then
					local world_r = math.max(55, (ui.target_ind_size:Get() or 22) * 3.4)
					R.draw_world_ring(tr.pos, world_r + 5, Color(c.r, c.g, c.b, math.floor(alpha * 0.28)), 4.0, 22, 8, scr, now)
					R.draw_world_ring(tr.pos, world_r, c, locked and 2.4 or 1.8, 22, 10, scr, now)
				end
				if ui.target_tracer:Get() then
					local tsp, tvis = Render.WorldToScreen(Vector(tr.pos.x, tr.pos.y, tr.pos.z + 16))
					local msp, mvis = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z + 16))
					if mvis and tvis and not R.is_in_minimap(tsp, scr, now) and not R.is_in_minimap(msp, scr, now) then
						Render.Line(msp, tsp, Color(c.r, c.g, c.b, math.floor(alpha * 0.25)), 4.0)
						Render.Line(msp, tsp, Color(c.r, c.g, c.b, math.floor(alpha * 0.78)), 1.6)
					end
				end
			end
		end
	end
end

-- ============================================================================
-- State Reset
-- ============================================================================
function H.reset_state()
	state.enemies = {}
	state.allies = {}
	state.incoming_projs = {}
	state.locked_target = nil
	state.preview_target = nil
	state.was_in_combo = false
	state.was_in_escape = false
	state.last_game_time = nil
	state.cached_extra_units = {}
	state.cached_extra_at = 0
	state.pending_cast = nil
	state.pending_linken = nil
	state.item_cast_cd = {}
	state.last_manual_t = 0
	state.last_auto_tick = -1
	state.last_move_at = 0
	state.last_move_pos = nil
	state.last_attack_at = 0
	state.last_atk_launch_at = 0
	state.last_atk_target = nil
	state.last_self_item_at = 0
	state.last_support_save_at = 0
	state.last_neutral_save_at = 0
	state.last_wand_at = 0
	state.grenade_target_cd = {}
	state.hex_flight = nil
	state.eul_flight = nil
	state.atos_flight = nil
	state.my_creeps = {}
	state.my_creeps_at = -1
	state.creep_order_cd = {}
	state.creep_spell_cd = {}
	state.pending_vec_hurricanes = {}
	state.target_cc_flight = {}
	state.last_hog_cast_at = 0
	state.hog_alert = nil
	state.last_df_cast_at = 0
	state.last_persuade_at = 0
	state.persuade_cd_until = {}
	state.camps_cache = nil
	state.camps_loaded = false
	state.stack_plan = nil
	state.stack_creep = nil
	state.stack_camp_pos = nil
	state.stack_pull_pos = nil
	state.stack_aggro_sent_min = -1
	state.stack_pull_sent_min = -1
	state.escape_invis_at = 0
	state.killable_cache = {}
	state.killable_cache_at = 0
	state.fountain_cache = nil
	state.dbg_cd = {}
	R.inv_badge_cache_at = -1
end

-- ============================================================================
-- GitHub Auto-Updater (ro33-it/Chen_pro) & In-Game Update Card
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
	if not path or type(content) ~= "string" or not io or type(io.open) ~= "function" then
		return false
	end
	local orig = H.upd_read_file(path)
	local bak = path .. ".backup"
	local tmp = path .. ".tmp"
	local bak_ok = false
	if orig and #orig > 0 then
		local fb = io.open(bak, "wb")
		if fb then
			local ok_bw = fb:write(orig)
			local ok_bf = fb:flush()
			local ok_bc = fb:close()
			if ok_bw and ok_bf ~= false and ok_bc ~= false and H.upd_read_file(bak) == orig then
				bak_ok = true
			end
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local ft = io.open(tmp, "wb")
	if ft then
		local ok_tw = ft:write(content)
		local ok_tf = ft:flush()
		local ok_tc = ft:close()
		local verify = H.upd_read_file(tmp)
		if ok_tw and ok_tf ~= false and ok_tc ~= false and verify == content then
			if has_rm and has_rn then
				local ok_ren = os.rename(tmp, path)
				if not ok_ren then
					os.remove(path)
					ok_ren = os.rename(tmp, path)
				end
				if ok_ren and H.upd_read_file(path) == content then
					return true
				end
			end
		end
		if has_rm then os.remove(tmp) end
	end
	local fw = io.open(path, "wb")
	if fw then
		local ok_fw = fw:write(content)
		local ok_ff = fw:flush()
		local ok_fc = fw:close()
		if ok_fw and ok_ff ~= false and ok_fc ~= false and H.upd_read_file(path) == content then
			return true
		end
	end
	if orig and #orig > 0 and H.upd_read_file(path) ~= orig then
		local restored = false
		if bak_ok and has_rn then
			restored = os.rename(bak, path) == true and H.upd_read_file(path) == orig
		end
		if not restored then
			local fr = io.open(path, "wb")
			if fr then
				fr:write(orig)
				fr:flush()
				fr:close()
			end
		end
	end
	return false
end

function H.upd_log(msg)
	if Log and type(Log.Write) == "function" then
		Log.Write("[Chen Pro] " .. tostring(msg))
	end
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
		H.upd_log("Update validate failed: size=" .. tostring(type(body) == "string" and #body or 0))
		return false
	end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	if body:find("^%s*<") then
		H.upd_log("Update validate failed: HTML response")
		return false
	end
	if not body:find('HERO_NAME%s*=%s*"npc_dota_hero_chen"') or not body:find('DB_KEY%s*=%s*"chen_pro"') then
		H.upd_log("Update validate failed: invalid script identity")
		return false
	end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t = H.upd_parse_ver(rv)
	local tv_t = H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) < 0 then
		H.upd_log("Update validate failed: expected >= " .. tostring(target_ver) .. ", got " .. tostring(rv))
		return false
	end
	if not body:find("return%s+script%s*$") then
		H.upd_log("Update validate failed: missing 'return script' at EOF")
		return false
	end
	if type(load) == "function" then
		local ok_p, chunk, lerr = pcall(load, body, "chen_pro_upd", "t")
		if not ok_p or not chunk then
			H.upd_log("Update validate failed: Lua syntax error: " .. tostring(lerr or chunk))
			return false
		end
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
		if val == nil or val == "" then
			db[K.DB_KEY .. "_" .. key] = nil
		else
			db[K.DB_KEY .. "_" .. key] = val
		end
	end
	if Config and type(Config.WriteString) == "function" then
		Config.WriteString(K.DB_KEY, key, val == nil and "" or tostring(val))
	end
end

function H.upd_can_open(path)
	if not path or not io or type(io.open) ~= "function" then return false end
	local f = io.open(path, "rb")
	if not f then return false end
	f:close()
	return true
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
	if dir ~= "" then
		return dir .. "/scripts", dir
	end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	if low == "" or low == K.UPD_FILE:lower() then return false end
	if low:match("^chen%s*%(%d+%)") then return true end
	if low:match("^chen[_%-]%d+%.lua$") then return true end
	if low:match("^chen%s*%-") then return true end
	return false
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then return out end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	local f = io.open(log_path, "rb")
	if not f then return out end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then txt = f:read("*a") end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then return out end
	local last_pos, from = nil, 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then break end
		last_pos = p + 19
		from = last_pos
	end
	if not last_pos then return out end
	local chunk = txt:sub(last_pos)
	local started = false
	for raw in chunk:gmatch("([^\r\n]*)[\r\n]?") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line == "" then
			if started then break end
		else
			local valid = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true))
			if not valid then
				if started then break end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local sz, head_txt, tail_txt = nil, nil, nil
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then f:close(); return nil end
			f:seek("set", 0)
			head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128))
			tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a")
		tail_txt = head_txt and head_txt:sub(-128) or ""
		sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then return nil end
	if not head_txt:find("chp_group_combo", 1, true) then return nil end
	if not head_txt:find('HERO_NAME%s*=%s*"npc_dota_hero_chen"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"chen_pro"') then return nil end
	if not tail_txt:find("return%s+script%s*$") then return nil end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }
	return {
		name = fname,
		path = path,
		size = sz,
		ver = ver or "v0.0.0",
		ver_t = ver_t,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then return {} end
	local cands, seen = {}, {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" then return end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do add_cand(logged[i]) end
	end
	add_cand(K.UPD_FILE)
	for i = 1, 25 do add_cand("chen (" .. tostring(i) .. ").lua") end
	for i = 1, 15 do
		add_cand("chen(" .. tostring(i) .. ").lua")
		add_cand("chen_" .. tostring(i) .. ".lua")
		add_cand("chen-" .. tostring(i) .. ".lua")
	end
	add_cand("chen - Copy.lua")
	add_cand("chen - копия.lua")
	local found = {}
	for i = 1, #cands do
		local nm = cands[i]
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then found[#found + 1] = rec end
	end
	return found
end

function H.upd_consolidate_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then return 0, 0, false end
	local files = H.upd_scan_files(true)
	if #files <= 1 then return 0, 0, false end
	local best, canon, had_old = nil, nil, false
	for i = 1, #files do
		local f = files[i]
		if f.is_canon then canon = f end
		if H.upd_ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then had_old = true end
		if not best then
			best = f
		else
			local cmp = H.upd_ver_cmp(f.ver_t, best.ver_t)
			if cmp > 0 or (cmp == 0 and f.is_canon and not best.is_canon) then best = f end
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if not best or (my_ver_t and H.upd_ver_cmp(best.ver_t, my_ver_t) < 0) then
		return 0, #files, false
	end
	local canon_path = sdir .. "/" .. K.UPD_FILE
	local canon_ok = false
	if canon and H.upd_ver_cmp(canon.ver_t, best.ver_t) == 0 then
		local cb = H.upd_read_file(canon.path)
		if cb and H.upd_validate_script(cb, canon.ver) then
			canon_ok = true
			canon_path = canon.path
		end
	end
	if not canon_ok then
		local src_bytes = H.upd_read_file(best.path)
		if src_bytes and H.upd_validate_script(src_bytes, best.ver) then
			if src_bytes:sub(1, 3) == "\239\187\191" then src_bytes = src_bytes:sub(4) end
			if H.upd_write_file(canon_path, src_bytes) and H.upd_read_file(canon_path) == src_bytes then
				canon_ok = true
			end
		end
	end
	if not canon_ok then return 0, #files - 1, false end
	local canon_low = canon_path:lower()
	local removed, locked = 0, 0
	for i = 1, #files do
		local f = files[i]
		if f.path:lower() ~= canon_low and not f.is_canon then
			if os and type(os.remove) == "function" then os.remove(f.path) end
			if H.upd_read_file(f.path) == nil then
				removed = removed + 1
				H.upd_log("Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
			else
				locked = locked + 1
				H.upd_log("Failed to remove duplicate script: " .. f.name)
			end
		end
	end
	local need_reload = had_old or (my_ver_t ~= nil and H.upd_ver_cmp(best.ver_t, my_ver_t) > 0)
	return removed, locked, need_reload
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
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then return end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then
		text = string.format(L("chp_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then
		text = string.format(L("chp_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(L("chp_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("chp_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("chp_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("chp_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("chp_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("chp_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("chp_upd_st_nowrite"), lat)
	end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	ui.upd_status:Name(text)
	if ui.upd_reload then
		ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		state.upd.http_seq = (state.upd.http_seq or 0) + 1
		url = url .. "?t=" .. tostring(math.floor(os.time())) .. "_" .. tostring(state.upd.http_seq)
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local url = urls[idx]
	if not url then
		on_done(false, "no_url")
		return
	end
	local u = state.upd
	u.http_seq = (u.http_seq or 0) + 1
	local tag = "chp_upd_" .. tostring(u.http_seq) .. "_" .. tostring(idx)
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-ChenPro" } }, function(res)
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local code = res and tonumber(res.code) or 0
		local ok = (code == 200) and type(body) == "string" and #body > 0
		if ok and validate_fn then
			ok = validate_fn(body) == true
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			H.upd_log("Fetch failed on all mirrors (last code=" .. tostring(code) .. ", err=" .. tostring(err) .. ", url=" .. tostring(url) .. ")")
			on_done(false, err)
		end
	end, tag)
	if sent == false then
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_parse_changelog_all(body)
	if type(body) ~= "string" or #body == 0 then return nil end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	local sections, cur_sec, cur_lang = {}, nil, nil
	local function ensure_sec(ver_str)
		local s = { ver = ver_str or K.VERSION, ru = {}, en = {} }
		sections[#sections + 1] = s
		cur_sec = s
		cur_lang = nil
	end
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = H.upd_parse_ver(hdr)
			local vlabel = hv and string.format("v%d.%d.%d", hv[1], hv[2], hv[3]) or hdr
			ensure_sec(vlabel)
		elseif line ~= "" then
			local low = line:lower()
			if low == "ru:" then
				if not cur_sec then ensure_sec(K.VERSION) end
				cur_lang = "ru"
			elseif low == "en:" then
				if not cur_sec then ensure_sec(K.VERSION) end
				cur_lang = "en"
			elseif line:sub(1, 1) == "-" or line:sub(1, 1) == "*" then
				if not cur_sec then ensure_sec(K.VERSION) end
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "en") and cur_sec.en or cur_sec.ru
					if #dst < 20 then dst[#dst + 1] = item end
				end
			end
		end
	end
	local out = {}
	for i = 1, #sections do
		local s = sections[i]
		if #s.ru > 0 or #s.en > 0 then
			if #s.ru == 0 then s.ru = s.en end
			if #s.en == 0 then s.en = s.ru end
			out[#out + 1] = s
		end
	end
	if #out == 0 then return nil end
	return out
end

function H.upd_parse_changelog(body, target_ver)
	local all = H.upd_parse_changelog_all(body)
	if not all then return nil end
	local tgt_v = H.upd_parse_ver(target_ver)
	if tgt_v then
		for i = 1, #all do
			local hv = H.upd_parse_ver(all[i].ver)
			if hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
				return { ru = all[i].ru, en = all[i].en }
			end
		end
	end
	return { ru = all[1].ru, en = all[1].en }
end

function H.upd_resolve_head_ref(on_done, is_stale_fn)
	local api_url = K.UPD_HEAD_API
	if not api_url or api_url == "" then on_done("main"); return end
	H.upd_fetch({ api_url }, 1, 5, function(body)
		local sha = type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		return sha ~= nil and #sha == 40
	end, function(ok, body)
		if is_stale_fn and is_stale_fn() then return end
		local sha = ok and type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		if sha and #sha == 40 then
			state.upd.head_sha = sha
			on_done(sha)
		else
			on_done("main")
		end
	end, is_stale_fn)
end

function H.upd_fetch_changelog(target_ver, on_done, pref_ref)
	local function do_fetch(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, "changelog.txt") end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt") end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt") end
		end
		H.upd_fetch(urls, 1, 6, function(body)
			return type(body) == "string" and #body > 0 and not body:find("^%s*<")
		end, function(ok, body)
			if ok then
				local hist = H.upd_parse_changelog_all(body)
				if hist then
					state.upd.remote_history = hist
					state.upd.layout_cache = nil
				end
				if on_done then on_done(H.upd_parse_changelog(body, target_ver), hist) end
			else
				if on_done then on_done(nil, nil) end
			end
		end)
	end
	if pref_ref then do_fetch(pref_ref) else H.upd_resolve_head_ref(do_fetch) end
end

function H.upd_fetch_remote_history(on_done, pref_ref)
	H.upd_fetch_changelog(nil, function(_, hist)
		if on_done then on_done(hist) end
	end, pref_ref)
end

function H.upd_open_card(mode)
	local u = state.upd
	u.card_open = true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.mouse_down = false
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines, cur = {}, ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local is_ru = (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("chp_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then return local_list end
	return K.CHANGELOG.en or { L("chp_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local is_ru = (localization.GetLanguage() == "ru")
	local hist = (type(u.remote_history) == "table" and #u.remote_history > 0) and u.remote_history or K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for i = 1, #hist do
			local e = hist[i]
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then out[#out + 1] = { ver = e.ver, items = list } end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = localization.GetLanguage()
	local c = u.layout_cache
	if c and c.mode == u.card_mode and c.latest == u.latest and c.notes == u.remote_notes
		and c.history == u.remote_history and c.lang == lang and c.text_w == text_w
		and c.font_n == R.font_n and c.font_b == R.font_b then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs, y = {}, 0
	for s_i = 1, #sections do
		local sec = sections[s_i]
		local s_items = sec.items or {}
		local sy0 = y
		local v_lbl = tostring(sec.ver or "")
		local vpw = 0
		if multi_ver then
			vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
			y = y + 24
		end
		local w_bullets = {}
		for b_i = 1, #s_items do
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
			local bh = #lines * 17
			local by0 = y
			w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
			y = y + bh + 6
		end
		if multi_ver and s_i < #sections then y = y + 8 end
		wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
	end
	c = {
		mode = u.card_mode, latest = u.latest, notes = u.remote_notes, history = u.remote_history,
		lang = lang, text_w = text_w, font_n = R.font_n, font_b = R.font_b,
		multi_ver = multi_ver, content_h = y, sections = wrapped_secs,
	}
	u.layout_cache = c
	return c
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "downloading"
	u.busy_since = os.clock()
	u.latest = target_ver
	if manual then
		if not u.card_open then H.upd_open_card("downloading") else u.card_mode = "downloading" end
	end
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	local function start_download(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, K.UPD_FILE) end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", K.UPD_FILE) end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE) end
		end
		H.upd_log("Downloading update " .. tostring(target_ver) .. " (ref=" .. tostring(ref) .. ")...")
		H.upd_fetch(urls, 1, 15, function(body)
			return H.upd_validate_script(body, target_ver)
		end, function(ok, body)
			if is_stale() then return end
			if not ok then
				u.st = "err"
				u.err = tostring(body or "dl")
				H.upd_refresh_ui()
				return
			end
			if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
			local path = H.upd_script_path()
			local wrote = path ~= nil and H.upd_write_file(path, body) and H.upd_read_file(path) == body
			if not wrote then
				local fname = (path and path:match("([^/]+)$")) or K.UPD_FILE
				local rel_path = "scripts/" .. fname
				if rel_path ~= path and H.upd_write_file(rel_path, body) and H.upd_read_file(rel_path) == body then
					path = rel_path
					wrote = true
				end
			end
			if not wrote then
				H.upd_log("Update write failed: " .. tostring(path or "nil"))
				u.st = "nowrite"
				u.err = "write"
				H.upd_refresh_ui()
				return
			end
			local path_low = path:lower()
			local all_files = H.upd_scan_files(true)
			for i = 1, #all_files do
				local f = all_files[i]
				if f.path:lower() ~= path_low then
					if os and type(os.remove) == "function" then os.remove(f.path) end
					if H.upd_read_file(f.path) == nil then
						H.upd_log("Cleaned duplicate after update: " .. f.name)
					end
				end
			end
			H.upd_kv_set("upd_post_ver", target_ver)
			u.st = "ready"
			u.pending_reload = true
			local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			u.force_reload = (manual and not in_game_now) and true or false
			u.reload_at = os.clock() + 1.2
			if u.card_open then u.card_mode = "ready" end
			H.upd_refresh_ui()
			if Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("chp_upd_toast_ready"), target_ver), 5.0)
			end
		end, is_stale)
	end
	if u.head_sha and #u.head_sha == 40 then start_download(u.head_sha) else H.upd_resolve_head_ref(start_download, is_stale) end
end

function H.upd_check(manual)
	local u = state.upd
	local clk = os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= (manual and 4 or 30) then return end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "checking"
	u.busy_since = clk
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	H.upd_resolve_head_ref(function(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, ref, "version.txt") end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt") end
		H.upd_fetch(urls, 1, 6, function(body)
			return H.upd_parse_ver(body) ~= nil and not body:find("<")
		end, function(ok, body)
			if is_stale() then return end
			if not ok then
				u.st = "err"
				u.err = tostring(body or "ver")
				H.upd_refresh_ui()
				return
			end
			local rv_t = H.upd_parse_ver(body)
			local cv_t = H.upd_parse_ver(K.VERSION)
			if not rv_t or not cv_t then
				u.st = "err"
				H.upd_refresh_ui()
				return
			end
			local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
			if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
				u.checked_latest = true
				u.st = u.pending_reload and "ready" or "idle"
				H.upd_refresh_ui()
				H.upd_fetch_remote_history(nil, ref)
				if manual and not u.pending_reload and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("chp_upd_toast_latest"), K.VERSION), 4.0)
				end
				return
			end
			u.latest = rv
			local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
			if cur_mode == 1 then H.upd_install(rv, manual); return end
			u.st = "avail"
			H.upd_refresh_ui()
			if manual then u.auto_shown = rv; H.upd_open_card("avail") end
			H.upd_fetch_changelog(rv, function(notes)
				if is_stale() then return end
				u.remote_notes = notes
				u.layout_cache = nil
				local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if manual then
					if not u.card_open then H.upd_open_card("avail") end
				elseif (not in_game) and rv ~= skip_ver and u.auto_shown ~= rv then
					u.auto_shown = rv
					H.upd_open_card("avail")
				elseif u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("chp_upd_toast_avail"), rv), 6.0)
					end
				end
			end, ref)
		end, is_stale)
	end, is_stale)
end

function H.upd_dedup_on_load()
	local u = state.upd
	local removed, locked, need_reload = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("chp_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				u.dup_reload_at = os.clock() + 1.0
				u.pending_reload = true
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("chp_upd_toast_dedup"), removed), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("chp_upd_toast_dedup"), removed), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("chp_upd_toast_dedup"), prev_cleaned), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local cur_mode_ui = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then H.upd_refresh_ui() end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		local pv = tostring(H.upd_kv_get("upd_post_ver", "") or "")
		if pv == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
			H.upd_fetch_remote_history()
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		u.dup_reload_at = nil
		local now_ts = (os and type(os.time) == "function") and os.time() or 0
		if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
		if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if (not in_game) or u.force_reload then
			u.reload_at = nil
			if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
			return
		end
	end
	if cur_mode_ui == 2 then return end
	if u.first then
		if clk - u.start_clock >= 2.0 then
			u.first = false
			u.next_tick = clk + K.UPD_CHECK_SEC
			H.upd_check(false)
		end
	elseif clk >= u.next_tick then
		u.next_tick = clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

local function upd_col_alpha(c, mul)
	local a = math.floor((c and c.a or 255) * H.clamp(mul or 1, 0, 1))
	return Color(c and c.r or 255, c and c.g or 255, c and c.b or 255, a)
end

local function upd_center_text(font, fsz, text, bx, by, bw, bh, col)
	local sz = Render.TextSize(font, fsz, text)
	Render.Text(font, fsz, text, Vec2(bx + (bw - sz.x) * 0.5, by + (bh - sz.y) * 0.5), col)
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
	u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if accent_fill == "primary" then
		local boost = hov and 18 or 0
		bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
		bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
		txt = Color(255, 255, 255, math.floor(255 * e))
	elseif accent_fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e))
		txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e))
		txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	upd_center_text(R.font_panel, 13, label, bx, by, bw, bh, txt)
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		if u.card_rect ~= nil then
			u.card_rect = nil; u.btns = {}; u.sb_rect = nil; u.sb_drag = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false; u.card_rect = nil; u.btns = {}; u.sb_rect = nil; u.sb_drag = nil
		return
	end
	R.ensure_fonts()
	local scr = Render.ScreenSize()
	local theme = R.get_theme()
	local ac = theme.primary
	local clk = os.clock()
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local extra_h = (is_dl or is_ready) and 28 or 0
	local header_h, footer_h = 46, 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px = math.max(12, math.floor(scr.x - w - 20))
	local py = math.floor(64 + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(105 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.bg, e * 0.96), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.outline, e), 10, Enum.DrawFlags.RoundCornersAll, 1.0)
	Render.FilledRect(Vec2(px + 12, py), Vec2(px + w - 12, py + 2), upd_col_alpha(ac, 0.88 * e), 1, Enum.DrawFlags.RoundCornersAll)

	local ix, iy = px + pad, py + pad + 2
	if R.hero_img then
		Render.Image(R.hero_img, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end
	local tx = ix + 34
	Render.Text(R.font_panel, 15, L("chp_upd_card_title"), Vec2(tx, py + pad - 1), upd_col_alpha(theme.text, e))
	local sub_key = "chp_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then sub_key = "chp_upd_card_sub_done" elseif is_avail then sub_key = "chp_upd_card_sub_avail" end
	Render.Text(R.font_panel, 13, L(sub_key), Vec2(tx, py + pad + 17), upd_col_alpha(theme.subtext, e))

	local pill_text = K.VERSION
	local pill_col = upd_col_alpha(ac, e)
	local pill_bg = upd_col_alpha(ac, 0.16 * e)
	if is_avail or is_dl then
		pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
	elseif is_ready or u.card_mode == "done" then
		pill_text = tostring(u.latest or K.VERSION)
		pill_col = upd_col_alpha(theme.active, e)
		pill_bg = upd_col_alpha(theme.active, 0.16 * e)
	end
	local psz = Render.TextSize(R.font_panel, 12, pill_text)
	local pw, ph = psz.x + 14, 20
	local cx, cy = px + w - pad - 20, py + pad + 1
	local pbx, pby = cx - pw - 8, cy + 1
	Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
	upd_center_text(R.font_panel, 12, pill_text, pbx, pby, pw, ph, pill_col)

	local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), upd_col_alpha(theme.btn_bg, (xhov and 0.95 or 0.55) * e), 5, Enum.DrawFlags.RoundCornersAll)
	upd_center_text(R.font_icon, 12, "\u{f00d}", cx, cy, 20, 20, upd_col_alpha(xhov and theme.primary or theme.subtext, e))

	local div_y = py + pad + header_h
	Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), Color(255, 255, 255, math.floor(16 * e)))

	local body_top = div_y + 10
	local body_bot = body_top + view_h
	if (u.max_scroll or 0) > 0 and content_h > 0 then
		local trk_x = px + w - 12
		local trk_y0 = body_top + 2
		local trk_h = math.max(24, view_h - 4)
		local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
		local travel = math.max(1, trk_h - th_h)
		if u.sb_drag then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				local _, cur_my = Input.GetCursorPos()
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
			else
				u.sb_drag = nil
			end
		end
		local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
		u.sb_rect = { x = trk_x - 8, y = trk_y0 - 4, w = 20, h = trk_h + 8, trk_x = trk_x, trk_y0 = trk_y0, trk_h = trk_h, th_y = th_y, th_h = th_h, travel = travel }
	else
		u.sb_rect = nil; u.sb_drag = nil
	end

	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top, vis_bot = scroll_px - 24, scroll_px + view_h + 24
	local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	local col_cur_fg = Color(ac.r, ac.g, ac.b, math.floor(240 * e))
	local col_old_bg = Color(255, 255, 255, math.floor(16 * e))
	local col_old_fg = Color(175, 182, 196, math.floor(225 * e))
	local col_rule = Color(255, 255, 255, math.floor(14 * e))
	local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
	local col_txt = Color(224, 228, 236, math.floor(245 * e))
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then break end
		if sec.y1 >= vis_top then
			if multi_ver then
				local sy = base_y + sec.y0
				if sy + 20 >= body_top and sy <= body_bot then
					local vpw = sec.vpw
					local is_cur_v = (s_i == 1)
					Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
					Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
					Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
				end
			end
			local w_bullets = sec.bullets
			for b_i = 1, #w_bullets do
				local b = w_bullets[b_i]
				if b.y0 > vis_bot then break end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					for j = 1, #b.lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, b.lines[j], Vec2(px + pad + 14, ly), col_txt)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local y = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, L("chp_upd_card_dl"), Vec2(px + pad, y), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y, bar_w = y + 17, w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local sx = px + pad + math.floor((bar_w - seg_w) * ((clk * 1.4) % 1))
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("chp_upd_card_ready"), Vec2(px + pad, y + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("chp_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("chp_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("chp_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("chp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("chp_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("chp_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		u.card_open = false; u.sb_drag = nil; return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			u.scroll = H.clamp((u.scroll or 0) + (is_scroll_up and -42 or 42), 0, u.max_scroll)
		end
		return false
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or not Heroes.GetLocal()) then
		if data.key == Enum.ButtonCode.KEY_UP or data.key == Enum.ButtonCode.KEY_DOWN
			or data.key == Enum.ButtonCode.KEY_PAGEUP or data.key == Enum.ButtonCode.KEY_PAGEDOWN then
			local kstep = (data.key == Enum.ButtonCode.KEY_UP) and -34 or (data.key == Enum.ButtonCode.KEY_DOWN) and 34
				or (data.key == Enum.ButtonCode.KEY_PAGEUP) and -140 or 140
			u.scroll = H.clamp((u.scroll or 0) + kstep, 0, u.max_scroll)
			return false
		end
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local sb = u.sb_rect
		if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
			if my >= sb.th_y and my <= sb.th_y + sb.th_h then
				u.sb_drag = { grab = my - sb.th_y }
			else
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			return false
		end
		if inside then u.mouse_down = true; return false end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then u.sb_drag = nil; u.mouse_down = false; return false end
		if not u.mouse_down and not inside then return true end
		u.mouse_down = false
		if inside then
			for i = 1, #u.btns do
				local b = u.btns[i]
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then
						u.card_open = false
					elseif b.id == "skip" then
						if u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end
						u.card_open = false
					elseif b.id == "update" then
						if u.latest then H.upd_install(u.latest, true) end
					elseif b.id == "reload" then
						if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
					end
					break
				end
			end
			return false
		end
	end
	return true
end

if ui.upd_check then
	ui.upd_check:SetCallback(function() H.upd_check(true) end)
end
if ui.upd_changelog then
	ui.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then u.card_open = false; return end
		local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
		H.upd_open_card(mode)
		if mode == "avail" or mode == "ready" then
			H.upd_fetch_changelog(u.latest, function(notes)
				if notes then u.remote_notes = notes; u.layout_cache = nil end
			end)
		else
			H.upd_fetch_remote_history()
		end
	end)
end
if ui.upd_reload then
	ui.upd_reload:SetCallback(function()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
	end)
end

-- ============================================================================
-- Umbrella API v2.0 Callbacks
-- ============================================================================
local script = {}

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.dbg("Loaded Chen Pro " .. K.VERSION)
end

function script.OnUpdateEx()
	H.upd_tick()
end

function script.OnFrame()
	H.upd_tick()
	H.upd_draw_card()
end

function script.OnGameEnd()
	H.reset_state()
end

function script.OnThemeUpdate()
	R.theme = nil
	R.theme_at = 0
end

function script.OnUnitInventoryUpdated()
	R.inv_badge_cache_at = -1
end

function script.OnUpdate()
	if not ui.enable:Get() then return end
	if not Engine.IsInGame() then return end
	local me = Heroes.GetLocal()
	if not me or not H.is_chen(me) then return end

	if not Entity.IsAlive(me) then
		state.pending_cast = nil
		state.pending_linken = nil
		state.locked_target = nil
		state.preview_target = nil
		state.was_in_combo = false
		state.was_in_escape = false
		return
	end

	if GameRules and type(GameRules.IsPaused) == "function" and GameRules.IsPaused() then
		return
	end

	local now = H.now()
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		H.reset_state()
	end
	state.last_game_time = now

	H.update_units_tracker(me, now)
	H.tick_pending_vec_hurricanes(now)

	-- Global Hand of God Save Predictor runs before everything else!
	if not H.is_manual_paused(now) then
		if H.run_hand_of_god_save(me, now) then return end
	end

	local input_blocked = Input.IsInputCaptured()
	local combo_down = (not input_blocked) and ui.combo_key:IsDown()
	local harass_down = (not input_blocked) and ui.harass_key:IsDown()
	local push_down = (not input_blocked) and ui.wave_push_key:IsDown()
	local escape_down = (not input_blocked) and ui.escape_key:IsDown()
	local persuade_down = (not input_blocked) and ui.persuade_key:IsDown()
	local stack_down = (not input_blocked) and ui.stack_key:IsDown()

	if combo_down and not state.was_in_combo then
		state.pending_cast = nil
		state.pending_linken = nil
		state.was_in_combo = true
	elseif (not combo_down) and state.was_in_combo then
		state.was_in_combo = false
		if not escape_down then state.pending_cast = nil end
		state.pending_linken = nil
		state.locked_target = nil
	end

	if escape_down and not state.was_in_escape then
		state.pending_linken = nil
		state.pending_cast = nil
		state.was_in_escape = true
	elseif (not escape_down) and state.was_in_escape then
		state.was_in_escape = false
	end

	-- 1. Escape Mode
	if escape_down then
		H.run_auto_wand_faerie(me, now)
		H.run_escape(me, now)
		return
	end

	H.run_auto_wand_faerie(me, now)

	-- 2. Manual Persuade Key
	if persuade_down then
		H.run_auto_persuade(me, now, true)
	end

	-- 3. Full Combo
	if combo_down then
		local target = H.select_target(me, true, now)
		H.run_combo(me, target, now, false)
		return
	end

	-- 4. Harass / Orb-Walk + Harpy/Satyr/Ghost Harass
	if harass_down then
		local target = H.select_target(me, true, now)
		H.run_combo(me, target, now, true)
		return
	end

	-- 5. Wave Push Key
	if push_down then
		H.run_wave_push(me, now)
		return
	end

	-- 6. Passive Automations
	state.locked_target = nil
	H.select_target(me, false, now)

	if H.is_stealth_protected(me, now) then return end

	if not H.is_manual_paused(now) then
		if H.run_auto_interrupt(me, now) then return end
		if H.run_auto_ks(me, now) then return end
		if H.run_support_savers(me, now, false) then return end
		if H.try_neutral_saves(me, false, now) then return end
		if H.run_divine_favor(me, now, false) then return end
		if H.run_creep_rescue(me, now) then return end
		if H.run_auto_persuade(me, now, false) then return end
		if H.run_creep_passive_abuses(me, now, false) then return end
		H.run_auto_stacker(me, now, stack_down)
	end
end

function script.OnDraw()
	if not ui.enable:Get() then return end
	local me = H.get_me()
	if not me then return end

	H.check_builtin_conflict()
	R.ensure_fonts()
	local scr = Render.ScreenSize()
	local now = H.now()
	R.draw_world_visuals(me, scr, now)
	R.draw_inventory_badges(me, scr, now)
	R.draw_builtin_warning(scr)
end

function script.OnKeyEvent(data)
	if H.upd_on_key(data) == false then return false end
	if not ui.enable:Get() then return true end
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end

	local mx, my = Input.GetCursorPos()
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and not Menu.Opened() and #R.badge_hits > 0 then
		for i = 1, #R.badge_hits do
			local b = R.badge_hits[i]
			if mx >= b.x and mx <= (b.x + b.w) and my >= b.y and my <= (b.y + b.h) then
				H.toggle_hud_item(b.id, b.kind)
				return false
			end
		end
	end
	return true
end

function script.OnPrepareUnitOrders(data)
	if not ui.enable:Get() or not data then return true end
	if data.identifier == K.ORDER_ID then return true end

	local me = H.get_me()
	if not me then return true end
	if not H.is_order_for_me(me, data) then return true end

	local now = H.now()
	local ord = data.order
	if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET then
		state.last_manual_t = now
	end

	-- Protect active Scepter Hand of God 6s channel from accidental movement/attack clicks
	if ui.protect_scepter_ult:Get() and H.is_hog_channelling(me) then
		if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION
			or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET
			or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE
			or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET then
			return false
		end
	end
	return true
end

function script.OnProjectile(data)
	if not ui.enable:Get() or not data then return end
	local me = H.get_me()
	if not me then return end
	local now = H.now()

	if data.isAttack and H.same_entity(data.source, me) then
		if (not state.last_atk_target) or H.same_entity(data.target, state.last_atk_target) or (not NPC.IsAttacking(me)) then
			state.last_atk_launch_at = now
		end
	end

	-- Track incoming enemy projectiles targeting any allied hero globally for Hand of God Predictor
	local tgt = data.target
	if tgt and Entity.IsEntity(tgt) and Entity.IsSameTeam(me, tgt) and Entity.IsHero(tgt) and not NPC.IsIllusion(tgt) then
		if data.source and Entity.IsSameTeam(me, data.source) then return end
		local tpos = Entity.GetAbsOrigin(tgt)
		local src = data.source
		local spos = (src and Entity.IsEntity(src)) and Entity.GetAbsOrigin(src) or nil
		local speed = (data.moveSpeed and data.moveSpeed > 0) and data.moveSpeed or 1000
		local dist = (spos and tpos) and H.dist2d(spos, tpos) or 600
		local impact_at = now + (dist / speed)
		if data.maxImpactTime and data.maxImpactTime > now and (data.maxImpactTime - now) < 6.0 then
			impact_at = math.min(impact_at, data.maxImpactTime)
		end

		local dmg = 90
		if data.isAttack then
			if src and Entity.IsNPC(src) then
				local raw_atk = (NPC.GetTrueDamage and NPC.GetTrueDamage(src)) or (NPC.GetMinDamage and NPC.GetMinDamage(src)) or 90
				if NPC.IsIllusion(src) then raw_atk = raw_atk * 0.40 end
				dmg = H.mitigate_damage(tgt, raw_atk, "phys")
			else
				dmg = H.mitigate_damage(tgt, 85, "phys")
			end
		elseif data.ability then
			local ab = data.ability
			local raw_ab = (Ability.GetDamage and Ability.GetDamage(ab)) or 0
			if raw_ab <= 0 and Ability.GetLevelSpecialValueFor then
				raw_ab = Ability.GetLevelSpecialValueFor(ab, "damage") or Ability.GetLevelSpecialValueFor(ab, "projectile_damage") or 0
			end
			if raw_ab <= 0 then raw_ab = 240 end
			local kind = "magic"
			local dt = Ability.GetDamageType and Ability.GetDamageType(ab)
			if Enum and Enum.DamageTypes then
				if dt == Enum.DamageTypes.DAMAGE_TYPE_PURE then kind = "pure"
				elseif dt == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then kind = "phys" end
			end
			dmg = H.mitigate_damage(tgt, raw_ab, kind)
		end

		local key = data.handle or ("chp_p_" .. tostring(now) .. "_" .. tostring(speed))
		state.incoming_projs[key] = {
			target = tgt,
			dmg = dmg,
			impact_at = impact_at,
		}
	end
end

function script.OnProjectileDestroy(data)
	if data and data.handle then
		state.incoming_projs[data.handle] = nil
	end
end

return script
