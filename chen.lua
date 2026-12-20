-- Chen Pro v3.0.0 (Patch 7.42a / Umbrella v2.0)
-- Complete rewrite built on verified Umbrella APIs & real Patch 7.42a Chen mechanics:
--   * Anointed Zealot / Martyrdom multi-creep sacrifice chain & exact damage/barrier calculator
--   * Humanizer-gated Creep Controller (rate budget, selection guard, ignore clicks, stable slots)
--   * Modes: Attack Cursor, Block (Wall/Ring), Carousel, Hold, Recall, One-Button Push (Nearest/Most-Pushed/Top/Mid/Bot)
--   * Smart Auto-Stack & Auto-Farm Jungle (distinct camps, melee/ranged timing, empty-camp memory)
--   * Global Hand of God predictor, Divine Favor, Support/Item saves, Interrupt, Killsteal, Interactive Panel, GitHub Updater

local script = {}

-- ============================================================================
-- Localization (EN / RU auto-detected; NO proxy wrapper around C++ userdata)
-- ============================================================================
local i18n = {
	lang = (Menu and type(Menu.Find) == "function")
		and Menu.Find("SettingsHidden", "", "", "", "Main", "Language") or nil,
	en = {
		-- Pages & Groups
		p_main = "Main Settings",
		p_saves = "Saves & Auto",
		p_extra = "Additional Settings",
		g_core = "Core & Combat",
		g_zealot = "Zealot / Martyrdom Chain (7.42a)",
		g_items = "Items",
		g_upd = "Auto Update",
		g_hog = "Hand of God & Saves",
		g_auto = "Interrupt & Killsteal",
		g_uc = "Unit Control",
		g_uc_modes = "Unit Modes & Automation",
		g_panel = "Unit Panel & Visuals",

		-- Core
		enable = "Enable Chen Pro",
		enable_tip = "Master switch for Chen Pro v3.0.0 (Patch 7.42a).",
		gear_extra = "Extra",
		debug = "Debug log",
		debug_tip = "Print actions and diagnostics to Umbrella log.",
		manual_pause = "Manual cast pause",
		manual_pause_tip = "Pause passive hero auto-casts briefly after your manual cast.",
		protect_scepter = "Protect Scepter ult channel",
		protect_scepter_tip = "Block accidental move/attack orders during Hand of God 6s channel.",
		combo_key = "Combo key",
		combo_key_tip = "Hold: Penitence, Divine Favor, items, hit & run, creeps focus & spells.",
		harass_key = "Harass key",
		harass_key_tip = "Hold: Penitence + poke with creep harass spells.",
		penitence_first = "Penitence first",
		df_combo = "Divine Favor in combo",
		hitrun = "Hit & Run",
		keep_dist = "Keep distance %",
		target_rad = "Target search radius",
		move_mode = "Combo movement",
		mv_target = "To target",
		mv_cursor = "To cursor",
		mv_none = "Stand still",

		-- Zealot / Martyrdom 7.42a Chain
		z_show = "Show chain damage label",
		z_show_tip = "Show exact Anoint + Martyrdom sacrifice damage above visible enemy heroes.",
		z_autokill = "Martyrdom auto-killsteal",
		z_autokill_tip = "Automatically finish visible enemy hero when creep sacrifice chain is lethal (counts barriers & armor/MR).",
		z_key = "Start / cancel chain key",
		z_key_tip = "First press locks cursor enemy and waits for lethal damage; second press cancels.",
		z_ox = "Label X offset (px)",
		z_oy = "Label height above hero (px)",
		z_scale = "Label scale (%)",

		-- Items
		items_on = "Use items",
		off_items = "Offensive & control",
		sup_items = "Save & aura items",
		linken_items = "Linken breakers",
		neu_off = "Offensive neutrals",
		neu_def = "Defensive neutrals",
		wand_auto = "Auto Wand / Stick / Faerie",
		wand_hp = "Wand HP%",

		-- Updater
		upd_mode = "Mode",
		upd_ask = "Ask me",
		upd_auto = "Auto",
		upd_off = "Off",
		upd_status = "v3.0.0",
		upd_check = "Check / Update",
		upd_notes = "What's New",
		upd_reload = "Reload Scripts",
		upd_st_idle = "%s (latest)",
		upd_st_chk = "Checking...",
		upd_st_dl = "Downloading %s...",
		upd_st_ok = "Updated to %s (reload)",
		upd_st_avail = "Available: %s",
		upd_st_err = "Update error",
		upd_card_title = "Chen Pro Update",
		upd_btn_inst = "Install",
		upd_btn_later = "Later",
		upd_btn_close = "Close",
		upd_btn_reload = "Reload",

		-- Saves & Auto
		hog_on = "Hand of God auto save",
		hog_ally_hp = "Ally save HP%",
		hog_self_hp = "Self save HP%",
		hog_proj = "Predict lethal projectiles",
		hog_min_allies = "Team heal min allies",
		hog_purge = "Purge talent save (Lvl 25)",
		hog_mek_first = "Prefer Mek/Greaves nearby",
		df_auto = "Auto Divine Favor (in danger)",
		df_hp = "Divine Favor HP%",
		sup_allies = "Save allies with items",
		sup_heal_hp = "Heal / aura HP%",
		sup_save_hp = "Shield / Glimmer HP%",
		sup_aoe_min = "Pipe / Crimson min enemies",

		int_on = "Auto interrupt (Chen + creeps)",
		int_tp = "Interrupt teleports",
		int_chan = "Interrupt channels",
		int_tools = "Interrupt tools",
		ks_on = "Auto killsteal (Penitence + creeps)",
		ks_tools = "Killsteal tools",

		-- Unit Control (Additional Settings)
		uc_guard = "Keep selection clean",
		uc_guard_tip = "Removes script-driven creeps from selection when Chen is selected so your clicks go to Chen.",
		uc_block_clicks = "Ignore my clicks on driven creeps",
		uc_block_clicks_tip = "Drops manual orders issued strictly to script-driven creeps.",
		uc_rate = "Order rate (orders/s)",
		uc_rate_tip = "Global order budget respecting Humanizer ticks. Lower if hero stutters.",
		uc_fight = "Fight with Chen",
		uc_focus = "Focus priority",
		uc_foc_hero = "Your target",
		uc_foc_low = "Lowest HP",
		uc_foc_near = "Nearest",
		uc_fight_rad = "Fight radius",
		uc_mytarget = "Attack my target",
		uc_mytarget_tip = "Creeps assist whatever Chen right-clicks (including creeps and neutrals).",
		uc_follow = "Escort Chen (formation)",
		uc_spread = "Formation spread",
		uc_spells = "Use creep spells",
		uc_spells_enemy = "Spells on target",
		uc_spells_ally = "Heals / buffs on allies",
		uc_spells_ally_hp = "Ally HP%",
		uc_spells_rad = "No-target spell radius",
		uc_spells_gap = "Gap between casts",
		uc_spells_save = "Save disables for heroes",
		uc_harpy = "Smart Harpy flying vision",

		-- Unit Modes & Automation
		key_attack = "Attack cursor key",
		key_attack_tip = "Creeps focus enemy under cursor and cast spells on it.",
		key_block = "Block target key",
		key_block_tip = "Wall ahead of target or closed ring around it.",
		block_mode = "Block shape",
		bm_wall = "Wall ahead",
		bm_ring = "Ring around",
		block_dist = "Wall distance",
		block_ring_r = "Ring radius",
		block_hold = "Hold position in block",
		key_dance = "Carousel key",
		key_dance_tip = "Creeps run in a circle continuously.",
		dance_center = "Carousel center",
		dc_hero = "Chen",
		dc_cursor = "Cursor",
		dc_target = "Target",
		dance_r = "Carousel radius",
		dance_speed = "Carousel speed %",
		dance_dir = "Direction",
		dd_cw = "Clockwise",
		dd_ccw = "Counter-clockwise",
		key_hold = "Hold position key",
		key_recall = "Recall to Chen key",

		key_push = "Auto-push ALL key (1 press)",
		key_push_tip = "Press once to send ALL creeps pushing the lane; press again to stop.",
		push_lane = "Push lane choice",
		pl_near = "Nearest lane",
		pl_max = "Most pushed / weakest tower",
		pl_top = "Top",
		pl_mid = "Mid",
		pl_bot = "Bottom",
		push_rad = "Push search radius",
		push_lasthit = "Finish wounded creeps first",
		push_tower = "Hit tower after wave",
		push_flee_hp = "Retreat creep HP% on push",

		stack_on = "Auto-stack jungle",
		stack_key = "Stack ALL key (toggle)",
		stack_sec = "Pull second",
		farm_on = "Auto-farm jungle",
		farm_key = "Farm ALL key (toggle)",
		farm_hp = "Farm retreat HP%",
		farm_spells = "Use spells when farming",

		pers_auto = "Auto Persuasion",
		pers_key = "Manual Persuade key",
		pers_mode = "Persuade mode",
		pm_off = "Off",
		pm_prio = "Best priority only",
		pm_fill = "Fill any & upgrade",
		pers_list = "Creep priority (drag)",
		pers_recall = "Safe auto-recall (7.42a self-TP)",
		pers_recall_hp = "Recall creep HP%",

		-- Panel & Visuals
		pnl_on = "Show Unit Control Panel",
		pnl_lock = "Lock panel position",
		pnl_compact = "Compact rows",
		vis_on = "Show world visuals",
		vis_camps = "Stack / farm camp lines",
		vis_ranges = "Penitence range ring on hold",
		vis_target = "Target circle & line",
		vis_hog = "Hand of God alert pill",
		inv_badges = "Inventory ON/OFF badges",
		badge_on = "ON",
		badge_off = "OFF",

		-- Panel text
		pnl_title = "CHEN UNITS",
		pnl_all = "ALL:",
		pnl_fol = "FOL",
		pnl_psh = "PSH",
		pnl_max = "MAX",
		pnl_stk = "STK",
		pnl_frm = "FRM",
		pnl_hld = "HLD",
		pnl_empty = "No controlled units",
		lbl_kill = "KILL",
		lbl_stack = "STACK",
		lbl_farm = "FARM",
		lbl_save = "HAND OF GOD",
		warn_title = "DISABLE BUILT-IN CHEN SCRIPT",
		warn_sub = "Both scripts are sending conflicting orders.",
		warn_path = "Turn off: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",
	},
	ru = {
		-- Pages & Groups
		p_main = "Основные настройки",
		p_saves = "Сейвы и Авто",
		p_extra = "Дополнительные настройки",
		g_core = "Ядро и Комбо",
		g_zealot = "Фанатик / Martyrdom цепочка (7.42a)",
		g_items = "Предметы",
		g_upd = "Автообновление",
		g_hog = "Hand of God и Сейвы",
		g_auto = "Сбив и Киллстил",
		g_uc = "Контроль юнитов",
		g_uc_modes = "Режимы юнитов и Автоматизация",
		g_panel = "Панель юнитов и Визуалы",

		-- Core
		enable = "Включить Chen Pro",
		enable_tip = "Главный переключатель Chen Pro v3.0.0 (патч 7.42a).",
		gear_extra = "Дополнительно",
		debug = "Отладка в лог",
		debug_tip = "Пишет действия и диагностику в лог Umbrella.",
		manual_pause = "Пауза после ручного каста",
		manual_pause_tip = "Краткая пауза автокастов героя после твоего ручного каста.",
		protect_scepter = "Защита 6с канала Аганима",
		protect_scepter_tip = "Блокирует случайные клики движения/атаки во время канала Hand of God.",
		combo_key = "Клавиша комбо",
		combo_key_tip = "Удержание: Penitence, Divine Favor, предметы, хит-энд-ран, фокус и спеллы крипов.",
		harass_key = "Клавиша харасса",
		harass_key_tip = "Удержание: Penitence и тычки с харассом крипов.",
		penitence_first = "Penitence первым",
		df_combo = "Divine Favor в комбо",
		hitrun = "Хит-энд-ран",
		keep_dist = "Дистанция %",
		target_rad = "Радиус поиска цели",
		move_mode = "Движение в комбо",
		mv_target = "К цели",
		mv_cursor = "К курсору",
		mv_none = "Стоять",

		-- Zealot / Martyrdom 7.42a Chain
		z_show = "Показывать урон цепочки",
		z_show_tip = "Точный урон цепочки Anoint + Martyrdom над видимыми вражескими героями.",
		z_autokill = "Авто-киллстилер Martyrdom",
		z_autokill_tip = "Автоматически добивает врага, если хватает урона крипов (с учётом барьеров, брони и маг. резиста).",
		z_key = "Запустить / отменить цепочку",
		z_key_tip = "Первое нажатие фиксирует врага под курсором и ждёт летального урона. Повторное отменяет.",
		z_ox = "Смещение по горизонтали (пкс)",
		z_oy = "Высота над врагом (пкс)",
		z_scale = "Размер метки (%)",

		-- Items
		items_on = "Использовать предметы",
		off_items = "Атакующие и контроль",
		sup_items = "Сейв и ауры",
		linken_items = "Сбив Linken",
		neu_off = "Атакующие нейтралки",
		neu_def = "Защитные нейтралки",
		wand_auto = "Авто Wand / Stick / Faerie",
		wand_hp = "HP% для Wand",

		-- Updater
		upd_mode = "Режим",
		upd_ask = "Спросить",
		upd_auto = "Авто",
		upd_off = "Выкл",
		upd_status = "v3.0.0",
		upd_check = "Проверить / Обновить",
		upd_notes = "Что нового",
		upd_reload = "Перезагрузить скрипты",
		upd_st_idle = "%s (актуальна)",
		upd_st_chk = "Проверка...",
		upd_st_dl = "Загрузка %s...",
		upd_st_ok = "Обновлено до %s (reload)",
		upd_st_avail = "Доступна: %s",
		upd_st_err = "Ошибка обновления",
		upd_card_title = "Обновление Chen Pro",
		upd_btn_inst = "Установить",
		upd_btn_later = "Позже",
		upd_btn_close = "Закрыть",
		upd_btn_reload = "Перезагрузить",

		-- Saves & Auto
		hog_on = "Авто-сейв Hand of God",
		hog_ally_hp = "HP% союзника для ульты",
		hog_self_hp = "Свой HP% для ульты",
		hog_proj = "Учёт летальных снарядов",
		hog_min_allies = "Мин. союзников для тимхила",
		hog_purge = "Сейв талантом развеивания (25 ур.)",
		hog_mek_first = "Сначала Mek/Greaves рядом",
		df_auto = "Авто Divine Favor (в опасности)",
		df_hp = "HP% для Divine Favor",
		sup_allies = "Сейвить союзников предметами",
		sup_heal_hp = "HP% хилов / аур",
		sup_save_hp = "HP% щитов / Glimmer",
		sup_aoe_min = "Мин. врагов для Pipe / Crimson",

		int_on = "Авто-сбив (Chen + крипы)",
		int_tp = "Сбивать телепорты",
		int_chan = "Сбивать ченелинг-спеллы",
		int_tools = "Инструменты сбива",
		ks_on = "Авто-киллстил (Penitence + крипы)",
		ks_tools = "Инструменты киллстила",

		-- Unit Control (Additional Settings)
		uc_guard = "Чистое выделение",
		uc_guard_tip = "Убирает ведомых крипов из выделения, если выбран Chen — клики идут герою.",
		uc_block_clicks = "Игнорировать мои клики по ведомым",
		uc_block_clicks_tip = "Твои приказы ведомым скриптом крипам гасятся.",
		uc_rate = "Темп приказов (в сек)",
		uc_rate_tip = "Бюджет приказов с проверкой Humanizer. Уменьши, если герой дёргается.",
		uc_fight = "Бить вместе с Ченом",
		uc_focus = "Выбор цели",
		uc_foc_hero = "Цель героя",
		uc_foc_low = "Меньше всего HP",
		uc_foc_near = "Ближайший",
		uc_fight_rad = "Радиус боя",
		uc_mytarget = "Бить мою цель",
		uc_mytarget_tip = "Крипы подхватывают того, кого бьёшь ты (крипы и нейтралы тоже).",
		uc_follow = "Водить за Ченом (строй)",
		uc_spread = "Разброс строя",
		uc_spells = "Жать способности крипов",
		uc_spells_enemy = "Спеллы по цели",
		uc_spells_ally = "Хил / бафы союзникам",
		uc_spells_ally_hp = "HP% союзника",
		uc_spells_rad = "Радиус спеллов без цели",
		uc_spells_gap = "Пауза между кастами",
		uc_spells_save = "Беречь станы на героев",
		uc_harpy = "Умный взлёт Гарпии",

		-- Unit Modes & Automation
		key_attack = "Клавиша атаки под курсором",
		key_attack_tip = "Крипы фокусят юнита под курсором и жмут в него спеллы.",
		key_block = "Клавиша блока цели",
		key_block_tip = "Стенка спереди цели или кольцо вокруг.",
		block_mode = "Форма блока",
		bm_wall = "Стенка спереди",
		bm_ring = "Кольцо вокруг",
		block_dist = "Вынос стенки",
		block_ring_r = "Радиус кольца",
		block_hold = "Держать позицию в блоке",
		key_dance = "Клавиша хоровода",
		key_dance_tip = "Крипы бегают по кругу друг за другом.",
		dance_center = "Центр хоровода",
		dc_hero = "Чен",
		dc_cursor = "Курсор",
		dc_target = "Цель",
		dance_r = "Радиус круга",
		dance_speed = "Скорость вращения %",
		dance_dir = "Направление",
		dd_cw = "По часовой",
		dd_ccw = "Против часовой",
		key_hold = "Клавиша стоять (Hold)",
		key_recall = "Клавиша сбора к Чену",

		key_push = "Автопуш ВСЕХ юнитов (1 нажатие)",
		key_push_tip = "Одно нажатие — все юниты пушат линию; повторное — стоп.",
		push_lane = "Линия для автопуша",
		pl_near = "Ближайшая линия",
		pl_max = "Самая пропушенная / слабая вышка",
		pl_top = "Верх",
		pl_mid = "Центр",
		pl_bot = "Низ",
		push_rad = "Радиус поиска на пуше",
		push_lasthit = "Добивать раненых крипов",
		push_tower = "Бить башню после волны",
		push_flee_hp = "HP% отхода крипа на пуше",

		stack_on = "Авто-стак леса",
		stack_key = "Стакать ВСЕМИ (вкл/выкл)",
		stack_sec = "Секунда отвода",
		farm_on = "Авто-фарм леса",
		farm_key = "Фармить ВСЕМИ (вкл/выкл)",
		farm_hp = "HP% отхода с фарма",
		farm_spells = "Спеллы на фарме",

		pers_auto = "Авто-приручение",
		pers_key = "Клавиша приручения",
		pers_mode = "Режим приручения",
		pm_off = "Выкл",
		pm_prio = "Только приоритетные",
		pm_fill = "Заполнять и улучшать",
		pers_list = "Приоритет крипов (таскай)",
		pers_recall = "Безопасный авто-отзыв (7.42a)",
		pers_recall_hp = "HP% для отзыва",

		-- Panel & Visuals
		pnl_on = "Панель управления юнитами",
		pnl_lock = "Закрепить панель",
		pnl_compact = "Компактные строки",
		vis_on = "Визуалы в мире",
		vis_camps = "Линии стаков и фарма",
		vis_ranges = "Радиус Penitence при зажатии",
		vis_target = "Кольцо и линия к цели",
		vis_hog = "Плашка Hand of God",
		inv_badges = "Бейджи ВКЛ/ВЫКЛ на слотах",
		badge_on = "ВКЛ",
		badge_off = "ВЫКЛ",

		-- Panel text
		pnl_title = "ЮНИТЫ CHEN",
		pnl_all = "ВСЕ:",
		pnl_fol = "ЗА",
		pnl_psh = "ПУШ",
		pnl_max = "МАКС",
		pnl_stk = "СТК",
		pnl_frm = "ФРМ",
		pnl_hld = "СТП",
		pnl_empty = "Нет подконтрольных юнитов",
		lbl_kill = "УБЬЁТ",
		lbl_stack = "СТАК",
		lbl_farm = "ФАРМ",
		lbl_save = "HAND OF GOD",
		warn_title = "ВЫКЛЮЧИ ВСТРОЕННЫЙ СКРИПТ CHEN",
		warn_sub = "Оба скрипта одновременно отдают приказы.",
		warn_path = "Отключи: Heroes -> Hero List -> Chen -> Main Settings -> Hero Settings -> Enable",
	},
}

