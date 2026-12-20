-- Chen Pro v2.0.0 (Complete Rewrite for Dota 2 Patch 7.42a / Umbrella v2.0)
-- Menu: Heroes -> Hero List -> Chen Pro
-- Repo: https://github.com/ro33-it/Chen_pro

local script = {}

-- ============================================================================
-- Localization (EN / RU auto-detected from Umbrella language setting)
-- ============================================================================
local localization = {
	lang_widget = (Menu and type(Menu.Find) == "function")
		and Menu.Find("SettingsHidden", "", "", "", "Main", "Language") or nil,
	en = {},
	ru = {},
}

function localization.Code()
	local w = localization.lang_widget
	if w and type(w.Get) == "function" then
		local ok, v = pcall(w.Get, w)
		if ok then
			if v == 1 or tostring(v):lower():find("ru", 1, true) then
				return "ru"
			end
		end
	end
	return "en"
end

function localization.Get(key)
	local tbl = localization[localization.Code()] or localization.en
	return tbl[key] or localization.en[key] or key
end

function localization.SetTables(t)
	localization.en = t.en or {}
	localization.ru = t.ru or {}
end

function localization.WrapLibrary(menuLib)
	local L = localization.Get
	local function wrap_group(g)
		if not g then return nil end
		local obj = {}
		local mt = { __index = g }
		setmetatable(obj, mt)
		for _, m in ipairs({ "Switch", "Bind", "Slider", "Combo", "MultiSelect", "Button", "Label", "ColorPicker" }) do
			if type(g[m]) == "function" then
				obj[m] = function(_, key, ...)
					local args = { ... }
					if m == "Combo" and type(args[1]) == "table" then
						local translated = {}
						for i, item in ipairs(args[1]) do translated[i] = L(item) end
						args[1] = translated
					end
					local w = g[m](g, L(key), table.unpack(args))
					if w and type(w.ToolTip) == "function" then
						local orig_tip = w.ToolTip
						w.ToolTip = function(self, tip_key) return orig_tip(self, L(tip_key)) end
					end
					if w and type(w.Gear) == "function" then
						local orig_gear = w.Gear
						w.Gear = function(self, g_key) return wrap_group(orig_gear(self, L(g_key))) end
					end
					return w
				end
			end
		end
		return obj
	end

	return {
		Create = function(...)
			local tab = menuLib.Create(...)
			if not tab then return nil end
			local t_wrap = setmetatable({}, { __index = tab })
			t_wrap.Create = function(_, page_name)
				local page = tab:Create(L(page_name))
				if not page then return nil end
				local p_wrap = setmetatable({}, { __index = page })
				p_wrap.Create = function(_, grp_key, side)
					return wrap_group(page:Create(L(grp_key), side))
				end
				return p_wrap
			end
			return t_wrap
		end,
	}
end

