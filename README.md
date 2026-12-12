# Puck Pro (Umbrella API v2.0)

Продвинутый скрипт на **Puck** для Dota 2 (Umbrella API v2.0) со встроенным автообновлением через GitHub.

Репозиторий: `https://github.com/ro33-it/puck-pro`

---

## Возможности / Features

- **Комбо (2 про-режима)**:
  - **Фулл урон (Про-прокаст)** — Blink / Orb-in -> мгновенные ампы (`Shiva / Veil / Crozier`) + контроль (`Hex / Abyssal / Bloodthorn / Orchid / Nullifier`) -> `Ethereal Blade` -> `Dream Coil` -> `Waning Rift` -> `Illusory Orb` сквозь цель -> `Dagon` (синхрон с Ethereal) -> `Shard Phase Shift` (0.12с тычка) -> `Refresher Orb` (2-й круг) + агрессивный догон на Jaunt.
  - **Фулл сейф (Про-уход)** — умная сейв-орба мимо врагов -> `Blink` на край радиуса -> мгновенный контроль + `Dream Coil` + отскок `Waning Rift` назад + быстрый бёрст -> `Phase Shift` -> 0-тик выход через `Ethereal Jaunt / 0-turn Blink / Fallen Sky / Wind Waker` + удержание безопасной дистанции после ухода.
- **Предметы и приоритеты**:
  - Настраиваемый порядок (drag & drop) атакующих, защитных, нейтральных предметов и сбития Linken's Sphere.
  - Мгновенная активация защитных предметов (Blade Mail, Pipe, Crimson, Bloodstone, Lotus, Manta, BKB и др.) сразу после выхода из Phase Shift.
- **Эскейп и мобильность**:
  - Логика: **Blink / Fallen Sky -> Phase Shift -> Illusory Orb -> Ethereal Jaunt** на максимальную дальность.
  - 18 настраиваемых предметов эскейпа (включая нейтралку **Fallen Sky**).
- **Авто-функции**:
  - **Auto Phase Shift (Доджер)** — направленные скиллы, линейные скиллшоты, замахи 85+ опасных AoE-способностей, смертельные тычки, бэкап через Eul / Wind Waker.
  - **Auto Dream Coil** — поиск лучшей точки мульти-Coil.
  - **Auto Interrupt** — сбив TP и ченнелингов (Hex, Eul, Abyssal, Atos, Gleipnir, Dream Coil, Orchid).
  - **Auto Killsteal** — точный расчёт урона с учётом маг. резиста, спелл-ампа и барьеров.
- **Дополнительные настройки (Additional Settings)**:
  - Выбор цели, Хит-энд-ран, Контроль юнитов (иллюзии/призывы), кликабельные **Вкл/Выкл** индикаторы предметов прямо в инвентаре.
- **Автообновление через GitHub**:
  - Проверка обновлений через GitHub Raw + 3 CDN-зеркала jsDelivr.
  - Режимы: **Спрашивать** (карточка с чейнджлогом), **Авто** (тихая установка в главном меню), **Выкл**.
  - Валидация скачанного Lua-кода, резервная копия `.backup`, автоочистка дубликатов `puck_pro (1).lua`.

---

## Установка / Installation

1. Скачайте файл [`puck_pro.lua`](puck_pro.lua).
2. Поместите его в папку `Umbrella/scripts/puck_pro.lua`.
3. В игре откройте меню Umbrella: **Heroes -> Hero List -> Puck Pro**.

---

## Как выпускать обновления / How to Release Updates

Чтобы пользователи автоматически получили новую версию:

1. Обновите версию в `puck_pro.lua`:
   - `VERSION = "v3.2.1"`
   - добавьте описание изменений в `K.CHANGELOG` и `K.CHANGELOG_HISTORY`
2. Обновите `version.txt`:
   ```txt
   v3.2.1
   ```
3. Добавьте блок `[v3.2.1]` в начало `changelog.txt`:
   ```txt
   [v3.2.1]
   ru:
   - Краткое описание изменения
   en:
   - Short description of the change
   ```
4. Загрузите `puck_pro.lua`, `version.txt` и `changelog.txt` в ветку **`main`** репозитория `ro33-it/puck-pro`.
   *(Опционально можно создать GitHub Release / тег `v3.2.1` — апдейтер поддерживает и теги, и прямую загрузку из ветки `main`.)*