local function L(key)
	local is_ru = false
	if i18n.lang and type(i18n.lang.Get) == "function" then
		local ok, v = pcall(i18n.lang.Get, i18n.lang)
		if ok and (v == 1 or tostring(v):lower():find("ru", 1, true)) then is_ru = true end
	end
	local t = is_ru and i18n.ru or i18n.en
	return t[key] or i18n.en[key] or key
end

local function LList(keys)
	local out = {}
	for i = 1, #keys do out[i] = L(keys[i]) end
	return out
end

-- ============================================================================
-- Constants (Dota 2 Patch 7.42a Verified Data)
-- ============================================================================
local K = {
	VERSION = "v3.0.0",
	HERO = "npc_dota_hero_chen",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_chen_png.vtex_c",
	ORD_ID = "chp3_ord",
	SLOTS = 8,
	MY_TARGET_RANGE = 1600,
	PENITENCE_DMG = { 60, 120, 180, 240 },
	UPD_MIRRORS = {
		{ base = "https://raw.githubusercontent.com/ro33-it/Chen_pro/", bust = true },
		{ base = "https://gcore.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ base = "https://fastly.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
		{ base = "https://cdn.jsdelivr.net/gh/ro33-it/Chen_pro@", bust = false },
	},
	FOUNTAIN_RAD = Vector(-7150, -6650, 384),
	FOUNTAIN_DIRE = Vector(7000, 6500, 384),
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
	BAD_TARGET_STATES = {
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
	SKIP_UNITS = { npc_dota_target_dummy = true, npc_dota_hero_target_dummy = true },
	NEVER_AUTO_SPELL = {
		mud_golem_rock_destroy = true,
		kobold_tunneler_prospecting = true,
		ghost_frost_attack = true,
		enraged_wildkin_hurricane = true,
		chen_martyrdom = true,
		chen_anoint = true,
		chen_test_of_faith_teleport = true,
	},
	SPELL_PRIO = {
		dark_troll_warlord_ensnare = 100,
		centaur_khan_war_stomp = 95,
		mud_golem_hurl_boulder = 92,
		mud_golem_hurl_big_boulder = 92,
		ogre_bruiser_ogre_smash = 90,
		frogmen_congregation_of_the_deep = 88,
		frogmen_tendrils_of_the_deep = 86,
		polar_furbolg_ursa_warrior_thunder_clap = 85,
		big_thunder_lizard_slam = 84,
		enraged_wildkin_tornado = 80,
		warpine_raider_seed_shot = 78,
		black_dragon_fireball = 76,
		satyr_hellcaller_shockwave = 74,
		harpy_storm_chain_lightning = 72,
		ancient_golem_rockslide = 70,
		giant_wolf_intimidate = 60,
		kobold_disarm = 58,
		satyr_soulstealer_mana_burn = 55,
		satyr_trickster_purge = 50,
		frogmen_water_bubble_large = 42,
		frogmen_water_bubble_medium = 41,
		frogmen_water_bubble_small = 40,
		big_thunder_lizard_frenzy = 40,
		forest_troll_high_priest_heal = 35,
		ogre_magi_frost_armor = 30,
		dark_troll_warlord_raise_dead = 25,
	},
	HERO_ONLY_SPELLS = {
		dark_troll_warlord_ensnare = true,
		mud_golem_hurl_boulder = true,
		mud_golem_hurl_big_boulder = true,
		giant_wolf_intimidate = true,
		kobold_disarm = true,
		satyr_soulstealer_mana_burn = true,
		satyr_trickster_purge = true,
		black_dragon_fireball = true,
		enraged_wildkin_tornado = true,
		warpine_raider_seed_shot = true,
		frogmen_congregation_of_the_deep = true,
		frogmen_tendrils_of_the_deep = true,
	},
	DISABLE_KIND = {
		dark_troll_warlord_ensnare = "root",
		centaur_khan_war_stomp = "stun",
		mud_golem_hurl_boulder = "stun",
		mud_golem_hurl_big_boulder = "stun",
		ogre_bruiser_ogre_smash = "stun",
		big_thunder_lizard_slam = "stun",
		enraged_wildkin_tornado = "stun",
		ancient_golem_rockslide = "stun",
		frogmen_congregation_of_the_deep = "stun",
		frogmen_tendrils_of_the_deep = "stun",
	},
	FARM_SPELLS = {
		centaur_khan_war_stomp = true,
		polar_furbolg_ursa_warrior_thunder_clap = true,
		satyr_hellcaller_shockwave = true,
		harpy_storm_chain_lightning = true,
		black_dragon_fireball = true,
		big_thunder_lizard_slam = true,
		dark_troll_warlord_raise_dead = true,
		ogre_bruiser_ogre_smash = true,
		warpine_raider_seed_shot = true,
		frogmen_congregation_of_the_deep = true,
	},
	KS_CREEP_DMG = {
		harpy_storm_chain_lightning = 170,
		satyr_hellcaller_shockwave = 160,
		mud_golem_hurl_boulder = 140,
		mud_golem_hurl_big_boulder = 160,
		black_dragon_fireball = 200,
		warpine_raider_seed_shot = 150,
	},
	SPELLS = {
		penitence = { ability = "chen_penitence", menu = "Penitence", target = "enemy", range = 800, icon = "panorama/images/spellicons/chen_penitence_png.vtex_c" },
		persuasion = { ability = "chen_holy_persuasion", menu = "Holy Persuasion", target = "unit", range = 600, icon = "panorama/images/spellicons/chen_holy_persuasion_png.vtex_c" },
		divine_favor = { ability = "chen_divine_favor", menu = "Divine Favor", target = "ally", range = 1200, icon = "panorama/images/spellicons/chen_divine_favor_png.vtex_c" },
		hand_of_god = { ability = "chen_hand_of_god", menu = "Hand of God", target = "none", range = 0, icon = "panorama/images/spellicons/chen_hand_of_god_png.vtex_c" },
	},
	PERSUADE_LIST = {
		{ menu = "Centaur Conqueror", unit = "npc_dota_neutral_centaur_khan", lvl = 5, anc = false, icon = "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", on = true },
		{ menu = "Dark Troll Summoner", unit = "npc_dota_neutral_dark_troll_warlord", lvl = 6, anc = false, icon = "panorama/images/spellicons/dark_troll_warlord_raise_dead_png.vtex_c", on = true },
		{ menu = "Hellbear Smasher", unit = "npc_dota_neutral_polar_furbolg_ursa_warrior", lvl = 5, anc = false, icon = "panorama/images/spellicons/polar_furbolg_ursa_warrior_thunder_clap_png.vtex_c", on = true },
		{ menu = "Satyr Tormenter", unit = "npc_dota_neutral_satyr_hellcaller", lvl = 6, anc = false, icon = "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", on = true },
		{ menu = "Wildwing Ripper", unit = "npc_dota_neutral_enraged_wildkin", lvl = 5, anc = false, icon = "panorama/images/spellicons/enraged_wildkin_hurricane_png.vtex_c", on = true },
		{ menu = "Mud Golem", unit = "npc_dota_neutral_mud_golem", lvl = 4, anc = false, icon = "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", on = true },
		{ menu = "Satyr Banisher", unit = "npc_dota_neutral_satyr_trickster", lvl = 2, anc = false, icon = "panorama/images/spellicons/satyr_trickster_purge_png.vtex_c", on = true },
		{ menu = "Harpy Stormcrafter", unit = "npc_dota_neutral_harpy_storm", lvl = 3, anc = false, icon = "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", on = true },
		{ menu = "Ogre Frostmage", unit = "npc_dota_neutral_ogre_magi", lvl = 3, anc = false, icon = "panorama/images/spellicons/ogre_magi_frost_armor_png.vtex_c", on = true },
		{ menu = "Alpha Wolf", unit = "npc_dota_neutral_alpha_wolf", lvl = 5, anc = false, icon = "panorama/images/spellicons/alpha_wolf_command_aura_png.vtex_c", on = true },
		{ menu = "Ghost", unit = "npc_dota_neutral_ghost", lvl = 3, anc = false, icon = "panorama/images/spellicons/ghost_frost_attack_png.vtex_c", on = true },
		{ menu = "Hill Troll Priest", unit = "npc_dota_neutral_forest_troll_high_priest", lvl = 2, anc = false, icon = "panorama/images/spellicons/forest_troll_high_priest_heal_png.vtex_c", on = true },
		{ menu = "Ancient Frog", unit = "npc_dota_neutral_ancient_frog", lvl = 5, anc = false, icon = "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", on = true },
		{ menu = "Warpine Raider", unit = "npc_dota_neutral_warpine_raider", lvl = 5, anc = false, icon = "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c", on = true },
		{ menu = "Ancient Black Dragon", unit = "npc_dota_neutral_black_dragon", lvl = 6, anc = true, icon = "panorama/images/spellicons/black_dragon_fireball_png.vtex_c", on = true },
		{ menu = "Ancient Thunderhide", unit = "npc_dota_neutral_big_thunder_lizard", lvl = 6, anc = true, icon = "panorama/images/spellicons/big_thunder_lizard_frenzy_png.vtex_c", on = true },
		{ menu = "Ancient Prowler Shaman", unit = "npc_dota_neutral_prowler_shaman", lvl = 6, anc = true, icon = "panorama/images/spellicons/spawnlord_master_stomp_png.vtex_c", on = true },
		{ menu = "Ancient Granite Golem", unit = "npc_dota_neutral_granite_golem", lvl = 6, anc = true, icon = "panorama/images/spellicons/granite_golem_hp_aura_png.vtex_c", on = true },
	},
	SHORT_NAMES = {
		npc_dota_neutral_centaur_khan = "Centaur",
		npc_dota_neutral_dark_troll_warlord = "Dark Troll",
		npc_dota_neutral_dark_troll = "Troll",
		npc_dota_neutral_polar_furbolg_ursa_warrior = "Hellbear",
		npc_dota_neutral_satyr_hellcaller = "Tormenter",
		npc_dota_neutral_satyr_trickster = "Banisher",
		npc_dota_neutral_satyr_soulstealer = "Mindsteal",
		npc_dota_neutral_enraged_wildkin = "Wildwing",
		npc_dota_neutral_mud_golem = "Mud Golem",
		npc_dota_neutral_mud_golem_split = "Shard",
		npc_dota_neutral_harpy_storm = "Harpy",
		npc_dota_neutral_harpy_scout = "Scout",
		npc_dota_neutral_ogre_magi = "Frostmage",
		npc_dota_neutral_ogre_mauler = "Bruiser",
		npc_dota_neutral_alpha_wolf = "Alpha Wolf",
		npc_dota_neutral_ghost = "Ghost",
		npc_dota_neutral_forest_troll_high_priest = "Priest",
		npc_dota_neutral_warpine_raider = "Warpine",
		npc_dota_neutral_black_dragon = "Black Drg",
		npc_dota_neutral_big_thunder_lizard = "Thunder",
		npc_dota_neutral_prowler_shaman = "Prowler",
		npc_dota_neutral_granite_golem = "Granite",
		npc_dota_neutral_ancient_frog = "Anc Frog",
		npc_dota_dark_troll_warlord_skeleton_warrior = "Skeleton",
		npc_dota_chen_zealot = "Zealot",
	},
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
	MOVE_ORDERS = {
		[Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION] = true,
		[Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE] = true,
	},
	MODES = {
		FOLLOW = "follow",
		PUSH_NEAR = "push_near",
		PUSH_MAX = "push_max",
		STACK = "stack",
		FARM = "farm",
		HOLD = "hold",
	},
}

K.ITEM_BY_MENU = {}
K.HUD_MAP = {}
for id, d in pairs(K.ITEMS) do K.ITEM_BY_MENU[d.menu] = id end
for _, id in ipairs(K.OFF_ORDER) do for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_MAP[nm] = { id = id, kind = "off" } end end
for _, id in ipairs(K.SUP_ORDER) do for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_MAP[nm] = { id = id, kind = "sup" } end end
for _, id in ipairs(K.NEU_OFF_ORDER) do for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_MAP[nm] = { id = id, kind = "neu_off" } end end
for _, id in ipairs(K.NEU_DEF_ORDER) do for _, nm in ipairs(K.ITEMS[id].names) do K.HUD_MAP[nm] = { id = id, kind = "neu_def" } end end
K.PERS_BY_UNIT = {}
for idx, rec in ipairs(K.PERSUADE_LIST) do K.PERS_BY_UNIT[rec.unit] = { rec = rec, rank = idx } end

-- ============================================================================
-- Menu Setup (Direct C++ Menu.Create userdata — zero proxy crash!)
-- ============================================================================
local ui = {}
do
	local tab = Menu.Create("Heroes", "Hero List", "Chen Pro")
	tab:Image(K.HERO_ICON)

	-- 1. Main Settings
	local p_main = tab:Create(L("p_main"))
	local g_core = p_main:Create(L("g_core"), Enum.GroupSide.Left)
	local g_zealot = p_main:Create(L("g_zealot"), Enum.GroupSide.Left)
	local g_items = p_main:Create(L("g_items"), Enum.GroupSide.Right)
	local g_upd = p_main:Create(L("g_upd"), Enum.GroupSide.Right)

	ui.enable = g_core:Switch(L("enable"), true, "\u{f011}")
	ui.enable:ToolTip(L("enable_tip"))
	local gg_extra = ui.enable:Gear(L("gear_extra"))
	ui.manual_pause = gg_extra:Slider(L("manual_pause"), 0.0, 3.0, 0.5, "%.1f s")
	ui.manual_pause:ToolTip(L("manual_pause_tip"))
	ui.protect_scepter = gg_extra:Switch(L("protect_scepter"), true, K.SPELLS.hand_of_god.icon)
	ui.protect_scepter:ToolTip(L("protect_scepter_tip"))
	ui.debug = gg_extra:Switch(L("debug"), false, "\u{f188}")
	ui.debug:ToolTip(L("debug_tip"))

	ui.combo_key = g_core:Bind(L("combo_key"), Enum.ButtonCode.KEY_MOUSE5, "\u{f11c}")
	ui.combo_key:ToolTip(L("combo_key_tip"))
	ui.harass_key = g_core:Bind(L("harass_key"), Enum.ButtonCode.KEY_NONE, K.SPELLS.penitence.icon)
	ui.harass_key:ToolTip(L("harass_key_tip"))
	ui.penitence_first = g_core:Switch(L("penitence_first"), true, K.SPELLS.penitence.icon)
	ui.df_combo = g_core:Switch(L("df_combo"), true, K.SPELLS.divine_favor.icon)
	ui.hitrun = g_core:Switch(L("hitrun"), true, "\u{f70c}")
	ui.keep_dist = g_core:Slider(L("keep_dist"), 0, 100, 70, "%d%%")
	ui.target_rad = g_core:Slider(L("target_rad"), 500, 2000, 1300, "%d")
	ui.move_mode = g_core:Combo(L("move_mode"), LList({ "mv_target", "mv_cursor", "mv_none" }), 0)

	-- Zealot / Martyrdom Chain (Patch 7.42a)
	ui.z_show = g_zealot:Switch(L("z_show"), true, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_show:ToolTip(L("z_show_tip"))
	ui.z_autokill = g_zealot:Switch(L("z_autokill"), false, "\u{f54c}")
	ui.z_autokill:ToolTip(L("z_autokill_tip"))
	ui.z_key = g_zealot:Bind(L("z_key"), Enum.ButtonCode.KEY_NONE, "panorama/images/spellicons/chen_martyrdom_png.vtex_c")
	ui.z_key:ToolTip(L("z_key_tip"))
	ui.z_ox = g_zealot:Slider(L("z_ox"), -250, 250, 0, "%d")
	ui.z_oy = g_zealot:Slider(L("z_oy"), -150, 300, 90, "%d")
	ui.z_scale = g_zealot:Slider(L("z_scale"), 50, 250, 100, "%d%%")

	-- Items
	ui.items_on = g_items:Switch(L("items_on"), true, "\u{f1de}")
	local off_l = {}
	for _, id in ipairs(K.OFF_ORDER) do local d = K.ITEMS[id]; off_l[#off_l + 1] = { d.menu, d.icon, id ~= "eul" and id ~= "wind_waker" and id ~= "ethereal" } end
	ui.off_items = g_items:MultiSelect(L("off_items"), off_l, false); ui.off_items:DragAllowed(true)
	local sup_l = {}
	for _, id in ipairs(K.SUP_ORDER) do local d = K.ITEMS[id]; sup_l[#sup_l + 1] = { d.menu, d.icon, id ~= "bkb" and id ~= "ghost" } end
	ui.sup_items = g_items:MultiSelect(L("sup_items"), sup_l, false); ui.sup_items:DragAllowed(true)
	local lnk_l = {}
	for _, id in ipairs(K.LINK_ORDER) do local d = K.ITEMS[id]; lnk_l[#lnk_l + 1] = { d.menu, d.icon, id ~= "hex" } end
	ui.linken_items = g_items:MultiSelect(L("linken_items"), lnk_l, false); ui.linken_items:DragAllowed(true)
	local no_l = {}
	for _, id in ipairs(K.NEU_OFF_ORDER) do local d = K.ITEMS[id]; no_l[#no_l + 1] = { d.menu, d.icon, true } end
	ui.neu_off = g_items:MultiSelect(L("neu_off"), no_l, false); ui.neu_off:DragAllowed(true)
	local nd_l = {}
	for _, id in ipairs(K.NEU_DEF_ORDER) do local d = K.ITEMS[id]; nd_l[#nd_l + 1] = { d.menu, d.icon, true } end
	ui.neu_def = g_items:MultiSelect(L("neu_def"), nd_l, false); ui.neu_def:DragAllowed(true)
	ui.wand_auto = g_items:Switch(L("wand_auto"), true, "panorama/images/items/magic_wand_png.vtex_c")
	ui.wand_hp = g_items:Slider(L("wand_hp"), 5, 55, 28, "%d%%")

	-- Updater
	ui.upd_mode = g_upd:Combo(L("upd_mode"), LList({ "upd_ask", "upd_auto", "upd_off" }), 0)
	ui.upd_status = g_upd:Label(L("upd_status"), "\u{f05a}")
	ui.upd_check = g_upd:Button(L("upd_check"), function() end); ui.upd_check:Icon("\u{f019}")
	ui.upd_notes = g_upd:Button(L("upd_notes"), function() end); ui.upd_notes:Icon("\u{f15c}")
	ui.upd_reload = g_upd:Button(L("upd_reload"), function() end); ui.upd_reload:Icon("\u{f2f1}"); ui.upd_reload:Visible(false)

	-- 2. Saves & Auto
	local p_saves = tab:Create(L("p_saves"))
	local g_hog = p_saves:Create(L("g_hog"), Enum.GroupSide.Left)
	local g_auto = p_saves:Create(L("g_auto"), Enum.GroupSide.Right)

	ui.hog_on = g_hog:Switch(L("hog_on"), true, K.SPELLS.hand_of_god.icon)
	ui.hog_ally_hp = g_hog:Slider(L("hog_ally_hp"), 10, 65, 28, "%d%%")
	ui.hog_self_hp = g_hog:Slider(L("hog_self_hp"), 10, 65, 26, "%d%%")
	ui.hog_proj = g_hog:Switch(L("hog_proj"), true, "\u{f0e7}")
	ui.hog_min_allies = g_hog:Slider(L("hog_min_allies"), 2, 5, 3, "%d")
	ui.hog_purge = g_hog:Switch(L("hog_purge"), true, "\u{f021}")
	ui.hog_mek_first = g_hog:Switch(L("hog_mek_first"), true, "panorama/images/items/guardian_greaves_png.vtex_c")
	ui.df_auto = g_hog:Switch(L("df_auto"), true, K.SPELLS.divine_favor.icon)
	ui.df_hp = g_hog:Slider(L("df_hp"), 20, 90, 62, "%d%%")
	ui.sup_allies = g_hog:Switch(L("sup_allies"), true, "\u{f3ed}")
	ui.sup_heal_hp = g_hog:Slider(L("sup_heal_hp"), 25, 90, 68, "%d%%")
	ui.sup_save_hp = g_hog:Slider(L("sup_save_hp"), 20, 85, 58, "%d%%")
	ui.sup_aoe_min = g_hog:Slider(L("sup_aoe_min"), 1, 5, 2, "%d")

	ui.int_on = g_auto:Switch(L("int_on"), true, "\u{f05e}")
	ui.int_tp = g_auto:Switch(L("int_tp"), true, "\u{f3c5}")
	ui.int_chan = g_auto:Switch(L("int_chan"), true, "\u{f0e7}")
	ui.int_tools = g_auto:MultiSelect(L("int_tools"), {
		{ "Centaur War Stomp", "panorama/images/spellicons/centaur_khan_war_stomp_png.vtex_c", true },
		{ "Dark Troll Ensnare", "panorama/images/spellicons/dark_troll_warlord_ensnare_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ "Frog Stun", "panorama/images/spellicons/frogmen_congregation_of_the_deep_png.vtex_c", true },
		{ "Ogre Smash", "panorama/images/spellicons/ogre_bruiser_ogre_smash_png.vtex_c", true },
		{ K.ITEMS.hex.menu, K.ITEMS.hex.icon, true },
		{ K.ITEMS.eul.menu, K.ITEMS.eul.icon, true },
	}, true); ui.int_tools:DragAllowed(true)

	ui.ks_on = g_auto:Switch(L("ks_on"), true, "\u{f54c}")
	ui.ks_tools = g_auto:MultiSelect(L("ks_tools"), {
		{ K.SPELLS.penitence.menu, K.SPELLS.penitence.icon, true },
		{ "Harpy Chain Lightning", "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c", true },
		{ "Satyr Shockwave", "panorama/images/spellicons/satyr_hellcaller_shockwave_png.vtex_c", true },
		{ "Mud Golem Boulder", "panorama/images/spellicons/mud_golem_hurl_boulder_png.vtex_c", true },
		{ "Black Dragon Fireball", "panorama/images/spellicons/black_dragon_fireball_png.vtex_c", true },
		{ "Warpine Seed Shot", "panorama/images/spellicons/warpine_raider_seed_shot_png.vtex_c", true },
		{ K.ITEMS.shiva.menu, K.ITEMS.shiva.icon, true },
		{ K.ITEMS.ethereal.menu, K.ITEMS.ethereal.icon, false },
	}, true); ui.ks_tools:DragAllowed(true)

	-- 3. Additional Settings (Unit Control + Modes + Interactive Panel)
	local p_extra = tab:Create(L("p_extra"))
	local g_uc = p_extra:Create(L("g_uc"), Enum.GroupSide.Left)
	local g_modes = p_extra:Create(L("g_uc_modes"), Enum.GroupSide.Left)
	local g_panel = p_extra:Create(L("g_panel"), Enum.GroupSide.Right)

	ui.uc_guard = g_uc:Switch(L("uc_guard"), true, "\u{f245}"); ui.uc_guard:ToolTip(L("uc_guard_tip"))
	ui.uc_block_clicks = g_uc:Switch(L("uc_block_clicks"), false, "\u{f05e}"); ui.uc_block_clicks:ToolTip(L("uc_block_clicks_tip"))
	ui.uc_rate = g_uc:Slider(L("uc_rate"), 1, 30, 12, "%d/s"); ui.uc_rate:ToolTip(L("uc_rate_tip"))
	ui.uc_fight = g_uc:Switch(L("uc_fight"), true, "\u{f71c}")
	ui.uc_focus = g_uc:Combo(L("uc_focus"), LList({ "uc_foc_hero", "uc_foc_low", "uc_foc_near" }), 0)
	ui.uc_fight_rad = g_uc:Slider(L("uc_fight_rad"), 600, 2000, 1100, "%d")
	ui.uc_mytarget = g_uc:Switch(L("uc_mytarget"), true, "\u{f140}"); ui.uc_mytarget:ToolTip(L("uc_mytarget_tip"))
	ui.uc_follow = g_uc:Switch(L("uc_follow"), true, "\u{f4d7}")
	ui.uc_spread = g_uc:Slider(L("uc_spread"), 120, 700, 260, "%d")
	ui.uc_spells = g_uc:Switch(L("uc_spells"), true, "\u{f0e7}")
	ui.uc_spells_enemy = g_uc:Switch(L("uc_spells_enemy"), true, "\u{f05b}")
	ui.uc_spells_ally = g_uc:Switch(L("uc_spells_ally"), true, "\u{f004}")
	ui.uc_spells_ally_hp = g_uc:Slider(L("uc_spells_ally_hp"), 20, 95, 72, "%d%%")
	ui.uc_spells_rad = g_uc:Slider(L("uc_spells_rad"), 200, 900, 400, "%d")
	ui.uc_spells_gap = g_uc:Slider(L("uc_spells_gap"), 0.1, 2.0, 0.35, "%.2f s")
	ui.uc_spells_save = g_uc:Switch(L("uc_spells_save"), true, "\u{f3ed}")
	ui.uc_harpy = g_uc:Switch(L("uc_harpy"), true, "panorama/images/spellicons/harpy_storm_chain_lightning_png.vtex_c")

	-- Modes: Attack, Block, Carousel, Hold, Recall, Auto-Push, Stack, Farm, Persuade
	ui.key_attack = g_modes:Bind(L("key_attack"), Enum.ButtonCode.KEY_NONE, "\u{f71c}"); ui.key_attack:ToolTip(L("key_attack_tip"))
	ui.key_block = g_modes:Bind(L("key_block"), Enum.ButtonCode.KEY_NONE, "\u{f05e}"); ui.key_block:ToolTip(L("key_block_tip"))
	ui.block_mode = g_modes:Combo(L("block_mode"), LList({ "bm_wall", "bm_ring" }), 0)
	ui.block_dist = g_modes:Slider(L("block_dist"), 80, 400, 160, "%d")
	ui.block_ring_r = g_modes:Slider(L("block_ring_r"), 90, 350, 150, "%d")
	ui.block_hold = g_modes:Switch(L("block_hold"), true, "\u{f256}")
	ui.key_dance = g_modes:Bind(L("key_dance"), Enum.ButtonCode.KEY_NONE, "\u{f0e2}"); ui.key_dance:ToolTip(L("key_dance_tip"))
	ui.dance_center = g_modes:Combo(L("dance_center"), LList({ "dc_hero", "dc_cursor", "dc_target" }), 0)
	ui.dance_r = g_modes:Slider(L("dance_r"), 120, 700, 260, "%d")
	ui.dance_speed = g_modes:Slider(L("dance_speed"), 10, 200, 70, "%d%%")
	ui.dance_dir = g_modes:Combo(L("dance_dir"), LList({ "dd_cw", "dd_ccw" }), 0)
	ui.key_hold = g_modes:Bind(L("key_hold"), Enum.ButtonCode.KEY_NONE, "\u{f256}")
	ui.key_recall = g_modes:Bind(L("key_recall"), Enum.ButtonCode.KEY_NONE, "\u{f0e7}")

	ui.key_push = g_modes:Bind(L("key_push"), Enum.ButtonCode.KEY_NONE, "\u{f447}"); ui.key_push:ToolTip(L("key_push_tip"))
	ui.push_lane = g_modes:Combo(L("push_lane"), LList({ "pl_near", "pl_max", "pl_top", "pl_mid", "pl_bot" }), 0)
	ui.push_rad = g_modes:Slider(L("push_rad"), 400, 1600, 950, "%d")
	ui.push_lasthit = g_modes:Switch(L("push_lasthit"), true, "\u{f004}")
	ui.push_tower = g_modes:Switch(L("push_tower"), true, "\u{f447}")
	ui.push_flee_hp = g_modes:Slider(L("push_flee_hp"), 0, 50, 18, "%d%%")

	ui.stack_on = g_modes:Switch(L("stack_on"), false, "\u{f017}")
	ui.stack_key = g_modes:Bind(L("stack_key"), Enum.ButtonCode.KEY_NONE, "\u{f017}")
	ui.stack_sec = g_modes:Slider(L("stack_sec"), 51.0, 55.5, 53.2, "%.1f s")
	ui.farm_on = g_modes:Switch(L("farm_on"), false, "\u{f1bb}")
	ui.farm_key = g_modes:Bind(L("farm_key"), Enum.ButtonCode.KEY_NONE, "\u{f1bb}")
	ui.farm_hp = g_modes:Slider(L("farm_hp"), 10, 55, 25, "%d%%")
	ui.farm_spells = g_modes:Switch(L("farm_spells"), true, "\u{f0d0}")

	ui.pers_auto = g_modes:Switch(L("pers_auto"), false, K.SPELLS.persuasion.icon)
	ui.pers_key = g_modes:Bind(L("pers_key"), Enum.ButtonCode.KEY_NONE, K.SPELLS.persuasion.icon)
	ui.pers_mode = g_modes:Combo(L("pers_mode"), LList({ "pm_off", "pm_prio", "pm_fill" }), 1)
	local pl = {}
	for _, rec in ipairs(K.PERSUADE_LIST) do pl[#pl + 1] = { rec.menu, rec.icon, rec.on } end
	ui.pers_list = g_modes:MultiSelect(L("pers_list"), pl, true); ui.pers_list:DragAllowed(true)
	ui.pers_recall = g_modes:Switch(L("pers_recall"), false, "\u{f3ed}")
	ui.pers_recall_hp = g_modes:Slider(L("pers_recall_hp"), 10, 55, 22, "%d%%")

	-- Panel & Visuals
	ui.pnl_on = g_panel:Switch(L("pnl_on"), true, "\u{f009}")
	ui.pnl_lock = g_panel:Switch(L("pnl_lock"), false, "\u{f023}")
	ui.pnl_compact = g_panel:Switch(L("pnl_compact"), false, "\u{f066}")
	ui.vis_on = g_panel:Switch(L("vis_on"), true, "\u{f06e}")
	ui.vis_camps = g_panel:Switch(L("vis_camps"), true, "\u{f017}")
	ui.vis_ranges = g_panel:Switch(L("vis_ranges"), true, "\u{f1ce}")
	ui.vis_target = g_panel:Switch(L("vis_target"), true, "\u{f05b}")
	ui.vis_hog = g_panel:Switch(L("vis_hog"), true, K.SPELLS.hand_of_god.icon)
	ui.inv_badges = g_panel:Switch(L("inv_badges"), true, "\u{f245}")
end

-- ============================================================================
-- State & Core Helpers (Humanizer-Gated Budget, Stable Slots, NPCs.Contains)
-- ============================================================================
local S = {
	me = nil, pl = nil, pid = 0, team = -1,
	units = {}, units_map = {}, scan = {}, scan_t = 0, scan_names = "", busy = {},
	unit_modes = {}, sent = {}, slot = {}, cast_cd = {}, spells_cache = {},
	unit_camp = {}, unit_lane = {}, camp_empty_min = {}, stack_aggro_min = {}, stack_pull_min = {},
	camps = {}, camps_loaded = false,
	mode = nil, cmd_target = nil, target = nil, hero_target = nil, locked_target = nil, preview_target = nil,
	dance_center = nil, dance_t0 = 0, recall_until = 0, hold_stop = false,
	dir_x = 1, dir_y = 0, rr = 0,
	next_tick_t = 0, budget = 0, budget_t = 0, gate = true, last_cast_t = 0, spell_t = 0, guard_t = 0,
	stat_orders = 0, stat_t = 0,
	-- Hero combat & trackers
	enemies = {}, allies = {}, projs = {}, item_cd = {}, pending = nil,
	was_combo = false, last_manual_t = 0, last_move_t = 0, last_move_pos = nil,
	last_atk_t = 0, last_atk_launch_t = 0, last_atk_tgt = nil,
	last_hog_t = 0, hog_alert = nil, last_df_t = 0, last_sup_t = 0, last_wand_t = 0, last_pers_t = 0, pers_cd = {},
	goal = nil, goal_unit = nil, goal_t = 0,
	-- Zealot / Martyrdom Chain (Patch 7.42a)
	z_chain = nil, z_armed = nil, z_auto = nil, z_scan_t = 0, z_markers = {}, z_marker_t = 0, z_creeps = {},
	-- Conflict, Panel & Updater
	builtin_widget = nil, builtin_conflict = false, builtin_t = 0,
	pnl_x = nil, pnl_y = nil, pnl_drag = false, pnl_dx = 0, pnl_dy = 0, pnl_hdr = nil, pnl_hits = {}, badge_hits = {},
	upd = { st = "idle", latest = nil, notes = "", card = false, mode = "info", need_reload = false, busy = false, btns = {} },
}

local H = {}
local Z = {}
local R = {}
local U = {}

function H.log(msg)
	if ui.debug and ui.debug:Get() then
		if Log and Log.Write then Log.Write("[ChenPro] " .. tostring(msg)) else print("[ChenPro] " .. tostring(msg)) end
	end
end

function H.clamp(v, lo, hi) return (v < lo and lo) or (v > hi and hi) or v end
function H.now() return (GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or os.clock() end
function H.dota_time() return (GameRules and GameRules.GetDOTATime) and (GameRules.GetDOTATime(false, true) or 0) or H.now() end
function H.ping()
	local n = (NetChannel and NetChannel.GetAvgLatency) and (NetChannel.GetAvgLatency(0) or 0.04) or 0.04
	return H.clamp(n, 0.01, 0.25)
end
function H.idx(u) return (u and Entity.IsEntity(u)) and (Entity.GetIndex(u) or -1) or -1 end
function H.same(a, b) return a ~= nil and b ~= nil and Entity.IsEntity(a) and Entity.IsEntity(b) and Entity.GetIndex(a) == Entity.GetIndex(b) end
function H.cell(pos) return math.floor(pos.x / 150) .. ":" .. math.floor(pos.y / 150) end
function H.dist2d(a, b) return (a and b) and a:Distance2D(b) or 1e9 end
function H.has_bit(mask, bit) return (mask and mask > 0) and (math.floor(mask / bit) % 2 == 1) or false end
function H.try(fn) local ok, r = pcall(fn); if ok then return r end end

function H.alive_vis(n)
	if not n or not NPCs.Contains(n) or not Entity.IsAlive(n) or Entity.IsDormant(n) then return false end
	if not NPC.IsVisible(n) then return false end
	for _, st in ipairs(K.BAD_TARGET_STATES) do
		if NPC.HasState(n, st) then return false end
	end
	return true
end

function H.alive_npc(n)
	return n ~= nil and NPCs.Contains(n) and Entity.IsAlive(n) and not Entity.IsDormant(n)
end

function H.muted(n)
	if not H.alive_npc(n) then return true end
	for _, st in ipairs(K.MUTE_STATES) do
		if NPC.HasState(n, st) then return true end
	end
	return false
end

function H.stealth(me)
	if not H.alive_npc(me) or not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE) then return false end
	return not NPC.HasModifier(me, "modifier_item_dustofappearance")
		and not NPC.HasModifier(me, "modifier_truesight")
		and not NPC.HasModifier(me, "modifier_gem_active")
end

function H.hog_channel(me)
	if not H.alive_npc(me) then return false end
	local h = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
	return (h and Ability.IsChannelling and Ability.IsChannelling(h)) or NPC.HasModifier(me, "modifier_chen_hand_of_god_channel")
end

function H.fountain(team) return (team == Enum.TeamNum.TEAM_DIRE) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RAD end
function H.norm2d(x, y) local l = math.sqrt(x * x + y * y); if l < 0.001 then return 1, 0, 0 end; return x / l, y / l, l end
function H.extend2d(a, b, d) local dx, dy, l = H.norm2d(b.x - a.x, b.y - a.y); if l < 0.001 then return a end; return Vector(a.x + dx * d, a.y + dy * d, b.z or a.z or 128) end
function H.hp_pct(u) return H.alive_npc(u) and (Entity.GetHealth(u) * 100.0 / math.max(1, Entity.GetMaxHealth(u))) or 0 end
function H.mp_pct(u) return H.alive_npc(u) and (NPC.GetMana(u) * 100.0 / math.max(1, NPC.GetMaxMana(u))) or 0 end
function H.has_mod_set(u, set)
	if not H.alive_npc(u) then return false end
	local mods = NPC.GetModifiers(u)
	if not mods then return false end
	for i = 1, #mods do local nm = Modifier.GetName(mods[i]); if nm and set[nm] then return true end end
	return false
end

function H.forward_of(n)
	local rot = Entity.GetRotation and Entity.GetRotation(n)
	local f = rot and rot:GetForward()
	if not f then return 1, 0 end
	local dx, dy, l = H.norm2d(f.x, f.y)
	return (l >= 0.01) and dx or 1, (l >= 0.01) and dy or 0
end

function H.facing_hero(me)
	local x, y = H.forward_of(me)
	if x * S.dir_x + y * S.dir_y < 0.77 then S.dir_x, S.dir_y = x, y end
	return S.dir_x, S.dir_y
end

function H.turned(center, dx, dy, ang, r)
	local c, s = math.cos(ang), math.sin(ang)
	return Vector(center.x + (dx * c - dy * s) * r, center.y + (dx * s + dy * c) * r, center.z)
end

-- Humanizer-gated order rate bucket
function H.refill_budget(now)
	local rate = ui.uc_rate:Get() or 12
	S.budget = math.min(rate, S.budget + math.max(0, now - S.budget_t) * rate)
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

function H.can_order() return S.gate and S.budget >= 1 end

function H.issue_unit(kind, target, pos, u, ab)
	if not S.pl or not u or not H.alive_npc(u) then return false end
	S.budget = S.budget - 1
	S.stat_orders = S.stat_orders + 1
	Player.PrepareUnitOrders(S.pl, kind, target, pos or Vector(0, 0, 0), ab,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u, false, false, false, false, K.ORD_ID, false)
	return true
end

function H.order_one(u, kind, pos, tag, hold, target, force)
	if not H.alive_npc(u) then return end
	local idx = H.idx(u)
	if not S.units_map[idx] then return end
	S.busy[idx] = true
	local now, prev = H.now(), S.sent[idx]
	if not force and prev and prev.key == tag and NPC.IsAttacking(u) then return end
	if prev and ((prev.key == tag and (now - prev.t) < hold) or (now - prev.t) < 0.40) then return end
	if not H.can_order() then return end
	S.sent[idx] = { key = tag, t = now }
	H.issue_unit(kind, target, pos, u, nil)
end

function H.slot_of(u)
	local idx = H.idx(u)
	if S.slot[idx] then return S.slot[idx] end
	local used = {}
	for _, v in pairs(S.slot) do used[v] = true end
	for i = 1, K.SLOTS do
		if not used[i] then S.slot[idx] = i; return i end
	end
	S.slot[idx] = 1
	return 1
end

function H.local_chen()
	local me = Heroes.GetLocal()
	if me and NPC.GetUnitName(me) == K.HERO and Entity.IsAlive(me) then return me end
	return nil
end

function H.has_shard(me)
	return H.alive_npc(me) and (NPC.HasModifier(me, "modifier_item_aghanims_shard") or (NPC.HasShard and NPC.HasShard(me)))
end

function H.has_purge_talent(me)
	if not H.alive_npc(me) then return false end
	for i = 0, 24 do
		local ab = NPC.GetAbilityByIndex(me, i)
		if ab and Ability.GetLevel(ab) > 0 then
			local nm = Ability.GetName(ab) or ""
			if nm:find("special_bonus_unique_chen_", 1, true) and (nm:find("purge", 1, true) or nm:find("strong_dispel", 1, true)) then
				return true
			end
		end
	end
	return false
end

function H.special(ab, key, fallback)
	if ab then
		for _, fn_name in ipairs({ "GetLevelSpecialValueFor", "GetSpecialValueFor" }) do
			local g = Ability[fn_name]
			if g then
				local ok, v = pcall(g, ab, key)
				if ok and type(v) == "number" and v > 0 then return v end
			end
		end
	end
	return fallback
end

function H.penitence_dmg(me)
	local p = NPC.GetAbility(me, K.SPELLS.penitence.ability)
	if not p or Ability.GetLevel(p) <= 0 then return 0 end
	local dmg = H.special(p, "damage", K.PENITENCE_DMG[Ability.GetLevel(p)] or 60)
	return dmg * (1 + ((NPC.GetSpellAmplification and NPC.GetSpellAmplification(me)) or 0))
end

function H.persuade_limits(me)
	local p = NPC.GetAbility(me, K.SPELLS.persuasion.ability)
	if not p or Ability.GetLevel(p) <= 0 then return 0, 0, 0 end
	local lvl = Ability.GetLevel(p)
	local max_u = math.min(4, lvl)
	local req = H.special(p, "level_req", ({ 4, 5, 6, 6 })[lvl] or 6)
	local max_anc = 0
	if H.has_shard(me) then
		local hog = NPC.GetAbility(me, K.SPELLS.hand_of_god.ability)
		max_anc = (hog and Ability.GetLevel(hog)) or 0
	end
	return max_u, req, max_anc
end

function H.zealot_amp(me)
	local innate = NPC.GetAbility(me, "chen_zealot")
	local amp = H.special(innate, "damage_bonus", -1)
	if amp >= 0 then return amp / 100.0 end
	return 0.05 + 0.02 * ((NPC.GetCurrentLevel and NPC.GetCurrentLevel(me)) or 1)
end

function H.mitigate(t, raw, kind)
	if not H.alive_npc(t) or raw <= 0 then return 0 end
	if kind == "pure" then return raw end
	if kind == "magic" then
		local m = NPC.GetMagicalArmorDamageMultiplier and NPC.GetMagicalArmorDamageMultiplier(t)
		return raw * (m or 0.75)
	end
	local p = NPC.GetArmorDamageMultiplier and NPC.GetArmorDamageMultiplier(t)
	return raw * (p or 1.0)
end

function H.get_action(me, id)
	if K.SPELLS[id] then return NPC.GetAbility(me, K.SPELLS[id].ability), K.SPELLS[id] end
	local def = K.ITEMS[id]
	if not def then return nil, nil end
	for i = 1, #def.names do
		local it = NPC.GetItem(me, def.names[i], true)
		if it and Item.IsItemEnabled(it) then return it, def end
	end
	if def.neutral then
		local neu = NPC.GetItemByIndex(me, 16)
		if neu and Item.IsItemEnabled(neu) then
			local nn = Ability.GetName(neu)
			for i = 1, #def.names do if nn == def.names[i] then return neu, def end end
		end
	end
	return nil, def
end

function H.can_cast(me, id, allow_hog)
	if not H.alive_npc(me) or H.muted(me) then return false end
	if H.hog_channel(me) and not allow_hog then return false end
	local ent, def = H.get_action(me, id)
	if not ent or not def then return false end
	local now, abi = H.now(), H.idx(ent)
	if (S.item_cd[abi] or 0) > now then return false end
	if K.SPELLS[id] then
		if Ability.GetLevel(ent) <= 0 or Ability.IsHidden(ent) or not Ability.IsActivated(ent) then return false end
		return Ability.IsCastable(ent, NPC.GetMana(me)), ent, def
	end
	if Item.RequiresCharges(ent) and Item.GetCurrentCharges(ent) <= 0 then return false end
	return Ability.IsCastable(ent, NPC.GetMana(me)), ent, def
end

function H.cast_range(me, ent, def)
	local bonus = (NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	local r = (ent and Ability.GetCastRange(ent)) or 0
	if r <= 0 then r = (def and def.range) or 0 end
	return (def and def.target ~= "none" and r > 0) and (r + bonus) or r
end

function H.cast_hero(me, id, tgt, pos)
	local ent, def = H.get_action(me, id)
	if not ent or not def then return false end
	local now, abi = H.now(), H.idx(ent)
	if def.target == "self" then
		Ability.CastTarget(ent, me, false, false, false, K.ORD_ID)
		S.item_cd[abi] = now + 0.22; return true, ent
	elseif def.target == "none" then
		Ability.CastNoTarget(ent, false, false, false, K.ORD_ID)
		S.item_cd[abi] = now + ((id == "hand_of_god") and 0.70 or 0.22)
		if id == "hand_of_god" then S.last_hog_t = now end
		return true, ent
	elseif def.target == "enemy" or def.target == "ally" or def.target == "unit" then
		if not tgt or not H.alive_npc(tgt) then return false end
		Ability.CastTarget(ent, tgt, false, false, false, K.ORD_ID)
		S.item_cd[abi] = now + ((id == "persuasion") and 0.85 or 0.28)
		if id == "persuasion" then S.last_pers_t = now end
		if id == "divine_favor" then S.last_df_t = now end
		return true, ent
	elseif pos then
		local mp = Entity.GetAbsOrigin(me)
		local cr = H.cast_range(me, ent, def)
		local p = (cr > 0 and H.dist2d(mp, pos) > cr - 15) and H.extend2d(mp, pos, math.max(120, cr - 15)) or pos
		Ability.CastPosition(ent, p, false, false, false, K.ORD_ID, false)
		S.item_cd[abi] = now + 0.22; return true, ent
	end
	return false
end

function H.begin_pending(id, ent, now)
	if K.INSTANT_SELF[id] or not ent then return end
	local cp = (Ability.GetCastPoint and Ability.GetCastPoint(ent)) or 0.20
	S.pending = { ent = ent, cd = Ability.GetCooldown(ent) or 0, started = now, until_at = now + math.min(0.60, cp + H.ping() + 0.14) }
end

function H.tick_pending(now)
	local p = S.pending
	if not p then return false end
	if now >= p.until_at or not p.ent then S.pending = nil; return false end
	local sec = (Ability.SecondsSinceLastUse and Ability.SecondsSinceLastUse(p.ent)) or -1
	if (Ability.GetCooldown(p.ent) or 0) > p.cd + 0.01 or (sec >= 0 and sec <= 0.25 and now - p.started >= 0.03) then
		S.pending = nil; return false
	end
	return true
end

-- ============================================================================
-- Creep Collector, Smart Spell Engine & All Creep Modes
-- ============================================================================
function H.collect_creeps(me, now)
	local my_idx = H.idx(me)
	local pid = (Hero and Hero.GetPlayerID) and Hero.GetPlayerID(me) or (S.pl and Player.GetPlayerID and Player.GetPlayerID(S.pl)) or 0
	S.pid = pid
	if now >= S.scan_t then
		S.scan_t = now + 0.45
		local found, tally, order = {}, {}, {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if H.alive_npc(u) then
				local nm = NPC.GetUnitName(u) or ""
				if NPC.IsControllableByPlayer(u, pid) and H.idx(u) ~= my_idx
					and Entity.IsSameTeam(u, me) and not NPC.IsHero(u) and not NPC.IsIllusion(u)
					and not NPC.IsCourier(u) and not NPC.IsWard(u) and not NPC.IsStructure(u)
					and not K.SKIP_UNITS[nm] then
					found[#found + 1] = u
					if not tally[nm] then order[#order + 1] = nm end
					tally[nm] = (tally[nm] or 0) + 1
				end
			end
		end
		table.sort(found, function(a, b) return H.idx(a) < H.idx(b) end)
		S.scan = found
		table.sort(order)
		local parts = {}
		for _, nm in ipairs(order) do parts[#parts + 1] = tally[nm] .. "x " .. nm:gsub("^npc_dota_neutral_", "") end
		local line = table.concat(parts, ", ")
		if line ~= S.scan_names then S.scan_names = line; H.log("driving: " .. (line == "" and "none" or line)) end
	end

	local map, list, alive_ids = {}, {}, {}
	for _, u in ipairs(S.scan) do
		if H.alive_npc(u) and not NPC.IsWaitingToSpawn(u) then
			local id = H.idx(u)
			map[id] = u
			list[#list + 1] = u
			alive_ids[id] = true
			if not S.unit_modes[id] then S.unit_modes[id] = S.mode or K.MODES.FOLLOW end
		end
	end
	S.units_map = map
	S.units = list
	for idx in pairs(S.slot) do
		if not alive_ids[idx] then
			S.slot[idx], S.sent[idx], S.spells_cache[idx] = nil, nil, nil
			S.unit_modes[idx], S.unit_camp[idx], S.unit_lane[idx] = nil, nil, nil
		end
	end
	return list
end

function H.unit_spells(u, idx, now)
	local c = S.spells_cache[idx]
	if c and now < c.t then return c.list end
	local list = {}
	for i = 0, 5 do
		local ab = NPC.GetAbilityByIndex(u, i)
		if ab and Ability.GetLevel(ab) > 0 and not Ability.IsPassive(ab) and not Ability.IsHidden(ab) then
			local beh = Ability.GetBehavior(ab)
			local skip = H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_PASSIVE)
				or H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_HIDDEN)
				or H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NOT_LEARNABLE)
				or H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_TOGGLE)
				or H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_AURA)
				or H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_ATTACK)
			local nm = Ability.GetName(ab) or ""
			if not skip and not K.NEVER_AUTO_SPELL[nm] and nm:sub(1, 5) ~= "chen_" then
				local score = K.SPELL_PRIO[nm] or (H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) and 50 or (H.has_bit(beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) and 45 or 40))
				list[#list + 1] = { ab = ab, key = idx .. ":" .. i, beh = beh, name = nm, score = score, team = Ability.GetTargetTeam(ab), cr = Ability.GetCastRange(ab) }
			end
		end
	end
	S.spells_cache[idx] = { t = now + 3.0, list = list }
	return list
end

function H.wounded_ally(u, pos, range)
	local pct = (ui.uc_spells_ally_hp:Get() or 72) / 100.0
	local best, bv
	for _, n in ipairs(NPCs.InRadius(pos, range, Entity.GetTeamNum(u), Enum.TeamType.TEAM_FRIEND, true, true) or {}) do
		if H.alive_npc(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) and not NPC.IsStructure(n) then
			local v = Entity.GetHealth(n) / math.max(1, Entity.GetMaxHealth(n))
			if v < pct and (not bv or v < bv) then best, bv = n, v end
		end
	end
	return best
end

function H.wasteful_spell(sp, t, is_hero, save)
	if sp.team == Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY then return false end
	if save and K.HERO_ONLY_SPELLS[sp.name] and not is_hero then return true end
	if not t or not H.alive_npc(t) then return false end
	local d = K.DISABLE_KIND[sp.name]
	if d == "stun" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_STUNNED) then return true end
	if d == "root" and NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return true end
	if sp.name == "satyr_soulstealer_mana_burn" and NPC.GetMana(t) < 50 then return true end
	return false
end

function H.cast_creep_spells(list, t, now)
	if not ui.uc_spells:Get() or now < S.spell_t then return end
	S.spell_t = now + 0.10
	if (now - S.last_cast_t) < (ui.uc_spells_gap:Get() or 0.35) then return end
	local tp = (t and H.alive_npc(t)) and Entity.GetAbsOrigin(t) or nil
	local is_hero = (t ~= nil and H.alive_npc(t) and Entity.IsHero(t))
	local en_on, al_on, save = ui.uc_spells_enemy:Get(), ui.uc_spells_ally:Get(), ui.uc_spells_save:Get()
	local best
	for _, u in ipairs(list) do
		if not H.muted(u) and not NPC.IsChannellingAbility(u) then
			local idx = H.idx(u)
			local upos, mana = Entity.GetAbsOrigin(u), NPC.GetMana(u)
			-- Smart Harpy Scout flying vision toggle
			if ui.uc_harpy:Get() then
				local fly = NPC.GetAbility(u, "harpy_scout_take_off")
				if fly and Ability.GetLevel(fly) > 0 and Ability.GetToggleState and not Ability.GetToggleState(fly) then
					local mp_pct = H.mp_pct(u)
					if mp_pct >= 45 and (NPC.IsRunning(u) or (tp and upos:Distance2D(tp) <= 1300)) and H.can_order() then
						H.issue_unit(Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE, nil, upos, u, fly)
						S.last_cast_t = now; return
					end
				end
			end
			-- Prowler Shaman auto-freeze
			local frz = NPC.GetAbility(u, "spawnlord_master_freeze")
			if frz and Ability.GetLevel(frz) > 0 and Ability.GetAutoCastState and not Ability.GetAutoCastState(frz) and H.can_order() then
				H.issue_unit(Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE_AUTO, nil, upos, u, frz)
				S.last_cast_t = now; return
			end

			local ally
			for _, sp in ipairs(H.unit_spells(u, idx, now)) do
				if (not best or sp.score > best.score)
					and ((not S.cast_cd[sp.key]) or (now - S.cast_cd[sp.key]) >= 1.0)
					and Ability.IsCastable(sp.ab, mana) and not H.wasteful_spell(sp, t, is_hero, save) then
					local cr = (sp.cr and sp.cr > 0) and sp.cr or (ui.uc_spells_rad:Get() or 400)
					local in_r = (tp ~= nil and upos:Distance2D(tp) <= cr)
					local kind, ct, cpos
					if H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
						if en_on and in_r and sp.team ~= Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
							kind, ct, cpos = Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, t, tp
						elseif al_on and sp.team == Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
							if ally == nil then ally = H.wounded_ally(u, upos, cr) or false end
							if ally and upos:Distance2D(Entity.GetAbsOrigin(ally)) <= cr then
								kind, ct, cpos = Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET, ally, Entity.GetAbsOrigin(ally)
							end
						end
					elseif en_on and in_r then
						if H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) then
							kind, cpos = Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, tp
						elseif H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
							kind, cpos = Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET, upos
						end
					end
					if kind then best = { u = u, idx = idx, sp = sp, kind = kind, t = ct, pos = cpos, score = sp.score } end
				end
			end
		end
	end
	if not best or not H.can_order() then return end
	S.cast_cd[best.sp.key] = now
	S.last_cast_t = now
	S.busy[best.idx] = true
	H.issue_unit(best.kind, best.t, best.pos, best.u, best.sp.ab)
	H.log((NPC.GetUnitName(best.u) or "unit") .. " casts " .. best.sp.name)
end

-- Real Lane Goals (tower1 -> tower2 -> tower3 -> tower4 -> fort) + Most Pushed / Nearest
function H.lane_goal_for(me, lane_key)
	local names = K.GOALS[Entity.GetTeamNum(me)]
	names = names and names[lane_key]
	if not names then return nil, nil end
	local rank = {}
	for i, n in ipairs(names) do rank[n] = i end
	local best, br
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and NPC.IsStructure(u) and not Entity.IsSameTeam(u, me) then
			local r = rank[NPC.GetUnitName(u)]
			if r and (not br or r < br) then best, br = u, r end
		end
	end
	return best and Entity.GetAbsOrigin(best) or nil, best
end

function H.pick_lane(me, pos, mode_idx)
	if mode_idx == 2 then return "top" end
	if mode_idx == 3 then return "mid" end
	if mode_idx == 4 then return "bot" end
	local ally_fnt = H.fountain(Entity.GetTeamNum(me))
	if mode_idx == 1 then -- Most pushed / weakest non-backdoored tower
		local best_k, best_sc = "mid", -1e9
		for _, lk in ipairs({ "top", "mid", "bot" }) do
			local gpos, gu = H.lane_goal_for(me, lk)
			local sc = 0
			if gu then
				if not H.has_mod_set(gu, K.BACKDOOR_MODS) then sc = sc + 900 end
				sc = sc + (100 - H.hp_pct(gu)) * 8
				sc = sc + H.dist2d(ally_fnt, gpos) * 0.05
			else
				sc = 1500
			end
			if sc > best_sc then best_sc = sc; best_k = lk end
		end
		return best_k
	end
	-- Nearest lane to unit/hero
	local best_k, best_d = "mid", math.huge
	for _, lk in ipairs({ "top", "mid", "bot" }) do
		local gpos = H.lane_goal_for(me, lk)
		if gpos then
			local d = H.dist2d(pos, gpos)
			if d < best_d then best_d = d; best_k = lk end
		end
	end
	return best_k
end

function H.run_push_units(me, list, lane_override)
	if #list == 0 then return nil end
	local r, low, hit_tw, flee_hp = ui.push_rad:Get() or 950, ui.push_lasthit:Get(), ui.push_tower:Get(), ui.push_flee_hp:Get() or 18
	local team, fnt, pack = Entity.GetTeamNum(me), H.fountain(Entity.GetTeamNum(me)), nil
	for _, u in ipairs(list) do
		local idx = H.idx(u)
		local upos = Entity.GetAbsOrigin(u)
		if flee_hp > 0 and H.hp_pct(u) <= flee_hp and H.count_enemies(upos, 850) > 0 then
			H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, H.extend2d(upos, fnt, 900), "pf" .. idx, 0.8, nil, true)
		else
			local lk = lane_override or S.unit_lane[idx] or H.pick_lane(me, upos, ui.push_lane:Get())
			S.unit_lane[idx] = lk
			local goal, gunit = H.lane_goal_for(me, lk)
			local best, bv
			for _, n in ipairs(NPCs.InRadius(upos, r, team, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
				if H.alive_vis(n) and not NPC.IsStructure(n) and not NPC.IsWard(n) and not NPC.IsCourier(n) then
					local v = low and Entity.GetHealth(n) or upos:Distance2D(Entity.GetAbsOrigin(n))
					if not bv or v < bv then best, bv = n, v end
				end
			end
			if best then
				pack = pack or best
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(best), "p" .. H.idx(best), 1.0, best)
			elseif goal then
				if hit_tw and gunit and H.alive_npc(gunit) and upos:Distance2D(goal) <= r and not H.has_mod_set(gunit, K.BACKDOOR_MODS) then
					H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, goal, "pt", 2.0, gunit)
				else
					H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, goal, "pm" .. H.cell(goal), 1.5, nil, true)
				end
			end
		end
	end
	return pack
end

-- Block (Wall / Ring), Carousel, Hold, Formation
function H.block_target(list, t)
	local tp, tag = Entity.GetAbsOrigin(t), "b" .. H.idx(t)
	table.sort(list, function(a, b) return H.slot_of(a) < H.slot_of(b) end)
	local n = #list
	if ui.block_mode:Get() == 1 then -- Ring around
		local r = ui.block_ring_r:Get() or 150
		for k, u in ipairs(list) do
			local ang = ((k - 0.5) / n) * math.pi * 2
			local p = Vector(tp.x + math.cos(ang) * r, tp.y + math.sin(ang) * r, tp.z)
			if Entity.GetAbsOrigin(u):Distance2D(p) > 80 then
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "g" .. tag .. k .. H.cell(p), 0.7, nil, true)
			elseif ui.block_hold:Get() then
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION, p, "gh" .. tag .. k, 2.5, nil, true)
			else
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.0, t)
			end
		end
	else -- Wall ahead
		local fx, fy = H.forward_of(t)
		local px, py, dist = -fy, fx, ui.block_dist:Get() or 160
		for k, u in ipairs(list) do
			local off = (k - (n + 1) / 2) * 90
			local p = Vector(tp.x + fx * dist + px * off, tp.y + fy * dist + py * off, tp.z)
			if Entity.GetAbsOrigin(u):Distance2D(p) > 70 then
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "w" .. tag .. k .. H.cell(p), 0.35, nil, true)
			elseif ui.block_hold:Get() then
				H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION, p, "wh" .. tag .. k, 2.5, nil, true)
			end
		end
	end
end

function H.carousel(list, now)
	local c = S.dance_center
	if not c or #list == 0 then return end
	local r, w = ui.dance_r:Get() or 260, (ui.dance_speed:Get() or 70) / 100.0
	local dir = (ui.dance_dir:Get() == 0) and -1 or 1
	table.sort(list, function(a, b) return H.slot_of(a) < H.slot_of(b) end)
	local base, n = (now - S.dance_t0) * w * dir, #list
	for k, u in ipairs(list) do
		local ang = base + ((k - 1) / n) * math.pi * 2 + 0.8 * dir
		local p = Vector(c.x + math.cos(ang) * r, c.y + math.sin(ang) * r, c.z)
		H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "d" .. k, 0, nil, true)
	end