localization.SetTables({
	en = {
		-- Pages & Groups
		cp_page_main = "Main Settings",
		cp_page_saves = "Saves & Auto",
		cp_page_extra = "Additional Settings",
		cp_grp_core = "Core & Combat",
		cp_grp_items = "Items",
		cp_grp_upd = "Auto Update",
		cp_grp_hog = "Hand of God & Saves",
		cp_grp_auto = "Interrupt & Killsteal",
		cp_grp_units = "Unit Control",
		cp_grp_panel = "Unit Panel & Visuals",

		-- Core
		cp_enable = "Enable Chen Pro",
		cp_enable_tip = "Master switch for Chen Pro v2.0.0 (Patch 7.42a).",
		cp_gear_core = "General Settings",
		cp_debug = "Debug Logs",
		cp_debug_tip = "Print action diagnostics to console.",
		cp_manual_pause = "Manual Cast Pause",
		cp_manual_pause_tip = "Pause passive auto-casts briefly after your manual spell cast.",
		cp_protect_scepter = "Protect Scepter Ult Channel",
		cp_protect_scepter_tip = "Block accidental move/attack clicks during Hand of God 6s channel.",
		cp_combo_key = "Combo Key",
		cp_combo_key_tip = "Hold: Penitence, Divine Favor, items, hit & run, creep chain-CC & focus.",
		cp_harass_key = "Harass Key",
		cp_harass_key_tip = "Hold: Penitence + ranged poke with Harpy/Satyr harass.",
		cp_penitence_first = "Penitence First",
		cp_penitence_first_tip = "Cast Penitence immediately when entering combo.",
		cp_df_combo = "Divine Favor in Combo",
		cp_df_combo_tip = "Buff Chen/ally or focused creep in combo.",
		cp_zealot_res = "Auto Resurrect Zealot (7.42a)",
		cp_zealot_res_tip = "Automatically resurrect Anointed Zealot when off cooldown and safe.",
		cp_martyrdom = "Smart Martyrdom (7.42a)",
		cp_martyrdom_tip = "Allow Anointed Zealot Martyrdom for emergency save or lethal finish.",
		cp_hitrun = "Hit & Run",
		cp_hitrun_tip = "Smooth orb-walking between Chen auto-attacks.",
		cp_keep_dist = "Keep Distance %",
		cp_keep_dist_tip = "Preferred attack spacing percentage in combo.",
		cp_target_rad = "Target Search Radius",
		cp_target_rad_tip = "Max cursor distance to pick a combo target.",
		cp_move_mode = "Combo Movement",
		cp_move_mode_tip = "Where Chen moves between attacks in combo.",
		cp_move_target = "To Target",
		cp_move_cursor = "To Cursor",
		cp_move_none = "Stand Still",

		-- Items
		cp_items_on = "Use Items",
		cp_items_on_tip = "Enable offensive, support, and neutral items.",
		cp_off_items = "Offensive & Control Items",
		cp_off_items_tip = "Drag to set priority order.",
		cp_sup_items = "Save & Aura Items",
		cp_sup_items_tip = "Mek/Greaves, Pipe, Crimson, Solar, Pavise, Glimmer, Lotus, Force Staff.",
		cp_linken_items = "Linken Breakers",
		cp_linken_items_tip = "Items used to pop Linken's Sphere before Penitence/Hex.",
		cp_neu_off = "Offensive Neutrals",
		cp_neu_def = "Defensive Neutrals",
		cp_wand_auto = "Auto Wand / Stick / Faerie",
		cp_wand_hp = "Wand HP%",

		-- Updater
		cp_upd_mode = "Mode",
		cp_upd_mode_tip = "Ask shows card; Auto installs in menu; Off manual only.",
		cp_upd_ask = "Ask me",
		cp_upd_auto = "Auto",
		cp_upd_off = "Off",
		cp_upd_status = "v2.0.0",
		cp_upd_check = "Check / Update",
		cp_upd_check_tip = "Check GitHub (ro33-it/Chen_pro) for updates.",
		cp_upd_notes = "What's New",
		cp_upd_notes_tip = "Show changelog card.",
		cp_upd_reload = "Reload Scripts",
		cp_upd_reload_tip = "Reload Umbrella scripts to apply update.",
		cp_upd_st_idle = "%s (latest)",
		cp_upd_st_chk = "Checking...",
		cp_upd_st_dl = "Downloading %s...",
		cp_upd_st_ok = "Updated to %s (reload)",
		cp_upd_st_avail = "Available: %s",
		cp_upd_st_err = "Update error",
		cp_upd_card_title = "Chen Pro Update",
		cp_upd_btn_inst = "Install",
		cp_upd_btn_later = "Later",
		cp_upd_btn_close = "Close",
		cp_upd_btn_reload = "Reload",

		-- Saves & Auto
		cp_hog_on = "Hand of God Auto Save",
		cp_hog_on_tip = "Global HP + lethal projectile impact predictor.",
		cp_hog_ally_hp = "Ally Save HP%",
		cp_hog_self_hp = "Self Save HP%",
		cp_hog_proj = "Predict Lethal Projectiles",
		cp_hog_proj_tip = "Include incoming attacks, spell projectiles and DoTs.",
		cp_hog_min_allies = "Team Heal Min Allies",
		cp_hog_purge = "Purge Talent Save",
		cp_hog_purge_tip = "Save stunned/silenced endangered ally if Lvl 25 purge talent is taken.",
		cp_hog_mek_first = "Prefer Mek/Greaves Nearby",
		cp_hog_mek_first_tip = "Use local Mek/Greaves before burning global ult when non-lethal.",
		cp_df_auto = "Auto Divine Favor",
		cp_df_auto_tip = "Cast only on allies in real danger (enemy/proj/DoT) or critically low HP.",
		cp_df_hp = "Divine Favor HP%",
		cp_sup_allies = "Save Allies with Items",
		cp_sup_heal_hp = "Heal/Aura HP%",
		cp_sup_save_hp = "Shield/Glimmer HP%",
		cp_sup_aoe_min = "Pipe/Crimson Min Enemies",

		cp_int_on = "Auto Interrupt (Chen + Units)",
		cp_int_on_tip = "Stop TP & channeling spells using Hex/Eul or creep stuns/roots/hurricane.",
		cp_int_tp = "Interrupt Teleports",
		cp_int_chan = "Interrupt Channel Spells",
		cp_int_tools = "Interrupt Tools",
		cp_ks_on = "Auto Killsteal (Chen + Units)",
		cp_ks_on_tip = "Finish low-HP heroes with Penitence (7.42a pure dmg), items, or creep nukes.",
		cp_ks_tools = "Killsteal Tools",

		-- Unit Control (Additional Settings)
		cp_uc_types = "Controlled Unit Types",
		cp_uc_types_tip = "Which units the script manages in Combo, Push, Stack & Farm.",
		cp_uc_chain_cc = "Creep Chain-CC (Zero Overlap)",
		cp_uc_chain_cc_tip = "Synchronize creep stuns/roots using cast point, travel time and remaining CC.",
		cp_uc_chain_gap = "Chain-CC Gap",
		cp_uc_buffs = "Auto Creep Buffs / Heals / Purge",
		cp_uc_buffs_tip = "Ogre Armor, Thunderhide Frenzy, Priest Heal, Frog Bubble, Satyr Purge.",
		cp_uc_harpy = "Smart Harpy Flying Vision",
		cp_uc_harpy_tip = "Enable Harpy Take Off only when moving or scouting near enemies.",
		cp_uc_hurricane = "Wildwing Hurricane Peel/Pull",
		cp_uc_bodyblock = "Melee Creep Bodyblock",
		cp_uc_push_toggle = "Auto-Push Toggle (1 Press)",
		cp_uc_push_toggle_tip = "Press once to send ALL units pushing the lane; press again to stop.",
		cp_uc_push_mode = "Auto-Push Lane Choice",
		cp_uc_push_near = "Nearest Lane",
		cp_uc_push_max = "Most Pushed / Weakest Tower",
		cp_uc_push_flee_hp = "Retreat Creep HP% on Push",
		cp_uc_stack_on = "Auto-Stack Jungle",
		cp_uc_stack_on_tip = "Automatically assign a free unit to stack nearby neutral camps.",
		cp_uc_stack_key = "Force Stack Key (Toggle)",
		cp_uc_stack_sec = "Default Pull Second",
		cp_uc_farm_on = "Auto-Farm Jungle",
		cp_uc_farm_on_tip = "Send free units to clear jungle camps across the map.",
		cp_uc_farm_key = "Force Farm Key (Toggle)",
		cp_uc_farm_hp = "Farm Retreat HP%",
		cp_uc_farm_spells = "Use Spells When Farming",
		cp_uc_pers_auto = "Auto Persuasion",
		cp_uc_pers_auto_tip = "Convert priority neutrals in cast range when safe and mana allows.",
		cp_uc_pers_key = "Manual Persuade Key",
		cp_uc_pers_mode = "Persuade Mode",
		cp_uc_pers_off = "Off",
		cp_uc_pers_prio = "Best Priority Only",
		cp_uc_pers_fill = "Fill Any & Upgrade",
		cp_uc_pers_list = "Persuasion Priority (Drag)",
		cp_uc_recall = "Auto Recall Low-HP Creeps",
		cp_uc_recall_tip = "Self-cast Holy Persuasion (7.42a delayed TP) when safe.",
		cp_uc_recall_hp = "Recall HP%",
		cp_uc_idle_follow = "Idle Units Follow Chen",

		-- Unit Panel & Visuals
		cp_panel_on = "Show Unit Control Panel",
		cp_panel_on_tip = "Interactive on-screen panel to assign Follow / Push / Stack / Farm per unit.",
		cp_panel_lock = "Lock Panel Position",
		cp_panel_compact = "Compact Unit Rows",
		cp_vis_on = "Show World Visuals",
		cp_vis_camps = "Show Stack / Farm Lines",
		cp_vis_ranges = "Show Cast Ranges on Hold",
		cp_vis_killable = "Show Killable Badge",
		cp_vis_target = "Target Circle & Line",
		cp_vis_hog = "Hand of God Alert Pill",
		cp_inv_badges = "Inventory ON/OFF Badges",
		cp_badge_on = "ON",
		cp_badge_off = "OFF",

		-- Panel Strings
		cp_pnl_title = "UNIT CONTROL",
		cp_pnl_all = "ALL:",
		cp_pnl_follow = "FOL",
		cp_pnl_push_n = "PSH",
		cp_pnl_push_m = "MAX",
		cp_pnl_stack = "STK",
		cp_pnl_farm = "FRM",
		cp_pnl_empty = "No controlled units",
		cp_pnl_push_active = "PUSHING",
		cp_pnl_farm_active = "FARMING",
		cp_pnl_stack_active = "STACKING",

		-- HUD / Warning
		cp_hud_killable = "KILLABLE",
		cp_hud_save = "HAND OF GOD",
		cp_hud_stack = "STACK",
		cp_hud_farm = "FARM",
		cp_hud_ready = "RDY",
		cp_warn_title = "DISABLE BUILT-IN CHEN SCRIPT",
		cp_warn_sub = "Conflict detected! Both scripts are sending orders at the same time.",
		cp_warn_path = "Turn off: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",
	},
	ru = {
		-- Pages & Groups
		cp_page_main = "Основные настройки",
		cp_page_saves = "Сейвы и Авто",
		cp_page_extra = "Дополнительные настройки",
		cp_grp_core = "Ядро и Комбо",
		cp_grp_items = "Предметы",
		cp_grp_upd = "Автообновление",
		cp_grp_hog = "Hand of God и Сейвы",
		cp_grp_auto = "Сбив и Киллстил",
		cp_grp_units = "Контроль юнитов",
		cp_grp_panel = "Панель юнитов и Визуалы",

		-- Core
		cp_enable = "Включить Chen Pro",
		cp_enable_tip = "Главный переключатель Chen Pro v2.0.0 (патч 7.42a).",
		cp_gear_core = "Общие параметры",
		cp_debug = "Логи отладки",
		cp_debug_tip = "Выводить диагностику действий в консоль.",
		cp_manual_pause = "Пауза после ручного каста",
		cp_manual_pause_tip = "Краткая пауза пассивных автокастов после вашего ручного каста.",
		cp_protect_scepter = "Защита канала Аганима",
		cp_protect_scepter_tip = "Блокирует случайные клики движения/атаки во время 6с канала Hand of God.",
		cp_combo_key = "Клавиша комбо",
		cp_combo_key_tip = "Удержание: Penitence, Divine Favor, предметы, хит-энд-ран, чейн-CC и фокус юнитов.",
		cp_harass_key = "Клавиша харасса",
		cp_harass_key_tip = "Удержание: Penitence и тычки с харассом Гарпии/Сатира.",
		cp_penitence_first = "Penitence первым",
		cp_penitence_first_tip = "Давать Penitence сразу при входе в комбо.",
		cp_df_combo = "Divine Favor в комбо",
		cp_df_combo_tip = "Бафать Chen/союзника или крипа во время комбо.",
		cp_zealot_res = "Авто-воскрешение Zealot (7.42a)",
		cp_zealot_res_tip = "Автоматически воскрешает Anointed Zealot по откату в безопасности.",
		cp_martyrdom = "Умный Martyrdom (7.42a)",
		cp_martyrdom_tip = "Использовать жертву Anointed Zealot для сейва или добивания.",
		cp_hitrun = "Хит-энд-ран",
		cp_hitrun_tip = "Плавный орб-волк между атаками Chen.",
		cp_keep_dist = "Дистанция %",
		cp_keep_dist_tip = "Предпочитаемая дистанция атаки в процентах от дальности Chen.",
		cp_target_rad = "Радиус поиска цели",
		cp_target_rad_tip = "Максимальная дистанция от курсора для захвата цели.",
		cp_move_mode = "Движение в комбо",
		cp_move_mode_tip = "Куда двигаться между атаками в комбо.",
		cp_move_target = "К цели",
		cp_move_cursor = "К курсору",
		cp_move_none = "Стоять",

		-- Items
		cp_items_on = "Использовать предметы",
		cp_items_on_tip = "Включить атакующие, сейв и нейтральные предметы.",
		cp_off_items = "Атакующие и контроль",
		cp_off_items_tip = "Перетаскивайте для задания приоритета.",
		cp_sup_items = "Сейв и ауры",
		cp_sup_items_tip = "Mek/Greaves, Pipe, Crimson, Solar, Pavise, Glimmer, Lotus, Force Staff.",
		cp_linken_items = "Сбив Linken",
		cp_linken_items_tip = "Предметы для снятия Linken's Sphere перед Penitence/Hex.",
		cp_neu_off = "Атакующие нейтралки",
		cp_neu_def = "Защитные нейтралки",
		cp_wand_auto = "Авто Wand / Stick / Faerie",
		cp_wand_hp = "HP% для Wand",

		-- Updater
		cp_upd_mode = "Режим",
		cp_upd_mode_tip = "Спросить: карточка; Авто: тихо в меню; Выкл: вручную.",
		cp_upd_ask = "Спросить",
		cp_upd_auto = "Авто",
		cp_upd_off = "Выкл",
		cp_upd_status = "v2.0.0",
		cp_upd_check = "Проверить / Обновить",
		cp_upd_check_tip = "Проверить обновления на GitHub (ro33-it/Chen_pro).",
		cp_upd_notes = "Что нового",
		cp_upd_notes_tip = "Показать список изменений.",
		cp_upd_reload = "Перезагрузить скрипты",
		cp_upd_reload_tip = "Перезагрузить скрипты Umbrella.",
		cp_upd_st_idle = "%s (актуальна)",
		cp_upd_st_chk = "Проверка...",
		cp_upd_st_dl = "Загрузка %s...",
		cp_upd_st_ok = "Обновлено до %s (reload)",
		cp_upd_st_avail = "Доступна: %s",
		cp_upd_st_err = "Ошибка обновления",
		cp_upd_card_title = "Обновление Chen Pro",
		cp_upd_btn_inst = "Установить",
		cp_upd_btn_later = "Позже",
		cp_upd_btn_close = "Закрыть",
		cp_upd_btn_reload = "Перезагрузить",

		-- Saves & Auto
		cp_hog_on = "Авто-сейв Hand of God",
		cp_hog_on_tip = "Глобальный предиктор HP + летальных снарядов.",
		cp_hog_ally_hp = "HP% союзника для ульты",
		cp_hog_self_hp = "Свой HP% для ульты",
		cp_hog_proj = "Учёт летальных снарядов",
		cp_hog_proj_tip = "Учитывать летящие тычки, спеллы и периодический урон.",
		cp_hog_min_allies = "Мин. союзников для тимхила",
		cp_hog_purge = "Сейв талантом на развеивание",
		cp_hog_purge_tip = "Снимать стан/сайленс с союзника при таланте 25 ур.",
		cp_hog_mek_first = "Сначала Mek/Greaves рядом",
		cp_hog_mek_first_tip = "Если угроза не летальная и союзник рядом — жать Mek/Greaves до ульты.",
		cp_df_auto = "Авто Divine Favor",
		cp_df_auto_tip = "Только при реальной опасности (враг/снаряд/DoT) или критическом HP.",
		cp_df_hp = "HP% для Divine Favor",
		cp_sup_allies = "Сейвить союзников предметами",
		cp_sup_heal_hp = "HP% хилов/аур",
		cp_sup_save_hp = "HP% щитов/Glimmer",
		cp_sup_aoe_min = "Мин. врагов для Pipe/Crimson",

		cp_int_on = "Авто-сбив (Chen + Юниты)",
		cp_int_on_tip = "Сбивать TP и касты через Hex/Eul или станы/корни/Hurricane крипов.",
		cp_int_tp = "Сбивать телепорты",
		cp_int_chan = "Сбивать ченелинг-спеллы",
		cp_int_tools = "Инструменты сбива",
		cp_ks_on = "Авто-киллстил (Chen + Юниты)",
		cp_ks_on_tip = "Добивать врагов через Penitence (чистый урон 7.42a), предметы и нюки крипов.",
		cp_ks_tools = "Инструменты киллстила",

		-- Unit Control (Additional Settings)
		cp_uc_types = "Типы юнитов",
		cp_uc_types_tip = "Какие юниты участвуют в комбо, пуше, стаке и фарме.",
		cp_uc_chain_cc = "Чейн-контроль крипов (без наложения)",
		cp_uc_chain_cc_tip = "Синхронизирует станы и корни с учётом анимации и полёта снаряда.",
		cp_uc_chain_gap = "Зазор чейн-CC",
		cp_uc_buffs = "Авто-бафы / хил / диспел крипов",
		cp_uc_buffs_tip = "Броня Огра, Frenzy Ящера, хил Жреца, пузырь Лягушки, Purge Сатира.",
		cp_uc_harpy = "Умный взлёт Гарпии",
		cp_uc_harpy_tip = "Включать обзор Гарпии только при движении или рядом с врагами.",
		cp_uc_hurricane = "Wildwing Hurricane (оттолкнуть/подтянуть)",
		cp_uc_bodyblock = "Бодиблок ближними крипами",
		cp_uc_push_toggle = "Автопуш всех юнитов (1 нажатие)",
		cp_uc_push_toggle_tip = "Одно нажатие — все юниты пушат линию; повторное — остановка.",
		cp_uc_push_mode = "Выбор линии для автопуша",
		cp_uc_push_near = "Ближайшая линия",
		cp_uc_push_max = "Самая пропушенная / слабая вышка",
		cp_uc_push_flee_hp = "HP% отхода крипа при пуше",
		cp_uc_stack_on = "Авто-стак леса",
		cp_uc_stack_on_tip = "Назначает свободного крипа стакать ближайший лагерь.",
		cp_uc_stack_key = "Клавиша стака (вкл/выкл)",
		cp_uc_stack_sec = "Секунда отвода по умолчанию",
		cp_uc_farm_on = "Авто-фарм леса",
		cp_uc_farm_on_tip = "Отправляет свободных юнитов чистить лесные лагеря.",
		cp_uc_farm_key = "Клавиша фарма (вкл/выкл)",
		cp_uc_farm_hp = "HP% отхода с фарма",
		cp_uc_farm_spells = "Юзать спеллы на фарме",
		cp_uc_pers_auto = "Авто-приручение",
		cp_uc_pers_auto_tip = "Конвертирует приоритетного нейтрала в радиусе каста, когда безопасно.",
		cp_uc_pers_key = "Клавиша приручения",
		cp_uc_pers_mode = "Режим приручения",
		cp_uc_pers_off = "Выкл",
		cp_uc_pers_prio = "Только приоритетные",
		cp_uc_pers_fill = "Заполнять и улучшать",
		cp_uc_pers_list = "Приоритет крипов (перетаскивайте)",
		cp_uc_recall = "Авто-отзыв лоу-HP крипов",
		cp_uc_recall_tip = "Таргет Holy Persuasion на себя (телепорт 7.42a) только когда безопасно.",
		cp_uc_recall_hp = "HP% для отзыва",
		cp_uc_idle_follow = "Свободные юниты идут за Chen",

		-- Unit Panel & Visuals
		cp_panel_on = "Панель управления юнитами",
		cp_panel_on_tip = "Интерактивная панель: назначайте Следовать / Пуш / Стак / Фарм каждому юниту.",
		cp_panel_lock = "Закрепить позицию панели",
		cp_panel_compact = "Компактные строки",
		cp_vis_on = "Визуалы в мире",
		cp_vis_camps = "Линии стаков и фарма",
		cp_vis_ranges = "Радиусы каста при удержании",
		cp_vis_killable = "Метка добивания",
		cp_vis_target = "Кольцо и линия к цели",
		cp_vis_hog = "Плашка Hand of God",
		cp_inv_badges = "Бейджи ВКЛ/ВЫКЛ на слотах",
		cp_badge_on = "ВКЛ",
		cp_badge_off = "ВЫКЛ",

		-- Panel Strings
		cp_pnl_title = "УПРАВЛЕНИЕ ЮНИТАМИ",
		cp_pnl_all = "ВСЕ:",
		cp_pnl_follow = "ЗА",
		cp_pnl_push_n = "ПУШ",
		cp_pnl_push_m = "МАКС",
		cp_pnl_stack = "СТК",
		cp_pnl_farm = "ФРМ",
		cp_pnl_empty = "Нет подконтрольных юнитов",
		cp_pnl_push_active = "ПУШ",
		cp_pnl_farm_active = "ФАРМ",
		cp_pnl_stack_active = "СТАК",

		-- HUD / Warning
		cp_hud_killable = "ДОБИТЬ",
		cp_hud_save = "HAND OF GOD",
		cp_hud_stack = "СТАК",
		cp_hud_farm = "ФАРМ",
		cp_hud_ready = "ГОТ",
		cp_warn_title = "ВЫКЛЮЧИ ВСТРОЕННЫЙ СКРИПТ CHEN",
		cp_warn_sub = "Конфликт! Оба скрипта одновременно отдают приказы.",
		cp_warn_path = "Отключи: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

-- ============================================================================
-- Constants (Dota 2 Patch 7.42a Verified Data)
-- ============================================================================
local K = {
	VERSION = "v2.0.0",
	DB_KEY = "chen_pro",
	ORDER_ID = "chp2_ord",
	HERO_NAME = "npc_dota_hero_chen",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_chen_png.vtex_c",
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/Chen_pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/Chen_pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
	},

	-- Patch 7.42a Penitence pure damage by level
	PENITENCE_DMG = { 60, 120, 180, 240 },

	-- Fountain & Dota 2 Lane Waypoints (Radiant -> Dire)
	FOUNTAIN_RAD = Vector(-7150, -6650, 384),
	FOUNTAIN_DIRE = Vector(7000, 6500, 384),
	LANES = {
		top = {
			Vector(-6200, -4000, 128),
			Vector(-6250, -1500, 128),
			Vector(-6250, 1500, 128),
			Vector(-6100, 4800, 128),
			Vector(-4200, 5850, 128),
			Vector(-1200, 5900, 128),
			Vector(2000, 5900, 128),
			Vector(5200, 5500, 256),
		},
		mid = {
			Vector(-5100, -4700, 128),
			Vector(-3400, -3000, 128),
			Vector(-1700, -1400, 128),
			Vector(-200, -200, 128),
			Vector(1400, 1200, 128),
			Vector(3100, 2700, 128),
			Vector(4800, 4400, 256),
		},
		bot = {
			Vector(-4600, -5800, 128),
			Vector(-1500, -5950, 128),
			Vector(1800, -5950, 128),
			Vector(4800, -5750, 128),
			Vector(6150, -4200, 128),
			Vector(6200, -1200, 128),
			Vector(6150, 1800, 128),
			Vector(5750, 4600, 256),
		},
	},

	-- Chen abilities
	SPELLS = {
		penitence = { ability = "chen_penitence", menu = "Penitence", target = "enemy", range = 800, delay = 0.25, icon = "panorama/images/spellicons/chen_penitence_png.vtex_c" },
		persuasion = { ability = "chen_holy_persuasion", menu = "Holy Persuasion", target = "unit", range = 600, delay = 0.30, icon = "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c" },
		divine_favor = { ability = "chen_divine_favor", menu = "Divine Favor", target = "ally", range = 1200, delay = 0.20, icon = "panorama/images/spellicons/chen_divine_favor_png.vtex_c" },
		hand_of_god = { ability = "chen_hand_of_god", menu = "Hand of God", target = "none", range = 0, delay = 0.30, icon = "panorama/images/spellicons/chen_hand_of_god_png.vtex_c" },
		zealot = { ability = "chen_zealot", menu = "Zealot", target = "none", range = 0, delay = 0.15, icon = "panorama/images/spellicons/chen_summon_convert_png.vtex_c" },
		martyrdom = { ability = "chen_martyrdom", menu = "Martyrdom", target = "unit", range = 1200, delay = 0.20, icon = "panorama/images/spellicons/chen_martyrdom_png.vtex_c" },
	},

	-- Active neutral creep spells (verified against game/gui.json 7.42a)
	CREEP_SPELLS = {
		centaur_khan_war_stomp = { target = "none", role = "cc", cc_dur = 1.6, radius = 250, cp = 0.40, tag = "STMP", farm = true, push = true },
		dark_troll_warlord_ensnare = { target = "enemy", role = "cc", cc_dur = 1.75, range = 550, speed = 1500, cp = 0.30, tag = "ROOT" },
		dark_troll_warlord_raise_dead = { target = "none", role = "summon", range = 0, cp = 0.30, tag = "SKEL", farm = true, push = true },
		mud_golem_hurl_big_boulder = { target = "point", role = "cc", cc_dur = 2.0, range = 800, radius = 175, speed = 900, cp = 1.00, dmg = 160, tag = "BLDR" },
		mud_golem_hurl_boulder = { target = "enemy", role = "cc", cc_dur = 0.5, range = 800, speed = 800, cp = 0.30, dmg = 140, tag = "ROCK" },
		ogre_bruiser_ogre_smash = { target = "point", role = "cc", cc_dur = 2.4, range = 215, radius = 215, cp = 1.40, tag = "SMSH", farm = true },
		frogmen_congregation_of_the_deep = { target = "none", role = "cc", cc_dur = 1.4, radius = 290, cp = 0.30, tag = "FSTN", farm = true },
		frogmen_tendrils_of_the_deep = { target = "point", role = "cc", cc_dur = 1.2, range = 300, radius = 220, cp = 0.30, tag = "TNDR" },
		frogmen_arm_of_the_deep = { target = "point", role = "cc", cc_dur = 0.8, range = 275, radius = 180, cp = 0.30, tag = "FARM" },
		enraged_wildkin_hurricane = { target = "vector_unit", role = "displace", range = 500, cp = 0.0, tag = "HURR" },
		enraged_wildkin_tornado = { target = "point", role = "zone", range = 500, cp = 0.40, tag = "TORN" },
		kobold_disarm = { target = "point", role = "disarm", range = 500, radius = 200, cp = 1.00, tag = "DSRM" },
		polar_furbolg_ursa_warrior_thunder_clap = { target = "none", role = "nuke", radius = 290, cp = 0.40, dmg = 180, tag = "CLAP", farm = true, push = true },
		satyr_hellcaller_shockwave = { target = "point", role = "nuke", range = 700, speed = 900, cp = 0.50, dmg = 160, tag = "WAVE", farm = true, push = true },
		satyr_soulstealer_mana_burn = { target = "enemy", role = "nuke", range = 600, cp = 0.30, tag = "MBRN" },
		satyr_trickster_purge = { target = "both", role = "purge", range = 450, cp = 0.20, tag = "PRGE" },
		harpy_storm_chain_lightning = { target = "enemy", role = "nuke", range = 900, cp = 0.30, dmg = 170, tag = "LGHT", farm = true, push = true },
		harpy_scout_take_off = { target = "toggle", role = "vision", range = 0, cp = 0.0, tag = "FLY" },
		ogre_magi_frost_armor = { target = "ally", role = "buff", mod = "modifier_ogre_magi_frost_armor", range = 800, cp = 0.56, tag = "ARMR", push = true },
		forest_troll_high_priest_heal = { target = "ally", role = "heal", range = 380, cp = 0.50, tag = "HEAL" },
		frogmen_water_bubble_large = { target = "ally", role = "shield", range = 550, cp = 0.30, tag = "BUBL" },
		frogmen_water_bubble_medium = { target = "ally", role = "shield", range = 550, cp = 0.30, tag = "BUBL" },
		frogmen_water_bubble_small = { target = "ally", role = "shield", range = 550, cp = 0.30, tag = "BUBL" },
		giant_wolf_intimidate = { target = "none", role = "debuff", radius = 350, cp = 0.20, tag = "INTM" },
		warpine_raider_seed_shot = { target = "enemy", role = "nuke", range = 575, cp = 0.20, dmg = 150, tag = "SEED", farm = true },
		fel_beast_haunt = { target = "enemy", role = "nuke", range = 600, cp = 0.30, tag = "HUNT" },
		eimermole_miners_slam = { target = "point", role = "nuke", range = 280, radius = 300, cp = 1.00, tag = "SLAM", farm = true },
		radigull_eggstremism = { target = "point", role = "nuke", range = 400, cp = 0.40, tag = "EGG" },
		spawnlord_master_stomp = { target = "none", role = "nuke", radius = 290, cp = 0.40, tag = "PSTM", farm = true },
		spawnlord_master_freeze = { target = "autocast", role = "cc_atk", range = 150, cp = 0.0, tag = "FRZE" },
		big_thunder_lizard_frenzy = { target = "ally", role = "buff", mod = "modifier_big_thunder_lizard_frenzy", range = 900, cp = 0.0, tag = "FRNZ", push = true },
		big_thunder_lizard_slam = { target = "none", role = "nuke", radius = 520, cp = 0.30, dmg = 70, tag = "TSLM", farm = true, push = true },
		black_dragon_fireball = { target = "point", role = "nuke", range = 1000, radius = 150, cp = 0.30, dmg = 200, tag = "FIRE", farm = true, push = true },
		ice_shaman_incendiary_bomb = { target = "enemy", role = "nuke", range = 700, cp = 0.35, tag = "BOMB" },
		ogre_seal_flop = { target = "none", role = "nuke", radius = 280, cp = 0.30, tag = "FLOP", farm = true },
	},

	-- Persuasion priority catalog
	PERSUADE_LIST = {
		{ menu = "Centaur Conqueror", unit = "npc_dota_neutral_centaur_khan", lvl = 5, ancient = false, icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", on = true },
		{ menu = "Dark Troll Summoner", unit = "npc_dota_neutral_dark_troll_warlord", lvl = 6, ancient = false, icon = "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c", on = true },
		{ menu = "Hellbear Smasher", unit = "npc_dota_neutral_polar_furbolg_ursa_warrior", lvl = 5, ancient = false, icon = "panorama/images/spellicons/polar_furbolg_ursa_warrior_thunder_clap_png.vtex_c", on = true },
		{ menu = "Satyr Tormenter", unit = "npc_dota_neutral_satyr_hellcaller", lvl = 6, ancient = false, icon = "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", on = true },
		{ menu = "Wildwing Ripper", unit = "npc_dota_neutral_enraged_wildkin", lvl = 5, ancient = false, icon = "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c", on = true },
		{ menu = "Mud Golem", unit = "npc_dota_neutral_mud_golem", lvl = 4, ancient = false, icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", on = true },
		{ menu = "Satyr Banisher", unit = "npc_dota_neutral_satyr_trickster", lvl = 2, ancient = false, icon = "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c", on = true },
		{ menu = "Harpy Stormcrafter", unit = "npc_dota_neutral_harpy_storm", lvl = 3, ancient = false, icon = "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", on = true },
		{ menu = "Ogre Frostmage", unit = "npc_dota_neutral_ogre_magi", lvl = 3, ancient = false, icon = "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c", on = true },
		{ menu = "Alpha Wolf", unit = "npc_dota_neutral_alpha_wolf", lvl = 5, ancient = false, icon = "panorama/images/spellicons/alpha_wolf_command_aura_png.vtex_c", on = true },
		{ menu = "Ghost", unit = "npc_dota_neutral_ghost", lvl = 3, ancient = false, icon = "panorama/images/spellicons/ghost_frost_attack_png.vtex_c", on = true },
		{ menu = "Hill Troll Priest", unit = "npc_dota_neutral_forest_troll_high_priest", lvl = 2, ancient = false, icon = "panorama/images/spellicons/forest_troll_high_priest_heal_png.vtex_c", on = true },
		{ menu = "Ancient Frog", unit = "npc_dota_neutral_ancient_frog", lvl = 5, ancient = false, icon = "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", on = true },
		{ menu = "Warpine Raider", unit = "npc_dota_neutral_warpine_raider", lvl = 5, ancient = false, icon = "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c", on = true },
		{ menu = "Ancient Black Dragon", unit = "npc_dota_neutral_black_dragon", lvl = 6, ancient = true, icon = "panorama/images/spellicons/black_dragon_fireball_png.vtex_c", on = true },
		{ menu = "Ancient Thunderhide", unit = "npc_dota_neutral_big_thunder_lizard", lvl = 6, ancient = true, icon = "panorama/images/spellicons/big_thunder_lizard_frenzy_png.vtex_c", on = true },
		{ menu = "Ancient Prowler Shaman", unit = "npc_dota_neutral_prowler_shaman", lvl = 6, ancient = true, icon = "panorama/images/spellicons/spawnlord_master_stomp_png.vtex_c", on = true },
		{ menu = "Ancient Granite Golem", unit = "npc_dota_neutral_granite_golem", lvl = 6, ancient = true, icon = "panorama/images/spellicons/granite_golem_hp_aura_png.vtex_c", on = true },
		{ menu = "Kobold Foreman", unit = "npc_dota_neutral_kobold_taskmaster", lvl = 2, ancient = false, icon = "panorama/images/spellicons/kobold_taskmaster_speed_aura_png.vtex_c", on = false },
		{ menu = "Satyr Mindstealer", unit = "npc_dota_neutral_satyr_soulstealer", lvl = 4, ancient = false, icon = "panorama/images/spellicons/satyr_soulstealer_mana_burn_png.vtex_c", on = false },
	},

	-- Short labels for Unit Control Panel
	SHORT_NAMES = {
		npc_dota_neutral_centaur_khan = "Centaur",
		npc_dota_neutral_dark_troll_warlord = "Dark Troll",
		npc_dota_neutral_dark_troll = "Troll",
		npc_dota_neutral_polar_furbolg_ursa_warrior = "Hellbear",
		npc_dota_neutral_polar_furbolg_champion = "Bear",
		npc_dota_neutral_satyr_hellcaller = "Tormenter",
		npc_dota_neutral_satyr_trickster = "Banisher",
		npc_dota_neutral_satyr_soulstealer = "Mindsteal",
		npc_dota_neutral_enraged_wildkin = "Wildwing",
		npc_dota_neutral_wildkin = "Bird",
		npc_dota_neutral_mud_golem = "Mud Golem",
		npc_dota_neutral_mud_golem_split = "Shard",
		npc_dota_neutral_harpy_storm = "Harpy",
		npc_dota_neutral_harpy_scout = "Scout",
		npc_dota_neutral_ogre_magi = "Frostmage",
		npc_dota_neutral_ogre_mauler = "Bruiser",
		npc_dota_neutral_alpha_wolf = "Alpha Wolf",
		npc_dota_neutral_giant_wolf = "Wolf",
		npc_dota_neutral_ghost = "Ghost",
		npc_dota_neutral_forest_troll_high_priest = "Priest",
		npc_dota_neutral_kobold_taskmaster = "Foreman",
		npc_dota_neutral_kobold_tunneler = "Kobold",
		npc_dota_neutral_warpine_raider = "Warpine",
		npc_dota_neutral_black_dragon = "Black Drg",
		npc_dota_neutral_black_drake = "Drake",
		npc_dota_neutral_big_thunder_lizard = "Thunder",
		npc_dota_neutral_prowler_shaman = "Prowler",
		npc_dota_neutral_granite_golem = "Granite",
		npc_dota_neutral_ice_shaman = "Ice Sham",
		npc_dota_neutral_ogre_seal = "Ogre Seal",
		npc_dota_neutral_ancient_frog = "Anc Frog",
		npc_dota_neutral_grown_frog = "Frog",
		npc_dota_neutral_froglet = "Froglet",
		npc_dota_dark_troll_warlord_skeleton_warrior = "Skeleton",
		npc_dota_chen_zealot = "Zealot",
	},

	-- Items catalog
	ITEMS = {
		hex = { menu = "Hex", names = { "item_sheepstick" }, target = "enemy", range = 800, icon = "panorama/images/items/sheepstick_png.vtex_c" },
		gleipnir = { menu = "Gleipnir", names = { "item_gungir" }, target = "point", range = 1100, aoe = 240, icon = "panorama/images/items/gungir_png.vtex_c" },
		atos = { menu = "Rod of Atos", names = { "item_rod_of_atos" }, target = "enemy", range = 1100, icon = "panorama/images/items/rod_of_atos_png.vtex_c" },
		bloodthorn = { menu = "Bloodthorn", names = { "item_bloodthorn" }, target = "enemy", range = 900, icon = "panorama/images/items/bloodthorn_png.vtex_c" },
		orchid = { menu = "Orchid", names = { "item_orchid" }, target = "enemy", range = 900, icon = "panorama/images/items/orchid_png.vtex_c" },
		nullifier = { menu = "Nullifier", names = { "item_nullifier" }, target = "enemy", range = 900, icon = "panorama/images/items/nullifier_png.vtex_c" },
		diffusal = { menu = "Diffusal Blade", names = { "item_diffusal_blade" }, target = "enemy", range = 600, icon = "panorama/images/items/diffusal_blade_png.vtex_c" },
		disperser = { menu = "Disperser", names = { "item_disperser" }, target = "enemy", range = 600, icon = "panorama/images/items/disperser_png.vtex_c" },
		halberd = { menu = "Heaven's Halberd", names = { "item_heavens_halberd" }, target = "enemy", range = 600, icon = "panorama/images/items/heavens_halberd_png.vtex_c" },
		ethereal = { menu = "Ethereal Blade", names = { "item_ethereal_blade" }, target = "enemy", range = 800, icon = "panorama/images/items/ethereal_blade_png.vtex_c" },
		vessel = { menu = "Spirit Vessel", names = { "item_spirit_vessel" }, target = "enemy", range = 950, icon = "panorama/images/items/spirit_vessel_png.vtex_c" },
		urn = { menu = "Urn of Shadows", names = { "item_urn_of_shadows" }, target = "enemy", range = 950, icon = "panorama/images/items/urn_of_shadows_png.vtex_c" },
		veil = { menu = "Veil of Discord", names = { "item_veil_of_discord" }, target = "none", range = 900, icon = "panorama/images/items/veil_of_discord_png.vtex_c" },
		shiva = { menu = "Shiva's Guard", names = { "item_shivas_guard" }, target = "none", range = 800, icon = "panorama/images/items/shivas_guard_png.vtex_c" },
		eul = { menu = "Eul's Scepter", names = { "item_cyclone" }, target = "enemy", range = 575, icon = "panorama/images/items/cyclone_png.vtex_c" },
		wind_waker = { menu = "Wind Waker", names = { "item_wind_waker" }, target = "enemy", range = 575, icon = "panorama/images/items/wind_waker_png.vtex_c" },
		blood_grenade = { menu = "Blood Grenade", names = { "item_blood_grenade" }, target = "point", range = 900, aoe = 200, icon = "panorama/images/items/blood_grenade_png.vtex_c" },
		-- Saves / Auras
		greaves = { menu = "Guardian Greaves", names = { "item_guardian_greaves" }, target = "none", range = 1200, icon = "panorama/images/items/guardian_greaves_png.vtex_c" },
		mekansm = { menu = "Mekansm", names = { "item_mekansm" }, target = "none", range = 1200, icon = "panorama/images/items/mekansm_png.vtex_c" },
		bearing = { menu = "Boots of Bearing", names = { "item_boots_of_bearing" }, target = "none", range = 1200, icon = "panorama/images/items/boots_of_bearing_png.vtex_c" },
		drums = { menu = "Drum of Endurance", names = { "item_ancient_janggo" }, target = "none", range = 1200, icon = "panorama/images/items/ancient_janggo_png.vtex_c" },
		pipe = { menu = "Pipe of Insight", names = { "item_pipe" }, target = "none", range = 1200, icon = "panorama/images/items/pipe_png.vtex_c" },
		crimson = { menu = "Crimson Guard", names = { "item_crimson_guard" }, target = "none", range = 1200, icon = "panorama/images/items/crimson_guard_png.vtex_c" },
		solar = { menu = "Solar Crest", names = { "item_solar_crest" }, target = "ally", range = 1000, icon = "panorama/images/items/solar_crest_png.vtex_c" },
		pavise = { menu = "Pavise", names = { "item_pavise" }, target = "ally", range = 1000, icon = "panorama/images/items/pavise_png.vtex_c" },
		glimmer = { menu = "Glimmer Cape", names = { "item_glimmer_cape" }, target = "ally", range = 600, icon = "panorama/images/items/glimmer_cape_png.vtex_c" },
		lotus = { menu = "Lotus Orb", names = { "item_lotus_orb" }, target = "ally", range = 900, icon = "panorama/images/items/lotus_orb_png.vtex_c" },
		force_staff = { menu = "Force Staff", names = { "item_force_staff" }, target = "ally", range = 550, icon = "panorama/images/items/force_staff_png.vtex_c" },
		holy_locket = { menu = "Holy Locket", names = { "item_holy_locket" }, target = "ally", range = 600, icon = "panorama/images/items/holy_locket_png.vtex_c" },
		arcane_boots = { menu = "Arcane Boots", names = { "item_arcane_boots" }, target = "none", range = 1200, icon = "panorama/images/items/arcane_boots_png.vtex_c" },
		ghost = { menu = "Ghost Scepter", names = { "item_ghost" }, target = "none", range = 0, icon = "panorama/images/items/ghost_png.vtex_c" },
		bkb = { menu = "Black King Bar", names = { "item_black_king_bar" }, target = "none", range = 0, icon = "panorama/images/items/black_king_bar_png.vtex_c" },
		-- Neutrals
		jidi_pollen_bag = { menu = "Jidi Pollen Bag", names = { "item_jidi_pollen_bag" }, target = "none", range = 850, neutral = true, icon = "panorama/images/items/jidi_pollen_bag_png.vtex_c" },
		crippling_crossbow = { menu = "Crippling Crossbow", names = { "item_crippling_crossbow" }, target = "enemy", range = 700, neutral = true, icon = "panorama/images/items/crippling_crossbow_png.vtex_c" },
		brick = { menu = "Brick", names = { "item_brick" }, target = "enemy", range = 600, neutral = true, icon = "panorama/images/items/brick_png.vtex_c" },
		heavy_blade = { menu = "Heavy Blade", names = { "item_heavy_blade" }, target = "point", range = 700, aoe = 200, neutral = true, icon = "panorama/images/items/heavy_blade_png.vtex_c" },
		demonicon = { menu = "Book of the Dead", names = { "item_demonicon" }, target = "none", range = 900, neutral = true, icon = "panorama/images/items/demonicon_png.vtex_c" },
		minotaur_horn = { menu = "Minotaur Horn", names = { "item_minotaur_horn" }, target = "none", range = 0, neutral = true, icon = "panorama/images/items/minotaur_horn_png.vtex_c" },
		ash_legion_shield = { menu = "Ash Legion Shield", names = { "item_ash_legion_shield" }, target = "none", range = 0, neutral = true, icon = "panorama/images/items/ash_legion_shield_png.vtex_c" },
		seeds_of_serenity = { menu = "Seeds of Serenity", names = { "item_seeds_of_serenity" }, target = "point", range = 350, neutral = true, icon = "panorama/images/items/seeds_of_serenity_png.vtex_c" },
		polliwog_charm = { menu = "Polliwog Charm", names = { "item_polliwog_charm" }, target = "self", range = 1000, neutral = true, icon = "panorama/images/items/polliwog_charm_png.vtex_c" },
		mana_draught = { menu = "Mana Draught", names = { "item_mana_draught" }, target = "none", range = 0, neutral = true, icon = "panorama/images/items/mana_draught_png.vtex_c" },
	},

	OFF_ORDER = { "hex", "gleipnir", "atos", "bloodthorn", "orchid", "nullifier", "diffusal", "disperser", "halberd", "ethereal", "vessel", "urn", "veil", "shiva", "eul", "wind_waker", "blood_grenade" },
	SUP_ORDER = { "greaves", "mekansm", "bearing", "drums", "pipe", "crimson", "solar", "pavise", "glimmer", "lotus", "force_staff", "holy_locket", "arcane_boots", "ghost", "bkb" },
	LINK_ORDER = { "force_staff", "atos", "eul", "wind_waker", "nullifier", "diffusal", "disperser", "halberd", "orchid", "bloodthorn", "ethereal", "hex" },
	NEU_OFF_ORDER = { "jidi_pollen_bag", "crippling_crossbow", "brick", "heavy_blade", "demonicon" },
	NEU_DEF_ORDER = { "minotaur_horn", "ash_legion_shield", "seeds_of_serenity", "polliwog_charm", "mana_draught" },

	INSTANT_SELF = {
		greaves = true, mekansm = true, bearing = true, drums = true, pipe = true, crimson = true,
		arcane_boots = true, ghost = true, bkb = true, shiva = true, veil = true,
		jidi_pollen_bag = true, demonicon = true, minotaur_horn = true, ash_legion_shield = true, mana_draught = true,
	},
	NO_KS_MODS = {
		modifier_dazzle_shallow_grave = true, modifier_oracle_false_promise_timer = true,
		modifier_abaddon_borrowed_time = true, modifier_skeleton_king_reincarnation_scepter_active = true,
		modifier_troll_warlord_battle_trance = true, modifier_nyx_assassin_spiked_carapace = true,
		modifier_winter_wyvern_cold_embrace = true, modifier_item_aeon_disk_buff = true,
	},
	PURGE_DEBUFFS = {
		modifier_orchid_malevolence_debuff = true, modifier_bloodthorn_debuff = true,
		modifier_rod_of_atos_debuff = true, modifier_gungir_debuff = true,
		modifier_item_dustofappearance = true, modifier_item_urn_damage = true,
		modifier_item_spirit_vessel_damage = true, modifier_skywrath_ancient_seal = true,
		modifier_frostbite = true, modifier_ember_spirit_searing_chains = true,
		modifier_crystal_maiden_frostbite = true, modifier_silencer_last_word = true,
		modifier_bounty_hunter_track = true, modifier_slardar_amplify_damage = true,
	},
	DOT_MODS = {
		modifier_item_urn_damage = 35, modifier_item_spirit_vessel_damage = 55,
		modifier_huskar_burning_spear_debuff = 30, modifier_venomancer_poison_sting = 24,
		modifier_venomancer_venomous_gale = 50, modifier_viper_poison_attack_slow = 28,
		modifier_queenofpain_shadow_strike = 55, modifier_doom_bringer_doom = 65,
		modifier_ice_blast = 25, modifier_ogre_magi_ignite = 40,
		modifier_jakiro_dual_breath_burn = 40, modifier_batrider_firefly = 50,
	},
	BACKDOOR_MODS = {
		modifier_backdoor_protection = true,
		modifier_backdoor_protection_active = true,
		modifier_backdoor_protection_in_base = true,
	},
	UNIT_MODES = {
		FOLLOW = "follow",
		PUSH_NEAR = "push_near",
		PUSH_MAX = "push_max",
		STACK = "stack",
		FARM = "farm",
	},
}

K.ITEM_BY_MENU = {}
K.HUD_ITEM_MAP = {}
for id, def in pairs(K.ITEMS) do K.ITEM_BY_MENU[def.menu] = id end
for _, id in ipairs(K.OFF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_ITEM_MAP[nm] = { id = id, kind = "off" } end
end
for _, id in ipairs(K.SUP_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_ITEM_MAP[nm] = { id = id, kind = "sup" } end
end
for _, id in ipairs(K.NEU_OFF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_ITEM_MAP[nm] = { id = id, kind = "neu_off" } end
end
for _, id in ipairs(K.NEU_DEF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_ITEM_MAP[nm] = { id = id, kind = "neu_def" } end
end
K.PERSUADE_BY_UNIT = {}
for idx, rec in ipairs(K.PERSUADE_LIST) do K.PERSUADE_BY_UNIT[rec.unit] = { rec = rec, rank = idx } end

-- ============================================================================
-- Menu Setup (3 Clean Tabs)
-- ============================================================================
local ui = {}

do
	local tab = UI.Create("Heroes", "Hero List", "Chen Pro")
	tab:Image(K.HERO_ICON)

	-- 1. Main Settings
	local p_main = tab:Create("cp_page_main")
	local g_core = p_main:Create("cp_grp_core", Enum.GroupSide.Left)
	local g_items = p_main:Create("cp_grp_items", Enum.GroupSide.Right)
	local g_upd = p_main:Create("cp_grp_upd", Enum.GroupSide.Right)

	ui.enable = g_core:Switch("cp_enable", true, "\u{f011}")
	ui.enable:ToolTip("cp_enable_tip")
	local gg_core = ui.enable:Gear("cp_gear_core")
	ui.debug = gg_core:Switch("cp_debug", false, "\u{f188}")
	ui.debug:ToolTip("cp_debug_tip")
	ui.manual_pause = gg_core:Slider("cp_manual_pause", 0.0, 3.0, 0.6, "%.1f s")
	ui.manual_pause:ToolTip("cp_manual_pause_tip")
	ui.protect_scepter = gg_core:Switch("cp_protect_scepter", true, K.SPELLS.hand_of_god.icon)
	ui.protect_scepter:ToolTip("cp_protect_scepter_tip")

	ui.combo_key = g_core:Bind("cp_combo_key", Enum.ButtonCode.KEY_MOUSE5, "\u{f11c}")
	ui.combo_key:ToolTip("cp_combo_key_tip")
	ui.harass_key = g_core:Bind("cp_harass_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.penitence.icon)
	ui.harass_key:ToolTip("cp_harass_key_tip")
	ui.penitence_first = g_core:Switch("cp_penitence_first", true, K.SPELLS.penitence.icon)
	ui.penitence_first:ToolTip("cp_penitence_first_tip")
	ui.df_combo = g_core:Switch("cp_df_combo", true, K.SPELLS.divine_favor.icon)
	ui.df_combo:ToolTip("cp_df_combo_tip")
	ui.zealot_res = g_core:Switch("cp_zealot_res", true, K.SPELLS.zealot.icon)
	ui.zealot_res:ToolTip("cp_zealot_res_tip")
	ui.martyrdom = g_core:Switch("cp_martyrdom", true, K.SPELLS.martyrdom.icon)
	ui.martyrdom:ToolTip("cp_martyrdom_tip")
	ui.hitrun = g_core:Switch("cp_hitrun", true, "\u{f70c}")
	ui.hitrun:ToolTip("cp_hitrun_tip")
	ui.keep_dist = g_core:Slider("cp_keep_dist", 0, 100, 70, "%d%%")
	ui.keep_dist:ToolTip("cp_keep_dist_tip")
	ui.target_rad = g_core:Slider("cp_target_rad", 500, 2000, 1300, "%d")
	ui.target_rad:ToolTip("cp_target_rad_tip")
	ui.move_mode = g_core:Combo("cp_move_mode", { "cp_move_target", "cp_move_cursor", "cp_move_none" }, 0)
	ui.move_mode:ToolTip("cp_move_mode_tip")

	ui.items_on = g_items:Switch("cp_items_on", true, "\u{f1de}")
	ui.items_on:ToolTip("cp_items_on_tip")
	local off_l = {}
	for _, id in ipairs(K.OFF_ORDER) do
		local d = K.ITEMS[id]
		off_l[#off_l + 1] = { d.menu, d.icon, id ~= "eul" and id ~= "wind_waker" and id ~= "ethereal" }
	end
	ui.off_items = g_items:MultiSelect("cp_off_items", off_l, false)
	ui.off_items:ToolTip("cp_off_items_tip")
	ui.off_items:DragAllowed(true)

	local sup_l = {}
	for _, id in ipairs(K.SUP_ORDER) do
		local d = K.ITEMS[id]
		sup_l[#sup_l + 1] = { d.menu, d.icon, id ~= "bkb" and id ~= "ghost" }
	end
	ui.sup_items = g_items:MultiSelect("cp_sup_items", sup_l, false)
	ui.sup_items:ToolTip("cp_sup_items_tip")
	ui.sup_items:DragAllowed(true)

	local lnk_l = {}
	for _, id in ipairs(K.LINK_ORDER) do
		local d = K.ITEMS[id]
		lnk_l[#lnk_l + 1] = { d.menu, d.icon, id ~= "hex" }
	end
	ui.linken_items = g_items:MultiSelect("cp_linken_items", lnk_l, false)
	ui.linken_items:ToolTip("cp_linken_items_tip")
	ui.linken_items:DragAllowed(true)

	local no_l = {}
	for _, id in ipairs(K.NEU_OFF_ORDER) do
		local d = K.ITEMS[id]
		no_l[#no_l + 1] = { d.menu, d.icon, true }
	end
	ui.neu_off = g_items:MultiSelect("cp_neu_off", no_l, false)
	ui.neu_off:DragAllowed(true)

	local nd_l = {}
	for _, id in ipairs(K.NEU_DEF_ORDER) do
		local d = K.ITEMS[id]
		nd_l[#nd_l + 1] = { d.menu, d.icon, true }
	end
	ui.neu_def = g_items:MultiSelect("cp_neu_def", nd_l, false)
	ui.neu_def:DragAllowed(true)

	ui.wand_auto = g_items:Switch("cp_wand_auto", true, "panorama/images/items/magic_wand_png.vtex_c")
	ui.wand_hp = g_items:Slider("cp_wand_hp", 5, 55, 28, "%d%%")

	-- Auto Update
	ui.upd_mode = g_upd:Combo("cp_upd_mode", { "cp_upd_ask", "cp_upd_auto", "cp_upd_off" }, 0)
	ui.upd_mode:ToolTip("cp_upd_mode_tip")
	ui.upd_status = g_upd:Label("cp_upd_status", "\u{f05a}")
	ui.upd_check = g_upd:Button("cp_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("cp_upd_check_tip")
	ui.upd_notes = g_upd:Button("cp_upd_notes", function() end)
	ui.upd_notes:Icon("\u{f15c}")
	ui.upd_notes:ToolTip("cp_upd_notes_tip")
	ui.upd_reload = g_upd:Button("cp_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("cp_upd_reload_tip")
	ui.upd_reload:Visible(false)

	-- 2. Saves & Auto
	local p_saves = tab:Create("cp_page_saves")
	local g_hog = p_saves:Create("cp_grp_hog", Enum.GroupSide.Left)
	local g_auto = p_saves:Create("cp_grp_auto", Enum.GroupSide.Right)

	ui.hog_on = g_hog:Switch("cp_hog_on", true, K.SPELLS.hand_of_god.icon)
	ui.hog_on:ToolTip("cp_hog_on_tip")
	ui.hog_ally_hp = g_hog:Slider("cp_hog_ally_hp", 10, 65, 28, "%d%%")
	ui.hog_self_hp = g_hog:Slider("cp_hog_self_hp", 10, 65, 26, "%d%%")
	ui.hog_proj = g_hog:Switch("cp_hog_proj", true, "\u{f0e7}")
	ui.hog_proj:ToolTip("cp_hog_proj_tip")
	ui.hog_min_allies = g_hog:Slider("cp_hog_min_allies", 2, 5, 3, "%d")
	ui.hog_purge = g_hog:Switch("cp_hog_purge", true, "\u{f021}")
	ui.hog_purge:ToolTip("cp_hog_purge_tip")
	ui.hog_mek_first = g_hog:Switch("cp_hog_mek_first", true, "panorama/images/items/guardian_greaves_png.vtex_c")
	ui.hog_mek_first:ToolTip("cp_hog_mek_first_tip")

	ui.df_auto = g_hog:Switch("cp_df_auto", true, K.SPELLS.divine_favor.icon)
	ui.df_auto:ToolTip("cp_df_auto_tip")
	ui.df_hp = g_hog:Slider("cp_df_hp", 20, 90, 62, "%d%%")
	ui.sup_allies = g_hog:Switch("cp_sup_allies", true, "\u{f3ed}")
	ui.sup_heal_hp = g_hog:Slider("cp_sup_heal_hp", 25, 90, 68, "%d%%")
	ui.sup_save_hp = g_hog:Slider("cp_sup_save_hp", 20, 85, 58, "%d%%")
	ui.sup_aoe_min = g_hog:Slider("cp_sup_aoe_min", 1, 5, 2, "%d")

	ui.int_on = g_auto:Switch("cp_int_on", true, "\u{f05e}")
	ui.int_on:ToolTip("cp_int_on_tip")
	ui.int_tp = g_auto:Switch("cp_int_tp", true, "\u{f3c5}")
	ui.int_chan = g_auto:Switch("cp_int_chan", true, "\u{f0e7}")
	ui.int_tools = g_auto:MultiSelect("cp_int_tools", {
		{ "Centaur War Stomp", "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", true },
		{ "Dark Troll Ensnare", "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ "Wildwing Hurricane", "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c", true },
		{ "Frog Stun", "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", true },
		{ "Ogre Smash", "panorama/images/spellicons/ogre_bruiser_ogre_smash_png.vtex_c", true },
		{ K.ITEMS.hex.menu, K.ITEMS.hex.icon, true },
		{ K.ITEMS.eul.menu, K.ITEMS.eul.icon, true },
	}, true)
	ui.int_tools:DragAllowed(true)

	ui.ks_on = g_auto:Switch("cp_ks_on", true, "\u{f54c}")
	ui.ks_on:ToolTip("cp_ks_on_tip")
	ui.ks_tools = g_auto:MultiSelect("cp_ks_tools", {
		{ K.SPELLS.penitence.menu, K.SPELLS.penitence.icon, true },
		{ "Harpy Chain Lightning", "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", true },
		{ "Satyr Shockwave", "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ "Black Dragon Fireball", "panorama/images/spellicons/black_dragon_fireball_png.vtex_c", true },
		{ "Warpine Seed Shot", "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c", true },
		{ K.ITEMS.shiva.menu, K.ITEMS.shiva.icon, true },
		{ K.ITEMS.ethereal.menu, K.ITEMS.ethereal.icon, false },
	}, true)
	ui.ks_tools:DragAllowed(true)

	-- 3. Additional Settings (Unit Control + Interactive Panel)
	local p_extra = tab:Create("cp_page_extra")
	local g_units = p_extra:Create("cp_grp_units", Enum.GroupSide.Left)
	local g_panel = p_extra:Create("cp_grp_panel", Enum.GroupSide.Right)

	ui.uc_types = g_units:MultiSelect("cp_uc_types", {
		{ "Persuaded", K.SPELLS.persuasion.icon, true },
		{ "Zealot", K.SPELLS.zealot.icon, true },
		{ "Summons", "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c", true },
		{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", false },
	}, true)
	ui.uc_types:ToolTip("cp_uc_types_tip")

	ui.uc_push_toggle = g_units:Bind("cp_uc_push_toggle", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
	ui.uc_push_toggle:ToolTip("cp_uc_push_toggle_tip")
	ui.uc_push_mode = g_units:Combo("cp_uc_push_mode", { "cp_uc_push_near", "cp_uc_push_max" }, 0)
	ui.uc_push_flee_hp = g_units:Slider("cp_uc_push_flee_hp", 0, 50, 18, "%d%%")

	ui.uc_stack_on = g_units:Switch("cp_uc_stack_on", false, "\u{f017}")
	ui.uc_stack_on:ToolTip("cp_uc_stack_on_tip")
	ui.uc_stack_key = g_units:Bind("cp_uc_stack_key", Enum.ButtonCode.KEY_NONE, "\u{f017}")
	ui.uc_stack_sec = g_units:Slider("cp_uc_stack_sec", 51.0, 55.5, 53.2, "%.1f s")

	ui.uc_farm_on = g_units:Switch("cp_uc_farm_on", false, "\u{f1bb}")
	ui.uc_farm_on:ToolTip("cp_uc_farm_on_tip")
	ui.uc_farm_key = g_units:Bind("cp_uc_farm_key", Enum.ButtonCode.KEY_NONE, "\u{f1bb}")
	ui.uc_farm_hp = g_units:Slider("cp_uc_farm_hp", 10, 55, 25, "%d%%")
	ui.uc_farm_spells = g_units:Switch("cp_uc_farm_spells", true, "\u{f0d0}")

	ui.uc_chain_cc = g_units:Switch("cp_uc_chain_cc", true, "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c")
	ui.uc_chain_cc:ToolTip("cp_uc_chain_cc_tip")
	ui.uc_chain_gap = g_units:Slider("cp_uc_chain_gap", 0.00, 0.45, 0.12, "%.2f s")
	ui.uc_buffs = g_units:Switch("cp_uc_buffs", true, "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c")
	ui.uc_buffs:ToolTip("cp_uc_buffs_tip")
	ui.uc_harpy = g_units:Switch("cp_uc_harpy", true, "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c")
	ui.uc_harpy:ToolTip("cp_uc_harpy_tip")
	ui.uc_hurricane = g_units:Switch("cp_uc_hurricane", true, "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c")
	ui.uc_bodyblock = g_units:Switch("cp_uc_bodyblock", true, "\u{f70c}")
	ui.uc_idle_follow = g_units:Switch("cp_uc_idle_follow", false, "\u{f0c0}")

	ui.uc_pers_auto = g_units:Switch("cp_uc_pers_auto", false, K.SPELLS.persuasion.icon)
	ui.uc_pers_auto:ToolTip("cp_uc_pers_auto_tip")
	ui.uc_pers_key = g_units:Bind("cp_uc_pers_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.persuasion.icon)
	ui.uc_pers_mode = g_units:Combo("cp_uc_pers_mode", { "cp_uc_pers_off", "cp_uc_pers_prio", "cp_uc_pers_fill" }, 1)
	local pl_items = {}
	for _, rec in ipairs(K.PERSUADE_LIST) do
		pl_items[#pl_items + 1] = { rec.menu, rec.icon, rec.on }
	end
	ui.uc_pers_list = g_units:MultiSelect("cp_uc_pers_list", pl_items, true)
	ui.uc_pers_list:DragAllowed(true)
	ui.uc_recall = g_units:Switch("cp_uc_recall", false, "\u{f3ed}")
	ui.uc_recall:ToolTip("cp_uc_recall_tip")
	ui.uc_recall_hp = g_units:Slider("cp_uc_recall_hp", 10, 55, 22, "%d%%")

	ui.panel_on = g_panel:Switch("cp_panel_on", true, "\u{f009}")
	ui.panel_on:ToolTip("cp_panel_on_tip")
	ui.panel_lock = g_panel:Switch("cp_panel_lock", false, "\u{f023}")
	ui.panel_compact = g_panel:Switch("cp_panel_compact", false, "\u{f066}")
	ui.vis_on = g_panel:Switch("cp_vis_on", true, "\u{f06e}")
	ui.vis_camps = g_panel:Switch("cp_vis_camps", true, "\u{f017}")
	ui.vis_ranges = g_panel:Switch("cp_vis_ranges", true, "\u{f1ce}")
	ui.vis_killable = g_panel:Switch("cp_vis_killable", true, "\u{f54c}")
	ui.vis_target = g_panel:Switch("cp_vis_target", true, "\u{f05b}")
	ui.vis_hog = g_panel:Switch("cp_vis_hog", true, K.SPELLS.hand_of_god.icon)
	ui.inv_badges = g_panel:Switch("cp_inv_badges", true, "\u{f245}")
end

-- ============================================================================
-- State & Core Entity Helpers
-- ============================================================================
local state = {
	my_hero = nil,
	my_player = nil,
	my_player_id = -1,
	my_team = -1,
	enemies = {},
	allies = {},
	incoming_projs = {},
	locked_target = nil,
	preview_target = nil,
	was_combo = false,
	last_game_t = 0,
	last_manual_t = 0,
	pending_cast = nil,
	pending_linken = nil,
	item_cd = {},
	last_move_t = 0,
	last_move_pos = nil,
	last_atk_t = 0,
	last_atk_launch_t = 0,
	last_atk_tgt = nil,
	-- Unit control & order dedup keyed by Entity Index
	units = {},
	units_at = -1,
	unit_modes = {},       -- [unit_idx] = "follow"|"push_near"|"push_max"|"stack"|"farm"
	unit_ord_cd = {},      -- [unit_idx] = next_time
	unit_last_ord = {},    -- [unit_idx] = { ord, tgt_idx, pos, at }
	unit_spell_cd = {},    -- [ab_idx] = next_time
	unit_camp = {},        -- [unit_idx] = camp_id
	unit_lane = {},        -- [unit_idx] = "top"|"mid"|"bot"
	vec_pending = {},      -- [unit_idx] = { creep, ab, target, pos, send_at, expire_at }
	cc_flight = {},        -- [enemy_idx] = { cc_end, expire_at }
	camps = {},
	camps_loaded = false,
	camp_empty_min = {},   -- [camp_id] = dota_minute cleared
	stack_aggro_min = {},  -- [unit_idx] = dota_minute
	stack_pull_min = {},   -- [unit_idx] = dota_minute
	global_mode = nil,     -- nil | "push_near" | "push_max" | "stack" | "farm"
	-- Key edge trackers
	prev_push_key = false,
	prev_stack_key = false,
	prev_farm_key = false,
	-- Timers
	last_hog_t = 0,
	hog_alert = nil,
	last_df_t = 0,
	last_sup_t = 0,
	last_wand_t = 0,
	last_pers_t = 0,
	last_zealot_t = 0,
	pers_cd = {},
	killable = {},
	killable_at = -1,
	builtin_widget = nil,
	builtin_conflict = false,
	builtin_checked = -1,
	-- Interactive Panel drag state
	pnl_x = nil,
	pnl_y = nil,
	pnl_drag = false,
	pnl_dx = 0,
	pnl_dy = 0,
	pnl_hits = {},
	badge_hits = {},
	-- Updater state
	upd = { st = "idle", latest = nil, ref = nil, notes = "", card_open = false, card_mode = "info", need_reload = false, checked_at = -999, busy = false, err = nil, btns = {}, scroll = 0 },
}

local H = {}
local R = {}
local U = {}

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.now()
	return (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or os.clock()
end

function H.dota_time()
	if GameRules and type(GameRules.GetDOTATime) == "function" then
		return GameRules.GetDOTATime(false, true) or 0
	end
	return H.now()
end

function H.ping()
	local n = (NetChannel and type(NetChannel.GetAvgLatency) == "function") and (NetChannel.GetAvgLatency(0) or 0.04) or 0.04
	return H.clamp(n, 0.01, 0.25)
end

function H.dbg(msg)
	if ui.debug and ui.debug:Get() then
		print("[ChenPro2] " .. tostring(msg))
	end
end

function H.idx(ent)
	if not ent or not Entity.IsEntity(ent) then return -1 end
	return Entity.GetIndex(ent) or -1
end

function H.same(a, b)
	return a ~= nil and b ~= nil and Entity.IsEntity(a) and Entity.IsEntity(b) and (Entity.GetIndex(a) == Entity.GetIndex(b))
end

function H.is_valid_npc(u)
	return u ~= nil and Entity.IsNPC(u) and Entity.IsAlive(u)
end

function H.dist2d(a, b)
	if not a or not b then return 1e9 end
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.norm2d(x, y)
	local l = math.sqrt(x * x + y * y)
	if l < 0.001 then return 1, 0, 0 end
	return x / l, y / l, l
end

function H.copy_vec(v)
	return v and Vector(v.x, v.y, v.z) or nil
end

function H.extend2d(from_p, to_p, dist)
	local dx, dy, l = H.norm2d(to_p.x - from_p.x, to_p.y - from_p.y)
	if l < 0.001 then return H.copy_vec(from_p) end
	return Vector(from_p.x + dx * dist, from_p.y + dy * dist, to_p.z or from_p.z or 128)
end

function H.hp_pct(u)
	if not H.is_valid_npc(u) then return 0 end
	local mx = Entity.GetMaxHealth(u) or 1
	return (Entity.GetHealth(u) or 0) * 100.0 / math.max(1, mx)
end

function H.mp_pct(u)
	if not H.is_valid_npc(u) then return 0 end
	local mx = NPC.GetMaxMana(u) or 1
	return (NPC.GetMana(u) or 0) * 100.0 / math.max(1, mx)
end

function H.queue_len()
	if Player and type(Player.GetOrderQueueLength) == "function" then
		return Player.GetOrderQueueLength() or 0
	end
	return 0
end

function H.is_disabled(u, allow_out)
	if not H.is_valid_npc(u) then return true end
	local ms = Enum.ModifierState
	if NPC.IsStunned(u) or NPC.HasState(u, ms.MODIFIER_STATE_HEXED) or NPC.HasState(u, ms.MODIFIER_STATE_NIGHTMARED) then
		return true
	end
	if (ms.MODIFIER_STATE_TAUNTED and NPC.HasState(u, ms.MODIFIER_STATE_TAUNTED))
		or (ms.MODIFIER_STATE_FEARED and NPC.HasState(u, ms.MODIFIER_STATE_FEARED))
		or (ms.MODIFIER_STATE_COMMAND_RESTRICTED and NPC.HasState(u, ms.MODIFIER_STATE_COMMAND_RESTRICTED)) then
		return true
	end
	if (not allow_out) and NPC.HasState(u, ms.MODIFIER_STATE_OUT_OF_GAME) then return true end
	return false
end

function H.is_stealth(me)
	if not H.is_valid_npc(me) then return false end
	if not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE) then return false end
	return not NPC.HasModifier(me, "modifier_item_dustofappearance")
		and not NPC.HasModifier(me, "modifier_truesight")
		and not NPC.HasModifier(me, "modifier_gem_active")
end

function H.is_hog_channel(me)
	if not H.is_valid_npc(me) then return false end
	local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
	if hog and Entity.IsAbility(hog) and Ability.IsChannelling and Ability.IsChannelling(hog) then
		return true
	end
	return NPC.HasModifier(me, "modifier_chen_hand_of_god_channel")
end

function H.fountain_pos(team)
	return (team == Enum.TeamNum.TEAM_DIRE) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RAD
end

function H.enemy_fountain_pos(team)
	return (team == Enum.TeamNum.TEAM_DIRE) and K.FOUNTAIN_RAD or K.FOUNTAIN_DIRE
end

function H.has_shard(me)
	return H.is_valid_npc(me) and (NPC.HasModifier(me, "modifier_item_aghanims_shard") or (NPC.HasShard and NPC.HasShard(me)))
end

function H.has_scepter(me)
	return H.is_valid_npc(me) and (NPC.HasModifier(me, "modifier_item_ultimate_scepter")
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed")
		or (NPC.HasScepter and NPC.HasScepter(me)))
end

function H.has_purge_talent(me)
	if not H.is_valid_npc(me) then return false end
	for i = 0, 24 do
		local ab = NPC.GetAbilityByIndex(me, i)
		if ab and (Ability.GetLevel(ab) or 0) > 0 then
			local nm = Ability.GetName(ab) or ""
			if nm:find("special_bonus_unique_chen_", 1, true) and (nm:find("purge", 1, true) or nm:find("strong_dispel", 1, true)) then
				return true
			end
		end
	end
	return false
end

-- Patch 7.42a Zealot Spell Amp: 5% + 2% * level (+12% talent check)
function H.zealot_spell_amp(me)
	if not H.is_valid_npc(me) then return 0.05 end
	local lvl = (NPC.GetCurrentLevel and NPC.GetCurrentLevel(me)) or 1
	local amp = 0.05 + 0.02 * lvl
	for i = 0, 24 do
		local ab = NPC.GetAbilityByIndex(me, i)
		if ab and (Ability.GetLevel(ab) or 0) > 0 then
			local nm = Ability.GetName(ab) or ""
			if nm:find("special_bonus_unique_chen_", 1, true) and nm:find("damage", 1, true) then
				amp = amp + 0.12
				break
			end
		end
	end
	return amp
end

-- Patch 7.42a Persuasion limits: Shard unlocks 1/2/3 ancients by HoG level
function H.persuade_limits(me)
	local p = NPC.GetAbility(me, K.SPELLS.persuasion.ability)
	if not p or (Ability.GetLevel(p) or 0) <= 0 then return 0, 0, 0 end
	local plvl = Ability.GetLevel(p)
	local max_units = math.min(4, plvl)
	local lvl_req = (Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(p, "level_req")) or 0
	if lvl_req <= 0 then
		lvl_req = ({ 4, 5, 6, 6 })[plvl] or 6
	end
	local max_anc = 0
	if H.has_shard(me) then
		local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
		max_anc = (hog and Ability.GetLevel(hog)) or 0
	end
	return max_units, lvl_req, max_anc
end

-- Patch 7.42a Penitence Pure Damage (60/120/180/240)
function H.penitence_damage(me)
	local p = NPC.GetAbility(me, K.SPELLS.penitence.ability)
	if not p or (Ability.GetLevel(p) or 0) <= 0 then return 0 end
	local dmg = (Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(p, "damage")) or 0
	if dmg <= 0 then
		dmg = K.PENITENCE_DMG[Ability.GetLevel(p)] or 60
	end
	local amp = (NPC.GetSpellAmplification and NPC.GetSpellAmplification(me)) or 0
	return dmg * (1.0 + amp)
end

function H.mitigate(target, raw, kind)
	if not H.is_valid_npc(target) or raw <= 0 then return 0 end
	if kind == "pure" then return raw end
	if kind == "magic" then
		local mr = (NPC.GetMagicalArmorValue and NPC.GetMagicalArmorValue(target)) or 0.25
		return raw * math.max(0, 1.0 - mr)
	end
	local ar = (NPC.GetPhysicalArmorValue and NPC.GetPhysicalArmorValue(target)) or 0
	local red = (0.06 * ar) / (1.0 + 0.06 * math.abs(ar))
	return raw * math.max(0.05, 1.0 - red)
end

function H.has_mod_set(u, set)
	if not H.is_valid_npc(u) then return false end
	local mods = NPC.GetModifiers(u)
	if not mods then return false end
	for i = 1, #mods do
		local nm = Modifier.GetName(mods[i])
		if nm and set[nm] then return true end
	end
	return false
end

function H.get_action(me, id)
	if K.SPELLS[id] then
		return NPC.GetAbility(me, K.SPELLS[id].ability), K.SPELLS[id]
	end
	local def = K.ITEMS[id]
	if not def then return nil, nil end
	for i = 1, #def.names do
		local it = NPC.GetItem(me, def.names[i], true)
		if it and Entity.IsAbility(it) and Item.IsItemEnabled(it) then return it, def end
	end
	if def.neutral then
		local neu = NPC.GetItemByIndex(me, 16)
		if neu and Entity.IsAbility(neu) and Item.IsItemEnabled(neu) then
			local nn = Ability.GetName(neu)
			for i = 1, #def.names do
				if nn == def.names[i] then return neu, def end
			end
		end
	end
	return nil, def
end

function H.can_cast(me, id, allow_in_hog)
	if not H.is_valid_npc(me) or H.is_disabled(me, false) then return false, nil, nil end
	if H.is_hog_channel(me) and not allow_in_hog then return false, nil, nil end
	local ent, def = H.get_action(me, id)
	if not ent or not def or not Entity.IsAbility(ent) then return false, nil, def end
	local now = H.now()
	local ab_i = H.idx(ent)
	if (state.item_cd[ab_i] or 0) > now then return false, ent, def end
	if (Ability.GetCooldown(ent) or 0) > 0.05 then return false, ent, def end
	local mana = NPC.GetMana(me) or 0
	if mana < (Ability.GetManaCost(ent) or 0) then return false, ent, def end

	if K.SPELLS[id] then
		if (Ability.GetLevel(ent) or 0) <= 0 or Ability.IsHidden(ent) or not Ability.IsActivated(ent) then return false, ent, def end
		if Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(ent) then return false, ent, def end
		if NPC.IsSilenced(me) then return false, ent, def end
		return true, ent, def
	end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then return false, ent, def end
	if Item.RequiresCharges(ent) and (Item.GetCurrentCharges(ent) or 0) <= 0 then return false, ent, def end
	if Ability.IsCastable and not Ability.IsCastable(ent, mana) then return false, ent, def end
	return true, ent, def
end

function H.cast_range(me, ent, def, id)
	local bonus = (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	local r = (ent and Entity.IsAbility(ent) and Ability.GetCastRange(ent)) or 0
	if r <= 0 then r = (def and def.range) or 0 end
	if def and def.target ~= "none" and r > 0 then return r + bonus end
	return r
end

function H.cast_hero(me, id, tgt, pos, fast)
	local ent, def = H.get_action(me, id)
	if not ent or not def or H.queue_len() >= (fast and 6 or 4) then return false end
	local now = H.now()
	local ef = (fast == true)
	local ab_i = H.idx(ent)
	if def.target == "self" then
		Ability.CastTarget(ent, me, false, false, ef, K.ORDER_ID)
		state.item_cd[ab_i] = now + 0.18
		return true, ent
	elseif def.target == "none" then
		Ability.CastNoTarget(ent, false, false, ef, K.ORDER_ID)
		state.item_cd[ab_i] = now + ((id == "hand_of_god") and 0.65 or 0.18)
		if id == "hand_of_god" then state.last_hog_t = now end
		return true, ent
	elseif def.target == "enemy" or def.target == "ally" or def.target == "unit" then
		if not tgt or not Entity.IsEntity(tgt) then return false end
		Ability.CastTarget(ent, tgt, false, false, ef, K.ORDER_ID)
		state.item_cd[ab_i] = now + ((id == "persuasion") and 0.75 or 0.25)
		if id == "persuasion" then state.last_pers_t = now end
		if id == "divine_favor" then state.last_df_t = now end
		return true, ent
	elseif pos then
		local mp = Entity.GetAbsOrigin(me)
		local cr = H.cast_range(me, ent, def, id)
		local p = H.copy_vec(pos)
		if mp and cr > 0 and H.dist2d(mp, p) > (cr - 15) then
			p = H.extend2d(mp, p, math.max(120, cr - 15))
		end
		Ability.CastPosition(ent, p, false, false, ef, K.ORDER_ID, false)
		state.item_cd[ab_i] = now + 0.20
		return true, ent
	end
	return false
end

function H.begin_pending(me, id, ent, now)
	if K.INSTANT_SELF[id] or not ent or not Entity.IsAbility(ent) then return end
	local cp = (Ability.GetCastPoint and Ability.GetCastPoint(ent)) or 0.20
	state.pending_cast = {
		id = id, ent = ent, cd = Ability.GetCooldown(ent) or 0,
		started = now, until_at = now + math.min(0.60, cp + H.ping() + 0.14),
	}
end

function H.tick_pending(now)
	local pc = state.pending_cast
	if not pc then return false end
	if now >= pc.until_at or not pc.ent or not Entity.IsAbility(pc.ent) then
		state.pending_cast = nil
		return false
	end
	local sec = (Ability.SecondsSinceLastUse and Ability.SecondsSinceLastUse(pc.ent)) or -1
	if (Ability.GetCooldown(pc.ent) or 0) > pc.cd + 0.01 or (sec >= 0 and sec <= 0.25 and (now - pc.started) >= 0.03) then
		state.pending_cast = nil
		return false
	end
	return true
end

-- ============================================================================
-- Trackers (Enemies, Allies, Projectiles, Controlled Units)
-- ============================================================================
function H.update_trackers(me, now)
	state.my_hero = me
	state.my_player = Players.GetLocal()
	state.my_player_id = (state.my_player and Player.GetPlayerID) and (Player.GetPlayerID(state.my_player) or 0) or 0
	state.my_team = Entity.GetTeamNum(me)

	local enemies, allies = {}, {}
	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and Entity.IsNPC(h) and not Entity.IsDormant(h) then
			local hi = H.idx(h)
			local alive = Entity.IsAlive(h)
			local pos = alive and Entity.GetAbsOrigin(h) or nil
			local same_t = (Entity.GetTeamNum(h) == state.my_team)
			if same_t and not NPC.IsIllusion(h) then
				local dot = 0
				local mods = alive and NPC.GetModifiers(h) or nil
				if mods then
					for mi = 1, #mods do
						local mn = Modifier.GetName(mods[mi])
						if mn and K.DOT_MODS[mn] then dot = dot + K.DOT_MODS[mn] end
					end
				end
				allies[hi] = {
					u = h, idx = hi, alive = alive, pos = pos,
					hp = alive and Entity.GetHealth(h) or 0,
					max_hp = alive and Entity.GetMaxHealth(h) or 1,
					hp_pct = alive and H.hp_pct(h) or 0,
					dot = dot,
					stunned = alive and NPC.IsStunned(h),
					silenced = alive and NPC.IsSilenced(h),
					rooted = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ROOTED),
					invuln = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE),
					ice_blast = alive and NPC.HasModifier(h, "modifier_ice_blast"),
					grave = alive and (NPC.HasModifier(h, "modifier_dazzle_shallow_grave") or NPC.HasModifier(h, "modifier_oracle_false_promise_timer")),
					has_df = alive and NPC.HasModifier(h, "modifier_chen_divine_favor"),
					has_glimmer = alive and NPC.HasModifier(h, "modifier_item_glimmer_cape_fade"),
					has_lotus = alive and NPC.HasModifier(h, "modifier_item_lotus_orb_active"),
					has_solar = alive and NPC.HasModifier(h, "modifier_item_solar_crest_armor_addition"),
					has_pavise = alive and NPC.HasModifier(h, "modifier_item_pavise_shield"),
					has_purge = alive and H.has_mod_set(h, K.PURGE_DEBUFFS),
				}
			elseif not same_t then
				local prev = state.enemies[hi]
				local vx, vy = 0, 0
				if prev and prev.pos and pos and (now - prev.seen_at) > 0.01 and (now - prev.seen_at) < 0.5 then
					local dt = now - prev.seen_at
					vx = (pos.x - prev.pos.x) / dt
					vy = (pos.y - prev.pos.y) / dt
				end
				enemies[hi] = {
					u = h, idx = hi, alive = alive, pos = pos, vx = vx, vy = vy, seen_at = now,
					is_ill = NPC.IsIllusion(h),
					hp = alive and Entity.GetHealth(h) or 0,
					immune = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE),
					invuln = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE),
					out = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME),
					stunned = alive and NPC.IsStunned(h),
					rooted = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ROOTED),
					linken = alive and (NPC.IsLinkensProtected(h) or NPC.HasModifier(h, "modifier_item_sphere_target")),
					lotus = alive and NPC.HasModifier(h, "modifier_item_lotus_orb_active"),
					tp = alive and NPC.HasModifier(h, "modifier_teleporting"),
					chan = alive and NPC.IsChannellingAbility(h) and not NPC.HasModifier(h, "modifier_teleporting"),
					cyclone = alive and (NPC.HasModifier(h, "modifier_eul_cyclone") or NPC.HasModifier(h, "modifier_wind_waker") or NPC.HasModifier(h, "modifier_invoker_tornado")),
					has_purge = alive and H.has_mod_set(h, K.PURGE_DEBUFFS),
				}
			end
		end
	end
	state.enemies = enemies
	state.allies = allies

	-- Prune expired projectiles
	for k, pr in pairs(state.incoming_projs) do
		if (not pr) or now > (pr.impact_at + 0.35) then state.incoming_projs[k] = nil end
	end
	for ei, cf in pairs(state.cc_flight) do
		if (not cf) or now > cf.expire_at then state.cc_flight[ei] = nil end
	end
end

function H.count_enemies(pos, rad)
	local cnt, min_d = 0, math.huge
	if not pos then return 0, min_d end
	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and tr.pos then
			local d = H.dist2d(pos, tr.pos)
			if d <= rad then cnt = cnt + 1; if d < min_d then min_d = d end end
		end
	end
	return cnt, min_d
end

function H.incoming_dmg(ally_idx, now, win)
	local total = 0
	local atr = state.allies[ally_idx]
	if atr and atr.dot > 0 then total = total + atr.dot * win end
	for _, pr in pairs(state.incoming_projs) do
		if pr.tgt_idx == ally_idx and pr.impact_at >= (now - 0.06) and pr.impact_at <= (now + win) then
			total = total + pr.dmg
		end
	end
	return total
end

function H.predict_pos(tr, dt)
	if not tr or not tr.pos then return nil end
	local speed = math.sqrt((tr.vx or 0) * (tr.vx or 0) + (tr.vy or 0) * (tr.vy or 0))
	if speed < 30 or speed > 900 or tr.stunned or tr.rooted then return tr.pos end
	return Vector(tr.pos.x + tr.vx * dt, tr.pos.y + tr.vy * dt, tr.pos.z)
end

-- Check if a unit matches enabled types in Additional Settings -> Unit Control
function H.is_my_unit(me, u)
	if not H.is_valid_npc(u) or Entity.IsDormant(u) or H.same(u, me) then return false end
	if Entity.GetTeamNum(u) ~= state.my_team or NPC.IsStructure(u) or NPC.IsCourier(u) then return false end
	local is_ctrl = (NPC.IsControllableByPlayer and NPC.IsControllableByPlayer(u, state.my_player_id))
	if not is_ctrl then
		local ow = Entity.GetOwner(u)
		if not (H.same(ow, me) or (state.my_player and H.same(ow, state.my_player))) then
			return false
		end
	end

	local un = NPC.GetUnitName(u) or ""
	if Entity.IsHero(u) then
		return NPC.IsIllusion(u) and ui.uc_types:Get("Illusions")
	end
	if NPC.HasModifier(u, "modifier_chen_holy_persuasion") or NPC.HasModifier(u, "modifier_dominated") then
		return ui.uc_types:Get("Persuaded")
	end
	if un:find("chen_zealot", 1, true) then
		return ui.uc_types:Get("Zealot")
	end
	return ui.uc_types:Get("Summons")
end

function H.get_units(me, now)
	if state.units_at >= 0 and now >= state.units_at and (now - state.units_at) < 0.10 then
		local clean = {}
		for i = 1, #state.units do
			local c = state.units[i]
			if c and H.is_valid_npc(c.u) and not Entity.IsDormant(c.u) then
				c.pos = Entity.GetAbsOrigin(c.u)
				c.hp_pct = H.hp_pct(c.u)
				c.mana = NPC.GetMana(c.u) or 0
				c.mode = state.unit_modes[c.idx] or K.UNIT_MODES.FOLLOW
				clean[#clean + 1] = c
			end
		end
		state.units = clean
		return clean
	end
	state.units_at = now

	local list = {}
	local alive_ids = {}
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.is_my_unit(me, u) then
			local ui_idx = H.idx(u)
			alive_ids[ui_idx] = true
			local un = NPC.GetUnitName(u) or ""
			local spells = {}
			for i = 0, 5 do
				local ab = NPC.GetAbilityByIndex(u, i)
				if ab and Entity.IsAbility(ab) and (Ability.GetLevel(ab) or 0) > 0 and Ability.IsActivated(ab) and not Ability.IsHidden(ab) then
					local an = Ability.GetName(ab)
					local def = an and K.CREEP_SPELLS[an] or nil
					if def then spells[#spells + 1] = { ab = ab, ab_idx = H.idx(ab), name = an, def = def } end
				end
			end
			local pinfo = K.PERSUADE_BY_UNIT[un]
			local lbl = K.SHORT_NAMES[un] or un:gsub("^npc_dota_neutral_", ""):gsub("^npc_dota_", ""):gsub("_", " ")
			local mode = state.unit_modes[ui_idx]
			if not mode then
				mode = state.global_mode or K.UNIT_MODES.FOLLOW
				state.unit_modes[ui_idx] = mode
			end
			list[#list + 1] = {
				u = u, idx = ui_idx, name = un, label = lbl,
				pos = Entity.GetAbsOrigin(u),
				hp_pct = H.hp_pct(u),
				mana = NPC.GetMana(u) or 0,
				max_mana = math.max(1, NPC.GetMaxMana(u) or 1),
				atk_range = (NPC.GetAttackRange and NPC.GetAttackRange(u)) or 150,
				rank = pinfo and pinfo.rank or 99,
				ancient = (NPC.IsAncient and NPC.IsAncient(u)) or (pinfo and pinfo.rec.ancient) or false,
				is_pers = NPC.HasModifier(u, "modifier_chen_holy_persuasion"),
				is_zealot = un:find("chen_zealot", 1, true) ~= nil,
				mode = mode,
				spells = spells,
			}
		end
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.idx < b.idx
	end)
	-- Cleanup stale unit entries
	for k in pairs(state.unit_modes) do if not alive_ids[k] then state.unit_modes[k] = nil; state.unit_camp[k] = nil; state.unit_lane[k] = nil; state.unit_last_ord[k] = nil; state.unit_ord_cd[k] = nil end end
	state.units = list
	return list
end

function H.unit_can_cast(c, sp, now)
	if not c or not H.is_valid_npc(c.u) or not sp or not sp.ab or not Entity.IsAbility(sp.ab) then return false end
	if H.is_disabled(c.u, false) or NPC.IsSilenced(c.u) then return false end
	if (state.unit_spell_cd[sp.ab_idx] or 0) > now then return false end
	if Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(sp.ab) then return false end
	if (Ability.GetCooldown(sp.ab) or 0) > 0.05 then return false end
	if (c.mana or 0) < (Ability.GetManaCost(sp.ab) or 0) then return false end
	return true
end

-- Clean order sender with per-unit deduplication (eliminates spam!)
function H.unit_order(c, ord, tgt, pos, ab, force)
	local pl = state.my_player
	if not pl or not c or not H.is_valid_npc(c.u) then return false end
	local now = H.now()
	local is_cast = (ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION)

	if not force and not is_cast then
		if (state.unit_ord_cd[c.idx] or 0) > now then return false end
		local prev = state.unit_last_ord[c.idx]
		local t_idx = (tgt and Entity.IsEntity(tgt)) and H.idx(tgt) or -1
		if prev and prev.ord == ord then
			local age = now - prev.at
			if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET and t_idx == prev.tgt_idx and t_idx > 0 then
				if age < 0.70 and (NPC.IsAttacking(c.u) or NPC.IsRunning(c.u) or age < 0.30) then return false end
			elseif (ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE) and pos and prev.pos then
				if age < 0.75 and H.dist2d(pos, prev.pos) <= 150 and (NPC.IsRunning(c.u) or NPC.IsAttacking(c.u) or age < 0.35) then return false end
				if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE and NPC.IsAttacking(c.u) and age < 1.15 then return false end
			end
		end
	end

	local issuer = Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY
	local ef = (ord ~= Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION)
	Player.PrepareUnitOrders(pl, ord, tgt, pos or Vector(0, 0, 0), ab, issuer, c.u, false, false, false, ef, K.ORDER_ID, false)
	state.unit_ord_cd[c.idx] = now + (is_cast and 0.14 or 0.18)
	if not is_cast then
		state.unit_last_ord[c.idx] = { ord = ord, tgt_idx = (tgt and Entity.IsEntity(tgt)) and H.idx(tgt) or -1, pos = pos and H.copy_vec(pos) or nil, at = now }
	elseif ord ~= Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE and ord ~= Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO then
		state.unit_last_ord[c.idx] = nil
	end
	return true
end

-- Two-step vector cast for Wildwing Hurricane (EF:0, 0.075s gap)
function H.cast_hurricane(c, sp, target_u, from_pos, push_to, now)
	local pl = state.my_player
	if not pl or not H.is_valid_npc(c.u) or not H.is_valid_npc(target_u) then return false end
	Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION, nil, push_to, sp.ab,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, c.u, false, false, false, false, K.ORDER_ID, false)
	state.vec_pending[c.idx] = {
		creep = c.u, ab = sp.ab, target = target_u, pos = H.copy_vec(from_pos),
		send_at = now + 0.075, expire_at = now + 0.45,
	}
	state.unit_spell_cd[sp.ab_idx] = now + 0.60
	return true
end

function H.tick_vec_pending(now)
	local pl = state.my_player
	if not pl then return end
	for u_idx, pv in pairs(state.vec_pending) do
		if (not pv) or now >= pv.expire_at or not H.is_valid_npc(pv.creep) then
			state.vec_pending[u_idx] = nil
		elseif now >= pv.send_at then
			if H.is_valid_npc(pv.target) then
				Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, pv.target,
					pv.pos or Entity.GetAbsOrigin(pv.target), pv.ab,
					Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, pv.creep, false, false, false, false, K.ORDER_ID, false)
			end
			state.vec_pending[u_idx] = nil
		end
	end
end

function H.set_all_units_mode(mode)
	if state.global_mode == mode then
		state.global_mode = K.UNIT_MODES.FOLLOW
	else
		state.global_mode = mode
	end
	for i = 1, #state.units do
		local c = state.units[i]
		state.unit_modes[c.idx] = state.global_mode
		c.mode = state.global_mode
		state.unit_lane[c.idx] = nil
		state.unit_camp[c.idx] = nil
		state.unit_last_ord[c.idx] = nil
	end
	H.dbg("ALL units mode -> " .. tostring(state.global_mode))
end

function H.set_unit_mode(u_idx, mode)
	state.unit_modes[u_idx] = mode
	state.unit_lane[u_idx] = nil
	state.unit_camp[u_idx] = nil
	state.unit_last_ord[u_idx] = nil
end

-- ============================================================================
-- Jungle Camps & Dota 2 Lane Pressure / Auto-Push Engine
-- ============================================================================
function H.load_camps()
	if state.camps_loaded then return state.camps end
	state.camps_loaded = true
	local camps = {}
	if Camps and type(Camps.GetAll) == "function" then
		for idx, camp in ipairs(Camps.GetAll() or {}) do
			local box = Camp and Camp.GetCampBox and Camp.GetCampBox(camp) or nil
			local orig = Entity.IsEntity(camp) and Entity.GetAbsOrigin(camp) or nil
			local cx, cy, cz = nil, nil, 128
			if orig and (math.abs(orig.x) > 1 or math.abs(orig.y) > 1) then
				cx, cy, cz = orig.x, orig.y, orig.z or 128
			elseif box and box.min and box.max then
				cx = (box.min.x + box.max.x) * 0.5
				cy = (box.min.y + box.max.y) * 0.5
				cz = box.min.z or 128
			end
			if cx and cy then
				camps[#camps + 1] = { id = idx, pos = Vector(cx, cy, cz), box = box }
			end
		end
	end
	state.camps = camps
	return camps
end

function H.camp_neutrals(camp)
	local out = {}
	if not camp or not camp.pos then return out end
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.is_valid_npc(u) and not Entity.IsDormant(u) and (NPC.IsNeutral and NPC.IsNeutral(u))
			and not (NPC.IsRoshan and NPC.IsRoshan(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local in_c = false
				if camp.box and camp.box.min and camp.box.max then
					in_c = (up.x >= camp.box.min.x - 100 and up.x <= camp.box.max.x + 100
						and up.y >= camp.box.min.y - 100 and up.y <= camp.box.max.y + 100)
				else
					in_c = H.dist2d(up, camp.pos) <= 450
				end
				if in_c then out[#out + 1] = { u = u, pos = up } end
			end
		end
	end
	return out
end

function H.is_backdoor(tower)
	if not H.is_valid_npc(tower) then return false end
	return H.has_mod_set(tower, K.BACKDOOR_MODS)
end

-- Returns lane waypoints ordered from local team toward enemy Ancient
function H.get_lane_points(lane_name)
	local raw = K.LANES[lane_name] or K.LANES.mid
	if state.my_team == Enum.TeamNum.TEAM_DIRE then
		local rev = {}
		for i = #raw, 1, -1 do rev[#rev + 1] = raw[i] end
		return rev
	end
	return raw
end

function H.nearest_lane_to(pos)
	local best_name, best_d = "mid", math.huge
	for _, lname in ipairs({ "top", "mid", "bot" }) do
		local pts = H.get_lane_points(lname)
		for i = 1, #pts do
			local d = H.dist2d(pos, pts[i])
			if d < best_d then best_d = d; best_name = lname end
		end
	end
	return best_name
end

-- Compute which lane is most pushed forward OR has weakest un-backdoored tower
function H.most_pushed_lane()
	local best_name, best_score = "mid", -1e9
	local ally_fnt = H.fountain_pos(state.my_team)
	local enemy_towers = {}
	if Towers and type(Towers.GetAll) == "function" then
		for _, t in ipairs(Towers.GetAll() or {}) do
			if H.is_valid_npc(t) and Entity.GetTeamNum(t) ~= state.my_team then
				local tp = Entity.GetAbsOrigin(t)
				if tp then enemy_towers[#enemy_towers + 1] = { u = t, pos = tp, lane = H.nearest_lane_to(tp), bd = H.is_backdoor(t), hp = H.hp_pct(t) } end
			end
		end
	end

	for _, lname in ipairs({ "top", "mid", "bot" }) do
		local pts = H.get_lane_points(lname)
		local score = 0
		local max_ally_prog = 0
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if H.is_valid_npc(u) and not Entity.IsDormant(u) and Entity.GetTeamNum(u) == state.my_team
				and (NPC.IsLaneCreep and NPC.IsLaneCreep(u)) then
				local up = Entity.GetAbsOrigin(u)
				if up and H.nearest_lane_to(up) == lname then
					local prog = H.dist2d(ally_fnt, up)
					if prog > max_ally_prog then max_ally_prog = prog end
				end
			end
		end
		score = score + max_ally_prog * 0.1
		local lane_tower = nil
		local min_td = math.huge
		for ti = 1, #enemy_towers do
			local tw = enemy_towers[ti]
			if tw.lane == lname then
				local td = H.dist2d(ally_fnt, tw.pos)
				if td < min_td then min_td = td; lane_tower = tw end
			end
		end
		if lane_tower then
			if not lane_tower.bd then score = score + 800 end
			score = score + (100 - lane_tower.hp) * 6
		else
			score = score + 1000
		end
		if score > best_score then best_score = score; best_name = lname end
	end
	return best_name
end

function H.next_lane_goal(c, lane_name)
	local pts = H.get_lane_points(lane_name)
	local enemy_core = H.enemy_fountain_pos(state.my_team)
	local nearest_i, best_d = 1, math.huge
	for i = 1, #pts do
		local d = H.dist2d(c.pos, pts[i])
		if d < best_d then best_d = d; nearest_i = i end
	end

	-- Look for real enemy wave creeps or non-backdoored tower nearby first
	local best_target_pos, best_score = nil, math.huge
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.is_valid_npc(u) and not Entity.IsDormant(u) and Entity.GetTeamNum(u) ~= state.my_team
			and not (NPC.IsNeutral and NPC.IsNeutral(u)) and not (NPC.IsCourier and NPC.IsCourier(u))
			and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local d = H.dist2d(c.pos, up)
				if d <= 1650 then
					local is_tw = NPC.IsStructure(u)
					if (not is_tw) or (not H.is_backdoor(u)) then
						local sc = d + (is_tw and 220 or 0)
						if sc < best_score then best_score = sc; best_target_pos = up end
					end
				end
			end
		end
	end
	if best_target_pos then return best_target_pos, true end

	-- Otherwise advance forward along the lane waypoints
	local next_i = math.min(#pts, nearest_i + ((best_d <= 600) and 1 or 0))
	local goal = pts[next_i] or enemy_core
	if next_i == #pts and H.dist2d(c.pos, goal) <= 550 then
		goal = enemy_core
	end
	return goal, false
end

function H.cast_unit_wave_spell(c, enemies_in_area, mode_tag, now)
	if #enemies_in_area == 0 then return false end
	for j = 1, #c.spells do
		local sp = c.spells[j]
		local def = sp.def
		if def[mode_tag] and H.unit_can_cast(c, sp, now) then
			local min_cnt = (def.role == "summon" or def.role == "buff") and 1 or 2
			local cr = (Ability.GetCastRange(sp.ab) or def.range or def.radius or 500)
			if def.role == "buff" then
				if not def.mod or not NPC.HasModifier(c.u, def.mod) then
					if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, c.u, c.pos, sp.ab, true) then
						state.unit_spell_cd[sp.ab_idx] = now + 0.60
						return true
					end
				end
			elseif def.role == "summon" then
				if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab, true) then
					state.unit_spell_cd[sp.ab_idx] = now + 0.60
					return true
				end
			elseif (c.mana / c.max_mana) >= 0.30 then
				local cnt, first_e = 0, nil
				for ei = 1, #enemies_in_area do
					if H.dist2d(c.pos, enemies_in_area[ei].pos) <= cr then
						cnt = cnt + 1
						if not first_e then first_e = enemies_in_area[ei] end
					end
				end
				if cnt >= min_cnt and first_e then
					if def.target == "none" then
						if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab, true) then
							state.unit_spell_cd[sp.ab_idx] = now + 0.60; return true
						end
					elseif def.target == "point" then
						if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, first_e.pos, sp.ab, true) then
							state.unit_spell_cd[sp.ab_idx] = now + 0.60; return true
						end
					elseif def.target == "enemy" then
						if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, first_e.u, first_e.pos, sp.ab, true) then
							state.unit_spell_cd[sp.ab_idx] = now + 0.60; return true
						end
					end
				end
			end
		end
	end
	return false
end

function H.run_unit_push(c, mode, now)
	if not c.pos then return end
	local fnt = H.fountain_pos(state.my_team)
	local flee_hp = ui.uc_push_flee_hp:Get() or 18
	if flee_hp > 0 and c.hp_pct <= flee_hp and H.count_enemies(c.pos, 900) > 0 then
		H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, H.extend2d(c.pos, fnt, 900), nil, false)
		return
	end

	local lane = state.unit_lane[c.idx]
	if (not lane) or mode == K.UNIT_MODES.PUSH_MAX then
		lane = (mode == K.UNIT_MODES.PUSH_MAX) and H.most_pushed_lane() or H.nearest_lane_to(c.pos)
		state.unit_lane[c.idx] = lane
	end
	local goal, has_wave = H.next_lane_goal(c, lane)
	if has_wave then
		local hostiles = {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if H.is_valid_npc(u) and not Entity.IsDormant(u) and Entity.GetTeamNum(u) ~= state.my_team
				and not (NPC.IsNeutral and NPC.IsNeutral(u)) then
				local up = Entity.GetAbsOrigin(u)
				if up and H.dist2d(c.pos, up) <= 750 then
					hostiles[#hostiles + 1] = { u = u, pos = up }
				end
			end
		end
		if H.cast_unit_wave_spell(c, hostiles, "push", now) then return end
	end
	H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, goal, nil, false)
end

-- ============================================================================
-- Smart Auto-Stack & Auto-Farm Jungle (Distinct Camp Assignment)
-- ============================================================================
function H.pick_camp_for_unit(c, used_camps, for_farm, cur_min)
	local camps = H.load_camps()
	local best, best_d = nil, math.huge
	for i = 1, #camps do
		local camp = camps[i]
		local skip = used_camps[camp.id]
		if for_farm and (state.camp_empty_min[camp.id] == cur_min) then skip = true end
		if not skip and H.count_enemies(camp.pos, 900) == 0 then
			local d = H.dist2d(c.pos, camp.pos)
			if d < best_d then best_d = d; best = camp end
		end
	end
	return best
end

function H.find_open_pull_point(camp, dist)
	local fnt = H.fountain_pos(state.my_team)
	local base = H.extend2d(camp.pos, fnt, dist)
	if GridNav and type(GridNav.IsTraversable) == "function" then
		if GridNav.IsTraversable(base) then return base end
		for ang = 30, 180, 30 do
			for _, sgn in ipairs({ 1, -1 }) do
				local dx, dy = H.norm2d(fnt.x - camp.pos.x, fnt.y - camp.pos.y)
				local rad = math.rad(ang * sgn)
				local rx = dx * math.cos(rad) - dy * math.sin(rad)
				local ry = dx * math.sin(rad) + dy * math.cos(rad)
				local cand = Vector(camp.pos.x + rx * dist, camp.pos.y + ry * dist, camp.pos.z)
				if GridNav.IsTraversable(cand) then return cand end
			end
		end
	end
	return base
end

function H.run_unit_stack(c, used_camps, now, force_early)
	if not c.pos then return end
	local dt = H.dota_time()
	if dt < 58 then return end -- Do not run before 01:00 spawn
	local cur_min = math.floor(dt / 60)
	local sec = dt % 60
	if (not force_early) and sec < 39.0 then
		return
	end

	local camps = H.load_camps()
	local camp = state.unit_camp[c.idx] and camps[state.unit_camp[c.idx]] or nil
	if (not camp) or used_camps[camp.id] then
		camp = H.pick_camp_for_unit(c, used_camps, false, cur_min)
		if not camp then return end
		state.unit_camp[c.idx] = camp.id
	end
	used_camps[camp.id] = true

	local wait_pt = H.find_open_pull_point(camp, 490)
	local pull_pt = H.find_open_pull_point(camp, 1280)
	local base_sec = ui.uc_stack_sec:Get() or 53.2
	local is_ranged = (c.atk_range >= 280)
	local pull_sec = is_ranged and (base_sec + 0.2) or (base_sec - 0.3)

	if sec < (pull_sec - 0.6) then
		if H.dist2d(c.pos, wait_pt) > 120 then
			H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, wait_pt, nil, false)
		end
	elseif sec >= pull_sec and sec < 55.4 then
		if state.stack_aggro_min[c.idx] ~= cur_min then
			local neutrals = H.camp_neutrals(camp)
			if #neutrals > 0 then
				H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, neutrals[1].u, neutrals[1].pos, nil, true)
			else
				H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, camp.pos, nil, true)
			end
			state.stack_aggro_min[c.idx] = cur_min
		elseif sec >= (pull_sec + 0.85) and state.stack_pull_min[c.idx] ~= cur_min then
			H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, pull_pt, nil, true)
			state.stack_pull_min[c.idx] = cur_min
		end
	elseif sec >= 55.4 and sec < 59.8 then
		if H.dist2d(c.pos, pull_pt) > 140 then
			H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, pull_pt, nil, false)
		end
	end
end

function H.run_unit_farm(c, used_camps, now, me)
	if not c.pos then return end
	local dt = H.dota_time()
	local cur_min = math.floor(dt / 60)
	local flee_hp = ui.uc_farm_hp:Get() or 25
	if c.hp_pct <= flee_hp then
		local safe = Entity.GetAbsOrigin(me) or H.fountain_pos(state.my_team)
		if H.dist2d(c.pos, safe) > 280 then
			H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, safe, nil, false)
		end
		return
	end

	local camps = H.load_camps()
	local camp = state.unit_camp[c.idx] and camps[state.unit_camp[c.idx]] or nil
	if (not camp) or (state.camp_empty_min[camp.id] == cur_min) or used_camps[camp.id] or H.count_enemies(camp.pos, 900) > 0 then
		camp = H.pick_camp_for_unit(c, used_camps, true, cur_min)
		if not camp then return end
		state.unit_camp[c.idx] = camp.id
	end
	used_camps[camp.id] = true

	local neutrals = H.camp_neutrals(camp)
	local d = H.dist2d(c.pos, camp.pos)
	if d <= 450 and #neutrals == 0 then
		state.camp_empty_min[camp.id] = cur_min
		state.unit_camp[c.idx] = nil
		return
	end

	if #neutrals > 0 then
		if ui.uc_farm_spells:Get() and H.cast_unit_wave_spell(c, neutrals, "farm", now) then
			return
		end
		H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, neutrals[1].u, neutrals[1].pos, nil, false)
	else
		H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, camp.pos, nil, false)
	end
end

function H.run_autonomous_units(me, now, in_combo)
	local units = H.get_units(me, now)
	if #units == 0 then return end
	local used_stack, used_farm = {}, {}
	local mp = Entity.GetAbsOrigin(me)
	local auto_stack = ui.uc_stack_on:Get()
	local auto_farm = ui.uc_farm_on:Get()

	for i = 1, #units do
		local c = units[i]
		local m = c.mode or K.UNIT_MODES.FOLLOW
		if m == K.UNIT_MODES.PUSH_NEAR or m == K.UNIT_MODES.PUSH_MAX then
			H.run_unit_push(c, m, now)
		elseif m == K.UNIT_MODES.STACK then
			H.run_unit_stack(c, used_stack, now, true)
		elseif m == K.UNIT_MODES.FARM then
			H.run_unit_farm(c, used_farm, now, me)
		elseif not in_combo then
			if auto_stack and i == #units and (H.dota_time() >= 58) and ((H.dota_time() % 60) >= 39.0) then
				H.run_unit_stack(c, used_stack, now, false)
			elseif auto_farm and H.dota_time() >= 60 then
				H.run_unit_farm(c, used_farm, now, me)
			elseif ui.uc_idle_follow:Get() and mp and c.pos and H.dist2d(c.pos, mp) > 420 then
				H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, mp, nil, false)
			end
		end
	end
end

-- ============================================================================
-- Creep Passive Saves, Buffs, Harpy Smart Vision & Hurricane Peel
-- ============================================================================
function H.run_unit_passive_abuses(me, now, in_combo)
	local units = H.get_units(me, now)
	if #units == 0 then return end
	local mp = Entity.GetAbsOrigin(me)

	for i = 1, #units do
		local c = units[i]
		if c.pos then
			for j = 1, #c.spells do
				local sp = c.spells[j]
				local def = sp.def
				if H.unit_can_cast(c, sp, now) then
					if sp.name == "harpy_scout_take_off" and ui.uc_harpy:Get() then
						local is_on = Ability.GetToggleState and Ability.GetToggleState(sp.ab)
						local want = (NPC.IsRunning(c.u) == true) or H.count_enemies(c.pos, 1450) > 0 or in_combo
						if (not is_on) and want and (c.mana / c.max_mana) >= 0.45 then
							H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE, nil, nil, sp.ab, true)
							state.unit_spell_cd[sp.ab_idx] = now + 1.2
							break
						end
					elseif sp.name == "spawnlord_master_freeze" then
						if Ability.GetAutoCastState and not Ability.GetAutoCastState(sp.ab) then
							H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO, nil, nil, sp.ab, true)
							state.unit_spell_cd[sp.ab_idx] = now + 1.2
							break
						end
					elseif ui.uc_buffs:Get() and (def.role == "buff" or def.role == "heal" or def.role == "shield") then
						local cr = Ability.GetCastRange(sp.ab) or def.range or 600
						local best_a, best_sc = nil, math.huge
						for _, atr in pairs(state.allies) do
							if atr.alive and atr.pos and not atr.invuln
								and not NPC.HasState(atr.u, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
								and H.dist2d(c.pos, atr.pos) <= cr then
								if def.role == "buff" then
									if (not def.mod or not NPC.HasModifier(atr.u, def.mod))
										and (in_combo or H.count_enemies(atr.pos, 1100) > 0 or NPC.IsAttacking(atr.u)) then
										local sc = H.same(atr.u, me) and 50 or atr.hp_pct
										if sp.name == "big_thunder_lizard_frenzy" and not H.same(atr.u, me) then sc = sc - 40 end
										if sc < best_sc then best_sc = sc; best_a = atr.u end
									end
								elseif def.role == "heal" and atr.hp_pct <= 82 and not atr.ice_blast then
									if atr.hp_pct < best_sc then best_sc = atr.hp_pct; best_a = atr.u end
								elseif def.role == "shield" and atr.hp_pct <= 75 and H.count_enemies(atr.pos, 950) > 0 then
									if atr.hp_pct < best_sc then best_sc = atr.hp_pct; best_a = atr.u end
								end
							end
						end
						if best_a and H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, best_a, Entity.GetAbsOrigin(best_a), sp.ab, true) then
							state.unit_spell_cd[sp.ab_idx] = now + 0.55
							break
						end
					elseif sp.name == "satyr_trickster_purge" and ui.uc_buffs:Get() then
						local cr = Ability.GetCastRange(sp.ab) or def.range or 450
						for _, atr in pairs(state.allies) do
							if atr.alive and atr.pos and (atr.silenced or atr.rooted or atr.has_purge) and H.dist2d(c.pos, atr.pos) <= cr then
								if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, atr.u, atr.pos, sp.ab, true) then
									state.unit_spell_cd[sp.ab_idx] = now + 0.50
									break
								end
							end
						end
					elseif sp.name == "enraged_wildkin_hurricane" and ui.uc_hurricane:Get() and (not in_combo) and mp and H.hp_pct(me) <= 45 then
						local cr = Ability.GetCastRange(sp.ab) or 500
						for _, tr in pairs(state.enemies) do
							if tr.alive and not tr.is_ill and not tr.immune and not tr.invuln and tr.pos
								and H.dist2d(mp, tr.pos) <= 320 and H.dist2d(c.pos, tr.pos) <= cr then
								H.cast_hurricane(c, sp, tr.u, tr.pos, H.extend2d(mp, tr.pos, 450), now)
								break
							end
						end
					end
				end
			end
		end
	end
end

-- ============================================================================
-- Patch 7.42a: Auto Persuasion, Zealot Resurrect, Recall & Martyrdom
-- ============================================================================
function H.run_zealot_742a(me, now)
	if not ui.zealot_res:Get() or H.is_stealth(me) or H.is_hog_channel(me) then return false end
	if (now - state.last_zealot_t) < 1.5 then return false end
	local units = H.get_units(me, now)
	for i = 1, #units do
		if units[i].is_zealot then return false end
	end
	local ok, z = H.can_cast(me, "zealot", false)
	if ok and z then
		local sent, sent_ent = H.cast_hero(me, "zealot", nil, nil, true)
		if sent then
			state.last_zealot_t = now
			H.begin_pending(me, "zealot", sent_ent, now)
			H.dbg("7.42a Zealot resurrected")
			return true
		end
	end
	return false
end

function H.run_martyrdom_742a(me, now)
	if not ui.martyrdom:Get() or H.is_stealth(me) or H.is_hog_channel(me) then return false end
	local ok, m_ent = H.can_cast(me, "martyrdom", false)
	if not ok or not m_ent then return false end
	local mp = Entity.GetAbsOrigin(me)
	local cr = H.cast_range(me, m_ent, K.SPELLS.martyrdom, "martyrdom")
	-- Emergency heal on critically endangered ally hero (<= 22% HP)
	for _, atr in pairs(state.allies) do
		if atr.alive and atr.pos and not atr.ice_blast and not atr.grave and atr.hp_pct <= 22
			and H.count_enemies(atr.pos, 900) > 0 and H.dist2d(mp, atr.pos) <= cr then
			local sent, sent_ent = H.cast_hero(me, "martyrdom", atr.u, atr.pos, true)
			if sent then H.begin_pending(me, "martyrdom", sent_ent, now); H.dbg("7.42a Martyrdom save!"); return true end
		end
	end
	return false
end

function H.persuade_rank(un)
	local enabled = {}
	for i, nm in ipairs(ui.uc_pers_list:ListEnabled() or {}) do enabled[nm] = i end
	local pinfo = K.PERSUADE_BY_UNIT[un]
	if pinfo then
		local en = enabled[pinfo.rec.menu]
		return en or (100 + pinfo.rank), (en ~= nil)
	end
	return 200, false
end

function H.run_persuade(me, now, force_key)
	local mode = ui.uc_pers_mode:Get() -- 0=Off, 1=Priority, 2=Fill+Upgrade
	if (not force_key) and ((not ui.uc_pers_auto:Get()) or mode == 0) then return false end
	if (now - state.last_pers_t) < 0.90 then return false end
	local ok, p_ent = H.can_cast(me, "persuasion", false)
	if not ok or not p_ent then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	if not force_key then
		if H.count_enemies(mp, 900) > 0 then return false end
		if H.count_enemies(mp, 1600) > 0 and (NPC.GetMana(me) or 0) < 220 then return false end
	end

	local max_u, lvl_req, max_anc = H.persuade_limits(me)
	if max_u <= 0 then return false end
	local cr = H.cast_range(me, p_ent, K.SPELLS.persuasion, "persuasion")
	local search_r = force_key and (cr + 300) or cr

	local units = H.get_units(me, now)
	local pers_cnt, anc_cnt, worst_rank = 0, 0, -1
	for i = 1, #units do
		if units[i].is_pers then
			pers_cnt = pers_cnt + 1
			if units[i].ancient then anc_cnt = anc_cnt + 1 end
			local rk = H.persuade_rank(units[i].name)
			if rk > worst_rank then worst_rank = rk end
		end
	end

	local cursor = force_key and Input.GetWorldCursorPos() or nil
	local best_u, best_sc = nil, math.huge
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.is_valid_npc(u) and not Entity.IsDormant(u) and Entity.GetTeamNum(u) ~= state.my_team
			and (NPC.IsNeutral and NPC.IsNeutral(u)) and not (NPC.IsRoshan and NPC.IsRoshan(u))
			and not NPC.HasModifier(u, "modifier_chen_holy_persuasion")
			and not NPC.HasModifier(u, "modifier_dominated")
			and (state.pers_cd[H.idx(u)] or 0) <= now
			and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
			local un = NPC.GetUnitName(u) or ""
			if not un:find("miniboss", 1, true) then
				local is_anc = (NPC.IsAncient and NPC.IsAncient(u)) or (K.PERSUADE_BY_UNIT[un] and K.PERSUADE_BY_UNIT[un].rec.ancient)
				local ulvl = (NPC.GetCurrentLevel and NPC.GetCurrentLevel(u)) or (K.PERSUADE_BY_UNIT[un] and K.PERSUADE_BY_UNIT[un].rec.lvl) or 3
				local up = Entity.GetAbsOrigin(u)
				if up and ulvl <= lvl_req and ((not is_anc) or anc_cnt < max_anc) and H.dist2d(mp, up) <= search_r then
					local rk, is_en = H.persuade_rank(un)
					local allow = false
					if pers_cnt < max_u then
						allow = force_key or (mode == 2) or is_en
					elseif (mode == 2 or force_key) and is_en and rk < worst_rank then
						allow = true
					end
					if allow then
						local sc = rk * 1000 + (cursor and H.dist2d(cursor, up) or H.dist2d(mp, up))
						if sc < best_sc then best_sc = sc; best_u = u end
					end
				end
			end
		end
	end
	if best_u then
		local sent, sent_ent = H.cast_hero(me, "persuasion", best_u, Entity.GetAbsOrigin(best_u), true)
		if sent then
			state.pers_cd[H.idx(best_u)] = now + 2.2
			H.begin_pending(me, "persuasion", sent_ent, now)
			H.dbg("Persuade -> " .. tostring(NPC.GetUnitName(best_u)))
			return true
		end
	end
	return false
end

function H.run_recall(me, now)
	if not ui.uc_recall:Get() or H.is_hog_channel(me) then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp or H.count_enemies(mp, 850) > 0 then return false end
	local ok, p_ent = H.can_cast(me, "persuasion", false)
	if not ok or not p_ent then return false end
	local thr = ui.uc_recall_hp:Get() or 22
	local units = H.get_units(me, now)
	for i = 1, #units do
		local c = units[i]
		if c.is_pers and c.pos and c.hp_pct <= thr and H.dist2d(mp, c.pos) > 1050 and H.count_enemies(c.pos, 900) > 0 then
			local sent, sent_ent = H.cast_hero(me, "persuasion", me, mp, true)
			if sent then H.begin_pending(me, "persuasion", sent_ent, now); H.dbg("Recall low-HP creep (7.42a self-TP)"); return true end
		end
	end
	return false
end

-- ============================================================================
-- Global Saves: Hand of God Predictor, Divine Favor, Items, Wand/Faerie
-- ============================================================================
function H.run_hog_save(me, now)
	if not ui.hog_on:Get() then state.hog_alert = nil; return false end
	local ok, hog = H.can_cast(me, "hand_of_god", false)
	if not ok or not hog or (now - state.last_hog_t) < 1.0 then return false end

	local mp = Entity.GetAbsOrigin(me)
	local cp = ((Ability.GetCastPoint and Ability.GetCastPoint(hog)) or 0.30) + H.ping() + 0.12
	local a_thr = ui.hog_ally_hp:Get() or 28
	local s_thr = ui.hog_self_hp:Get() or 26
	local min_a = ui.hog_min_allies:Get() or 3
	local use_proj = ui.hog_proj:Get()
	local purge_ok = ui.hog_purge:Get() and H.has_purge_talent(me)
	local hurt_cnt, target_atr, reason = 0, nil, nil

	for ai, atr in pairs(state.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.grave and not atr.ice_blast then
			local is_me = H.same(atr.u, me)
			local thr = is_me and s_thr or a_thr
			local n_en, min_ed = H.count_enemies(atr.pos, 950)
			local inc = use_proj and H.incoming_dmg(ai, now, cp + 0.25) or 0
			local lethal = inc > 0 and (atr.hp - inc) <= math.max(85, atr.max_hp * 0.12)
			local danger = (n_en > 0) or (inc > 0) or (atr.dot > 0)
			if danger and atr.hp_pct <= 55 then hurt_cnt = hurt_cnt + 1 end

			local save = false
			local rsn = nil
			if lethal then save = true; rsn = "LETHAL PROJ"
			elseif danger and atr.hp_pct <= thr then save = true; rsn = string.format("HP %.0f%%", atr.hp_pct)
			elseif purge_ok and danger and (atr.stunned or atr.silenced) and atr.hp_pct <= (thr + 22) and min_ed <= 750 then save = true; rsn = "PURGE SAVE" end

			if save then
				if ui.hog_mek_first:Get() and not lethal and atr.hp_pct > 15 and mp and H.dist2d(mp, atr.pos) <= 1150 then
					for _, mid in ipairs({ "greaves", "mekansm" }) do
						if ui.items_on:Get() and ui.sup_items:Get(K.ITEMS[mid].menu) then
							local ok_m = H.can_cast(me, mid, false)
							if ok_m and H.cast_hero(me, mid, nil, nil, true) then
								H.dbg("Saved with " .. mid .. " before HoG")
								return true
							end
						end
					end
				end
				target_atr = atr; reason = rsn
				break
			end
		end
	end

	if (not target_atr) and hurt_cnt >= min_a then
		target_atr = state.allies[H.idx(me)]
		reason = string.format("TEAM x%d", hurt_cnt)
	end
	if target_atr then
		local sent, sent_ent = H.cast_hero(me, "hand_of_god", nil, nil, true)
		if sent then
			H.begin_pending(me, "hand_of_god", sent_ent, now)
			local nm = (NPC.GetUnitName(target_atr.u) or "Ally"):gsub("^npc_dota_hero_", ""):gsub("_", " "):upper()
			state.hog_alert = { text = nm .. " • " .. tostring(reason), until_at = now + 3.0 }
			H.dbg("Hand of God -> " .. state.hog_alert.text)
			return true
		end
	end
	return false
end

function H.run_divine_favor(me, now, in_combo)
	local ok, df = H.can_cast(me, "divine_favor", false)
	if not ok or not df or (now - state.last_df_t) < 0.35 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local cr = H.cast_range(me, df, K.SPELLS.divine_favor, "divine_favor")
	local thr = ui.df_hp:Get() or 62
	local best, best_hp = nil, 101
	for ai, atr in pairs(state.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.has_df
			and not NPC.HasState(atr.u, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
			and H.dist2d(mp, atr.pos) <= cr then
			local n_en = H.count_enemies(atr.pos, 950)
			local danger = (n_en > 0) or (atr.dot > 0) or (H.incoming_dmg(ai, now, 0.8) > 0)
			local want = (in_combo and ui.df_combo:Get() and n_en > 0 and atr.hp_pct <= 92)
				or (ui.df_auto:Get() and ((danger and atr.hp_pct <= thr) or (atr.hp_pct <= math.min(thr, 38))))
			if want and atr.hp_pct < best_hp then best_hp = atr.hp_pct; best = atr end
		end
	end
	if best then
		local sent, sent_ent = H.cast_hero(me, "divine_favor", best.u, best.pos, true)
		if sent then H.begin_pending(me, "divine_favor", sent_ent, now); return true end
	end
	return false
end

function H.run_support_items(me, now, in_combo)
	if not ui.items_on:Get() or (now - state.last_sup_t) < 0.18 then return false end
	if H.is_hog_channel(me) or (not in_combo and H.is_stealth(me)) then return false end
	local mp = Entity.GetAbsOrigin(me)
	local my_hp = H.hp_pct(me)
	local heal_thr = ui.sup_heal_hp:Get() or 68
	local save_thr = ui.sup_save_hp:Get() or 58
	local aoe_min = ui.sup_aoe_min:Get() or 2
	local near_en = H.count_enemies(mp, 1050)
	local save_allies = ui.sup_allies:Get()
	local hurt_near, low_a, dispel_a, invis_a, force_a = 0, nil, nil, nil, nil
	local low_hp = 101

	for ai, atr in pairs(state.allies) do
		if atr.alive and atr.pos and not atr.invuln then
			local d = H.dist2d(mp, atr.pos)
			if d <= 1200 then
				local n_en = H.count_enemies(atr.pos, 900)
				local danger = (n_en > 0) or (atr.dot > 0) or (H.incoming_dmg(ai, now, 0.6) > 0)
				if danger and atr.hp_pct <= heal_thr then hurt_near = hurt_near + 1 end
				if (save_allies or H.same(atr.u, me)) and danger then
					if atr.hp_pct < low_hp then low_hp = atr.hp_pct; low_a = atr end
					if (atr.silenced or atr.rooted or atr.stunned or atr.has_purge) and not atr.has_lotus and d <= 900 then dispel_a = atr end
					if not atr.has_glimmer and not NPC.HasState(atr.u, Enum.ModifierState.MODIFIER_STATE_INVISIBLE) and atr.hp_pct <= save_thr and d <= 600 then invis_a = atr end
					if atr.hp_pct <= math.min(40, save_thr) and n_en > 0 and d <= 550 then force_a = atr end
				end
			end
		end
	end

	for _, menu_nm in ipairs(ui.sup_items:ListEnabled() or {}) do
		local id = K.ITEM_BY_MENU[menu_nm]
		local def = id and K.ITEMS[id] or nil
		if id and def then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local cr = H.cast_range(me, ent, def, id)
				local fire, tgt, pos = false, nil, mp
				if id == "greaves" then fire = (hurt_near >= 1) or (near_en > 0 and NPC.IsSilenced(me))
				elseif id == "mekansm" then fire = (hurt_near >= 1) and not NPC.HasModifier(me, "modifier_item_mekansm_noheal")
				elseif id == "bearing" or id == "drums" then fire = (in_combo and near_en > 0)
				elseif id == "pipe" then fire = (near_en >= aoe_min) and not NPC.HasModifier(me, "modifier_item_pipe_barrier")
				elseif id == "crimson" then fire = (near_en >= aoe_min) and not NPC.HasModifier(me, "modifier_item_crimson_guard_extra")
				elseif id == "arcane_boots" then fire = H.mp_pct(me) <= 68
				elseif id == "holy_locket" and low_a and low_hp <= heal_thr and H.dist2d(mp, low_a.pos) <= cr and (Item.GetCurrentCharges(ent) or 0) >= 8 then
					fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "solar" and low_a and not low_a.has_solar and (low_hp <= save_thr or (in_combo and low_hp <= 92)) and H.dist2d(mp, low_a.pos) <= cr then
					fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "pavise" and low_a and not low_a.has_pavise and low_hp <= save_thr and H.dist2d(mp, low_a.pos) <= cr then
					fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "glimmer" and invis_a then fire, tgt, pos = true, invis_a.u, invis_a.pos
				elseif id == "lotus" and dispel_a then fire, tgt, pos = true, dispel_a.u, dispel_a.pos
				elseif id == "force_staff" and force_a and Entity.GetRotation then
					local rot = Entity.GetRotation(force_a.u)
					local fwd = rot and rot:GetForward() or nil
					local fnt = H.fountain_pos(state.my_team)
					local dx, dy = H.norm2d(fnt.x - force_a.pos.x, fnt.y - force_a.pos.y)
					if fwd and (fwd.x * dx + fwd.y * dy) >= 0.45 then fire, tgt, pos = true, force_a.u, force_a.pos end
				elseif id == "ghost" then fire = near_en > 0 and my_hp <= math.min(45, save_thr) and not NPC.HasModifier(me, "modifier_ghost_state")
				elseif id == "bkb" then fire = in_combo and near_en >= 2 and my_hp <= math.min(48, save_thr)
				end
				if fire then
					local sent, sent_ent = H.cast_hero(me, id, tgt, pos, true)
					if sent then state.last_sup_t = now; H.begin_pending(me, id, sent_ent, now); return true end
				end
			end
		end
	end

	-- Defensive neutrals
	for _, menu_nm in ipairs(ui.neu_def:ListEnabled() or {}) do
		local id = K.ITEM_BY_MENU[menu_nm]
		if id then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local fire, tgt, pos = false, me, mp
				if id == "minotaur_horn" then fire = near_en > 0 and my_hp <= save_thr
				elseif id == "ash_legion_shield" then fire = near_en > 0 and my_hp <= save_thr + 15
				elseif id == "seeds_of_serenity" then fire = my_hp <= save_thr; tgt = nil
				elseif id == "polliwog_charm" then fire = my_hp <= save_thr + 15
				elseif id == "mana_draught" then fire = (not in_combo) and H.mp_pct(me) <= 55
				end
				if fire then
					local sent, sent_ent = H.cast_hero(me, id, tgt, pos, true)
					if sent then state.last_sup_t = now; H.begin_pending(me, id, sent_ent, now); return true end
				end
			end
		end
	end
	return false
end

function H.run_wand(me, now)
	if not ui.wand_auto:Get() or (now - state.last_wand_t) < 0.35 then return false end
	if H.is_disabled(me, false) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then return false end
	if H.hp_pct(me) > (ui.wand_hp:Get() or 28) then return false end
	if H.count_enemies(Entity.GetAbsOrigin(me), 950) == 0 then return false end
	for _, nm in ipairs({ "item_holy_locket", "item_magic_wand", "item_magic_stick", "item_faerie_fire" }) do
		local it = NPC.GetItem(me, nm, true)
		if it and Entity.IsAbility(it) and Item.IsItemEnabled(it) and (Ability.GetCooldown(it) or 0) <= 0.05 then
			local ch = Item.RequiresCharges(it) and (Item.GetCurrentCharges(it) or 0) or 1
			if ch > 0 then
				Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
				state.last_wand_t = now
				return true
			end
		end
	end
	return false
end

-- ============================================================================
-- Auto Interrupt & Killsteal (Chen 7.42a + Controlled Units)
-- ============================================================================
function H.run_interrupt(me, now)
	if not ui.int_on:Get() or H.is_hog_channel(me) or H.tick_pending(now) then return false end
	local mp = Entity.GetAbsOrigin(me)
	local tools = ui.int_tools:ListEnabled() or {}
	if #tools == 0 or not mp then return false end
	local want_tp, want_ch = ui.int_tp:Get(), ui.int_chan:Get()
	local units = H.get_units(me, now)

	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and not tr.immune and tr.pos then
			if (want_tp and tr.tp) or (want_ch and tr.chan) then
				for _, mname in ipairs(tools) do
					if (mname == K.ITEMS.hex.menu or mname == K.ITEMS.eul.menu) and not tr.linken and not tr.lotus then
						local id = (mname == K.ITEMS.hex.menu) and "hex" or (H.can_cast(me, "wind_waker", false) and "wind_waker" or "eul")
						local ok, it = H.can_cast(me, id, false)
						if ok and it and H.dist2d(mp, tr.pos) <= H.cast_range(me, it, K.ITEMS[id], id) + 20 then
							local sent, sent_ent = H.cast_hero(me, id, tr.u, tr.pos, true)
							if sent then H.begin_pending(me, id, sent_ent, now); return true end
						end
					else
						local wanted = nil
						if mname == "Centaur War Stomp" then wanted = "centaur_khan_war_stomp"
						elseif mname == "Dark Troll Ensnare" then wanted = "dark_troll_warlord_ensnare"
						elseif mname == "Mud Golem Boulder" then wanted = "mud_golem_hurl_boulder"
						elseif mname == "Wildwing Hurricane" then wanted = "enraged_wildkin_hurricane"
						elseif mname == "Frog Stun" then wanted = "frogmen_congregation_of_the_deep"
						elseif mname == "Ogre Smash" then wanted = "ogre_bruiser_ogre_smash" end
						if wanted then
							for ui_i = 1, #units do
								local c = units[ui_i]
								if c.pos then
									for si = 1, #c.spells do
										local sp = c.spells[si]
										local match = (sp.name == wanted)
											or (mname == "Mud Golem Boulder" and sp.name == "mud_golem_hurl_big_boulder")
											or (mname == "Frog Stun" and (sp.name == "frogmen_tendrils_of_the_deep" or sp.name == "frogmen_arm_of_the_deep"))
										if match and H.unit_can_cast(c, sp, now) then
											local d = H.dist2d(c.pos, tr.pos)
											local cr = Ability.GetCastRange(sp.ab) or sp.def.range or sp.def.radius or 500
											if sp.def.target == "none" and d <= (sp.def.radius or 250) then
												if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab, true) then
													state.unit_spell_cd[sp.ab_idx] = now + 0.55; return true
												end
											elseif sp.def.target == "enemy" and d <= cr then
												if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, tr.u, tr.pos, sp.ab, true) then
													state.unit_spell_cd[sp.ab_idx] = now + 0.55; return true
												end
											elseif sp.def.target == "point" and d <= cr then
												if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, tr.pos, sp.ab, true) then
													state.unit_spell_cd[sp.ab_idx] = now + 0.55; return true
												end
											elseif sp.def.target == "vector_unit" and d <= cr then
												H.cast_hurricane(c, sp, tr.u, tr.pos, H.extend2d(c.pos, tr.pos, 400), now); return true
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

function H.total_burst_dmg(me, tr, now)
	if not tr or not tr.alive or not tr.pos or tr.is_ill or tr.immune then return 0 end
	local mp = Entity.GetAbsOrigin(me)
	local d = H.dist2d(mp, tr.pos)
	local total = 0
	local ok_p, pen = H.can_cast(me, "penitence", false)
	if ok_p and pen and not tr.linken and d <= H.cast_range(me, pen, K.SPELLS.penitence, "penitence") then
		total = total + H.penitence_damage(me)
	end
	if ui.items_on:Get() and ui.off_items:Get(K.ITEMS.shiva.menu) then
		local ok_s, sh = H.can_cast(me, "shiva", true)
		if ok_s and sh and d <= 780 then
			local raw = (Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(sh, "blast_damage")) or 225
			if raw <= 0 then raw = 225 end
			total = total + H.mitigate(tr.u, raw * (1 + ((NPC.GetSpellAmplification and NPC.GetSpellAmplification(me)) or 0)), "magic")
		end
	end
	local z_amp = H.zealot_spell_amp(me)
	local units = H.get_units(me, now)
	for i = 1, #units do
		local c = units[i]
		if c.pos then
			for j = 1, #c.spells do
				local sp = c.spells[j]
				if sp.def.dmg and H.unit_can_cast(c, sp, now) and H.dist2d(c.pos, tr.pos) <= (Ability.GetCastRange(sp.ab) or sp.def.range or 700) then
					local raw = ((Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(sp.ab, "damage")) or sp.def.dmg) * (1 + z_amp)
					total = total + H.mitigate(tr.u, raw, "magic")
				end
			end
		end
	end
	return total
end

function H.run_killsteal(me, now)
	if not ui.ks_on:Get() or H.is_hog_channel(me) or H.tick_pending(now) then return false end
	local mp = Entity.GetAbsOrigin(me)
	local tools = ui.ks_tools:ListEnabled() or {}
	if #tools == 0 or not mp then return false end
	local z_amp = H.zealot_spell_amp(me)
	local units = H.get_units(me, now)

	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and not tr.immune and tr.pos
			and not NPC.HasAegis(tr.u) and not H.has_mod_set(tr.u, K.NO_KS_MODS) then
			local d = H.dist2d(mp, tr.pos)
			for _, mname in ipairs(tools) do
				if mname == K.SPELLS.penitence.menu and not tr.linken and not tr.lotus then
					local ok, pen = H.can_cast(me, "penitence", false)
					if ok and pen and d <= H.cast_range(me, pen, K.SPELLS.penitence, "penitence") and H.penitence_damage(me) >= (tr.hp + 8) then
						local sent, sent_ent = H.cast_hero(me, "penitence", tr.u, tr.pos, true)
						if sent then H.begin_pending(me, "penitence", sent_ent, now); return true end
					end
				elseif mname == K.ITEMS.shiva.menu then
					local ok, sh = H.can_cast(me, "shiva", true)
					if ok and sh and d <= 780 then
						local raw = ((Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(sh, "blast_damage")) or 225)
							* (1 + ((NPC.GetSpellAmplification and NPC.GetSpellAmplification(me)) or 0))
						if H.mitigate(tr.u, raw, "magic") >= (tr.hp + 10) then
							local sent, sent_ent = H.cast_hero(me, "shiva", nil, nil, true)
							if sent then H.begin_pending(me, "shiva", sent_ent, now); return true end
						end
					end
				elseif mname == K.ITEMS.ethereal.menu and not tr.linken and not tr.lotus then
					local ok, eb = H.can_cast(me, "ethereal", false)
					if ok and eb and d <= H.cast_range(me, eb, K.ITEMS.ethereal, "ethereal") then
						local raw = 125 + ((Hero and Hero.GetIntellectTotal and Hero.GetIntellectTotal(tr.u)) or 50) * 1.5
						if H.mitigate(tr.u, raw, "magic") >= (tr.hp + 12) then
							local sent, sent_ent = H.cast_hero(me, "ethereal", tr.u, tr.pos, true)
							if sent then H.begin_pending(me, "ethereal", sent_ent, now); return true end
						end
					end
				else
					local wanted = nil
					if mname == "Harpy Chain Lightning" then wanted = "harpy_storm_chain_lightning"
					elseif mname == "Satyr Shockwave" then wanted = "satyr_hellcaller_shockwave"
					elseif mname == "Mud Golem Boulder" then wanted = "mud_golem_hurl_boulder"
					elseif mname == "Black Dragon Fireball" then wanted = "black_dragon_fireball"
					elseif mname == "Warpine Seed Shot" then wanted = "warpine_raider_seed_shot" end
					if wanted then
						for ci = 1, #units do
							local c = units[ci]
							if c.pos then
								for si = 1, #c.spells do
									local sp = c.spells[si]
									local match = (sp.name == wanted) or (wanted == "mud_golem_hurl_boulder" and sp.name == "mud_golem_hurl_big_boulder")
									if match and H.unit_can_cast(c, sp, now) and H.dist2d(c.pos, tr.pos) <= (Ability.GetCastRange(sp.ab) or sp.def.range or 700) then
										local raw = ((Ability.GetLevelSpecialValueFor and Ability.GetLevelSpecialValueFor(sp.ab, "damage")) or sp.def.dmg or 150) * (1 + z_amp)
										if H.mitigate(tr.u, raw, "magic") >= (tr.hp + 10) then
											if sp.def.target == "point" then
												local pred = H.predict_pos(tr, 0.45) or tr.pos
												if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, sp.ab, true) then
													state.unit_spell_cd[sp.ab_idx] = now + 0.55; return true
												end
											else
												if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, tr.u, tr.pos, sp.ab, true) then
													state.unit_spell_cd[sp.ab_idx] = now + 0.50; return true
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
-- Combo, Target Selector, Creep Chain-CC & Hit & Run
-- ============================================================================
function H.select_target(me, active, now)
	local rad = ui.target_rad:Get() or 1300
	local mp = Entity.GetAbsOrigin(me)
	local eff = math.max(rad, 1500)
	if active and state.locked_target then
		local tr = state.enemies[state.locked_target]
		if tr and tr.alive and not tr.invuln and not tr.out and tr.pos and H.dist2d(mp, tr.pos) <= eff + 400 then
			state.preview_target = tr.u
			return tr
		end
		state.locked_target = nil
	end
	local cursor = Input.GetWorldCursorPos()
	local best, best_sc = nil, math.huge
	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.invuln and not tr.out and tr.pos and (not tr.is_ill or ui.uc_types:Get("Illusions")) then
			local dh = H.dist2d(mp, tr.pos)
			local dc = cursor and H.dist2d(cursor, tr.pos) or dh
			if dh <= eff and dc <= rad then
				local sc = tr.is_ill and (dc * 1.4) or dc
				if sc < best_sc then best_sc = sc; best = tr end
			end
		end
	end
	state.preview_target = best and best.u or nil
	state.locked_target = (active and best) and best.idx or nil
	return best
end

function H.cc_remaining(tr, now)
	local rem = 0
	local cf = state.cc_flight[tr.idx]
	if cf and cf.cc_end > now then rem = math.max(rem, cf.cc_end - now) end
	local mods = NPC.GetModifiers(tr.u)
	if mods then
		for i = 1, #mods do
			local m = mods[i]
			local nm = Modifier.GetName(m) or ""
			if nm:find("stun", 1, true) or nm:find("hex", 1, true) or nm:find("ensnare", 1, true)
				or nm:find("root", 1, true) or nm:find("sheep", 1, true) or nm:find("frostbite", 1, true) then
				local r = (Modifier.GetRemainingTime and Modifier.GetRemainingTime(m)) or 0
				if r > rem then rem = r end
			end
		end
	end
	return rem
end

function H.run_units_combo(me, tr, now, harass_only)
	local units = H.get_units(me, now)
	if #units == 0 or not tr or not tr.pos then return end
	local mp = Entity.GetAbsOrigin(me)
	local gap = ui.uc_chain_gap:Get() or 0.12
	local cc_rem = H.cc_remaining(tr, now)
	local chain_on = (not harass_only) and ui.uc_chain_cc:Get()

	for i = 1, #units do
		local c = units[i]
		-- Skip units explicitly assigned to Push/Stack/Farm unless holding full combo near them
		local is_busy = (c.mode == K.UNIT_MODES.PUSH_NEAR or c.mode == K.UNIT_MODES.PUSH_MAX or c.mode == K.UNIT_MODES.STACK or c.mode == K.UNIT_MODES.FARM)
		if c.pos and ((not is_busy) or H.dist2d(c.pos, tr.pos) <= 950) then
			local d = H.dist2d(c.pos, tr.pos)
			local acted = false
			if (not tr.cyclone) and (not tr.invuln) and (not tr.out) then
				for j = 1, #c.spells do
					local sp = c.spells[j]
					local def = sp.def
					if H.unit_can_cast(c, sp, now) then
						local allow = true
						if harass_only then
							allow = (sp.name == "harpy_storm_chain_lightning" or sp.name == "satyr_hellcaller_shockwave"
								or sp.name == "satyr_trickster_purge" or sp.name == "warpine_raider_seed_shot")
						end
						if allow then
							if def.role == "cc" then
								if (not chain_on) or tr.immune or (tr.linken and def.target == "enemy") or cc_rem > gap then allow = false end
							elseif def.role == "purge" then
								if (not ui.uc_buffs:Get()) or tr.immune or ((not tr.has_purge) and (not tr.is_ill) and cc_rem > 0.2) then allow = false end
							elseif def.role == "displace" then
								if (not ui.uc_hurricane:Get()) or tr.immune or (mp and H.dist2d(mp, tr.pos) <= 450) then allow = false end
							elseif def.role == "buff" or def.role == "heal" or def.role == "shield" or def.role == "vision" or def.role == "zone" then
								allow = false
							elseif def.role == "nuke" or def.role == "debuff" or def.role == "disarm" then
								if tr.immune then allow = false end
							end
						end
						if allow then
							local cr = Ability.GetCastRange(sp.ab) or def.range or 600
							if def.target == "none" and d <= ((def.radius or 250) - 30) then
								if H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, nil, nil, sp.ab, true) then
									state.unit_spell_cd[sp.ab_idx] = now + 0.55
									if def.role == "cc" then
										local fin = now + (def.cp or 0.35) + (def.cc_dur or 1.4) + 0.1
										state.cc_flight[tr.idx] = { cc_end = fin, expire_at = fin + 0.2 }
										cc_rem = def.cc_dur or 1.4
									end
									acted = true; break
								end
							elseif def.target == "enemy" or def.target == "both" then
								if d <= cr + 15 and H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, tr.u, tr.pos, sp.ab, true) then
									state.unit_spell_cd[sp.ab_idx] = now + 0.50
									if def.role == "cc" then
										local t = (def.cp or 0.3) + (def.speed and (d / def.speed) or 0.2)
										state.cc_flight[tr.idx] = { cc_end = now + t + (def.cc_dur or 1.4), expire_at = now + t + (def.cc_dur or 1.4) + 0.2 }
										cc_rem = def.cc_dur or 1.4
									end
									acted = true; break
								end
							elseif def.target == "point" then
								local pred = H.predict_pos(tr, math.min(1.1, (def.cp or 0.35) + 0.3)) or tr.pos
								if H.dist2d(c.pos, pred) <= cr + 15 and H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, pred, sp.ab, true) then
									state.unit_spell_cd[sp.ab_idx] = now + 0.55
									if def.role == "cc" then
										state.cc_flight[tr.idx] = { cc_end = now + 0.8 + (def.cc_dur or 1.5), expire_at = now + 1.0 + (def.cc_dur or 1.5) }
										cc_rem = def.cc_dur or 1.5
									end
									acted = true; break
								end
							elseif def.target == "vector_unit" and mp and d <= cr + 15 then
								H.cast_hurricane(c, sp, tr.u, tr.pos, H.extend2d(tr.pos, mp, 420), now)
								acted = true; break
							end
						end
					end
				end
			end

			if not acted then
				local spd_sq = (tr.vx or 0) * (tr.vx or 0) + (tr.vy or 0) * (tr.vy or 0)
				if (not harass_only) and ui.uc_bodyblock:Get() and c.atk_range <= 250 and (not tr.stunned) and (not tr.rooted)
					and spd_sq > (185 * 185) and (i % 2 == 0) and d <= 420 then
					H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, H.predict_pos(tr, 0.35) or tr.pos, nil, false)
				else
					H.unit_order(c, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, tr.u, tr.pos, nil, false)
				end
			end
		end
	end
