# Chen Pro (Umbrella API v2.0)

**Версия:** `v1.0.0`  
**Путь в меню:** `Heroes → Hero List → Chen Pro`

Самодостаточный скрипт на Chen (`npc_dota_hero_chen`) для Umbrella v2.0 с глобальным предиктором спасения `Hand of God`, чейн-контролем нейтральных крипов без наложения, авто-приручением и отзывом крипов, авто-стаком леса, пушем линий и встроенным автообновлением с GitHub.

## Основные функции

* **Глобальный Hand of God:** предиктор летального урона от входящих снарядов и DoT, пороги HP союзников и Chen, проверка на `Ice Blast`, учёт таланта 25-го уровня на развеивание и жёсткая защита 6-секундного канала с Aghanim's Scepter.
* **Чейн-контроль крипов без наложения:** синхронизированная цепочка контроля (`Centaur War Stomp` → `Dark Troll Ensnare` → `Mud Golem Hurl Boulder` → `Frogmen` → `Ogre Smash`), векторный `Wildwing Hurricane`, `Satyr Purge` по врагам и союзникам, обзор/харасс с `Harpy`, авто-бафы (`Ogre Frost Armor`, `Thunderhide Frenzy`, `Hill Troll Heal`, `Frogmen Bubble`) и бодиблок.
* **Авто-приручение и спасение крипов:** приоритет выбора лучших крипов по уровню `Holy Persuasion`, с учётом `Aghanim's Shard` и лимита древних с `Aghanim's Scepter`, отзыв и спасение раненых крипов, плюс автоматический стак лесных лагерей.
* **Умное комбо и харасс:** `Penitence` + фокус атаки крипов и Chen, `Divine Favor` на уязвимых союзников и крипов, `Zealot`, `Martyrdom`, авто-киллстил и авто-сбив прерываемых заклинаний/TP.
* **Полная синергия предметов:** **Mekansm / Guardian Greaves**, **Drum of Endurance / Boots of Bearing**, **Pipe of Insight**, **Crimson Guard**, **Solar Crest**, **Pavise**, **Glimmer Cape**, **Force Staff / Hurricane Pike**, **Lotus Orb**, **Holy Locket**, **Scythe of Vyse**, **Rod of Atos / Gleipnir**, **Orchid / Bloodthorn**, а также нейтральные предметы.
* **Визуалы и HUD:** компактный HUD статуса прирученных крипов, мировые индикаторы, кликабельные бейджи `ВКЛ/ВЫКЛ` на слотах инвентаря, предупреждение при включённом встроенном скрипте Chen и автообновление с GitHub.

## Горячие клавиши

Настраиваются в **Main Settings** (`Heroes → Hero List → Chen Pro`):
* **Клавиша комбо** (по умолчанию `Mouse5`) — полное комбо (`Penitence`, `Divine Favor`, предметы, фокус и чейн-контроль крипов).
* **Клавиша харасса** — орб-харасс и пок по цели с крипами.
* **Клавиша пуша линии** — пуш линий и фарм волн крипами.
* **Клавиша приручения лучшего** — ручной поиск и приручение приоритетного нейтрального крипа рядом.
* **Клавиша стака лагеря** — стак ближайшего лесного лагеря свободным крипом.
* **Клавиша побега (Escape)** — диспел, сейв-предметы, `Hand of God` при угрозе и отход.

## Установка

1. Скачайте [`chen.lua`](https://raw.githubusercontent.com/ro33-it/Chen_pro/main/chen.lua) (или файл из [Releases](https://github.com/ro33-it/Chen_pro/releases)).
2. Поместите `chen.lua` в папку `Umbrella/scripts/`.
3. Перезагрузите скрипты в меню Umbrella и включите **Heroes → Hero List → Chen Pro**.

## История изменений

Полный список изменений доступен в [`changelog.txt`](https://github.com/ro33-it/Chen_pro/blob/main/changelog.txt).