end

function H.attack_all(list, t)
	if not H.alive_vis(t) then return end
	local tp, tag = Entity.GetAbsOrigin(t), "t" .. H.idx(t)
	for _, u in ipairs(list) do H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, tp, tag, 2.2, t) end
end

function H.hold_all(list, pos)
	if S.hold_stop then
		S.hold_stop = false
		for _, u in ipairs(list) do S.sent[H.idx(u)] = nil; H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_STOP, pos, "stop", 0.5, nil, true) end
		return
	end
	for _, u in ipairs(list) do H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION, pos, "hold", 3.0, nil, true) end
end

function H.formation(me, list, r)
	if #list == 0 then return end
	local pos = Entity.GetAbsOrigin(me)
	local dx, dy = H.facing_hero(me)
	local n = #list
	for k = 1, n do
		local u = list[(S.rr + k - 1) % n + 1]
		local slot = H.slot_of(u)
		local p = H.turned(pos, dx, dy, math.pi + ((slot - 0.5) / K.SLOTS - 0.5) * math.pi * 1.4, r)
		if Entity.GetAbsOrigin(u):Distance2D(p) > 220 then
			H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, p, "f" .. H.cell(p), 1.2)
		end
	end
	S.rr = (S.rr + 1) % n
end

-- ============================================================================
-- Jungle Auto-Stack & Auto-Farm (Distinct Camps, Empty Memory, Traversable)
-- ============================================================================
function H.load_camps()
	if S.camps_loaded then return S.camps end
	S.camps_loaded = true
	local camps = {}
	if Camps and Camps.GetAll then
		for i, camp in ipairs(Camps.GetAll() or {}) do
			local box = Camp and Camp.GetCampBox and Camp.GetCampBox(camp) or nil
			local orig = Entity.IsEntity(camp) and Entity.GetAbsOrigin(camp) or nil
			local cx, cy, cz = nil, nil, 128
			if orig and (math.abs(orig.x) > 1 or math.abs(orig.y) > 1) then cx, cy, cz = orig.x, orig.y, orig.z or 128
			elseif box and box.min and box.max then cx, cy, cz = (box.min.x + box.max.x) * 0.5, (box.min.y + box.max.y) * 0.5, box.min.z or 128 end
			if cx and cy then camps[#camps + 1] = { id = i, pos = Vector(cx, cy, cz), box = box } end
		end
	end
	S.camps = camps
	return camps
end

function H.camp_neutrals(camp)
	local out = {}
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if H.alive_npc(u) and (NPC.IsNeutral and NPC.IsNeutral(u)) and not (NPC.IsRoshan and NPC.IsRoshan(u)) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local ok = (camp.box and camp.box.min and camp.box.max)
					and (up.x >= camp.box.min.x - 100 and up.x <= camp.box.max.x + 100 and up.y >= camp.box.min.y - 100 and up.y <= camp.box.max.y + 100)
					or (H.dist2d(up, camp.pos) <= 450)
				if ok then out[#out + 1] = u end
			end
		end
	end
	return out
end

function H.pick_camp(pos, used, for_farm, cur_min)
	local best, bd = nil, math.huge
	for _, camp in ipairs(H.load_camps()) do
		local skip = used[camp.id] or (for_farm and S.camp_empty_min[camp.id] == cur_min)
		if not skip and H.count_enemies(camp.pos, 900) == 0 then
			local d = H.dist2d(pos, camp.pos)
			if d < bd then bd = d; best = camp end
		end
	end
	return best
end

function H.open_pull_point(camp, dist)
	local fnt = H.fountain(S.team)
	local base = H.extend2d(camp.pos, fnt, dist)
	if GridNav and GridNav.IsTraversable then
		if GridNav.IsTraversable(base) then return base end
		local dx, dy = H.norm2d(fnt.x - camp.pos.x, fnt.y - camp.pos.y)
		for ang = 30, 180, 30 do
			for _, sgn in ipairs({ 1, -1 }) do
				local r = math.rad(ang * sgn)
				local p = Vector(camp.pos.x + (dx * math.cos(r) - dy * math.sin(r)) * dist, camp.pos.y + (dx * math.sin(r) + dy * math.cos(r)) * dist, camp.pos.z)
				if GridNav.IsTraversable(p) then return p end
			end
		end
	end
	return base
end

function H.run_stack_unit(u, used, force_early)
	local dt = H.dota_time()
	if dt < 58 then return end
	local cur_min, sec = math.floor(dt / 60), dt % 60
	if (not force_early) and sec < 39.0 then return end
	local idx, upos = H.idx(u), Entity.GetAbsOrigin(u)
	local camps = H.load_camps()
	local camp = S.unit_camp[idx] and camps[S.unit_camp[idx]] or nil
	if (not camp) or used[camp.id] then
		camp = H.pick_camp(upos, used, false, cur_min)
		if not camp then return end
		S.unit_camp[idx] = camp.id
	end
	used[camp.id] = true

	local wait_pt = H.open_pull_point(camp, 490)
	local pull_pt = H.open_pull_point(camp, 1280)
	local base_s = ui.stack_sec:Get() or 53.2
	local ranged = ((NPC.GetAttackRange and NPC.GetAttackRange(u)) or 150) >= 280
	local pull_s = ranged and (base_s + 0.2) or (base_s - 0.3)

	if sec < (pull_s - 0.6) then
		if upos:Distance2D(wait_pt) > 120 then H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, wait_pt, "sw" .. camp.id, 1.0, nil, true) end
	elseif sec >= pull_s and sec < 55.4 then
		if S.stack_aggro_min[idx] ~= cur_min then
			local neu = H.camp_neutrals(camp)
			if #neu > 0 then H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(neu[1]), "sa" .. camp.id, 0.5, neu[1], true)
			else H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, camp.pos, "sa" .. camp.id, 0.5, nil, true) end
			S.stack_aggro_min[idx] = cur_min
		elseif sec >= (pull_s + 0.85) and S.stack_pull_min[idx] ~= cur_min then
			H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, pull_pt, "sp" .. camp.id, 0.5, nil, true)
			S.stack_pull_min[idx] = cur_min
		end
	elseif sec >= 55.4 and sec < 59.8 and upos:Distance2D(pull_pt) > 140 then
		H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, pull_pt, "sp" .. camp.id, 0.8, nil, true)
	end