end

function H.try_hitrun(me, tr, now)
	if H.is_hog_channel(me) or state.pending_cast or H.queue_len() >= 2 then return end
	local mp = Entity.GetAbsOrigin(me)
	local ms = ui.move_mode:Get()
	if not tr or not tr.pos then
		if ms == 1 and (now - state.last_move_t) >= 0.22 then
			local cp = Input.GetWorldCursorPos()
			if cp and ((not state.last_move_pos) or H.dist2d(cp, state.last_move_pos) > 45) then
				NPC.MoveTo(me, cp, false, false, false, false, K.ORDER_ID, false)
				state.last_move_t = now; state.last_move_pos = H.copy_vec(cp)
			end
		end
		return
	end

	local d = H.dist2d(mp, tr.pos)
	local atk_r = (NPC.GetAttackRange(me) or 650) + (NPC.GetAttackRangeBonus(me) or 0)
	if (not tr.invuln) and (not tr.out) and not NPC.HasState(tr.u, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED) and d <= (atk_r + 160) then
		local atk_cd = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 1.2
		local since_cmd = now - state.last_atk_t
		local since_launch = now - state.last_atk_launch_t
		local attacking = (NPC.IsAttacking(me) == true)
		local changed = (state.last_atk_tgt ~= tr.idx)

		if ui.hitrun:Get() then
			local atk_pt = H.clamp(atk_cd * 0.35, 0.24, 0.48)
			local ready = since_launch >= math.max(0.25, atk_cd - atk_pt)
			local pending = state.last_atk_t > state.last_atk_launch_t
			if pending and (not changed) and (attacking or since_cmd < atk_cd * 0.7) then return end
			if ready and state.my_player and (not attacking or changed or since_cmd >= 0.65) and since_cmd >= 0.18 then
				Player.AttackTarget(state.my_player, me, tr.u, false, false, false, K.ORDER_ID, false)
				state.last_atk_t = now; state.last_atk_tgt = tr.idx
				return
			end
			if (not ready) and (not pending) and (not attacking) and since_launch >= 0.05 and (now - state.last_move_t) >= 0.20 and ms ~= 2 then
				local dst = (ms == 1 and Input.GetWorldCursorPos()) or H.predict_pos(tr, 0.18) or tr.pos
				local stop_r = math.max(120, atk_r * ((ui.keep_dist:Get() or 70) / 100.0))
				if ms == 0 and d <= stop_r then dst = H.extend2d(tr.pos, mp, stop_r) end
				if dst and ((not state.last_move_pos) or H.dist2d(dst, state.last_move_pos) > 42 or (now - state.last_move_t) >= 0.55) then
					NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
					state.last_move_t = now; state.last_move_pos = H.copy_vec(dst)
				end
				return
			end
		elseif state.my_player and (not attacking or changed) and since_cmd >= 0.25 then
			Player.AttackTarget(state.my_player, me, tr.u, false, false, false, K.ORDER_ID, false)
			state.last_atk_t = now; state.last_atk_tgt = tr.idx
			return
		end
	end

	if ms ~= 2 and (now - state.last_move_t) >= 0.22 then
		local dst = (ms == 1 and Input.GetWorldCursorPos()) or tr.pos
		if dst and ((not state.last_move_pos) or H.dist2d(dst, state.last_move_pos) > 45 or (now - state.last_move_t) >= 0.55) then
			local stop_r = math.max(120, atk_r * ((ui.keep_dist:Get() or 70) / 100.0))
			if ms == 0 and d <= stop_r then return end
			NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
			state.last_move_t = now; state.last_move_pos = H.copy_vec(dst)
		end
	end
end

function H.run_combo(me, tr, now, harass_only)
	if H.tick_pending(now) then return end
	if not tr then H.try_hitrun(me, nil, now); return end
	H.run_units_combo(me, tr, now, harass_only)
	if H.is_hog_channel(me) and ui.protect_scepter:Get() then return end

	if not harass_only then
		H.run_support_items(me, now, true)
	end
	local mp = Entity.GetAbsOrigin(me)
	local d = H.dist2d(mp, tr.pos)

	-- Linken break
	if (not harass_only) and tr.linken and ui.items_on:Get() then
		for _, nm in ipairs(ui.linken_items:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			if id then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and d <= H.cast_range(me, ent, K.ITEMS[id], id) + 15 then
					local sent, sent_ent = H.cast_hero(me, id, tr.u, tr.pos, true)
					if sent then H.begin_pending(me, id, sent_ent, now); return end
				end
			end
		end
	end

	-- 1. Penitence (Patch 7.42a Pure Dmg + Slow + AS)
	if (harass_only or ui.penitence_first:Get()) and not tr.linken then
		local ok, pen = H.can_cast(me, "penitence", false)
		if ok and pen and d <= H.cast_range(me, pen, K.SPELLS.penitence, "penitence") + 15 then
			local sent, sent_ent = H.cast_hero(me, "penitence", tr.u, tr.pos, true)
			if sent then H.begin_pending(me, "penitence", sent_ent, now); return end
		end
	end

	if harass_only then H.try_hitrun(me, tr, now); return end

	-- 2. Divine Favor
	if ui.df_combo:Get() and H.run_divine_favor(me, now, true) then return end

	-- 3. Offensive Items & Neutrals
	if ui.items_on:Get() and not tr.cyclone and not tr.invuln then
		local cc_rem = H.cc_remaining(tr, now)
		for _, nm in ipairs(ui.off_items:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			local def = id and K.ITEMS[id] or nil
			if id and def and (id ~= "eul" and id ~= "wind_waker" or tr.tp or tr.chan) then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and d <= H.cast_range(me, ent, def, id) + (def.aoe or 15) then
					local skip = (id == "hex" and cc_rem > 0.35)
						or ((id == "atos" or id == "gleipnir") and cc_rem > 0.35)
						or ((id == "orchid" or id == "bloodthorn") and (NPC.HasModifier(tr.u, "modifier_bloodthorn_debuff") or NPC.HasModifier(tr.u, "modifier_orchid_malevolence_debuff")))
						or (id == "nullifier" and NPC.HasModifier(tr.u, "modifier_item_nullifier_mute"))
						or (id == "veil" and NPC.HasModifier(tr.u, "modifier_item_veil_of_discord_debuff"))
					if not skip and not (tr.linken and def.target == "enemy" and id == "hex") then
						local tgt = (def.target == "enemy") and tr.u or nil
						local pos = (def.target == "point") and (H.predict_pos(tr, 0.2) or tr.pos) or tr.pos
						local sent, sent_ent = H.cast_hero(me, id, tgt, pos, true)
						if sent then
							H.begin_pending(me, id, sent_ent, now)
							if not K.INSTANT_SELF[id] then return end
						end
					end
				end
			end
		end
		for _, nm in ipairs(ui.neu_off:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			local def = id and K.ITEMS[id] or nil
			if id and def then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and d <= H.cast_range(me, ent, def, id) + (def.aoe or 15) then
					local tgt = (def.target == "enemy") and tr.u or nil
					local sent, sent_ent = H.cast_hero(me, id, tgt, tr.pos, true)
					if sent then H.begin_pending(me, id, sent_ent, now); if not K.INSTANT_SELF[id] then return end end
				end
			end
		end
	end

	H.try_hitrun(me, tr, now)
end

-- ============================================================================
-- Interactive Unit Control Panel & World Visuals + Conflict Banner
-- ============================================================================
function H.check_conflict()
	local clk = os.clock()
	if (clk - state.builtin_checked) < 0.30 then return end
	state.builtin_checked = clk
	if not ui.enable:Get() then state.builtin_conflict = false; return end
	if (not state.builtin_widget) and Menu and type(Menu.Find) == "function" then
		state.builtin_widget = Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Chen", "Main Settings", "Main", "Enable")
	end
	local active = false
	if state.builtin_widget and type(state.builtin_widget.Get) == "function" then
		local ok, v = pcall(state.builtin_widget.Get, state.builtin_widget)
		if ok and v == true then active = true end
	end
	state.builtin_conflict = active
end

function R.init()
	if R.ready then return end
	R.fb = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	R.fn = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not R.fn or R.fn == 0 then R.fn = R.fb end
	R.hog_img = Render.LoadImage and Render.LoadImage(K.SPELLS.hand_of_god.icon) or nil
	R.ready = true
end

function R.theme()
	local s = (Menu and type(Menu.Style) == "function" and Menu.Style()) or {}
	return {
		bg = s.main_background or Color(16, 19, 27, 232),
		card = s.group_background or Color(24, 29, 41, 225),
		btn = s.button_background or Color(36, 42, 58, 225),
		line = s.outline or Color(255, 255, 255, 34),
		ac = s.primary or Color(86, 224, 172, 255),
		txt = s.active_widgets_text or Color(240, 244, 252, 255),
		sub = s.primary_widgets_text or Color(160, 172, 194, 225),
	}
end

function R.draw_pill(x, y, title, col, sub)
	local s1 = Render.TextSize(R.fb, 11, title)
	local s2 = sub and Render.TextSize(R.fn, 10, sub) or Vec2(0, 0)
	local w = math.max(s1.x, s2.x) + 16
	local h = sub and 30 or 18
	local bx, by = math.floor(x - w * 0.5), math.floor(y - h * 0.5)
	Render.FilledRect(Vec2(bx, by), Vec2(bx + w, by + h), Color(12, 15, 22, 225), 5)
	Render.Rect(Vec2(bx, by), Vec2(bx + w, by + h), col, 5, Enum.DrawFlags.None, 1.2)
	Render.Text(R.fb, 11, title, Vec2(bx + math.floor((w - s1.x) * 0.5), by + 3), col)
	if sub then
		Render.Text(R.fn, 10, sub, Vec2(bx + math.floor((w - s2.x) * 0.5), by + 16), Color(235, 240, 248, 240))
	end
end

function R.draw_panel(me, scr, now)
	state.pnl_hits = {}
	if not ui.panel_on:Get() then return end
	local th = R.theme()
	local compact = ui.panel_compact:Get()
	local units = H.get_units(me, now)
	local w = compact and 262 or 318
	local hdr_h = 26
	local bar_h = 26
	local row_h = compact and 24 or 30
	local max_rows = math.min(#units, 10)
	local h = hdr_h + bar_h + math.max(1, max_rows) * row_h + 10

	if not state.pnl_x then state.pnl_x = math.floor(scr.x * 0.015) end
	if not state.pnl_y then state.pnl_y = math.floor(scr.y * 0.30) end
	local px = H.clamp(state.pnl_x, 4, math.max(4, scr.x - w - 4))
	local py = H.clamp(state.pnl_y, 4, math.max(4, scr.y - h - 4))
	if state.pnl_drag and not ui.panel_lock:Get() then
		local mx, my = Input.GetCursorPos()
		px = H.clamp(mx - state.pnl_dx, 4, math.max(4, scr.x - w - 4))
		py = H.clamp(my - state.pnl_dy, 4, math.max(4, scr.y - h - 4))
		state.pnl_x = px; state.pnl_y = py
	end

	-- Panel frame
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), th.bg, 8)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), th.line, 8, Enum.DrawFlags.None, 1.0)
	Render.Text(R.fb, 11, L("cp_pnl_title") .. " (" .. #units .. ")", Vec2(px + 10, py + 7), th.txt)

	-- Global mode badge in header
	local gm = state.global_mode
	if gm and gm ~= K.UNIT_MODES.FOLLOW then
		local gm_lbl = (gm == K.UNIT_MODES.FARM and L("cp_pnl_farm_active"))
			or (gm == K.UNIT_MODES.STACK and L("cp_pnl_stack_active"))
			or L("cp_pnl_push_active")
		local gsz = Render.TextSize(R.fb, 10, gm_lbl)
		local bx = px + w - gsz.x - 18
		Render.FilledRect(Vec2(bx, py + 5), Vec2(px + w - 8, py + 21), Color(th.ac.r, th.ac.g, th.ac.b, 48), 4)
		Render.Text(R.fb, 10, gm_lbl, Vec2(bx + 5, py + 7), th.ac)
	end
	state.pnl_hdr = { x = px, y = py, w = w, h = hdr_h }

	-- ALL quick-assign buttons
	local by = py + hdr_h
	Render.Text(R.fb, 10, L("cp_pnl_all"), Vec2(px + 10, by + 6), th.sub)
	local defs = {
		{ mode = K.UNIT_MODES.FOLLOW, lbl = L("cp_pnl_follow") },
		{ mode = K.UNIT_MODES.PUSH_NEAR, lbl = L("cp_pnl_push_n") },
		{ mode = K.UNIT_MODES.PUSH_MAX, lbl = L("cp_pnl_push_m") },
		{ mode = K.UNIT_MODES.STACK, lbl = L("cp_pnl_stack") },
		{ mode = K.UNIT_MODES.FARM, lbl = L("cp_pnl_farm") },
	}
	local bw = compact and 38 or 44
	local bx0 = px + w - 8 - (#defs * (bw + 3))
	for di = 1, #defs do
		local d = defs[di]
		local bx = bx0 + (di - 1) * (bw + 3)
		local active = (state.global_mode == d.mode)
		Render.FilledRect(Vec2(bx, by + 3), Vec2(bx + bw, by + 21), active and Color(th.ac.r, th.ac.g, th.ac.b, 70) or th.btn, 4)
		Render.Rect(Vec2(bx, by + 3), Vec2(bx + bw, by + 21), active and th.ac or th.line, 4, Enum.DrawFlags.None, 1.0)
		local lsz = Render.TextSize(R.fb, 9, d.lbl)
		Render.Text(R.fb, 9, d.lbl, Vec2(bx + math.floor((bw - lsz.x) * 0.5), by + 7), active and th.ac or th.txt)
		state.pnl_hits[#state.pnl_hits + 1] = { x = bx, y = by + 3, w = bw, h = 18, all = true, mode = d.mode }
	end

	-- Per-unit rows
	local ry = by + bar_h + 2
	if max_rows == 0 then
		Render.Text(R.fn, 11, L("cp_pnl_empty"), Vec2(px + 10, ry + 4), th.sub)
		return
	end
	for i = 1, max_rows do
		local c = units[i]
		local name_w = w - 16 - (#defs * (compact and 26 or 30)) - 4
		local nm = c.label
		if #nm > (compact and 10 or 12) then nm = nm:sub(1, compact and 9 or 11) .. "." end
		Render.Text(R.fn, compact and 10 or 11, nm, Vec2(px + 10, ry + 2), th.txt)
		local hp_col = c.hp_pct > 55 and Color(92, 224, 148, 235) or (c.hp_pct > 28 and Color(255, 198, 72, 235) or Color(255, 86, 98, 240))
		local bar_w = math.max(36, name_w - 6)
		Render.FilledRect(Vec2(px + 10, ry + row_h - 8), Vec2(px + 10 + bar_w, ry + row_h - 5), Color(255, 255, 255, 22), 2)
		Render.FilledRect(Vec2(px + 10, ry + row_h - 8), Vec2(px + 10 + math.max(2, math.floor(bar_w * H.clamp(c.hp_pct / 100, 0, 1))), ry + row_h - 5), hp_col, 2)

		local ubw = compact and 23 or 27
		local ubx0 = px + w - 8 - (#defs * (ubw + 3))
		for di = 1, #defs do
			local d = defs[di]
			local ux = ubx0 + (di - 1) * (ubw + 3)
			local is_act = (c.mode == d.mode)
			local txt = ({ "F", "P", "M", "S", "J" })[di]
			Render.FilledRect(Vec2(ux, ry + 3), Vec2(ux + ubw, ry + row_h - 6), is_act and Color(th.ac.r, th.ac.g, th.ac.b, 75) or th.btn, 3)
			Render.Rect(Vec2(ux, ry + 3), Vec2(ux + ubw, ry + row_h - 6), is_act and th.ac or th.line, 3, Enum.DrawFlags.None, 1.0)
			local tsz = Render.TextSize(R.fb, 9, txt)
			Render.Text(R.fb, 9, txt, Vec2(ux + math.floor((ubw - tsz.x) * 0.5), ry + math.floor((row_h - 9) * 0.5) - 1), is_act and th.ac or th.sub)
			state.pnl_hits[#state.pnl_hits + 1] = { x = ux, y = ry + 3, w = ubw, h = row_h - 9, unit_idx = c.idx, mode = d.mode }
		end
		ry = ry + row_h
	end
end

function R.draw_world(me, scr, now)
	if not ui.vis_on:Get() then return end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end

	-- Range rings on combo/harass/persuade hold
	if ui.vis_ranges:Get() and (ui.combo_key:IsDown() or ui.harass_key:IsDown()) then
		local ok_p, pen = H.can_cast(me, "penitence", false)
		if ok_p and pen then
			local r = H.cast_range(me, pen, K.SPELLS.penitence, "penitence")
			local pts = {}
			for s = 0, 32 do
				local a = s * (math.pi * 2 / 32)
				local sp, vis = Render.WorldToScreen(Vector(mp.x + math.cos(a) * r, mp.y + math.sin(a) * r, mp.z + 10))
				if vis then pts[#pts + 1] = sp end
			end
			if #pts >= 2 then Render.PolyLine(pts, Color(96, 224, 172, 115), 1.6) end
		end
	end

	-- Camp lines for Stacking & Farming units
	if ui.vis_camps:Get() and #state.camps > 0 then
		for i = 1, #state.units do
			local c = state.units[i]
			local cid = state.unit_camp[c.idx]
			if cid and state.camps[cid] and c.pos and (c.mode == K.UNIT_MODES.STACK or c.mode == K.UNIT_MODES.FARM or ui.uc_stack_on:Get() or ui.uc_farm_on:Get()) then
				local camp = state.camps[cid]
				local sp1, v1 = Render.WorldToScreen(c.pos)
				local sp2, v2 = Render.WorldToScreen(camp.pos)
				local is_stk = (c.mode == K.UNIT_MODES.STACK or (ui.uc_stack_on:Get() and c.mode == K.UNIT_MODES.FOLLOW))
				local col = is_stk and Color(110, 220, 255, 190) or Color(255, 200, 90, 190)
				if v1 and v2 then Render.Line(sp1, sp2, col, 1.5) end
				if v2 then R.draw_pill(sp2.x, sp2.y - 16, is_stk and L("cp_hud_stack") or L("cp_hud_farm"), col, c.label) end
			end
		end
	end

	-- Killable badge
	if ui.vis_killable:Get() then
		if now >= state.killable_at then
			state.killable_at = now + 0.18
			local k = {}
			for _, tr in pairs(state.enemies) do
				if tr.alive and not tr.is_ill and tr.pos and H.dist2d(mp, tr.pos) <= 1800 and H.total_burst_dmg(me, tr, now) >= tr.hp then
					k[tr.idx] = true
				end
			end
			state.killable = k
		end
		for ei in pairs(state.killable) do
			local tr = state.enemies[ei]
			if tr and tr.alive and tr.pos then
				local sp, vis = Render.WorldToScreen(Vector(tr.pos.x, tr.pos.y, tr.pos.z + 195))
				if vis then R.draw_pill(sp.x, sp.y, L("cp_hud_killable"), Color(255, 86, 108, 245), nil) end
			end
		end
	end

	-- Target circle & tracer
	if ui.vis_target:Get() and (state.locked_target or state.preview_target) then
		local tr = state.locked_target and state.enemies[state.locked_target] or (state.preview_target and state.enemies[H.idx(state.preview_target)])
		if tr and tr.alive and tr.pos then
			local tsp, tv = Render.WorldToScreen(Vector(tr.pos.x, tr.pos.y, tr.pos.z + 16))
			local msp, mv = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z + 16))
			if tv and mv then Render.Line(msp, tsp, Color(92, 232, 178, 175), 1.8) end
			local pts = {}
			for s = 0, 22 do
				local a = s * (math.pi * 2 / 22)
				local sp, vis = Render.WorldToScreen(Vector(tr.pos.x + math.cos(a) * 68, tr.pos.y + math.sin(a) * 68, tr.pos.z + 10))
				if vis then pts[#pts + 1] = sp end
			end
			if #pts >= 2 then Render.PolyLine(pts, Color(92, 232, 178, 225), 2.2) end
		end
	end

	-- Hand of God Alert
	if ui.vis_hog:Get() and state.hog_alert and now <= state.hog_alert.until_at then
		R.draw_pill(math.floor(scr.x * 0.5), math.floor(scr.y * 0.14), L("cp_hud_save"), Color(98, 240, 156, 250), state.hog_alert.text)
	end
end

function R.draw_inv_badges(me, scr)
	state.badge_hits = {}
	if not ui.inv_badges:Get() or Menu.Opened() or not Panorama then return end
	local hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	local th = R.theme()
	for slot = 0, 5 do
		local it = NPC.GetItemByIndex(me, slot)
		if it and Entity.IsAbility(it) then
			local info = K.HUD_ITEM_MAP[Ability.GetName(it) or ""]
			if info then
				local p = (hud and hud:FindChildTraverse("inventory_slot_" .. slot)) or Panorama.GetPanelByName("inventory_slot_" .. slot, false)
				if p and p:IsValid() and p:IsVisible() then
					local b = p:GetBounds()
					if b and b.w and b.w > 12 and b.h > 12 then
						local mname = K.ITEMS[info.id].menu
						local on = false
						if info.kind == "off" then on = ui.items_on:Get() and ui.off_items:Get(mname)
						elseif info.kind == "sup" then on = ui.items_on:Get() and ui.sup_items:Get(mname)
						elseif info.kind == "neu_off" then on = ui.items_on:Get() and ui.neu_off:Get(mname)
						elseif info.kind == "neu_def" then on = ui.items_on:Get() and ui.neu_def:Get(mname) end
						local lbl = on and L("cp_badge_on") or L("cp_badge_off")
						local bw, bh = 28, 14
						local bx, by = math.floor(b.x + b.w - bw - 1), math.floor(b.y + 1)
						Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(14, 18, 26, 228), 3)
						Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), on and th.ac or th.line, 3, Enum.DrawFlags.None, 1.0)
						local lsz = Render.TextSize(R.fb, 9, lbl)
						Render.Text(R.fb, 9, lbl, Vec2(bx + math.floor((bw - lsz.x) * 0.5), by + 2), on and th.ac or th.sub)
						state.badge_hits[#state.badge_hits + 1] = { x = bx - 2, y = by - 2, w = bw + 4, h = bh + 4, info = info, mname = mname }
					end
				end
			end
		end
	end
end

function R.draw_conflict(scr)
	if not state.builtin_conflict then return end
	local t1, t2, t3 = L("cp_warn_title"), L("cp_warn_sub"), L("cp_warn_path")
	local f1, f2, f3 = math.max(32, math.floor(scr.y * 0.045)), math.max(18, math.floor(scr.y * 0.022)), math.max(15, math.floor(scr.y * 0.017))
	local s1, s2, s3 = Render.TextSize(R.fb, f1, t1), Render.TextSize(R.fn, f2, t2), Render.TextSize(R.fn, f3, t3)
	local bw = math.min(math.floor(scr.x * 0.90), math.max(s1.x, s2.x, s3.x) + 80)
	local bh = s1.y + s2.y + s3.y + 64
	local bx, by = math.floor((scr.x - bw) * 0.5), math.floor((scr.y - bh) * 0.40)
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(28, 6, 8, 232), 12)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(255, 52, 52, 248), 12, Enum.DrawFlags.None, 3.0)
	Render.Text(R.fb, f1, t1, Vec2(math.floor((scr.x - s1.x) * 0.5), by + 22), Color(255, 56, 56, 255))
	Render.Text(R.fn, f2, t2, Vec2(math.floor((scr.x - s2.x) * 0.5), by + 30 + s1.y), Color(255, 220, 220, 250))
	Render.Text(R.fn, f3, t3, Vec2(math.floor((scr.x - s3.x) * 0.5), by + 38 + s1.y + s2.y), Color(255, 165, 165, 240))
end

-- ============================================================================
-- GitHub Auto-Updater (ro33-it/Chen_pro)
-- ============================================================================
function U.parse_ver(s)
	local a, b, c = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""):match("^v?(%d+)%.(%d+)%.(%d+)$")
	return a and { tonumber(a), tonumber(b), tonumber(c) } or nil
end

function U.ver_cmp(a, b)
	if not a or not b then return 0 end
	for i = 1, 3 do if a[i] ~= b[i] then return (a[i] < b[i]) and -1 or 1 end end
	return 0
end

function U.read(path)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb"); if not f then return nil end
	local d = f:read("*a"); f:close(); return d
end

function U.write_safe(path, content)
	if not path or type(content) ~= "string" or not io or type(io.open) ~= "function" then return false end
	local orig = U.read(path)
	if orig and #orig > 0 then
		local fb = io.open(path .. ".backup", "wb")
		if fb then fb:write(orig); fb:flush(); fb:close() end
	end
	local tmp = path .. ".tmp"
	local ft = io.open(tmp, "wb")
	if not ft then return false end
	ft:write(content); ft:flush(); ft:close()
	if U.read(tmp) ~= content then return false end
	if os and type(os.rename) == "function" then
		local ok = os.rename(tmp, path)
		if not ok then os.remove(path); ok = os.rename(tmp, path) end
		if ok and U.read(path) == content then return true end
	end
	local f = io.open(path, "wb"); if not f then return false end
	f:write(content); f:flush(); f:close()
	if os and os.remove then os.remove(tmp) end
	return U.read(path) == content
end

function U.script_path()
	if debug and type(debug.getinfo) == "function" then
		local src = (debug.getinfo(1, "S") or {}).source or ""
		if src:sub(1, 1) == "@" then return src:sub(2) end
	end
	return "scripts/chen.lua"
end

function U.set_status(msg)
	if ui.upd_status and ui.upd_status.Set then pcall(ui.upd_status.Set, ui.upd_status, msg) end
end

function U.refresh_ui()
	local u = state.upd
	if u.st == "checking" then U.set_status(L("cp_upd_st_chk"))
	elseif u.st == "downloading" then U.set_status(string.format(L("cp_upd_st_dl"), tostring(u.latest or "")))
	elseif u.st == "updated" then U.set_status(string.format(L("cp_upd_st_ok"), tostring(u.latest or "")))
	elseif u.st == "available" then U.set_status(string.format(L("cp_upd_st_avail"), tostring(u.latest or "")))
	elseif u.st == "error" then U.set_status(L("cp_upd_st_err"))
	else U.set_status(string.format(L("cp_upd_st_idle"), K.VERSION)) end
	if ui.upd_reload and ui.upd_reload.Visible then ui.upd_reload:Visible(u.need_reload == true) end
end

function U.fetch(urls, idx, on_done)
	if not HTTP or type(HTTP.Request) ~= "function" then on_done(nil, "no HTTP"); return end
	if idx > #urls then on_done(nil, "all mirrors failed"); return end
	local ok = HTTP.Request("GET", urls[idx], { timeout = 8, headers = { ["User-Agent"] = "Umbrella-ChenPro" } }, function(res)
		if res and (res.code == 200 or res.status == 200) and type(res.response) == "string" and #res.response > 0 then
			on_done(res.response, nil)
		else
			U.fetch(urls, idx + 1, on_done)
		end
	end)
	if not ok then U.fetch(urls, idx + 1, on_done) end
end

function U.urls_for(file)
	local ref = state.upd.ref or "main"
	local out = {}
	for i = 1, #K.UPD_MIRRORS do
		local m = K.UPD_MIRRORS[i]
		local url = m.base .. ref .. "/" .. file
		if m.bust then url = url .. "?t=" .. tostring(math.floor(os.time())) end
		out[#out + 1] = url
	end
	return out
end

function U.install(ver)
	local u = state.upd
	if u.busy then return end
	u.busy = true; u.st = "downloading"; u.latest = ver; U.refresh_ui()
	U.fetch(U.urls_for("chen.lua"), 1, function(body, err)
		u.busy = false
		if not body or not body:find("return script", 1, true) or #body < 1000 then
			u.st = "error"; u.err = err or "invalid body"; U.refresh_ui(); return
		end
		if U.write_safe(U.script_path(), body) then
			u.st = "updated"; u.need_reload = true; u.card_open = true; u.card_mode = "updated"
		else
			u.st = "error"; u.err = "write failed"
		end
		U.refresh_ui()
	end)
end

function U.check(manual)
	local u = state.upd
	if u.busy or (ui.upd_mode:Get() == 2 and not manual) then return end
	u.busy = true; u.st = "checking"; u.checked_at = os.clock(); U.refresh_ui()
	U.fetch(U.urls_for("version.txt"), 1, function(body)
		u.busy = false
		local remote = body and body:match("v?%d+%.%d+%.%d+") or nil
		local rv, lv = U.parse_ver(remote), U.parse_ver(K.VERSION)
		if not rv then u.st = "error"; U.refresh_ui(); return end
		if U.ver_cmp(rv, lv) > 0 then
			u.latest = remote:sub(1, 1) == "v" and remote or ("v" .. remote)
			u.st = "available"
			U.fetch(U.urls_for("changelog.txt"), 1, function(cb)
				u.notes = cb and cb:sub(1, 2000) or ""
				if ui.upd_mode:Get() == 1 and not Engine.IsInGame() then U.install(u.latest)
				else u.card_open = true; u.card_mode = "update" end
				U.refresh_ui()
			end)
		else
			u.st = "idle"; U.refresh_ui()
			if manual then
				U.fetch(U.urls_for("changelog.txt"), 1, function(cb)
					u.notes = cb and cb:sub(1, 2000) or ""
					u.card_open = true; u.card_mode = "info"
				end)
			end
		end
	end)
end

function U.draw_card()
	local u = state.upd
	if not u.card_open then return end
	local scr = Render.ScreenSize()
	local th = R.theme()
	local cw, ch = math.min(540, scr.x - 60), math.min(360, scr.y - 80)
	local cx, cy = math.floor((scr.x - cw) * 0.5), math.floor((scr.y - ch) * 0.5)
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + cw, cy + ch), th.bg, 10)
	Render.Rect(Vec2(cx, cy), Vec2(cx + cw, cy + ch), th.ac, 10, Enum.DrawFlags.None, 1.5)
	Render.Text(R.fb, 16, L("cp_upd_card_title") .. " (" .. tostring(u.latest or K.VERSION) .. ")", Vec2(cx + 16, cy + 14), th.txt)

	local y = cy + 46
	local notes = (u.notes and #u.notes > 0) and u.notes or K.VERSION
	local line_no = 0
	for ln in (notes .. "\n"):gmatch("([^\n]*)\n") do
		line_no = line_no + 1
		if line_no <= 14 then
			Render.Text(R.fn, 11, ln:sub(1, 78), Vec2(cx + 16, y), th.sub)
			y = y + 17
		end
	end

	u.btns = {}
	local by = cy + ch - 40
	local function add_btn(id, bx, bw, lbl, accent)
		Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + 26), accent and Color(th.ac.r, th.ac.g, th.ac.b, 90) or th.btn, 5)
		Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + 26), accent and th.ac or th.line, 5, Enum.DrawFlags.None, 1.0)
		local sz = Render.TextSize(R.fb, 11, lbl)
		Render.Text(R.fb, 11, lbl, Vec2(bx + math.floor((bw - sz.x) * 0.5), by + 6), th.txt)
		u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = 26 }
	end
	if u.card_mode == "update" then
		add_btn("install", cx + cw - 216, 98, L("cp_upd_btn_inst"), true)
		add_btn("close", cx + cw - 110, 94, L("cp_upd_btn_later"), false)
	elseif u.card_mode == "updated" then
		add_btn("reload", cx + cw - 216, 108, L("cp_upd_btn_reload"), true)
		add_btn("close", cx + cw - 100, 84, L("cp_upd_btn_close"), false)
	else
		add_btn("close", cx + cw - 110, 94, L("cp_upd_btn_close"), false)
	end