end

function H.run_farm_unit(me, u, used, now)
	local idx, upos = H.idx(u), Entity.GetAbsOrigin(u)
	if H.hp_pct(u) <= (ui.farm_hp:Get() or 25) then
		local safe = Entity.GetAbsOrigin(me) or H.fountain(S.team)
		if upos:Distance2D(safe) > 260 then H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION, safe, "ff" .. idx, 0.9, nil, true) end
		return
	end
	local cur_min = math.floor(H.dota_time() / 60)
	local camps = H.load_camps()
	local camp = S.unit_camp[idx] and camps[S.unit_camp[idx]] or nil
	if (not camp) or S.camp_empty_min[camp.id] == cur_min or used[camp.id] or H.count_enemies(camp.pos, 900) > 0 then
		camp = H.pick_camp(upos, used, true, cur_min)
		if not camp then return end
		S.unit_camp[idx] = camp.id
	end
	used[camp.id] = true
	local neu = H.camp_neutrals(camp)
	if upos:Distance2D(camp.pos) <= 450 and #neu == 0 then
		S.camp_empty_min[camp.id] = cur_min; S.unit_camp[idx] = nil; return
	end
	if #neu > 0 then
		if ui.farm_spells:Get() and H.mp_pct(u) >= 35 and not H.muted(u) then
			for _, sp in ipairs(H.unit_spells(u, idx, now)) do
				if K.FARM_SPELLS[sp.name] and Ability.IsCastable(sp.ab, NPC.GetMana(u)) and H.can_order() then
					local k = H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
						or (H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
						or Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET)
					local tg = (k == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET) and neu[1] or nil
					if H.issue_unit(k, tg, Entity.GetAbsOrigin(neu[1]), u, sp.ab) then return end
				end
			end
		end
		H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET, Entity.GetAbsOrigin(neu[1]), "fn" .. H.idx(neu[1]), 1.2, neu[1])
	else
		H.order_one(u, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, camp.pos, "fm" .. camp.id, 1.4, nil, true)
	end