end

function U.on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if data.key == Enum.ButtonCode.KEY_ESCAPE then u.card_open = false; return false end
		if data.key == Enum.ButtonCode.KEY_MOUSE1 then
			local mx, my = Input.GetCursorPos()
			for i = 1, #u.btns do
				local b = u.btns[i]
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "install" then U.install(u.latest)
					elseif b.id == "reload" and Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem()
					elseif b.id == "close" then u.card_open = false end
					return false
				end
			end
		end
	end
	return true
end

ui.upd_check:SetCallback(function() U.check(true) end)
ui.upd_notes:SetCallback(function()
	U.fetch(U.urls_for("changelog.txt"), 1, function(cb)
		state.upd.notes = cb and cb:sub(1, 2000) or ""
		state.upd.card_open = true; state.upd.card_mode = "info"
	end)
end)
ui.upd_reload:SetCallback(function()
	if Engine and type(Engine.ReloadScriptSystem) == "function" then Engine.ReloadScriptSystem() end
end)

-- ============================================================================
-- Umbrella Callbacks
-- ============================================================================
function script.OnScriptsLoaded()
	U.refresh_ui()
	if ui.upd_mode:Get() ~= 2 then U.check(false) end
end

function script.OnGameEnd()
	state.enemies = {}; state.allies = {}; state.incoming_projs = {}
	state.units = {}; state.unit_modes = {}; state.unit_camp = {}; state.unit_lane = {}
	state.unit_last_ord = {}; state.unit_ord_cd = {}; state.camp_empty_min = {}
	state.global_mode = nil; state.camps_loaded = false; state.camps = {}
end

function script.OnFrame()
	if state.upd.card_open then U.draw_card() end
end

function script.OnUpdate()
	if not ui.enable:Get() or not Engine.IsInGame() then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsNPC(me) or (NPC.GetUnitName(me) ~= K.HERO_NAME) then return end
	if not Entity.IsAlive(me) then state.pending_cast = nil; state.locked_target = nil; return end
	if GameRules and type(GameRules.IsPaused) == "function" and GameRules.IsPaused() then return end

	local now = H.now()
	if now + 5 < state.last_game_t then script.OnGameEnd() end
	state.last_game_t = now

	H.update_trackers(me, now)
	H.tick_vec_pending(now)

	-- Global Hand of God Save runs first!
	if H.run_hog_save(me, now) then return end
	H.run_wand(me, now)

	local blocked = Input.IsInputCaptured()
	local combo_down = (not blocked) and ui.combo_key:IsDown()
	local harass_down = (not blocked) and ui.harass_key:IsDown()
	local pers_down = (not blocked) and ui.uc_pers_key:IsDown()

	-- One-Button Toggles (Push ALL, Force Stack, Force Farm)
	local push_k = (not blocked) and ui.uc_push_toggle:IsDown()
	if push_k and not state.prev_push_key then
		local pm = (ui.uc_push_mode:Get() == 1) and K.UNIT_MODES.PUSH_MAX or K.UNIT_MODES.PUSH_NEAR
		H.set_all_units_mode(pm)
	end
	state.prev_push_key = push_k

	local stk_k = (not blocked) and ui.uc_stack_key:IsDown()
	if stk_k and not state.prev_stack_key then H.set_all_units_mode(K.UNIT_MODES.STACK) end
	state.prev_stack_key = stk_k

	local frm_k = (not blocked) and ui.uc_farm_key:IsDown()
	if frm_k and not state.prev_farm_key then H.set_all_units_mode(K.UNIT_MODES.FARM) end
	state.prev_farm_key = frm_k

	if combo_down and not state.was_combo then state.pending_cast = nil; state.was_combo = true
	elseif (not combo_down) and state.was_combo then state.was_combo = false; state.pending_cast = nil; state.locked_target = nil end

	if pers_down then H.run_persuade(me, now, true) end

	-- Active Combo / Harass
	if combo_down then
		local tr = H.select_target(me, true, now)
		H.run_combo(me, tr, now, false)
		H.run_autonomous_units(me, now, true)
		return
	end
	if harass_down then
		local tr = H.select_target(me, true, now)
		H.run_combo(me, tr, now, true)
		H.run_autonomous_units(me, now, true)
		return
	end

	state.locked_target = nil
	H.select_target(me, false, now)

	-- Passive Automations (respect manual pause)
	if (now - state.last_manual_t) >= (ui.manual_pause:Get() or 0.6) then
		if not H.is_stealth(me) then
			if H.run_interrupt(me, now) then return end
			if H.run_killsteal(me, now) then return end
			if H.run_martyrdom_742a(me, now) then return end
			if H.run_support_items(me, now, false) then return end
			if H.run_divine_favor(me, now, false) then return end
			if H.run_recall(me, now) then return end
			if H.run_zealot_742a(me, now) then return end
			if H.run_persuade(me, now, false) then return end
			H.run_unit_passive_abuses(me, now, false)
		end
	end

	-- Always keep assigned unit modes running (Push / Stack / Farm)
	H.run_autonomous_units(me, now, false)