end

-- ============================================================================
-- Patch 7.42a: Exact Anoint + Martyrdom Multi-Creep Sacrifice Chain
-- ============================================================================
function Z.spell(unit, name)
	local ab = NPC.GetAbility(unit, name)
	if ab and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then return ab end
end

function Z.ready(unit, ab)
	return ab ~= nil and Ability.IsCastable(ab, NPC.GetMana(unit))
end

function Z.sacrifice_dmg(unit, martyr, hp_bonus, amp)
	local hp = Entity.GetHealth(unit)
	if not martyr then hp = hp * (1 + hp_bonus / 100.0) end
	return (25 + hp * 0.20) * (1 + amp / 100.0)
end

function Z.scan(hero, team, pid, target)
	local units = (target and H.alive_npc(target)) and NPCs.InRadius(Entity.GetAbsOrigin(target), 3500, team, Enum.TeamType.TEAM_FRIEND, true, true) or NPCs.GetAll()
	S.z_creeps = {}
	for _, u in ipairs(units or {}) do
		if u ~= hero and Entity.GetTeamNum(u) == team and H.alive_npc(u) and NPC.IsControllableByPlayer(u, pid) then
			local m = Z.spell(u, "chen_martyrdom")
			if m or Z.spell(u, "chen_anoint") then
				S.z_creeps[#S.z_creeps + 1] = { u = u, martyr = m }
			end
		end
	end
end

function Z.plan(hero, target, ignore_dist)
	local first
	for _, r in ipairs(S.z_creeps) do if r.martyr then first = r; break end end
	local steps = {}
	local tp = Entity.GetAbsOrigin(target)
	if first and Z.ready(first.u, first.martyr) then
		local mr = Ability.GetCastRange(first.martyr)
		if ignore_dist or H.dist2d(Entity.GetAbsOrigin(first.u), tp) <= (mr > 0 and mr or 500) then
			steps[1] = first.u
		end
	end
	for _, r in ipairs(S.z_creeps) do
		if (not r.martyr) and Z.ready(r.u, Z.spell(r.u, "chen_anoint"))
			and (ignore_dist or H.dist2d(Entity.GetAbsOrigin(r.u), tp) <= 500) then
			steps[#steps + 1] = r.u
		end
	end
	table.sort(steps, function(a, b)
		if first and a ~= b then
			if a == first.u then return true end
			if b == first.u then return false end
		end
		return Entity.GetHealth(a) > Entity.GetHealth(b)
	end)
	local mult = 1.0
	local dtype = first and Ability.GetDamageType(first.martyr) or 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then mult = NPC.GetMagicalArmorDamageMultiplier(target)
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then mult = NPC.GetArmorDamageMultiplier(target)
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then
		mult = math.max(0, math.min(1, NPC.GetArmorDamageMultiplier(target), NPC.GetMagicalArmorDamageMultiplier(target)))
	end
	local innate = NPC.GetAbility(hero, "chen_zealot")
	local talent = NPC.GetAbility(hero, "special_bonus_unique_chen_zealot")
	local hp_bonus = (talent and Ability.GetLevel(talent) > 0) and H.special(innate, "bonus_hp", 25) or 0
	local amp = H.special(innate, "damage_bonus", 0)
	local raw = 0
	for _, u in ipairs(steps) do raw = raw + Z.sacrifice_dmg(u, Z.spell(u, "chen_martyrdom"), hp_bonus, amp) end
	local shields = (NPC.GetBarriers and NPC.GetBarriers(target)) or {}
	local function sh(k) return (shields[k] or {}).current or 0 end
	local typed = 0
	if dtype == Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then typed = sh("magic")
	elseif dtype == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then typed = sh("physical")
	elseif dtype ~= Enum.DamageTypes.DAMAGE_TYPE_PURE then typed = math.max(sh("physical"), sh("magic")) end
	local amt = math.max(0, math.floor(raw * mult - sh("all") - typed))
	return { target = target, steps = steps, amount = amt, raw = math.floor(raw + 0.5), idx = 1 }
end

function Z.advance(now)
	local c = S.z_chain
	local u = c and c.steps[c.idx]
	if (not c) or (not H.alive_npc(c.target)) or (not u) or now > c.deadline then S.z_chain = nil; return end
	if c.phase == "sac" then
		if H.alive_npc(u) then return end
		S.z_armed, S.z_chain, S.z_scan_t = c.target, nil, nil; return
	end
	if not H.alive_npc(u) then S.z_armed, S.z_chain, S.z_scan_t = c.target, nil, nil; return end
	if NPC.HasState(c.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then return end
	local m = Z.spell(u, "chen_martyrdom")
	if m then
		if c.phase == "anoint" then S.z_armed, S.z_chain, S.z_scan_t = c.target, nil, nil; return end
		local mr = Ability.GetCastRange(m)
		if Z.ready(u, m) and H.dist2d(Entity.GetAbsOrigin(u), Entity.GetAbsOrigin(c.target)) <= (mr > 0 and mr or 500) then
			Ability.CastTarget(m, c.target)
			c.phase, c.deadline = "sac", now + 2.0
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
	if not ui.z_show:Get() and not ui.z_autokill:Get() then S.z_auto, S.z_chain, S.z_armed = nil, nil, nil; return end
	local pressed = (not Input.IsInputCaptured()) and ui.z_key:IsPressed()
	if S.z_auto and (pressed or not ui.z_autokill:Get()) then S.z_armed, S.z_chain, S.z_auto = nil, nil, nil end
	if pressed and (S.z_chain or S.z_armed) then S.z_chain, S.z_armed = nil, nil; return end
	if S.z_chain then Z.advance(now); if not S.z_chain and not S.z_armed then S.z_auto = nil end; return end
	if (not pressed) and S.z_scan_t and now >= S.z_scan_t and (now - S.z_scan_t) < 0.18 then return end
	S.z_scan_t = now
	local team, pid = Entity.GetTeamNum(me), S.pid
	local cursor = Input.GetWorldCursorPos()
	local target = S.z_armed
	if pressed and cursor then
		local best, bd = nil, 250
		for _, e in ipairs(Heroes.GetAll() or {}) do
			if H.alive_npc(e) and Entity.GetTeamNum(e) ~= team and not NPC.IsIllusion(e) then
				local d = H.dist2d(Entity.GetAbsOrigin(e), cursor)
				if d < bd then best, bd = e, d end
			end
		end
		S.z_armed, target = best, best
	end
	if (not S.z_armed) and (not pressed) and ui.z_autokill:Get() then
		Z.scan(me, team, pid)
		local lowest
		for _, e in ipairs(Heroes.GetAll() or {}) do
			if H.alive_npc(e) and Entity.GetTeamNum(e) ~= team and not NPC.IsIllusion(e)
				and not NPC.HasState(e, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
				and not H.has_mod_set(e, K.NO_KS_MODS) then
				local hp = Entity.GetHealth(e)
				if (not lowest or hp < lowest) and Z.plan(me, e).amount >= hp then lowest, target = hp, e end
			end
		end
		if lowest then S.z_armed, S.z_auto = target, true end
	end
	if not H.alive_npc(target) then S.z_armed, S.z_auto = nil, nil; return end
	Z.scan(me, team, pid, target)
	local p = Z.plan(me, target)
	if S.z_auto and p.amount < Entity.GetHealth(target) then S.z_armed, S.z_auto = nil, nil; return end
	if S.z_armed and p.amount >= Entity.GetHealth(target) and #p.steps > 0 and not NPC.HasState(target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
		S.z_chain, S.z_armed = p, nil
		S.z_chain.deadline = now + 2.0
		Z.advance(now)
	end
end

-- ============================================================================
-- Trackers, Saves (Hand of God / Divine Favor / Items), Interrupt & KS
-- ============================================================================
function H.update_trackers(me, now)
	S.me, S.pl, S.team = me, Players.GetLocal(), Entity.GetTeamNum(me)
	local ens, als = {}, {}
	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and NPCs.Contains(h) and not Entity.IsDormant(h) then
			local hi, alive = H.idx(h), Entity.IsAlive(h)
			local pos = alive and Entity.GetAbsOrigin(h) or nil
			if Entity.GetTeamNum(h) == S.team and not NPC.IsIllusion(h) then
				local dot = 0
				if alive then
					for _, m in ipairs(NPC.GetModifiers(h) or {}) do
						local mn = Modifier.GetName(m); if mn and K.DOT_MODS[mn] then dot = dot + K.DOT_MODS[mn] end
					end
				end
				als[hi] = {
					u = h, idx = hi, alive = alive, pos = pos, dot = dot,
					hp = alive and Entity.GetHealth(h) or 0, max_hp = alive and Entity.GetMaxHealth(h) or 1, hp_pct = alive and H.hp_pct(h) or 0,
					stunned = alive and NPC.IsStunned(h), silenced = alive and NPC.IsSilenced(h),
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
			elseif Entity.GetTeamNum(h) ~= S.team then
				ens[hi] = {
					u = h, idx = hi, alive = alive, pos = pos, is_ill = NPC.IsIllusion(h),
					hp = alive and Entity.GetHealth(h) or 0,
					immune = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE),
					invuln = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE),
					out = alive and NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME),
					linken = alive and (NPC.IsLinkensProtected(h) or NPC.HasModifier(h, "modifier_item_sphere_target")),
					lotus = alive and NPC.HasModifier(h, "modifier_item_lotus_orb_active"),
					tp = alive and NPC.HasModifier(h, "modifier_teleporting"),
					chan = alive and NPC.IsChannellingAbility(h) and not NPC.HasModifier(h, "modifier_teleporting"),
				}
			end
		end
	end
	S.enemies, S.allies = ens, als
	for k, p in pairs(S.projs) do if now > p.impact_at + 0.35 then S.projs[k] = nil end end
end

function H.count_enemies(pos, rad)
	local cnt, md = 0, math.huge
	if not pos then return 0, md end
	for _, tr in pairs(S.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and tr.pos then
			local d = H.dist2d(pos, tr.pos)
			if d <= rad then cnt = cnt + 1; if d < md then md = d end end
		end
	end
	return cnt, md
end

function H.incoming_dmg(ai, now, win)
	local tot = (S.allies[ai] and S.allies[ai].dot or 0) * win
	for _, p in pairs(S.projs) do if p.tgt_idx == ai and p.impact_at >= now - 0.06 and p.impact_at <= now + win then tot = tot + p.dmg end end
	return tot
end

function H.run_hog_save(me, now)
	if not ui.hog_on:Get() then S.hog_alert = nil; return false end
	local ok, hog = H.can_cast(me, "hand_of_god", false)
	if not ok or not hog or (now - S.last_hog_t) < 1.0 then return false end
	local mp, cp = Entity.GetAbsOrigin(me), ((Ability.GetCastPoint and Ability.GetCastPoint(hog)) or 0.30) + H.ping() + 0.12
	local a_thr, s_thr, min_a = ui.hog_ally_hp:Get(), ui.hog_self_hp:Get(), ui.hog_min_allies:Get()
	local purge_ok = ui.hog_purge:Get() and H.has_purge_talent(me)
	local hurt, tgt, rsn = 0, nil, nil
	for ai, atr in pairs(S.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.grave and not atr.ice_blast then
			local thr = H.same(atr.u, me) and s_thr or a_thr
			local n_en, min_d = H.count_enemies(atr.pos, 950)
			local inc = ui.hog_proj:Get() and H.incoming_dmg(ai, now, cp + 0.25) or 0
			local lethal = inc > 0 and (atr.hp - inc) <= math.max(85, atr.max_hp * 0.12)
			local danger = (n_en > 0) or (inc > 0) or (atr.dot > 0)
			if danger and atr.hp_pct <= 55 then hurt = hurt + 1 end
			local save, r = false, nil
			if lethal then save, r = true, "LETHAL"
			elseif danger and atr.hp_pct <= thr then save, r = true, string.format("HP %.0f%%", atr.hp_pct)
			elseif purge_ok and danger and (atr.stunned or atr.silenced) and atr.hp_pct <= thr + 22 and min_d <= 750 then save, r = true, "PURGE" end
			if save then
				if ui.hog_mek_first:Get() and not lethal and atr.hp_pct > 15 and H.dist2d(mp, atr.pos) <= 1150 then
					for _, mid in ipairs({ "greaves", "mekansm" }) do
						if ui.items_on:Get() and ui.sup_items:Get(K.ITEMS[mid].menu) and H.can_cast(me, mid, false) and H.cast_hero(me, mid) then return true end
					end
				end
				tgt, rsn = atr, r; break
			end
		end
	end
	if (not tgt) and hurt >= min_a then tgt, rsn = S.allies[H.idx(me)], "TEAM x" .. hurt end
	if tgt and H.cast_hero(me, "hand_of_god") then
		S.hog_alert = { text = (NPC.GetUnitName(tgt.u) or "Ally"):gsub("^npc_dota_hero_", ""):upper() .. " • " .. tostring(rsn), until_at = now + 3.0 }
		return true
	end
	return false
end

function H.run_divine_favor(me, now, in_combo)
	local ok, df = H.can_cast(me, "divine_favor", false)
	if not ok or not df or (now - S.last_df_t) < 0.35 then return false end
	local mp, cr, thr = Entity.GetAbsOrigin(me), H.cast_range(me, df, K.SPELLS.divine_favor), ui.df_hp:Get()
	local best, bhp = nil, 101
	for ai, atr in pairs(S.allies) do
		if atr.alive and atr.pos and not atr.invuln and not atr.has_df and H.dist2d(mp, atr.pos) <= cr then
			local n_en = H.count_enemies(atr.pos, 950)
			local danger = (n_en > 0) or (atr.dot > 0) or (H.incoming_dmg(ai, now, 0.8) > 0)
			local want = (in_combo and ui.df_combo:Get() and n_en > 0 and atr.hp_pct <= 92)
				or (ui.df_auto:Get() and ((danger and atr.hp_pct <= thr) or atr.hp_pct <= math.min(thr, 38)))
			if want and atr.hp_pct < bhp then bhp = atr.hp_pct; best = atr end
		end
	end
	if best then return H.cast_hero(me, "divine_favor", best.u, best.pos) end
	return false
end

function H.run_support_items(me, now, in_combo)
	if not ui.items_on:Get() or (now - S.last_sup_t) < 0.20 or H.hog_channel(me) or (not in_combo and H.stealth(me)) then return false end
	local mp, my_hp = Entity.GetAbsOrigin(me), H.hp_pct(me)
	local heal_thr, save_thr, aoe_min = ui.sup_heal_hp:Get(), ui.sup_save_hp:Get(), ui.sup_aoe_min:Get()
	local near_en = H.count_enemies(mp, 1050)
	local hurt, low_a, low_hp, dispel_a, invis_a, force_a = 0, nil, 101, nil, nil, nil
	for ai, atr in pairs(S.allies) do
		if atr.alive and atr.pos and not atr.invuln and H.dist2d(mp, atr.pos) <= 1200 then
			local d = H.dist2d(mp, atr.pos)
			local n_en = H.count_enemies(atr.pos, 900)
			local danger = (n_en > 0) or (atr.dot > 0) or (H.incoming_dmg(ai, now, 0.6) > 0)
			if danger and atr.hp_pct <= heal_thr then hurt = hurt + 1 end
			if (ui.sup_allies:Get() or H.same(atr.u, me)) and danger then
				if atr.hp_pct < low_hp then low_hp = atr.hp_pct; low_a = atr end
				if (atr.silenced or atr.rooted or atr.stunned or atr.has_purge) and not atr.has_lotus and d <= 900 then dispel_a = atr end
				if not atr.has_glimmer and atr.hp_pct <= save_thr and d <= 600 then invis_a = atr end
				if atr.hp_pct <= math.min(40, save_thr) and n_en > 0 and d <= 550 then force_a = atr end
			end
		end
	end
	for _, nm in ipairs(ui.sup_items:ListEnabled() or {}) do
		local id = K.ITEM_BY_MENU[nm]
		local def = id and K.ITEMS[id]
		if id and def then
			local ok, ent = H.can_cast(me, id, false)
			if ok and ent then
				local cr, fire, tgt, pos = H.cast_range(me, ent, def), false, nil, mp
				if id == "greaves" then fire = (hurt >= 1) or (near_en > 0 and NPC.IsSilenced(me))
				elseif id == "mekansm" then fire = (hurt >= 1) and not NPC.HasModifier(me, "modifier_item_mekansm_noheal")
				elseif id == "bearing" or id == "drums" then fire = in_combo and near_en > 0
				elseif id == "pipe" then fire = near_en >= aoe_min and not NPC.HasModifier(me, "modifier_item_pipe_barrier")
				elseif id == "crimson" then fire = near_en >= aoe_min and not NPC.HasModifier(me, "modifier_item_crimson_guard_extra")
				elseif id == "arcane_boots" then fire = H.mp_pct(me) <= 68
				elseif id == "holy_locket" and low_a and low_hp <= heal_thr and H.dist2d(mp, low_a.pos) <= cr and Item.GetCurrentCharges(ent) >= 8 then fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "solar" and low_a and not low_a.has_solar and (low_hp <= save_thr or (in_combo and low_hp <= 92)) and H.dist2d(mp, low_a.pos) <= cr then fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "pavise" and low_a and not low_a.has_pavise and low_hp <= save_thr and H.dist2d(mp, low_a.pos) <= cr then fire, tgt, pos = true, low_a.u, low_a.pos
				elseif id == "glimmer" and invis_a then fire, tgt, pos = true, invis_a.u, invis_a.pos
				elseif id == "lotus" and dispel_a then fire, tgt, pos = true, dispel_a.u, dispel_a.pos
				elseif id == "force_staff" and force_a then
					local fx, fy = H.forward_of(force_a.u)
					local fnt = H.fountain(S.team)
					local dx, dy = H.norm2d(fnt.x - force_a.pos.x, fnt.y - force_a.pos.y)
					if fx * dx + fy * dy >= 0.45 then fire, tgt, pos = true, force_a.u, force_a.pos end
				elseif id == "ghost" then fire = near_en > 0 and my_hp <= math.min(45, save_thr)
				elseif id == "bkb" then fire = in_combo and near_en >= 2 and my_hp <= math.min(48, save_thr) end
				if fire and H.cast_hero(me, id, tgt, pos) then S.last_sup_t = now; return true end
			end
		end
	end
	return false
end

function H.run_wand(me, now)
	if not ui.wand_auto:Get() or (now - S.last_wand_t) < 0.35 or H.muted(me) then return false end
	if H.hp_pct(me) > ui.wand_hp:Get() or H.count_enemies(Entity.GetAbsOrigin(me), 950) == 0 then return false end
	for _, nm in ipairs({ "item_holy_locket", "item_magic_wand", "item_magic_stick", "item_faerie_fire" }) do
		local it = NPC.GetItem(me, nm, true)
		if it and Item.IsItemEnabled(it) and (Ability.GetCooldown(it) or 0) <= 0.05 then
			if (not Item.RequiresCharges(it)) or Item.GetCurrentCharges(it) > 0 then
				Ability.CastNoTarget(it, false, false, false, K.ORD_ID); S.last_wand_t = now; return true
			end
		end
	end
	return false
end

function H.run_interrupt(me, now)
	if not ui.int_on:Get() or H.hog_channel(me) or H.tick_pending(now) then return false end
	local mp, tools = Entity.GetAbsOrigin(me), ui.int_tools:ListEnabled() or {}
	local wtp, wch = ui.int_tp:Get(), ui.int_chan:Get()
	for _, tr in pairs(S.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and not tr.immune and tr.pos and ((wtp and tr.tp) or (wch and tr.chan)) then
			for _, mn in ipairs(tools) do
				if (mn == K.ITEMS.hex.menu or mn == K.ITEMS.eul.menu) and not tr.linken and not tr.lotus then
					local id = (mn == K.ITEMS.hex.menu) and "hex" or (H.can_cast(me, "wind_waker", false) and "wind_waker" or "eul")
					local ok, ent = H.can_cast(me, id, false)
					if ok and ent and H.dist2d(mp, tr.pos) <= H.cast_range(me, ent, K.ITEMS[id]) + 20 then
						local s, se = H.cast_hero(me, id, tr.u, tr.pos); if s then H.begin_pending(id, se, now); return true end
					end
				else
					local want = (mn == "Centaur War Stomp" and "centaur_khan_war_stomp")
						or (mn == "Dark Troll Ensnare" and "dark_troll_warlord_ensnare")
						or (mn == "Mud Golem Boulder" and "mud_golem_hurl_boulder")
						or (mn == "Frog Stun" and "frogmen_congregation_of_the_deep")
						or (mn == "Ogre Smash" and "ogre_bruiser_ogre_smash")
					if want then
						for _, u in ipairs(S.units) do
							if not H.muted(u) then
								for _, sp in ipairs(H.unit_spells(u, H.idx(u), now)) do
									local match = (sp.name == want) or (want == "mud_golem_hurl_boulder" and sp.name == "mud_golem_hurl_big_boulder")
									if match and Ability.IsCastable(sp.ab, NPC.GetMana(u)) and H.can_order() then
										local cr = (sp.cr and sp.cr > 0) and sp.cr or 260
										if H.dist2d(Entity.GetAbsOrigin(u), tr.pos) <= cr then
											local k = H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
												or (H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
												or Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET)
											H.issue_unit(k, (k == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET) and tr.u or nil, tr.pos, u, sp.ab)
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

function H.run_killsteal(me, now)
	if not ui.ks_on:Get() or H.hog_channel(me) or H.tick_pending(now) then return false end
	local mp, tools, zamp = Entity.GetAbsOrigin(me), ui.ks_tools:ListEnabled() or {}, H.zealot_amp(me)
	for _, tr in pairs(S.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and not tr.immune and tr.pos
			and not NPC.HasAegis(tr.u) and not H.has_mod_set(tr.u, K.NO_KS_MODS) then
			local d = H.dist2d(mp, tr.pos)
			for _, mn in ipairs(tools) do
				if mn == K.SPELLS.penitence.menu and not tr.linken and not tr.lotus then
					local ok, pen = H.can_cast(me, "penitence", false)
					if ok and pen and d <= H.cast_range(me, pen, K.SPELLS.penitence) and H.penitence_dmg(me) >= tr.hp + 8 then
						local s, se = H.cast_hero(me, "penitence", tr.u, tr.pos); if s then H.begin_pending("penitence", se, now); return true end
					end
				elseif mn == K.ITEMS.shiva.menu then
					local ok, sh = H.can_cast(me, "shiva", true)
					if ok and sh and d <= 780 and H.mitigate(tr.u, H.special(sh, "blast_damage", 225), "magic") >= tr.hp + 10 then
						if H.cast_hero(me, "shiva") then return true end
					end
				elseif mn == K.ITEMS.ethereal.menu and not tr.linken and not tr.lotus then
					local ok, eb = H.can_cast(me, "ethereal", false)
					if ok and eb and d <= H.cast_range(me, eb, K.ITEMS.ethereal) then
						local raw = 125 + ((Hero and Hero.GetIntellectTotal and Hero.GetIntellectTotal(tr.u)) or 50) * 1.5
						if H.mitigate(tr.u, raw, "magic") >= tr.hp + 12 then
							local s, se = H.cast_hero(me, "ethereal", tr.u, tr.pos); if s then H.begin_pending("ethereal", se, now); return true end
						end
					end
				else
					local want = (mn == "Harpy Chain Lightning" and "harpy_storm_chain_lightning")
						or (mn == "Satyr Shockwave" and "satyr_hellcaller_shockwave")
						or (mn == "Mud Golem Boulder" and "mud_golem_hurl_boulder")
						or (mn == "Black Dragon Fireball" and "black_dragon_fireball")
						or (mn == "Warpine Seed Shot" and "warpine_raider_seed_shot")
					if want then
						for _, u in ipairs(S.units) do
							if not H.muted(u) then
								for _, sp in ipairs(H.unit_spells(u, H.idx(u), now)) do
									local match = (sp.name == want) or (want == "mud_golem_hurl_boulder" and sp.name == "mud_golem_hurl_big_boulder")
									if match and Ability.IsCastable(sp.ab, NPC.GetMana(u)) and H.can_order() then
										local cr = (sp.cr and sp.cr > 0) and sp.cr or 700
										if H.dist2d(Entity.GetAbsOrigin(u), tr.pos) <= cr then
											local raw = H.special(sp.ab, "damage", K.KS_CREEP_DMG[sp.name] or 150) * (1 + zamp)
											if H.mitigate(tr.u, raw, "magic") >= tr.hp + 10 then
												local k = H.has_bit(sp.beh, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION or Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
												H.issue_unit(k, (k == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET) and tr.u or nil, tr.pos, u, sp.ab)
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
					local allow = (pers_cnt < max_u and (force_key or mode == 2 or is_en)) or (pers_cnt >= max_u and (mode == 2 or force_key) and is_en and rk < worst_rk)
					if allow then
						local sc = rk * 1000 + (cur and H.dist2d(cur, up) or H.dist2d(mp, up))
						if sc < bsc then bsc = sc; best = u end
					end
				end
			end
		end
	end
	if best and H.cast_hero(me, "persuasion", best, Entity.GetAbsOrigin(best)) then
		S.pers_cd[H.idx(best)] = now + 2.2; return true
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
-- Hero Combo, Target Selector & Hit & Run
-- ============================================================================
function H.pick_fight_target(me)
	local pos, r, focus = Entity.GetAbsOrigin(me), ui.uc_fight_rad:Get() or 1100, ui.uc_focus:Get()
	local list = {}
	for _, h in ipairs(Heroes.InRadius(pos, r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
		if H.alive_vis(h) and not NPC.IsIllusion(h) then list[#list + 1] = h end
	end
	if #list == 0 then return nil end
	if focus == 0 and H.alive_vis(S.hero_target) and pos:Distance2D(Entity.GetAbsOrigin(S.hero_target)) <= r then return S.hero_target end
	local best, bv
	for _, h in ipairs(list) do
		local v = (focus == 2) and pos:Distance2D(Entity.GetAbsOrigin(h)) or (Entity.GetHealth(h) / math.max(1, Entity.GetMaxHealth(h)))
		if not bv or v < bv then best, bv = h, v end
	end
	return best
end

function H.combo_target(me, active)
	local rad, mp = ui.target_rad:Get() or 1300, Entity.GetAbsOrigin(me)
	local eff = math.max(rad, 1500)
	if active and H.alive_vis(S.locked_target) and H.dist2d(mp, Entity.GetAbsOrigin(S.locked_target)) <= eff + 350 then
		S.preview_target = S.locked_target; return S.locked_target
	end
	local cur = Input.GetWorldCursorPos()
	local best, bd = nil, math.huge
	for _, tr in pairs(S.enemies) do
		if tr.alive and not tr.is_ill and not tr.invuln and not tr.out and tr.pos then
			local dh, dc = H.dist2d(mp, tr.pos), cur and H.dist2d(cur, tr.pos) or H.dist2d(mp, tr.pos)
			if dh <= eff and dc <= rad and dc < bd then bd = dc; best = tr.u end
		end
	end
	S.preview_target = best
	S.locked_target = active and best or nil
	return best
end

function H.hitrun(me, t, now)
	if H.hog_channel(me) or S.pending then return end
	local mp, ms = Entity.GetAbsOrigin(me), ui.move_mode:Get()
	if not t or not H.alive_vis(t) then
		if ms == 1 and (now - S.last_move_t) >= 0.22 then
			local cp = Input.GetWorldCursorPos()
			if cp and ((not S.last_move_pos) or H.dist2d(cp, S.last_move_pos) > 45) then
				NPC.MoveTo(me, cp, false, false, false, false, K.ORD_ID, false); S.last_move_t = now; S.last_move_pos = cp
			end
		end
		return
	end
	local tp = Entity.GetAbsOrigin(t)
	local d, atk_r = H.dist2d(mp, tp), (NPC.GetAttackRange(me) or 650) + (NPC.GetAttackRangeBonus(me) or 0)
	if d <= atk_r + 160 and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED) then
		local atk_cd = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 1.2
		local since_cmd, since_l = now - S.last_atk_t, now - S.last_atk_launch_t
		local attacking, changed = NPC.IsAttacking(me) == true, S.last_atk_tgt ~= H.idx(t)
		if ui.hitrun:Get() then
			local ready = since_l >= math.max(0.25, atk_cd - H.clamp(atk_cd * 0.35, 0.24, 0.48))
			local pending = S.last_atk_t > S.last_atk_launch_t
			if pending and not changed and (attacking or since_cmd < atk_cd * 0.7) then return end
			if ready and (not attacking or changed or since_cmd >= 0.65) and since_cmd >= 0.18 then
				Player.AttackTarget(S.pl, me, t, false, false, false, K.ORD_ID, false); S.last_atk_t = now; S.last_atk_tgt = H.idx(t); return
			end
			if (not ready) and (not pending) and (not attacking) and since_l >= 0.05 and (now - S.last_move_t) >= 0.20 and ms ~= 2 then
				local dst = (ms == 1 and Input.GetWorldCursorPos()) or tp
				local stop_r = math.max(120, atk_r * ((ui.keep_dist:Get() or 70) / 100.0))
				if ms == 0 and d <= stop_r then dst = H.extend2d(tp, mp, stop_r) end
				if dst and ((not S.last_move_pos) or H.dist2d(dst, S.last_move_pos) > 45) then
					NPC.MoveTo(me, dst, false, false, false, false, K.ORD_ID, false); S.last_move_t = now; S.last_move_pos = dst
				end
				return
			end
		elseif (not attacking or changed) and since_cmd >= 0.25 then
			Player.AttackTarget(S.pl, me, t, false, false, false, K.ORD_ID, false); S.last_atk_t = now; S.last_atk_tgt = H.idx(t); return
		end
	end
	if ms ~= 2 and (now - S.last_move_t) >= 0.22 then
		local dst = (ms == 1 and Input.GetWorldCursorPos()) or tp
		if dst and ((not S.last_move_pos) or H.dist2d(dst, S.last_move_pos) > 45) then
			local stop_r = math.max(120, atk_r * ((ui.keep_dist:Get() or 70) / 100.0))
			if ms == 0 and d <= stop_r then return end
			NPC.MoveTo(me, dst, false, false, false, false, K.ORD_ID, false); S.last_move_t = now; S.last_move_pos = dst
		end
	end
end

function H.run_combo(me, t, now, harass)
	if H.tick_pending(now) then return end
	if not t then H.hitrun(me, nil, now); return end
	H.attack_all(S.units, t)
	H.cast_creep_spells(S.units, t, now)
	if H.hog_channel(me) and ui.protect_scepter:Get() then return end
	if not harass then H.run_support_items(me, now, true) end
	local tr = S.enemies[H.idx(t)]
	local tp = Entity.GetAbsOrigin(t)
	local d = H.dist2d(Entity.GetAbsOrigin(me), tp)
	if not harass and tr and tr.linken and ui.items_on:Get() then
		for _, nm in ipairs(ui.linken_items:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			local ok, ent = id and H.can_cast(me, id, false)
			if ok and ent and d <= H.cast_range(me, ent, K.ITEMS[id]) + 15 then
				local s, se = H.cast_hero(me, id, t, tp); if s then H.begin_pending(id, se, now); return end
			end
		end
	end
	if (harass or ui.penitence_first:Get()) and (not tr or not tr.linken) then
		local ok, pen = H.can_cast(me, "penitence", false)
		if ok and pen and d <= H.cast_range(me, pen, K.SPELLS.penitence) + 15 then
			local s, se = H.cast_hero(me, "penitence", t, tp); if s then H.begin_pending("penitence", se, now); return end
		end
	end
	if harass then H.hitrun(me, t, now); return end
	if ui.df_combo:Get() and H.run_divine_favor(me, now, true) then return end
	if ui.items_on:Get() then
		for _, nm in ipairs(ui.off_items:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			local def = id and K.ITEMS[id]
			if id and def and (id ~= "eul" and id ~= "wind_waker") then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and d <= H.cast_range(me, ent, def) + (def.aoe or 15) then
					local s, se = H.cast_hero(me, id, (def.target == "enemy") and t or nil, tp)
					if s then H.begin_pending(id, se, now); if not K.INSTANT_SELF[id] then return end end
				end
			end
		end
		for _, nm in ipairs(ui.neu_off:ListEnabled() or {}) do
			local id = K.ITEM_BY_MENU[nm]
			local def = id and K.ITEMS[id]
			if id and def then
				local ok, ent = H.can_cast(me, id, false)
				if ok and ent and d <= H.cast_range(me, ent, def) + (def.aoe or 15) then
					local s, se = H.cast_hero(me, id, (def.target == "enemy") and t or nil, tp)
					if s then H.begin_pending(id, se, now); if not K.INSTANT_SELF[id] then return end end
				end
			end
		end
	end
	H.hitrun(me, t, now)
end

-- Clean Selection Guard (removes script-driven creeps when Chen is selected!)
function H.guard_selection(me, now)
	if not ui.uc_guard:Get() or not next(S.busy) or now < S.guard_t then return end
	S.guard_t = now + 0.20
	local my_idx, keep, drop, has_hero = H.idx(me), {}, false, false
	for _, u in ipairs(Player.GetSelectedUnits(S.pl) or {}) do
		local id = H.idx(u)
		if id == my_idx then has_hero = true end
		if S.busy[id] and id ~= my_idx then drop = true else keep[#keep + 1] = u end
	end
	if not has_hero or not drop or #keep == 0 then return end
	Player.ClearSelectedUnits(S.pl)
	for _, u in ipairs(keep) do Player.AddSelectedUnit(S.pl, u) end
end

function H.set_all_mode(mode)
	S.mode = (S.mode == mode) and nil or mode
	S.cmd_target, S.recall_until, S.hold_stop = nil, 0, (S.mode == K.MODES.HOLD)
	for _, u in ipairs(S.units) do
		local id = H.idx(u)
		S.unit_modes[id] = S.mode or K.MODES.FOLLOW
		S.unit_camp[id], S.unit_lane[id], S.sent[id] = nil, nil, nil
	end
	H.log("ALL mode -> " .. tostring(S.mode or "follow"))
end

function H.set_one_mode(u_idx, mode)
	S.unit_modes[u_idx] = mode
	S.unit_camp[u_idx], S.unit_lane[u_idx], S.sent[u_idx] = nil, nil, nil
	if mode == K.MODES.HOLD then S.hold_stop = true end
end

-- ============================================================================
-- Rendering: Unit Control Panel, Martyrdom Damage Pills, World Visuals, Conflict
-- ============================================================================
function R.init()
	if R.ready then return end
	R.fb = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	R.fn = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not R.fn or R.fn == 0 then R.fn = R.fb end
	R.chen_img = Render.LoadImage and Render.LoadImage(K.HERO_ICON) or nil
	R.ready = true
end

function R.theme()
	local s = (Menu and Menu.Style and Menu.Style()) or {}
	return {
		bg = s.main_background or Color(16, 19, 27, 232),
		btn = s.button_background or Color(36, 42, 58, 225),
		line = s.outline or Color(255, 255, 255, 34),
		ac = s.primary or Color(86, 224, 172, 255),
		txt = s.active_widgets_text or Color(240, 244, 252, 255),
		sub = s.primary_widgets_text or Color(160, 172, 194, 225),
	}
end

function R.draw_panel(me, scr)
	S.pnl_hits = {}
	if not ui.pnl_on:Get() then return end
	local th, compact, units = R.theme(), ui.pnl_compact:Get(), S.units
	local defs = {
		{ m = K.MODES.FOLLOW, lbl = L("pnl_fol"), s = "F" },
		{ m = K.MODES.PUSH_NEAR, lbl = L("pnl_psh"), s = "P" },
		{ m = K.MODES.PUSH_MAX, lbl = L("pnl_max"), s = "M" },
		{ m = K.MODES.STACK, lbl = L("pnl_stk"), s = "S" },
		{ m = K.MODES.FARM, lbl = L("pnl_frm"), s = "J" },
		{ m = K.MODES.HOLD, lbl = L("pnl_hld"), s = "H" },
	}
	local w = compact and 282 or 342
	local hdr_h, bar_h, row_h = 26, 26, compact and 24 or 30
	local max_r = math.min(#units, 10)
	local h = hdr_h + bar_h + math.max(1, max_r) * row_h + 10
	if not S.pnl_x then S.pnl_x = math.floor(scr.x * 0.015) end
	if not S.pnl_y then S.pnl_y = math.floor(scr.y * 0.30) end
	local px = H.clamp(S.pnl_x, 4, math.max(4, scr.x - w - 4))
	local py = H.clamp(S.pnl_y, 4, math.max(4, scr.y - h - 4))
	if S.pnl_drag and not ui.pnl_lock:Get() then
		local mx, my = Input.GetCursorPos()
		px = H.clamp(mx - S.pnl_dx, 4, math.max(4, scr.x - w - 4))
		py = H.clamp(my - S.pnl_dy, 4, math.max(4, scr.y - h - 4))
		S.pnl_x, S.pnl_y = px, py
	end

	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), th.bg, 8)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), th.line, 8, Enum.DrawFlags.None, 1.0)
	Render.Text(R.fb, 11, L("pnl_title") .. " (" .. #units .. ")", Vec2(px + 10, py + 7), th.txt)
	if S.mode then
		local sz = Render.TextSize(R.fb, 10, tostring(S.mode):upper())
		Render.Text(R.fb, 10, tostring(S.mode):upper(), Vec2(px + w - sz.x - 10, py + 7), th.ac)
	end
	S.pnl_hdr = { x = px, y = py, w = w, h = hdr_h }

	local by = py + hdr_h
	Render.Text(R.fb, 10, L("pnl_all"), Vec2(px + 10, by + 6), th.sub)
	local bw = compact and 34 or 42
	local bx0 = px + w - 8 - (#defs * (bw + 3))
	for i, d in ipairs(defs) do
		local bx = bx0 + (i - 1) * (bw + 3)
		local act = (S.mode == d.m) or (d.m == K.MODES.FOLLOW and S.mode == nil)
		Render.FilledRect(Vec2(bx, by + 3), Vec2(bx + bw, by + 21), act and Color(th.ac.r, th.ac.g, th.ac.b, 72) or th.btn, 4)
		Render.Rect(Vec2(bx, by + 3), Vec2(bx + bw, by + 21), act and th.ac or th.line, 4, Enum.DrawFlags.None, 1.0)
		local sz = Render.TextSize(R.fb, 9, d.lbl)
		Render.Text(R.fb, 9, d.lbl, Vec2(bx + math.floor((bw - sz.x) * 0.5), by + 7), act and th.ac or th.txt)
		S.pnl_hits[#S.pnl_hits + 1] = { x = bx, y = by + 3, w = bw, h = 18, all = true, mode = d.m }
	end

	local ry = by + bar_h + 2
	if max_r == 0 then Render.Text(R.fn, 11, L("pnl_empty"), Vec2(px + 10, ry + 4), th.sub); return end
	for i = 1, max_r do
		local u = units[i]
		local id = H.idx(u)
		local un = NPC.GetUnitName(u) or ""
		local lbl = K.SHORT_NAMES[un] or un:gsub("^npc_dota_neutral_", ""):gsub("^npc_dota_", ""):gsub("_", " ")
		if #lbl > (compact and 9 or 11) then lbl = lbl:sub(1, compact and 8 or 10) .. "." end
		local hp = H.hp_pct(u)
		local hp_col = hp > 55 and Color(92, 224, 148, 235) or (hp > 28 and Color(255, 198, 72, 235) or Color(255, 86, 98, 240))
		Render.Text(R.fn, compact and 10 or 11, lbl, Vec2(px + 10, ry + 2), th.txt)
		local ubw = compact and 22 or 26
		local ubx0 = px + w - 8 - (#defs * (ubw + 3))
		local bar_w = math.max(36, ubx0 - px - 18)
		Render.FilledRect(Vec2(px + 10, ry + row_h - 8), Vec2(px + 10 + bar_w, ry + row_h - 5), Color(255, 255, 255, 22), 2)
		Render.FilledRect(Vec2(px + 10, ry + row_h - 8), Vec2(px + 10 + math.max(2, math.floor(bar_w * H.clamp(hp / 100, 0, 1))), ry + row_h - 5), hp_col, 2)
		local cm = S.unit_modes[id] or K.MODES.FOLLOW
		for di, d in ipairs(defs) do
			local ux = ubx0 + (di - 1) * (ubw + 3)
			local act = (cm == d.m)
			Render.FilledRect(Vec2(ux, ry + 3), Vec2(ux + ubw, ry + row_h - 6), act and Color(th.ac.r, th.ac.g, th.ac.b, 75) or th.btn, 3)
			Render.Rect(Vec2(ux, ry + 3), Vec2(ux + ubw, ry + row_h - 6), act and th.ac or th.line, 3, Enum.DrawFlags.None, 1.0)
			local sz = Render.TextSize(R.fb, 9, d.s)
			Render.Text(R.fb, 9, d.s, Vec2(ux + math.floor((ubw - sz.x) * 0.5), ry + math.floor((row_h - 9) * 0.5) - 1), act and th.ac or th.sub)
			S.pnl_hits[#S.pnl_hits + 1] = { x = ux, y = ry + 3, w = ubw, h = row_h - 9, unit_idx = id, mode = d.m }
		end
		ry = ry + row_h
	end
end

function R.draw_world(me, scr, now)
	if not ui.vis_on:Get() then return end
	local mp = Entity.GetAbsOrigin(me)
	-- Exact Patch 7.42a Anoint + Martyrdom Chain Labels
	if ui.z_show:Get() then
		if (now - S.z_marker_t) >= 0.18 then
			S.z_markers, S.z_marker_t = {}, now
			Z.scan(me, S.team, S.pid)
			for _, e in ipairs(Heroes.GetAll() or {}) do
				if H.alive_npc(e) and Entity.GetTeamNum(e) ~= S.team and not NPC.IsIllusion(e) then
					local _, vis = Render.WorldToScreen(Entity.GetAbsOrigin(e))
					if vis then
						local row = Z.plan(me, e, true)
						row.in_range = Z.plan(me, e).amount
						S.z_markers[#S.z_markers + 1] = row
					end
				end
			end
		end
		local sc = (ui.z_scale:Get() or 100) / 100.0
		local fsz = math.floor(14 * sc + 0.5)
		local dx, dy = ui.z_ox:Get() or 0, ui.z_oy:Get() or 90
		for _, row in ipairs(S.z_markers) do
			if H.alive_npc(row.target) then
				local anc = Entity.GetAbsOrigin(row.target) + Vector(0, 0, NPC.GetHealthBarOffset(row.target))
				local pos, vis = Render.WorldToScreen(anc)
				if vis then
					local lethal = row.in_range >= Entity.GetHealth(row.target) and not NPC.HasState(row.target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
					local lbl = tostring(row.amount) .. (lethal and (" • " .. L("lbl_kill")) or "")
					local w = Render.TextSize(R.fb, fsz, lbl).x + 36 * sc
					local x, y = math.floor(pos.x + dx - w * 0.5), math.floor(pos.y - dy)
					Render.FilledRect(Vec2(x, y), Vec2(x + w, y + 23 * sc), Color(23, 23, 29, 232), 5 * sc)
					Render.FilledRect(Vec2(x, y + 20 * sc), Vec2(x + w, y + 23 * sc), lethal and Color(224, 52, 68, 255) or Color(86, 224, 172, 220), 2 * sc)
					if R.chen_img and R.chen_img ~= 0 then Render.Image(R.chen_img, Vec2(x + 2 * sc, y + 1 * sc), Vec2(20 * sc, 20 * sc), Color(255, 255, 255, 255), 4 * sc) end
					Render.Text(R.fb, fsz, lbl, Vec2(x + 26 * sc, y + 3 * sc), lethal and Color(255, 128, 138, 255) or Color(246, 246, 248, 255))
				end
			end
		end
	end

	-- Penitence range ring
	if ui.vis_ranges:Get() and (ui.combo_key:IsDown() or ui.harass_key:IsDown()) then
		local ok, pen = H.can_cast(me, "penitence", false)
		if ok and pen then
			local r, pts = H.cast_range(me, pen, K.SPELLS.penitence), {}
			for s = 0, 32 do
				local a = s * (math.pi * 2 / 32)
				local sp, v = Render.WorldToScreen(Vector(mp.x + math.cos(a) * r, mp.y + math.sin(a) * r, mp.z + 10))
				if v then pts[#pts + 1] = sp end
			end
			if #pts >= 2 then Render.PolyLine(pts, Color(92, 224, 172, 115), 1.6) end
		end
	end

	-- Stack / Farm lines
	if ui.vis_camps:Get() and #S.camps > 0 then
		for _, u in ipairs(S.units) do
			local cid = S.unit_camp[H.idx(u)]
			local camp = cid and S.camps[cid]
			if camp then
				local p1, v1 = Render.WorldToScreen(Entity.GetAbsOrigin(u))
				local p2, v2 = Render.WorldToScreen(camp.pos)
				local is_s = (S.unit_modes[H.idx(u)] == K.MODES.STACK)
				local col = is_s and Color(110, 220, 255, 200) or Color(255, 200, 90, 200)
				if v1 and v2 then Render.Line(p1, p2, col, 1.5) end
				if v2 then
					local lbl = is_s and L("lbl_stack") or L("lbl_farm")
					local sz = Render.TextSize(R.fb, 10, lbl)
					Render.Text(R.fb, 10, lbl, Vec2(p2.x - sz.x * 0.5, p2.y - 14), col)
				end
			end
		end
	end

	-- Target line
	if ui.vis_target:Get() and (S.locked_target or S.preview_target) then
		local t = S.locked_target or S.preview_target
		if H.alive_vis(t) then
			local p1, v1 = Render.WorldToScreen(mp + Vector(0, 0, 16))
			local p2, v2 = Render.WorldToScreen(Entity.GetAbsOrigin(t) + Vector(0, 0, 16))
			if v1 and v2 then Render.Line(p1, p2, Color(92, 232, 178, 175), 1.8) end
		end
	end

	-- Hand of God Alert
	if ui.vis_hog:Get() and S.hog_alert and now <= S.hog_alert.until_at then
		local t1, t2 = L("lbl_save"), S.hog_alert.text
		local s1, s2 = Render.TextSize(R.fb, 12, t1), Render.TextSize(R.fn, 11, t2)
		local w = math.max(s1.x, s2.x) + 22
		local bx, by = math.floor(scr.x * 0.5 - w * 0.5), math.floor(scr.y * 0.13)
		Render.FilledRect(Vec2(bx, by), Vec2(bx + w, by + 36), Color(14, 18, 26, 230), 6)
		Render.Rect(Vec2(bx, by), Vec2(bx + w, by + 36), Color(96, 240, 156, 250), 6, Enum.DrawFlags.None, 1.5)
		Render.Text(R.fb, 12, t1, Vec2(bx + math.floor((w - s1.x) * 0.5), by + 4), Color(96, 240, 156, 255))
		Render.Text(R.fn, 11, t2, Vec2(bx + math.floor((w - s2.x) * 0.5), by + 19), Color(240, 245, 252, 245))
	end
end

function R.draw_badges(me)
	S.badge_hits = {}
	if not ui.inv_badges:Get() or Menu.Opened() or not Panorama then return end
	local hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	local th = R.theme()
	for slot = 0, 5 do
		local it = NPC.GetItemByIndex(me, slot)
		if it and Entity.IsAbility(it) then
			local info = K.HUD_MAP[Ability.GetName(it) or ""]
			if info then
				local p = (hud and hud:FindChildTraverse("inventory_slot_" .. slot)) or Panorama.GetPanelByName("inventory_slot_" .. slot, false)
				if p and p:IsValid() and p:IsVisible() then
					local b = p:GetBounds()
					if b and b.w and b.w > 12 then
						local mn = K.ITEMS[info.id].menu
						local wg = (info.kind == "off" and ui.off_items) or (info.kind == "sup" and ui.sup_items) or (info.kind == "neu_off" and ui.neu_off) or ui.neu_def
						local on = ui.items_on:Get() and wg:Get(mn)
						local lbl = on and L("badge_on") or L("badge_off")
						local bw, bh = 28, 14
						local bx, by = math.floor(b.x + b.w - bw - 1), math.floor(b.y + 1)
						Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), Color(14, 18, 26, 228), 3)
						Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), on and th.ac or th.line, 3, Enum.DrawFlags.None, 1.0)
						local sz = Render.TextSize(R.fb, 9, lbl)
						Render.Text(R.fb, 9, lbl, Vec2(bx + math.floor((bw - sz.x) * 0.5), by + 2), on and th.ac or th.sub)
						S.badge_hits[#S.badge_hits + 1] = { x = bx - 2, y = by - 2, w = bw + 4, h = bh + 4, wg = wg, mn = mn }
					end
				end
			end
		end
	end
end

function R.draw_conflict(scr)
	if not S.builtin_conflict then return end
	local t1, t2, t3 = L("warn_title"), L("warn_sub"), L("warn_path")
	local f1, f2, f3 = math.max(30, math.floor(scr.y * 0.044)), math.max(17, math.floor(scr.y * 0.021)), math.max(14, math.floor(scr.y * 0.017))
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
-- GitHub Auto-Updater (ro33-it/Chen_pro)
-- ============================================================================
function U.parse_ver(s)
	local a, b, c = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""):match("^v?(%d+)%.(%d+)%.(%d+)$")
	return a and { tonumber(a), tonumber(b), tonumber(c) } or nil
end
function U.cmp(a, b) for i = 1, 3 do if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end end; return 0 end
function U.read(p) local f = io and io.open and io.open(p, "rb"); if not f then return nil end; local d = f:read("*a"); f:close(); return d end
function U.write_safe(p, body)
	if not io or not io.open then return false end
	local orig = U.read(p)
	if orig and #orig > 0 then local fb = io.open(p .. ".backup", "wb"); if fb then fb:write(orig); fb:close() end end
	local tmp = p .. ".tmp"
	local ft = io.open(tmp, "wb"); if not ft then return false end
	ft:write(body); ft:flush(); ft:close()
	if U.read(tmp) ~= body then return false end
	if os and os.rename then
		local ok = os.rename(tmp, p)
		if not ok then os.remove(p); ok = os.rename(tmp, p) end
		if ok and U.read(p) == body then return true end
	end
	local f = io.open(p, "wb"); if not f then return false end
	f:write(body); f:flush(); f:close()
	if os and os.remove then os.remove(tmp) end
	return U.read(p) == body
end
function U.path()
	if debug and debug.getinfo then
		local s = (debug.getinfo(1, "S") or {}).source or ""
		if s:sub(1, 1) == "@" then return s:sub(2) end
	end
	return "scripts/chen.lua"
end
function U.urls(file)
	local out = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		out[#out + 1] = m.base .. "main/" .. file .. (m.bust and ("?t=" .. tostring(os.time())) or "")
	end
	return out
end
function U.fetch(urls, i, cb)
	if not HTTP or not HTTP.Request then cb(nil); return end
	if i > #urls then cb(nil); return end
	local ok = HTTP.Request("GET", urls[i], { timeout = 8, headers = { ["User-Agent"] = "Umbrella-ChenPro" } }, function(res)
		if res and (res.code == 200 or res.status == 200) and type(res.response) == "string" and #res.response > 0 then cb(res.response)
		else U.fetch(urls, i + 1, cb) end
	end)
	if not ok then U.fetch(urls, i + 1, cb) end
end
function U.refresh()
	local u = S.upd
	local msg = (u.st == "checking" and L("upd_st_chk"))
		or (u.st == "downloading" and string.format(L("upd_st_dl"), tostring(u.latest or "")))
		or (u.st == "updated" and string.format(L("upd_st_ok"), tostring(u.latest or "")))
		or (u.st == "available" and string.format(L("upd_st_avail"), tostring(u.latest or "")))
		or (u.st == "error" and L("upd_st_err"))
		or string.format(L("upd_st_idle"), K.VERSION)
	if ui.upd_status and ui.upd_status.Set then pcall(ui.upd_status.Set, ui.upd_status, msg) end
	if ui.upd_reload and ui.upd_reload.Visible then ui.upd_reload:Visible(u.need_reload) end
end
function U.install(ver)
	local u = S.upd; if u.busy then return end
	u.busy, u.st, u.latest = true, "downloading", ver; U.refresh()
	U.fetch(U.urls("chen.lua"), 1, function(body)
		u.busy = false
		if body and #body > 1000 and body:find("return script", 1, true) and U.write_safe(U.path(), body) then
			u.st, u.need_reload, u.card, u.mode = "updated", true, true, "updated"
		else u.st = "error" end
		U.refresh()
	end)
end
function U.check(manual)
	local u = S.upd
	if u.busy or (ui.upd_mode:Get() == 2 and not manual) then return end
	u.busy, u.st = true, "checking"; U.refresh()
	U.fetch(U.urls("version.txt"), 1, function(body)
		u.busy = false
		local rem = body and body:match("v?%d+%.%d+%.%d+")
		local rv, lv = U.parse_ver(rem), U.parse_ver(K.VERSION)
		if not rv then u.st = "error"; U.refresh(); return end
		if U.cmp(rv, lv) > 0 then
			u.latest = (rem:sub(1, 1) == "v") and rem or ("v" .. rem)
			u.st = "available"
			U.fetch(U.urls("changelog.txt"), 1, function(cb)
				u.notes = cb and cb:sub(1, 1800) or ""
				if ui.upd_mode:Get() == 1 and not Engine.IsInGame() then U.install(u.latest) else u.card, u.mode = true, "update" end
				U.refresh()
			end)
		else
			u.st = "idle"; U.refresh()
			if manual then U.fetch(U.urls("changelog.txt"), 1, function(cb) u.notes = cb and cb:sub(1, 1800) or ""; u.card, u.mode = true, "info" end) end
		end
	end)
end
function U.draw_card()
	local u = S.upd; if not u.card then return end
	local scr, th = Render.ScreenSize(), R.theme()
	local cw, ch = math.min(540, scr.x - 60), math.min(350, scr.y - 80)
	local cx, cy = math.floor((scr.x - cw) * 0.5), math.floor((scr.y - ch) * 0.5)
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + cw, cy + ch), th.bg, 10)
	Render.Rect(Vec2(cx, cy), Vec2(cx + cw, cy + ch), th.ac, 10, Enum.DrawFlags.None, 1.5)
	Render.Text(R.fb, 15, L("upd_card_title") .. " (" .. tostring(u.latest or K.VERSION) .. ")", Vec2(cx + 16, cy + 14), th.txt)
	local y, n = cy + 44, 0
	for ln in ((u.notes ~= "" and u.notes or K.VERSION) .. "\n"):gmatch("([^\n]*)\n") do
		n = n + 1; if n <= 14 then Render.Text(R.fn, 11, ln:sub(1, 78), Vec2(cx + 16, y), th.sub); y = y + 17 end
	end
	u.btns = {}
	local by = cy + ch - 38
	local function btn(id, bx, bw, lbl, acc)
		Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + 26), acc and Color(th.ac.r, th.ac.g, th.ac.b, 90) or th.btn, 5)
		Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + 26), acc and th.ac or th.line, 5, Enum.DrawFlags.None, 1.0)
		local sz = Render.TextSize(R.fb, 11, lbl)
		Render.Text(R.fb, 11, lbl, Vec2(bx + math.floor((bw - sz.x) * 0.5), by + 6), th.txt)
		u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = 26 }
	end
	if u.mode == "update" then btn("inst", cx + cw - 216, 98, L("upd_btn_inst"), true); btn("close", cx + cw - 110, 94, L("upd_btn_later"), false)
	elseif u.mode == "updated" then btn("rel", cx + cw - 216, 108, L("upd_btn_reload"), true); btn("close", cx + cw - 100, 84, L("upd_btn_close"), false)
	else btn("close", cx + cw - 110, 94, L("upd_btn_close"), false) end
end
function U.on_key(data)
	local u = S.upd; if not u.card or not data or data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE then u.card = false; return false end
	if data.key == Enum.ButtonCode.KEY_MOUSE1 then
		local mx, my = Input.GetCursorPos()
		for _, b in ipairs(u.btns) do
			if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				if b.id == "inst" then U.install(u.latest)
				elseif b.id == "rel" and Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem()
				else u.card = false end
				return false
			end
		end
	end
	return true
end
ui.upd_check:SetCallback(function() U.check(true) end)
ui.upd_notes:SetCallback(function() U.fetch(U.urls("changelog.txt"), 1, function(cb) S.upd.notes = cb and cb:sub(1, 1800) or ""; S.upd.card, S.upd.mode = true, "info" end) end)
ui.upd_reload:SetCallback(function() if Engine and Engine.ReloadScriptSystem then Engine.ReloadScriptSystem() end end)

-- ============================================================================
-- Umbrella Callbacks
-- ============================================================================
function script.OnScriptsLoaded()
	U.refresh()
	if ui.upd_mode:Get() ~= 2 then U.check(false) end
end

function script.OnGameEnd()
	S.units, S.units_map, S.scan, S.busy, S.sent, S.slot, S.cast_cd, S.spells_cache = {}, {}, {}, {}, {}, {}, {}, {}
	S.unit_modes, S.unit_camp, S.unit_lane, S.camp_empty_min = {}, {}, {}, {}
	S.stack_aggro_min, S.stack_pull_min, S.enemies, S.allies, S.projs = {}, {}, {}, {}, {}
	S.mode, S.cmd_target, S.target, S.hero_target, S.locked_target, S.dance_center = nil, nil, nil, nil, nil, nil
	S.z_chain, S.z_armed, S.z_auto, S.z_markers, S.camps_loaded, S.camps = nil, nil, nil, {}, false, {}
end

function script.OnFrame()
	if S.upd.card then R.init(); U.draw_card() end
end

function script.OnUpdate()
	if not ui.enable:Get() or not Engine.IsInGame() then return end
	local me = H.local_chen()
	if not me then S.target, S.busy, S.units_map, S.z_chain, S.z_armed = nil, {}, {}, nil, nil; return end
	if GameRules and GameRules.IsPaused and GameRules.IsPaused() then return end
	local now = H.now()
	H.update_trackers(me, now)
	H.collect_creeps(me, now)

	-- Patch 7.42a Anoint + Martyrdom Killsteal Chain
	Z.tick(me, now)

	-- Global Hand of God Save Predictor & Wand
	if H.run_hog_save(me, now) then return end
	H.run_wand(me, now)

	-- One-press Mode Keys
	if not Input.IsInputCaptured() then
		local function cur_tgt()
			return Input.GetNearestHeroToCursor(S.team, Enum.TeamType.TEAM_ENEMY)
				or Input.GetNearestUnitToCursor(S.team, Enum.TeamType.TEAM_ENEMY)
		end
		if ui.key_attack:IsPressed() then
			local t = cur_tgt(); if H.alive_vis(t) then S.mode, S.cmd_target = "attack", t; H.log("attack cursor") end
		end
		if ui.key_block:IsPressed() then
			local t = cur_tgt(); if H.alive_vis(t) then S.mode, S.cmd_target = "block", t; H.log("block cursor") end
		end
		if ui.key_dance:IsPressed() then
			if S.mode == "dance" then S.mode = nil
			else
				local t = cur_tgt()
				S.mode, S.dance_t0, S.cmd_target = "dance", now, H.alive_vis(t) and t or nil
				local dc = ui.dance_center:Get()
				S.dance_center = (dc == 1 and Input.GetWorldCursorPos()) or ((dc == 2 and S.cmd_target) and Entity.GetAbsOrigin(S.cmd_target)) or Entity.GetAbsOrigin(me)
			end
		end
		if ui.key_push:IsPressed() then
			local pm = (ui.push_lane:Get() == 1) and K.MODES.PUSH_MAX or K.MODES.PUSH_NEAR
			H.set_all_mode(pm)
		end
		if ui.stack_key:IsPressed() then H.set_all_mode(K.MODES.STACK) end
		if ui.farm_key:IsPressed() then H.set_all_mode(K.MODES.FARM) end
		if ui.key_hold:IsPressed() then H.set_all_mode(K.MODES.HOLD) end
		if ui.key_recall:IsPressed() then S.mode, S.cmd_target, S.recall_until = nil, nil, now + 4.0; for _, u in ipairs(S.units) do S.unit_modes[H.idx(u)] = K.MODES.FOLLOW end end
		if ui.pers_key:IsDown() then H.run_persuade(me, now, true) end
	end

	-- Active Hero Combo / Harass
	local blocked = Input.IsInputCaptured()
	local combo_down = (not blocked) and ui.combo_key:IsDown()
	local harass_down = (not blocked) and ui.harass_key:IsDown()
	if combo_down and not S.was_combo then S.pending, S.was_combo = nil, true
	elseif not combo_down and S.was_combo then S.was_combo, S.pending, S.locked_target = false, nil, nil end

	-- Unit Controller Tick (10 Hz, Humanizer-gated budget)
	if now >= S.next_tick_t then
		S.next_tick_t = now + 0.10
		H.refill_budget(now)
		H.update_gate()
		S.busy = {}
		local used_stk, used_frm = {}, {}
		local list = S.units
		if #list > 0 then
			if S.mode == "dance" then
				if ui.dance_center:Get() == 0 then S.dance_center = Entity.GetAbsOrigin(me) end
				if ui.dance_center:Get() == 2 and H.alive_vis(S.cmd_target) then S.dance_center = Entity.GetAbsOrigin(S.cmd_target) end
				H.carousel(list, now)
			elseif S.mode == "attack" and H.alive_vis(S.cmd_target) then
				H.attack_all(list, S.cmd_target); H.cast_creep_spells(list, S.cmd_target, now)
			elseif S.mode == "block" and H.alive_vis(S.cmd_target) then
				H.block_target(list, S.cmd_target); H.cast_creep_spells(list, S.cmd_target, now)
			else
				if S.mode == "attack" or S.mode == "block" then S.mode, S.cmd_target = nil, nil end
				local free_list = {}
				for i, u in ipairs(list) do
					local um = S.unit_modes[H.idx(u)] or K.MODES.FOLLOW
					if um == K.MODES.PUSH_NEAR or um == K.MODES.PUSH_MAX then
						local lo = (um == K.MODES.PUSH_MAX) and H.pick_lane(me, Entity.GetAbsOrigin(u), 1) or nil
						local pt = H.run_push_units(me, { u }, lo)
						if pt then H.cast_creep_spells({ u }, pt, now) end
					elseif um == K.MODES.STACK then
						H.run_stack_unit(u, used_stk, true)
					elseif um == K.MODES.FARM then
						H.run_farm_unit(me, u, used_frm, now)
					elseif um == K.MODES.HOLD then
						H.hold_all({ u }, Entity.GetAbsOrigin(me))
					elseif ui.stack_on:Get() and i == #list and H.dota_time() >= 58 and (H.dota_time() % 60) >= 39.0 then
						H.run_stack_unit(u, used_stk, false)
					elseif ui.farm_on:Get() and H.dota_time() >= 60 then
						H.run_farm_unit(me, u, used_frm, now)
					else
						free_list[#free_list + 1] = u
					end
				end
				if #free_list > 0 then
					if now < S.recall_until then
						H.formation(me, free_list, 180)
					elseif ui.uc_mytarget:Get() and H.alive_vis(S.hero_target) and not Entity.IsSameTeam(S.hero_target, me)
						and H.dist2d(Entity.GetAbsOrigin(me), Entity.GetAbsOrigin(S.hero_target)) <= K.MY_TARGET_RANGE then
						H.attack_all(free_list, S.hero_target); H.cast_creep_spells(free_list, S.hero_target, now)
					else
						local ft = ui.uc_fight:Get() and H.pick_fight_target(me) or nil
						if ft then H.attack_all(free_list, ft); H.cast_creep_spells(free_list, ft, now)
						else
							H.cast_creep_spells(free_list, nil, now)
							if ui.uc_follow:Get() then H.formation(me, free_list, ui.uc_spread:Get()) end
						end
					end
				end
			end
		end
		H.guard_selection(me, now)
	end

	if combo_down then H.run_combo(me, H.combo_target(me, true), now, false); return end
	if harass_down then H.run_combo(me, H.combo_target(me, true), now, true); return end
	H.combo_target(me, false)

	-- Passive Hero Automations
	if (now - S.last_manual_t) >= (ui.manual_pause:Get() or 0.5) and not H.stealth(me) then
		if H.run_interrupt(me, now) then return end
		if H.run_killsteal(me, now) then return end
		if H.run_support_items(me, now, false) then return end
		if H.run_divine_favor(me, now, false) then return end
		if H.run_recall_742a(me, now) then return end
		H.run_persuade(me, now, false)
	end
end

function script.OnDraw()
	if not ui.enable:Get() or not Engine.IsInGame() then return end
	local me = H.local_chen()
	if not me then return end
	H.check_conflict()
	R.init()
	local scr = Render.ScreenSize()
	R.draw_world(me, scr, H.now())
	R.draw_panel(me, scr)
	R.draw_badges(me)
	R.draw_conflict(scr)
end

function script.OnKeyEvent(data)
	if U.on_key(data) == false then return false end
	if not ui.enable:Get() or not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then S.pnl_drag = false; return true end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN or Menu.Opened() then return true end
	local mx, my = Input.GetCursorPos()
	for _, h in ipairs(S.pnl_hits) do
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			if h.all then H.set_all_mode(h.mode) else H.set_one_mode(h.unit_idx, h.mode) end
			return false
		end
	end
	if S.pnl_hdr and not ui.pnl_lock:Get() then
		local hd = S.pnl_hdr
		if mx >= hd.x and mx <= hd.x + hd.w and my >= hd.y and my <= hd.y + hd.h then
			S.pnl_drag, S.pnl_dx, S.pnl_dy = true, mx - hd.x, my - hd.y; return false
		end
	end
	for _, b in ipairs(S.badge_hits) do
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
			b.wg:Set(b.mn, not b.wg:Get(b.mn)); return false
		end
	end
	return true
end

function script.OnPrepareUnitOrders(data)
	if not ui.enable:Get() or not data or data.identifier == K.ORD_ID then return true end
	local me = H.local_chen()
	if not me then return true end
	local units = data.npc and { data.npc } or {}
	if data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_SELECTED_UNITS then
		units = Player.GetSelectedUnits(data.player) or {}
	elseif data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_HERO_ONLY then
		units = { me }
	end
	local my_idx, mine, others = H.idx(me), 0, 0
	for _, u in ipairs(units) do
		local id = H.idx(u)
		if id == my_idx then
			others = others + 1
			local ord = data.order
			if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET then
				S.last_manual_t = H.now()
			end
			if ui.protect_scepter:Get() and H.hog_channel(me) then
				if K.MOVE_ORDERS[ord] or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET then
					return false
				end
			end
			if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target and not Entity.IsSameTeam(data.target, me) then
				S.hero_target = data.target
			elseif K.MOVE_ORDERS[ord] or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION then
				S.hero_target = nil
			end
		elseif S.units_map[id] then mine = mine + 1
		else others = others + 1 end
	end
	if ui.uc_block_clicks:Get() and mine > 0 and others == 0 then return false end
	return true
end

function script.OnProjectile(data)
	if not ui.enable:Get() or not data then return end
	local me = H.local_chen()
	if not me then return end
	local now = H.now()
	if data.isAttack and H.same(data.source, me) then S.last_atk_launch_t = now end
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
			dmg = H.mitigate(tgt, raw > 0 and raw or 220, "magic")
		end
		S.projs[data.handle or ("p_" .. tostring(now) .. "_" .. tostring(spd))] = { tgt_idx = H.idx(tgt), dmg = dmg, impact_at = now + (dist / spd) }
	end
end

function script.OnProjectileDestroy(data)
	if data and data.handle then S.projs[data.handle] = nil end
end

return script