end

function script.OnDraw()
	if not ui.enable:Get() or not Engine.IsInGame() then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsNPC(me) or (NPC.GetUnitName(me) ~= K.HERO_NAME) then return end
	H.check_conflict()
	R.init()
	local scr = Render.ScreenSize()
	local now = H.now()
	R.draw_world(me, scr, now)
	R.draw_panel(me, scr, now)
	R.draw_inv_badges(me, scr)
	R.draw_conflict(scr)
end

function script.OnKeyEvent(data)
	if U.on_key(data) == false then return false end
	if not ui.enable:Get() or not data then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end

	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		state.pnl_drag = false
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Menu.Opened() then return true end
	local mx, my = Input.GetCursorPos()

	-- Unit Control Panel clicks & drag
	for i = 1, #state.pnl_hits do
		local h = state.pnl_hits[i]
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			if h.all then H.set_all_units_mode(h.mode)
			else H.set_unit_mode(h.unit_idx, h.mode) end
			return false
		end
	end
	if state.pnl_hdr and not ui.panel_lock:Get() then
		local hd = state.pnl_hdr
		if mx >= hd.x and mx <= hd.x + hd.w and my >= hd.y and my <= hd.y + hd.h then
			state.pnl_drag = true; state.pnl_dx = mx - hd.x; state.pnl_dy = my - hd.y
			return false
		end
	end

	-- Inventory badge clicks
	for i = 1, #state.badge_hits do
		local b = state.badge_hits[i]
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
			local w = (b.info.kind == "off" and ui.off_items)
				or (b.info.kind == "sup" and ui.sup_items)
				or (b.info.kind == "neu_off" and ui.neu_off)
				or ui.neu_def
			if w then w:Set(b.mname, not w:Get(b.mname)) end
			return false
		end
	end
	return true
end

function script.OnPrepareUnitOrders(data)
	if not ui.enable:Get() or not data or data.identifier == K.ORDER_ID then return true end
	local me = Heroes.GetLocal()
	if not me or not H.is_valid_npc(me) then return true end
	if data.npc and Entity.IsEntity(data.npc) and not H.same(data.npc, me) then return true end
	local ord = data.order
	if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET then
		state.last_manual_t = H.now()
	end
	if ui.protect_scepter:Get() and H.is_hog_channel(me) then
		if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET
			or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET then
			return false
		end
	end
	return true
end

function script.OnProjectile(data)
	if not ui.enable:Get() or not data then return end
	local me = Heroes.GetLocal()
	if not me then return end
	local now = H.now()
	if data.isAttack and H.same(data.source, me) then
		state.last_atk_launch_t = now
	end
	local tgt = data.target
	if tgt and Entity.IsNPC(tgt) and Entity.IsSameTeam(me, tgt) and Entity.IsHero(tgt) and not NPC.IsIllusion(tgt) then
		if data.source and Entity.IsSameTeam(me, data.source) then return end
		local tpos = Entity.GetAbsOrigin(tgt)
		local spos = (data.source and Entity.IsEntity(data.source)) and Entity.GetAbsOrigin(data.source) or nil
		local spd = (data.moveSpeed and data.moveSpeed > 0) and data.moveSpeed or 1000
		local dist = (spos and tpos) and H.dist2d(spos, tpos) or 600
		local dmg = 90
		if data.isAttack and data.source and Entity.IsNPC(data.source) then
			local raw = (NPC.GetTrueDamage and NPC.GetTrueDamage(data.source)) or (NPC.GetMinDamage and NPC.GetMinDamage(data.source)) or 90
			if NPC.IsIllusion(data.source) then raw = raw * 0.4 end
			dmg = H.mitigate(tgt, raw, "phys")
		elseif data.ability and Entity.IsAbility(data.ability) then
			local raw = (Ability.GetDamage and Ability.GetDamage(data.ability)) or 0
			if raw <= 0 then raw = 220 end
			dmg = H.mitigate(tgt, raw, "magic")
		end
		local key = data.handle or ("p_" .. tostring(now) .. "_" .. tostring(spd))
		state.incoming_projs[key] = { tgt_idx = H.idx(tgt), dmg = dmg, impact_at = now + (dist / spd) }
	end
end

function script.OnProjectileDestroy(data)
	if data and data.handle then state.incoming_projs[data.handle] = nil end
end

return script
